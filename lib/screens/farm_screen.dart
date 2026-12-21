import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/api_models.dart';
import '../providers/completeness_provider.dart';
import '../services/api_session.dart';
import '../services/offline_queue.dart';
import '../widgets/attachment_thumbnail.dart';
import '../widgets/completeness_actions.dart';
import '../widgets/farmer_ui.dart';
import '../widgets/quick_form.dart';
import 'completeness_screen.dart';
import 'fuel_management_screen.dart' show VehicleFormDialog;
import 'notification_screen.dart';
import 'plots_screen.dart';
import 'settings_screen.dart';

class FarmScreen extends StatefulWidget {
  const FarmScreen({super.key});
  @override
  State<FarmScreen> createState() => _FarmScreenState();
}

class _FarmScreenState extends State<FarmScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final c = maybeRead<CompletenessController>(context);
      if (c != null && !c.loading) c.load();
    });
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _openCompleteness() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const CompletenessScreen()));
  }

  Future<void> _plotForm(CompletenessController c, {Plot? plot}) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => PlotFormDialog(plot: plot),
    );
    if (result == null || !mounted) return;
    try {
      final api = context.read<ApiSession>().api;
      if (plot == null) {
        await api.createPlot(
          result['name'] as String,
          result['area'] as double,
          result['soil'] as String?,
        );
      } else {
        await api.updatePlot(
          plot.id,
          result['name'] as String,
          result['area'] as double,
          result['soil'] as String?,
        );
      }
      await c.load();
    } catch (e) {
      _toast('บันทึกแปลงไม่สำเร็จ: $e');
    }
  }

  Future<void> _deletePlot(CompletenessController c, Plot plot) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('ยืนยันการลบ'),
        content: Text('ต้องการลบแปลง "${plot.name}" หรือไม่?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('ลบ'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    try {
      await context.read<ApiSession>().api.deletePlot(plot.id);
      await c.load();
    } catch (e) {
      _toast('ลบแปลงไม่สำเร็จ: $e');
    }
  }

  Future<void> _plotPhoto(CompletenessController c, Plot plot) async {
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
    if (source == null || !mounted) return;
    final files = <XFile>[];
    if (source == ImageSource.camera) {
      final file = await ImagePicker().pickImage(
        source: source,
        imageQuality: 60,
        maxWidth: 1000,
      );
      if (file != null) files.add(file);
    } else {
      files.addAll(
        await ImagePicker().pickMultiImage(imageQuality: 60, maxWidth: 1000),
      );
    }
    if (files.isEmpty || !mounted) return;
    try {
      await context.read<ApiSession>().api.uploadAttachments(
        parentType: 'plot',
        parentId: plot.id,
        files: files,
      );
      _toast('เพิ่มรูปแปลงแล้ว ${files.length} รูป');
      await c.load();
    } on OfflineQueuedException {
      _toast('ออฟไลน์: รูปแปลงเข้าคิวอัปโหลดแล้ว');
      await c.load();
    } catch (e) {
      _toast('อัปโหลดรูปไม่สำเร็จ: $e');
    }
  }

  Future<void> _vehicleForm(CompletenessController c, {Vehicle? v}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => VehicleFormDialog(vehicle: v),
    );
    if (ok == true && mounted) await c.load();
  }

  Future<void> _deleteVehicle(CompletenessController c, Vehicle v) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('ยืนยันการลบ'),
        content: Text('ต้องการลบ "${v.name}" หรือไม่?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('ลบ'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    try {
      await context.read<ApiSession>().api.delete('/vehicles/${v.id}');
      await c.load();
    } catch (e) {
      _toast('ลบยานพาหนะไม่สำเร็จ: $e');
    }
  }

  Future<void> _logout() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('ออกจากระบบ'),
        content: const Text('ต้องการออกจากระบบตอนนี้หรือไม่?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('ออกจากระบบ'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) {
      await context.read<ApiSession>().logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<CompletenessController>();
    if (!c.loaded && c.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (!c.loaded && c.error != null) {
      return FarmerEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'โหลดข้อมูลฟาร์มไม่สำเร็จ',
        subtitle: c.error!,
        actionLabel: 'ลองใหม่',
        actionIcon: Icons.refresh,
        onAction: c.load,
      );
    }
    final plots = c.plots;
    final vehicles = c.vehicles;
    final totalArea = plots.fold<double>(0, (s, p) => s + p.area);
    final areaText = totalArea == totalArea.roundToDouble()
        ? totalArea.toStringAsFixed(0)
        : totalArea.toStringAsFixed(1);
    return RefreshIndicator(
      onRefresh: c.load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          CompletenessCard(maxGaps: 4, onViewAll: _openCompleteness),
          const SizedBox(height: 14),
          _sectionHeader(
            'แปลงเกษตร · ${plots.length} แปลง $areaText ไร่',
            onAdd: () => _plotForm(c),
          ),
          const SizedBox(height: 6),
          FarmerCard(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              children: [
                if (plots.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: TextButton.icon(
                      onPressed: () => _plotForm(c),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('เพิ่มแปลงเกษตรแรก'),
                    ),
                  ),
                for (var i = 0; i < plots.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _plotRow(c, plots[i]),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          _sectionHeader(
            'ยานพาหนะ · ${vehicles.length} คัน',
            onAdd: () => _vehicleForm(c),
          ),
          const SizedBox(height: 6),
          FarmerCard(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              children: [
                if (vehicles.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: TextButton.icon(
                      onPressed: () => _vehicleForm(c),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('เพิ่มยานพาหนะคันแรก'),
                    ),
                  ),
                for (var i = 0; i < vehicles.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _vehicleRow(c, vehicles[i]),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 6),
            child: Text(
              'ตั้งค่า',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: kInk,
              ),
            ),
          ),
          FarmerCard(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              children: [
                _settingsTile(
                  icon: Icons.tune_rounded,
                  title: 'ตั้งค่าหมวดหมู่',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  ),
                ),
                const Divider(height: 1),
                _settingsTile(
                  icon: Icons.person_outline_rounded,
                  title: 'ข้อมูลส่วนตัว',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  ),
                ),
                const Divider(height: 1),
                _settingsTile(
                  icon: Icons.notifications_none_rounded,
                  title: 'การแจ้งเตือน',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const NotificationScreen(),
                    ),
                  ),
                ),
                const Divider(height: 1),
                _settingsTile(
                  icon: Icons.logout_rounded,
                  title: 'ออกจากระบบ',
                  color: kRed,
                  onTap: _logout,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title, {required VoidCallback onAdd}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: kInk,
              height: 1.3,
            ),
          ),
        ),
        TextButton.icon(
          onPressed: onAdd,
          style: TextButton.styleFrom(
            foregroundColor: kGreen800,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: const Icon(Icons.add, size: 16),
          label: const Text(
            'เพิ่ม',
            style: TextStyle(fontSize: 12.3, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ),
  );

  Widget _plotRow(CompletenessController c, Plot p) {
    final hasImage = c.result.plotsWithImage.contains(p.id);
    final cycle =
        c.cycles
            .where((x) => x.plotId == p.id && x.status == 'active')
            .firstOrNull ??
        c.cycles.where((x) => x.plotId == p.id).firstOrNull;
    final area = p.area == p.area.roundToDouble()
        ? p.area.toStringAsFixed(0)
        : p.area.toStringAsFixed(1);
    return ListTile(
      onTap: () => _plotPhoto(c, p),
      leading: AttachmentThumbnail(parentType: 'plot', parentId: p.id),
      title: Text(
        p.name,
        style: const TextStyle(fontWeight: FontWeight.w700, color: kInk),
      ),
      subtitle: Text(
        '$area ไร่ · ${p.soil} · ${cycle?.name ?? 'ยังไม่มีรอบ'}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!hasImage)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: kAmberSoft,
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Text(
                'ไม่มีรูป',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: kAmber,
                ),
              ),
            ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'edit') _plotForm(c, plot: p);
              if (v == 'delete') _deletePlot(c, p);
              if (v == 'photo') _plotPhoto(c, p);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'photo', child: Text('เพิ่ม/เปลี่ยนรูป')),
              PopupMenuItem(value: 'edit', child: Text('แก้ไข')),
              PopupMenuItem(value: 'delete', child: Text('ลบ')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _vehicleRow(CompletenessController c, Vehicle v) {
    final plate = (v.licensePlate ?? '').trim();
    final color = (v.color ?? '').trim();
    final missing = plate.isEmpty || color.isEmpty;
    return ListTile(
      onTap: () => _vehicleForm(c, v: v),
      leading: const FarmerSquareIcon(
        icon: Icons.agriculture_outlined,
        bg: kAmberSoft,
        fg: kAmberInk,
      ),
      title: Text(
        v.name,
        style: const TextStyle(fontWeight: FontWeight.w700, color: kInk),
      ),
      subtitle: Text(
        missing
            ? '${v.category} · ยังไม่มีทะเบียน/สี'
            : '${v.category} · $plate · $color',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (missing)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: kAmberSoft,
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Text(
                'ขาดข้อมูล',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: kAmber,
                ),
              ),
            ),
          PopupMenuButton<String>(
            onSelected: (x) {
              if (x == 'edit') _vehicleForm(c, v: v);
              if (x == 'delete') _deleteVehicle(c, v);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('แก้ไข')),
              PopupMenuItem(value: 'delete', child: Text('ลบ')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _settingsTile({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    Color color = kInk,
  }) => ListTile(
    onTap: onTap,
    leading: FarmerSquareIcon(icon: icon, size: 30, iconSize: 16),
    title: Text(
      title,
      style: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    ),
    trailing: const Icon(Icons.chevron_right_rounded, color: kMuted),
  );
}
