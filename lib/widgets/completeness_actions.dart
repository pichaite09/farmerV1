import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/api_models.dart';
import '../providers/completeness_provider.dart';
import '../services/api_session.dart';
import '../services/offline_queue.dart';
import '../widgets/farmer_ui.dart';
import '../widgets/quick_form.dart';
import '../screens/activities_screen.dart';
import '../screens/field_inspections_screen.dart';
import '../screens/finance_screen.dart';
import '../screens/fuel_management_screen.dart';
import '../screens/plots_screen.dart';

IconData completenessIcon(String componentKey) => switch (componentKey) {
  'plots' => Icons.landscape_outlined,
  'vehicles' => Icons.agriculture_outlined,
  'fuel' => Icons.local_gas_station_outlined,
  'inspections' => Icons.fact_check_outlined,
  'transactions' => Icons.receipt_long_outlined,
  'activities' => Icons.eco_outlined,
  _ => Icons.auto_awesome_outlined,
};

void _toast(BuildContext context, String text) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

/// Opens the form / field that fixes a completeness gap. Returns true when
/// data changed (the caller may want to refresh its own view).
Future<bool> handleCompletenessGap(
  BuildContext context,
  CompletenessGap gap,
  CompletenessController ctl,
) async {
  final api = context.read<ApiSession>().api;
  var changed = false;
  try {
    switch (gap.target) {
      case 'new_plot':
        final result = await showDialog<Map<String, dynamic>>(
          context: context,
          builder: (_) => const PlotFormDialog(),
        );
        if (result != null) {
          await api.createPlot(
            result['name'] as String,
            result['area'] as double,
            result['soil'] as String?,
          );
          changed = true;
        }
      case 'plot_photo':
        final plot = ctl.plots.where((p) => p.id == gap.refId).firstOrNull;
        if (plot == null) break;
        final source = await showModalBottomSheet<ImageSource>(
          context: context,
          builder: (sheet) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.camera_alt_outlined),
                  title: const Text('ถ่ายรูป'),
                  onTap: () => Navigator.pop(sheet, ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: const Text('เลือกจากคลังรูปภาพ'),
                  onTap: () => Navigator.pop(sheet, ImageSource.gallery),
                ),
              ],
            ),
          ),
        );
        if (source == null) break;
        final files = <XFile>[];
        if (source == ImageSource.camera) {
          final file = await ImagePicker().pickImage(
            source: source,
            imageQuality: 60,
            maxWidth: 900,
          );
          if (file != null) files.add(file);
        } else {
          files.addAll(
            await ImagePicker().pickMultiImage(
              imageQuality: 60,
              maxWidth: 900,
            ),
          );
        }
        if (files.isEmpty) break;
        try {
          await api.uploadAttachments(
            parentType: 'plot',
            parentId: plot.id,
            files: files,
          );
          _toast(context, 'เพิ่มรูปแปลงแล้ว ${files.length} รูป');
          changed = true;
        } on OfflineQueuedException {
          _toast(context, 'ออฟไลน์: รูปแปลงเข้าคิวอัปโหลดแล้ว');
          changed = true;
        }
      case 'new_vehicle':
        final ok = await showDialog<bool>(
          context: context,
          builder: (_) => const VehicleFormDialog(),
        );
        changed = ok == true;
      case 'vehicle':
        final vehicle = ctl.vehicles
            .where((v) => v.id == gap.refId)
            .firstOrNull;
        if (vehicle == null) break;
        final ok = await showDialog<bool>(
          context: context,
          builder: (_) => VehicleFormDialog(vehicle: vehicle),
        );
        changed = ok == true;
      case 'new_fuel':
        if (ctl.vehicles.isEmpty) {
          _toast(context, 'กรุณาเพิ่มยานพาหนะก่อน');
          break;
        }
        final ok = await showQuickPage<bool>(
          context,
          FuelFormDialog(vehicles: ctl.vehicles, initialVehicleId: gap.refId),
        );
        changed = ok == true;
      case 'fuel':
        final record = ctl.fuelRecords
            .where((r) => r.id == gap.refId)
            .firstOrNull;
        if (record == null || ctl.vehicles.isEmpty) break;
        final ok = await showQuickPage<bool>(
          context,
          FuelFormDialog(record: record, vehicles: ctl.vehicles),
        );
        changed = ok == true;
      case 'new_inspection':
        final ok = await showNewFieldInspectionDialog(context);
        changed = ok == true;
      case 'inspection':
        final inspection = ctl.inspections
            .where((i) => i.id == gap.refId)
            .firstOrNull;
        if (inspection == null || ctl.plots.isEmpty) break;
        final ok = await showQuickPage<bool>(
          context,
          FieldInspectionFormDialog(
            existing: inspection,
            plots: ctl.plots,
            cycles: ctl.cycles,
            initialCycleId: inspection.cycleId,
          ),
        );
        changed = ok == true;
      case 'new_activity':
        final ok = await showNewActivityDialog(context);
        changed = ok == true;
      case 'activity':
        final activity = ctl.activities
            .where((a) => a.id == gap.refId)
            .firstOrNull;
        if (activity == null) break;
        final ok = await showQuickPage<bool>(
          context,
          ActivityFormDialog(
            activity: activity,
            cycles: ctl.cycles,
            initialCycleId: activity.cycleId,
          ),
        );
        changed = ok == true;
      case 'new_tx':
        final ok = await showNewTransactionDialog(context);
        changed = ok == true;
      case 'tx':
        final tx = ctl.transactions.where((t) => t.id == gap.refId).firstOrNull;
        if (tx == null) break;
        final picked = await pickCycleId(
          context,
          cycles: ctl.cycles,
          selectedId: tx.cycleId,
          allowNone: true,
          title: 'เลือกรอบให้รายการนี้',
        );
        if (picked == null || picked.isEmpty) break;
        await api.updateTransaction(tx.id, {'cycleId': picked});
        _toast(context, 'จัดรายการเข้ารอบแล้ว');
        changed = true;
    }
  } catch (e) {
    _toast(context, 'ดำเนินการไม่สำเร็จ: $e');
  }
  if (changed) {
    await ctl.load();
  }
  return changed;
}

/// Circular completion ring used on cards and the completeness page.
class CompletenessRing extends StatelessWidget {
  const CompletenessRing({
    super.key,
    required this.score,
    this.size = 54,
    this.stroke = 6,
    this.labelSize = 12.5,
  });
  final int score;
  final double size;
  final double stroke;
  final double labelSize;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: CircularProgressIndicator(
            value: (score.clamp(0, 100)) / 100,
            strokeWidth: stroke,
            backgroundColor: kLineSoft,
            valueColor: const AlwaysStoppedAnimation(kGreen700),
            strokeCap: StrokeCap.round,
          ),
        ),
        Text(
          '$score%',
          style: TextStyle(
            fontSize: labelSize,
            fontWeight: FontWeight.w800,
            color: kGreen800,
            height: 1.1,
          ),
        ),
      ],
    ),
  );
}

/// One gap row with a compact action pill on the right.
class CompletenessGapRow extends StatelessWidget {
  const CompletenessGapRow({
    super.key,
    required this.gap,
    required this.controller,
    this.onChanged,
  });
  final CompletenessGap gap;
  final CompletenessController controller;
  final Future<void> Function()? onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        FarmerSquareIcon(
          icon: completenessIcon(gap.componentKey),
          bg: kGreenSoft,
          fg: kGreen800,
          size: 28,
          iconSize: 14,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            gap.title,
            style: const TextStyle(
              fontSize: 12.2,
              fontWeight: FontWeight.w600,
              color: kText,
              height: 1.35,
            ),
          ),
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: () async {
            final changed = await handleCompletenessGap(
              context,
              gap,
              controller,
            );
            if (changed) await onChanged?.call();
          },
          style: TextButton.styleFrom(
            foregroundColor: kGreen800,
            backgroundColor: kGreen50,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          child: Text(
            gap.actionLabel,
            style: const TextStyle(fontSize: 11.4, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ),
  );
}

/// Completeness summary card used on Today and Farm.
class CompletenessCard extends StatelessWidget {
  const CompletenessCard({
    super.key,
    this.maxGaps = 3,
    this.onViewAll,
    this.onChanged,
  });
  final int maxGaps;
  final VoidCallback? onViewAll;
  final Future<void> Function()? onChanged;

  @override
  Widget build(BuildContext context) {
    final ctl = context.watch<CompletenessController>();
    final res = ctl.result;
    final gaps = res.gaps.take(maxGaps).toList();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const FarmerSquareIcon(
                icon: Icons.auto_awesome_outlined,
                bg: kGreenSoft,
                fg: kGreen800,
                size: 32,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ข้อมูลฟาร์มครบถ้วน',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: kInk,
                        height: 1.3,
                      ),
                    ),
                    SizedBox(height: 1),
                    Text(
                      'ช่วยให้สรุปต้นทุน–กำไรต่อรอบแม่นยำ · อัปเดตวันนี้',
                      style: TextStyle(
                        fontSize: 11,
                        color: kMuted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (!ctl.loaded && ctl.loading)
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                )
              else
                CompletenessRing(score: res.score),
            ],
          ),
          const SizedBox(height: 8),
          if (gaps.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 18,
                    color: kGreen700,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      ctl.loaded
                          ? 'ข้อมูลสำคัญครบถ้วนแล้ว'
                          : 'กำลังตรวจสอบข้อมูล...',
                      style: const TextStyle(
                        fontSize: 12.3,
                        fontWeight: FontWeight.w600,
                        color: kGreen800,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            for (final g in gaps)
              CompletenessGapRow(gap: g, controller: ctl, onChanged: onChanged),
            if (res.gaps.length > maxGaps && onViewAll != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: onViewAll,
                  style: TextButton.styleFrom(
                    foregroundColor: kGreen800,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'ดูจุดที่ขาดทั้งหมด ${res.gaps.length} จุด ›',
                    style: const TextStyle(
                      fontSize: 11.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
