import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/api_models.dart';
import '../utils/thai_date.dart';
import '../utils/uuid.dart';
import '../services/api_session.dart';
import '../services/offline_queue.dart' show OfflineQueuedException;
import '../services/quick_draft.dart';
import '../providers/active_cycle.dart';
import '../widgets/farmer_ui.dart';
import '../widgets/quick_form.dart';

const _inspectionStatuses = <String, String>{
  'good': 'ปกติ',
  'attention': 'เฝ้าระวัง',
  'critical': 'พบปัญหา',
};
const _checklistLabels = <String, String>{
  'cropHealth': 'สุขภาพพืช',
  'soilMoisture': 'ความชื้นในดิน',
  'pests': 'โรคและแมลง',
  'irrigation': 'ระบบน้ำ',
};

String _apiDate(String value) =>
    value.length >= 10 ? value.substring(0, 10) : value;

String _followUpStatusLabel(String? status) => switch (status) {
  'pending' => 'รอดำเนินการ',
  'in_progress' => 'กำลังติดตามผล',
  'completed' => 'ติดตามผลแล้ว',
  _ => 'ยังไม่มีสถานะ',
};

String _followUpSummary(FieldInspection x) {
  if (x.followUpTaskId == null) return 'ต้องติดตามผล';
  return 'งานติดตามผล: ${x.followUpTaskId} • ${_followUpStatusLabel(x.followUpStatus)}';
}

Future<bool?> showNewFieldInspectionDialog(
  BuildContext context, {
  String? initialCycleId,
}) async {
  final api = context.read<ApiSession>().api;
  final results = await Future.wait([api.plots(), api.cycles()]);
  if (!context.mounted) return false;
  final plots = results[0] as List<Plot>;
  final cycles = results[1] as List<ProductionCycle>;
  if (plots.isEmpty) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('กรุณาสร้างแปลงเกษตรก่อน')));
    return false;
  }
  final activeId =
      initialCycleId ?? maybeRead<ActiveCycleController>(context)?.active?.id;
  final res = await showQuickPage<bool>(
    context,
    FieldInspectionFormDialog(
      plots: plots,
      cycles: cycles,
      initialCycleId: activeId,
    ),
  );
  return res ?? false;
}

class FieldInspectionsScreen extends StatefulWidget {
  const FieldInspectionsScreen({super.key, this.cycleId});
  final String? cycleId;
  @override
  State<FieldInspectionsScreen> createState() => _FieldInspectionsScreenState();
}

class _FieldInspectionsScreenState extends State<FieldInspectionsScreen> {
  late Future<List<FieldInspection>> _future;
  List<Plot> plots = [];
  List<ProductionCycle> cycles = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final api = context.read<ApiSession>().api;
    _future = api.fieldInspections(cycleId: widget.cycleId);
    Future.wait([api.plots(), api.cycles()]).then((value) {
      if (mounted)
        setState(() {
          plots = value[0] as List<Plot>;
          cycles = value[1] as List<ProductionCycle>;
        });
    });
  }

  String _plot(String id) =>
      plots.where((x) => x.id == id).firstOrNull?.name ?? 'ไม่ระบุแปลง';
  String _cycle(String? id) => id == null
      ? 'ไม่ผูกรอบผลิต'
      : cycles.where((x) => x.id == id).firstOrNull?.name ?? 'ไม่ระบุรอบ';

  @override
  Widget build(BuildContext context) => Scaffold(
    body: FutureBuilder<List<FieldInspection>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting)
          return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError)
          return FarmerEmptyState(
            icon: Icons.cloud_off_outlined,
            title: 'โหลดข้อมูลไม่สำเร็จ',
            subtitle: '${snapshot.error}',
            actionLabel: 'ลองใหม่',
            actionIcon: Icons.refresh,
            onAction: _load,
          );
        final items = snapshot.data ?? [];
        if (items.isEmpty)
          return FarmerEmptyState(
            icon: Icons.fact_check_outlined,
            title: 'ยังไม่มีการตรวจแปลง',
            subtitle: 'บันทึกผลตรวจแปลงเพื่อติดตามสุขภาพพืชและงานติดตามผล',
            actionLabel: 'เพิ่มการตรวจแปลง',
            onAction: () async {
              if (await showNewFieldInspectionDialog(
                    context,
                    initialCycleId: widget.cycleId,
                  ) ==
                  true)
                setState(_load);
            },
          );
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) {
            final x = items[i];
            return Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: const FarmerSquareIcon(
                  icon: Icons.fact_check_outlined,
                ),
                title: Text('${_plot(x.plotId)} • ${_cycle(x.cycleId)}'),
                subtitle: Text(
                  '${_inspectionStatuses[x.overallStatus] ?? x.overallStatus} • ${ThaiDate.format(x.inspectionDate)}${x.followUpRequired || x.followUpTaskId != null ? '\n${_followUpSummary(x)}' : ''}',
                ),
                isThreeLine: x.followUpRequired || x.followUpTaskId != null,
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (_) => FieldInspectionDetailsDialog(inspection: x),
                ),
                trailing: PopupMenuButton<String>(
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'delete', child: Text('ลบ')),
                  ],
                  onSelected: (_) async {
                    await context.read<ApiSession>().api.deleteFieldInspection(
                      x.id,
                    );
                    if (mounted) setState(_load);
                  },
                ),
              ),
            );
          },
        );
      },
    ),
    floatingActionButton: FloatingActionButton(
      onPressed: () async {
        if (await showNewFieldInspectionDialog(
              context,
              initialCycleId: widget.cycleId,
            ) ==
            true)
          setState(_load);
      },
      tooltip: 'เพิ่มการตรวจแปลง',
      child: const Icon(Icons.add),
    ),
  );
}

class FieldInspectionFormDialog extends StatefulWidget {
  final List<Plot> plots;
  final List<ProductionCycle> cycles;
  final String? initialCycleId;
  final FieldInspection? existing;
  const FieldInspectionFormDialog({
    super.key,
    required this.plots,
    required this.cycles,
    this.initialCycleId,
    this.existing,
  });
  @override
  State<FieldInspectionFormDialog> createState() =>
      _FieldInspectionFormDialogState();
}

class _FieldInspectionFormDialogState extends State<FieldInspectionFormDialog> {
  static const _draftKey = 'inspection';
  late String plotId, status;
  String? cycleId;
  late DateTime date;
  final notes = TextEditingController(),
      recommendation = TextEditingController();
  late final DraftWriter _draft;
  final checks = <String, bool?>{
    for (final key in _checklistLabels.keys) key: null,
  };
  bool followUp = false;
  bool _followUpError = false;
  bool _showDetails = false;
  bool _showChecklist = false;
  bool _draftRestored = false;
  bool saving = false;
  bool _savedAny = false;
  String? _checkError;
  DateTime? followUpDate;
  List<XFile> files = [];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final preferred =
        e?.cycleId ?? widget.initialCycleId ?? widget.cycles.firstOrNull?.id;
    final match = preferred == null
        ? null
        : widget.cycles.where((c) => c.id == preferred).firstOrNull;
    cycleId = match?.id ?? e?.cycleId;
    plotId = e?.plotId ?? match?.plotId ?? widget.plots.first.id;
    cycleId ??= widget.cycles
        .where((c) => c.plotId == plotId && c.status == 'active')
        .firstOrNull
        ?.id;
    status = (e != null && _inspectionStatuses.containsKey(e.overallStatus))
        ? e.overallStatus
        : 'good';
    date = e?.inspectionDate ?? DateTime.now();
    if (e != null) {
      notes.text = e.notes ?? '';
      recommendation.text = e.recommendation ?? '';
      followUp = e.followUpRequired;
      followUpDate = e.followUpDate;
      for (final key in checks.keys) {
        if (e.checklist.containsKey(key)) checks[key] = e.checklist[key];
      }
    }
    _draft = DraftWriter(_draftKey);
    notes.addListener(_touchDraft);
    recommendation.addListener(_touchDraft);
    if (e == null) {
      _restoreDraft();
    } else {
      _draft.enabled = false;
    }
  }

  Future<void> _restoreDraft() async {
    final d = await QuickDraft.load(_draftKey);
    if (!mounted) return;
    if (d != null) {
      setState(() {
        final savedPlot = d['plotId'];
        if (savedPlot is String && widget.plots.any((p) => p.id == savedPlot)) {
          plotId = savedPlot;
        }
        final savedCycle = d['cycleId'];
        if (savedCycle is String &&
            widget.cycles.any(
              (c) => c.id == savedCycle && c.plotId == plotId,
            )) {
          cycleId = savedCycle;
        }
        final savedStatus = d['status'];
        if (savedStatus is String &&
            _inspectionStatuses.containsKey(savedStatus)) {
          status = savedStatus;
        }
        date = DateTime.tryParse((d['date'] as String?) ?? '') ?? date;
        final rawChecks = d['checks'];
        if (rawChecks is Map) {
          for (final key in checks.keys) {
            final v = rawChecks[key];
            checks[key] = v is bool ? v : null;
          }
        }
        notes.text = (d['notes'] as String?) ?? '';
        recommendation.text = (d['recommendation'] as String?) ?? '';
        followUp = d['followUp'] == true;
        followUpDate = DateTime.tryParse((d['followUpDate'] as String?) ?? '');
        _showDetails = d['showDetails'] == true || _showDetails;
        _showChecklist = d['showChecklist'] == true || _showChecklist;
      });
      _draftRestored = true;
    }
    _draft.enabled = true;
  }

  @override
  void dispose() {
    notes.removeListener(_touchDraft);
    recommendation.removeListener(_touchDraft);
    _draft.dispose();
    notes.dispose();
    recommendation.dispose();
    super.dispose();
  }

  Map<String, dynamic> _draftMap() => {
    'plotId': plotId,
    'cycleId': cycleId,
    'date': date.toIso8601String(),
    'status': status,
    'checks': checks,
    'notes': notes.text,
    'recommendation': recommendation.text,
    'followUp': followUp,
    'followUpDate': followUpDate?.toIso8601String(),
    'showDetails': _showDetails,
    'showChecklist': _showChecklist,
  };

  void _touchDraft() => _draft.schedule(_draftMap);

  Future<void> _pickCycle() async {
    final v = await pickCycleId(
      context,
      cycles: widget.cycles.where((c) => c.plotId == plotId).toList(),
      selectedId: cycleId,
      allowNone: true,
    );
    if (v == null) return;
    setState(() => cycleId = v.isEmpty ? null : v);
    _touchDraft();
  }

  Future<void> _pickFollowUp() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: followUpDate ?? DateTime.now().add(const Duration(days: 3)),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        followUpDate = picked;
        _followUpError = false;
      });
      _touchDraft();
    }
  }

  Future<void> _resetForm({bool removeDraft = true}) async {
    if (removeDraft) await _draft.clear();
    _draft.reset();
    _draft.enabled = true;
    if (!mounted) return;
    setState(() {
      for (final key in checks.keys) {
        checks[key] = null;
      }
      notes.clear();
      recommendation.clear();
      status = 'good';
      followUp = false;
      _followUpError = false;
      followUpDate = null;
      files = [];
      _showDetails = false;
      _checkError = null;
      _draftRestored = false;
      _showDetails = false;
      _showChecklist = false;
      date = DateTime.now();
    });
  }

  void _setCheck(String key, bool value) {
    setState(() {
      checks[key] = value;
      _checkError = null;
      if (!value && status == 'good') status = 'attention';
    });
    _touchDraft();
  }

  void _allNormal() {
    setState(() {
      for (final key in checks.keys) {
        checks[key] = true;
      }
      _checkError = null;
    });
    _touchDraft();
  }

  Future<void> _save() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final missing = checks.values.where((v) => v == null).length;
    setState(() {
      _checkError = missing > 0
          ? 'ตรวจเช็กลิสต์ให้ครบทั้ง 4 ข้อก่อนบันทึก'
          : null;
      _followUpError = followUp && followUpDate == null;
      if (_checkError != null) _showChecklist = true;
      if (_followUpError) _showDetails = true;
    });
    if (_checkError != null || _followUpError) return;
    final cleanChecks = {
      for (final e in checks.entries) e.key: e.value ?? false,
    };
    final targetId = widget.existing?.id ?? newUuidV4();
    final body = <String, dynamic>{
      if (widget.existing == null) 'id': targetId,
      'plotId': plotId,
      if (cycleId != null) 'cycleId': cycleId,
      'inspectionDate': _apiDate(date.toIso8601String()),
      'overallStatus': status,
      'checklist': cleanChecks,
      'notes': notes.text.trim(),
      'recommendation': recommendation.text.trim(),
      'followUpRequired': followUp,
      if (followUp && followUpDate != null)
        'followUpDate': _apiDate(followUpDate!.toIso8601String()),
    };
    setState(() => saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final api = context.read<ApiSession>().api;
    try {
      final inspection = widget.existing != null
          ? await api.updateFieldInspection(widget.existing!.id, body)
          : await api.createFieldInspection(body);
      var uploadNote = '';
      if (files.isNotEmpty) {
        try {
          await api.uploadAttachments(
            parentType: 'field_inspection',
            parentId: inspection.id,
            files: files,
          );
        } on OfflineQueuedException {
          uploadNote = ' • รูปเข้าคิวอัปโหลด';
        } catch (_) {
          uploadNote = ' • แนบรูปไม่สำเร็จ';
        }
      }
      await _draft.clear();
      _savedAny = true;
      if (!mounted) return;
      setState(() => saving = false);
      final plotName = widget.plots
          .where((p) => p.id == plotId)
          .firstOrNull
          ?.name;
      final cyc = widget.cycles.where((c) => c.id == cycleId).firstOrNull;
      final passed = cleanChecks.values.where((v) => v).length;
      final isEdit = widget.existing != null;
      final action = await showQuickSavedSheet(
        context,
        title: isEdit ? 'อัปเดตการตรวจแปลงแล้ว' : 'บันทึกการตรวจแปลงแล้ว',
        subtitle:
            '${plotName ?? ''} • ${_inspectionStatuses[status] ?? status} • เช็กลิสต์ปกติ $passed/4$uploadNote\n${cyc == null ? 'ไม่ระบุรอบ' : '${cyc.plotName} • ${cyc.name}'} • ${ThaiDate.format(date)}',
        canContinue: !isEdit,
      );
      if (!mounted) return;
      if (action == QuickSavedAction.again && !isEdit) {
        await _resetForm(removeDraft: false);
      } else {
        Navigator.pop(context, true);
      }
    } on OfflineQueuedException {
      var queuedPhotos = 0;
      for (final f in files) {
        try {
          await api.uploadAttachment(
            parentType: 'field_inspection',
            parentId: targetId,
            file: f,
          );
        } on OfflineQueuedException {
          queuedPhotos++;
        } catch (_) {}
      }
      await _draft.clear();
      _savedAny = true;
      if (!mounted) return;
      Navigator.pop(context, true);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            files.isEmpty
                ? 'ออฟไลน์: บันทึกการตรวจแปลงเข้าคิวแล้ว จะซิงค์เมื่อออนไลน์'
                : 'ออฟไลน์: บันทึกการตรวจและรูป $queuedPhotos รูปเข้าคิวแล้ว จะซิงค์เมื่อออนไลน์',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => saving = false);
        messenger.showSnackBar(SnackBar(content: Text('บันทึกไม่สำเร็จ: $e')));
      }
      return;
    } finally {
      if (mounted && saving) setState(() => saving = false);
    }
  }

  Widget _checkToggle(String key, bool value, String label) {
    final selected = checks[key] == value;
    final bg = value ? kGreen50 : kRedSoft;
    final fg = value ? kGreen800 : kRed;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => _setCheck(key, value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? bg : Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? fg : kLine),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.8,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? fg : kMuted,
              height: 1.2,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plot = widget.plots.where((p) => p.id == plotId).firstOrNull;
    final cyc = widget.cycles.where((c) => c.id == cycleId).firstOrNull;
    final passed = checks.values.where((v) => v == true).length;
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    int? presetDays;
    if (followUpDate != null) {
      final d = DateTime(
        followUpDate!.year,
        followUpDate!.month,
        followUpDate!.day,
      );
      final diff = d.difference(todayOnly).inDays;
      if (diff == 3 || diff == 7 || diff == 14) presetDays = diff;
    }
    final isCustomDate = followUpDate != null && presetDays == null;
    return PopScope(
      canPop: !_savedAny,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) Navigator.pop(context, true);
      },
      child: QuickFormFrame(
        title: widget.existing == null ? 'ตรวจแปลง' : 'แก้ไขการตรวจแปลง',
        contextIcon: Icons.agriculture_outlined,
        contextLabel: 'รอบการผลิต',
        contextValue: cyc == null
            ? 'ไม่ระบุรอบ (ทั่วไป)'
            : '${cyc.plotName} • ${cyc.name}',
        onContextTap: _pickCycle,
        submitLabel: widget.existing == null
            ? 'บันทึกการตรวจ'
            : 'บันทึกการแก้ไข',
        footerCaption:
            'เช็กลิสต์ครบ 4 ข้อ · สถานะเฝ้าระวังถูกเลือกให้เมื่อพบปัญหา',
        saving: saving,
        onSubmit: _save,
        onBack: () => Navigator.pop(context, _savedAny ? true : null),
        children: [
          if (_draftRestored) QuickDraftBanner(onClear: () => _resetForm()),
          QuickSection(
            label: 'แปลงที่ตรวจ',
            hint: '${widget.plots.length} แปลง',
            child: QuickChips(
              options: widget.plots.map((p) => p.name).toList(),
              value: plot?.name,
              onChanged: (name) {
                final pick = widget.plots
                    .where((p) => p.name == name)
                    .firstOrNull;
                if (pick == null) return;
                setState(() {
                  plotId = pick.id;
                  final preferred = widget.cycles
                      .where((c) => c.id == cycleId && c.plotId == pick.id)
                      .firstOrNull;
                  cycleId =
                      preferred?.id ??
                      widget.cycles
                          .where(
                            (c) => c.plotId == pick.id && c.status == 'active',
                          )
                          .firstOrNull
                          ?.id;
                });
                _touchDraft();
              },
            ),
          ),
          QuickSection(
            label: 'สถานะโดยรวม',
            child: QuickChips(
              options: _inspectionStatuses.values.toList(),
              value: _inspectionStatuses[status],
              onChanged: (label) {
                final key = _inspectionStatuses.entries
                    .firstWhere((e) => e.value == label)
                    .key;
                setState(() => status = key);
                _touchDraft();
              },
            ),
          ),
          QuickSection(
            label: 'วันที่ตรวจ',
            child: QuickDateChips(
              value: date,
              onChanged: (d) {
                setState(() => date = d);
                _touchDraft();
              },
            ),
          ),
          QuickExpander(
            title: 'เช็กลิสต์ตรวจแปลง',
            subtitle: () {
              final missing = checks.values.where((v) => v == null).length;
              return missing > 0
                  ? 'ยังไม่ได้ตรวจ $missing ข้อ (กดเพื่อเปิด)'
                  : '$passed/${checks.length} ปกติ';
            }(),
            expanded: _showChecklist,
            onToggle: () {
              setState(() => _showChecklist = !_showChecklist);
              _touchDraft();
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final entry in _checklistLabels.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: kLine),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              entry.value,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: kInk,
                                height: 1.3,
                              ),
                            ),
                          ),
                          _checkToggle(entry.key, true, 'ปกติ'),
                          const SizedBox(width: 6),
                          _checkToggle(entry.key, false, 'มีปัญหา'),
                        ],
                      ),
                    ),
                  ),
                if (_checkError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2, bottom: 4),
                    child: Text(
                      _checkError!,
                      style: const TextStyle(
                        fontSize: 11.6,
                        color: kRed,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _allNormal,
                    style: TextButton.styleFrom(
                      foregroundColor: kGreen800,
                      backgroundColor: kGreen50,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.done_all_rounded, size: 16),
                    label: const Text(
                      'ทุกรายการปกติ',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          QuickSection(
            label: 'โน้ตเพิ่มเติม',
            hint: 'ไม่บังคับ',
            child: TextFormField(
              controller: notes,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'เช่น ข้าวเริ่มออกรวง น้ำในแปลงเพียงพอ',
              ),
            ),
          ),
          QuickExpander(
            title: 'รายละเอียดเพิ่มเติม (ไม่บังคับ)',
            subtitle: 'คำแนะนำ · การติดตามผล · รูปภาพ',
            expanded: _showDetails,
            onToggle: () {
              setState(() => _showDetails = !_showDetails);
              _touchDraft();
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: recommendation,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'คำแนะนำ / การแก้ไข',
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'ต้องติดตามผล',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: kInk,
                        ),
                      ),
                    ),
                    Switch(
                      value: followUp,
                      activeTrackColor: kGreen700,
                      onChanged: (v) {
                        setState(() {
                          followUp = v;
                          if (!v) _followUpError = false;
                        });
                        _touchDraft();
                      },
                    ),
                  ],
                ),
                if (followUp) ...[
                  const Text(
                    'ติดตามผลภายใน',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: kText,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final days in const [3, 7, 14])
                        QuickChipButton(
                          label: '$days วัน',
                          selected: presetDays == days,
                          onTap: () {
                            final now = DateTime.now();
                            setState(() {
                              followUpDate = DateTime(
                                now.year,
                                now.month,
                                now.day + days,
                              );
                              _followUpError = false;
                            });
                            _touchDraft();
                          },
                        ),
                      QuickChipButton(
                        label: isCustomDate
                            ? ThaiDate.format(followUpDate!)
                            : 'เลือกวันที่',
                        icon: Icons.event_rounded,
                        selected: isCustomDate,
                        onTap: _pickFollowUp,
                      ),
                    ],
                  ),
                  if (_followUpError)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'เลือกวันติดตามผลก่อนบันทึก',
                        style: const TextStyle(
                          fontSize: 11.6,
                          color: kRed,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: 10),
                const Text(
                  'รูปภาพ (ไม่บังคับ · แนบได้เมื่อออนไลน์)',
                  style: TextStyle(
                    fontSize: 11.4,
                    fontWeight: FontWeight.w600,
                    color: kMuted,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await ImagePicker().pickMultiImage(
                            imageQuality: 70,
                            maxWidth: 1200,
                          );
                          if (picked.isNotEmpty) {
                            setState(() => files = [...files, ...picked]);
                          }
                        },
                        icon: const Icon(Icons.photo_library, size: 17),
                        label: Text(
                          files.isEmpty
                              ? 'เลือกจากคลัง'
                              : 'เลือกแล้ว ${files.length} รูป',
                          style: const TextStyle(fontSize: 12),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final file = await ImagePicker().pickImage(
                            source: ImageSource.camera,
                            imageQuality: 70,
                            maxWidth: 1200,
                          );
                          if (file != null) {
                            setState(() => files = [...files, file]);
                          }
                        },
                        icon: const Icon(Icons.camera_alt_outlined, size: 17),
                        label: const Text(
                          'ถ่ายรูป',
                          style: TextStyle(fontSize: 12),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class FieldInspectionDetailsDialog extends StatelessWidget {
  final FieldInspection inspection;
  const FieldInspectionDetailsDialog({super.key, required this.inspection});
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('รายละเอียดการตรวจแปลง'),
    content: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'สถานะ: ${_inspectionStatuses[inspection.overallStatus] ?? inspection.overallStatus}',
          ),
          const SizedBox(height: 12),
          if (inspection.notes?.isNotEmpty == true)
            Text('หมายเหตุ: ${inspection.notes}'),
          if (inspection.recommendation?.isNotEmpty == true)
            Text('คำแนะนำ: ${inspection.recommendation}'),
          if (inspection.followUpRequired ||
              inspection.followUpTaskId != null) ...[
            const SizedBox(height: 12),
            Text(_followUpSummary(inspection)),
            if (inspection.followUpDate != null)
              Text(
                'วันที่ติดตามผล: ${ThaiDate.format(inspection.followUpDate!)}',
              ),
          ],
          const SizedBox(height: 12),
          AttachmentGrid(parentId: inspection.id),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('ปิด'),
      ),
    ],
  );
}

class AttachmentGrid extends StatefulWidget {
  final String parentId;
  const AttachmentGrid({super.key, required this.parentId});
  @override
  State<AttachmentGrid> createState() => _AttachmentGridState();
}

class _AttachmentGridState extends State<AttachmentGrid> {
  late Future<List<Attachment>> future;
  final failed = <XFile>[];
  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() => future = context.read<ApiSession>().api.attachments(
    'field_inspection',
    widget.parentId,
  );
  Future<void> _upload(List<XFile> files) async {
    try {
      await context.read<ApiSession>().api.uploadAttachments(
        parentType: 'field_inspection',
        parentId: widget.parentId,
        files: files,
      );
      failed.removeWhere((x) => files.contains(x));
      setState(_reload);
    } catch (_) {
      failed.addAll(files);
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Attachment>>(
    future: future,
    builder: (_, snapshot) {
      final items = snapshot.data ?? [];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              ...items.map(
                (a) => _AttachmentTile(
                  attachment: a,
                  onDelete: () async {
                    await context.read<ApiSession>().api.deleteAttachment(a.id);
                    setState(_reload);
                  },
                ),
              ),
              ...failed.map(
                (x) => ActionChip(
                  label: Text('ลองใหม่: ${x.name}'),
                  onPressed: () => _upload([x]),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final files = await ImagePicker().pickMultiImage(
                imageQuality: 70,
                maxWidth: 1200,
              );
              if (files.isNotEmpty) _upload(files);
            },
            icon: const Icon(Icons.add_photo_alternate),
            label: const Text('เพิ่มรูปภาพ'),
          ),
        ],
      );
    },
  );
}

class _AttachmentTile extends StatelessWidget {
  final Attachment attachment;
  final VoidCallback onDelete;
  const _AttachmentTile({required this.attachment, required this.onDelete});
  @override
  Widget build(BuildContext context) => Stack(
    children: [
      FutureBuilder<Uint8List>(
        future: context.read<ApiSession>().api.attachmentContent(attachment.id),
        builder: (_, s) => SizedBox(
          width: 88,
          height: 88,
          child: s.hasData
              ? Image.memory(s.data!, fit: BoxFit.cover)
              : const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      ),
      Positioned(
        right: 0,
        top: 0,
        child: IconButton(
          icon: const Icon(Icons.delete, color: kRed),
          onPressed: onDelete,
        ),
      ),
    ],
  );
}
