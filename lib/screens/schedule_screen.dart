import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../models/api_models.dart';
import '../services/api_session.dart';
import '../widgets/farmer_ui.dart';
import '../services/offline_queue.dart';
import '../utils/thai_date.dart';
import '../providers/active_cycle.dart';
import '../widgets/quick_form.dart';
import '../widgets/attachment_thumbnail.dart';

String _sd(DateTime d) => ThaiDate.toIsoDate(d);
final _taskNumFmt = NumberFormat('#,##0.##', 'en');
String _taskMoney(double? v) => v == null ? '-' : _taskNumFmt.format(v);

IconData _taskTypeIcon(String category) {
  final c = category.toLowerCase();
  if (c.contains('เตรียมดิน')) return Icons.agriculture_outlined;
  if (c.contains('หว่าน') || c.contains('ปักดำ')) return Icons.grass;
  if (c.contains('ปุ๋ย')) return Icons.eco_outlined;
  if (c.contains('ฉีด') || c.contains('ยา')) return Icons.science_outlined;
  if (c.contains('น้ำ')) return Icons.water_drop_outlined;
  if (c.contains('เกี่ยว')) return Icons.task_alt;
  if (c.contains('อื่น')) return Icons.more_horiz_rounded;
  return Icons.event_note_outlined;
}
Future<bool> _sc(BuildContext c, String n) => showDialog<bool>(
  context: c,
  builder: (x) => AlertDialog(
    title: const Text('ยืนยันการลบ'),
    content: Text('ลบงาน "$n"?'),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(x, false),
        child: const Text('ยกเลิก'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(x, true),
        child: const Text('ลบ'),
      ),
    ],
  ),
).then((v) => v ?? false);

Future<bool?> showNewTaskDialog(BuildContext context, {FarmerTask? task}) async {
  final api = context.read<ApiSession>().api;
  final cycles = await api.cycles();
  List<String> activityCategories = const [];
  try {
    activityCategories = (await api.categories()).activityCategories;
  } catch (_) {}
  if (!context.mounted) return false;
  final activeId = maybeRead<ActiveCycleController>(context)?.active?.id;
  final ordered = activeId == null
      ? cycles
      : [
          ...cycles.where((c) => c.id == activeId),
          ...cycles.where((c) => c.id != activeId),
        ];
  return showDialog<bool>(
    context: context,
    builder: (_) => TaskDialog(
      task: task,
      cycles: ordered,
      activityCategories: activityCategories,
    ),
  );
}

Future<bool?> showNewDroneTaskDialog(
  BuildContext context, {
  FarmerTask? task,
}) async {
  if (!context.mounted) return false;
  return showDialog<bool>(
    context: context,
    builder: (_) => DroneTaskDialog(task: task),
  );
}

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key, this.cycleId});
  final String? cycleId;
  @override
  State<ScheduleScreen> createState() => _ScheduleState();
}

class _ScheduleState extends State<ScheduleScreen> {
  late Future<List<FarmerTask>> f;
  late Future<List<ProductionCycle>> cf;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final api = context.read<ApiSession>().api;
    final cycleId = widget.cycleId;
    f = api.tasks().then(
      (xs) => cycleId == null
          ? xs
          : xs
                .where((t) => t.cycleId == cycleId || t.isDrone)
                .toList(),
    );
    cf = api.cycles();
  }

  void _refresh() => setState(_load);

  void _showUndoSnack(String message, Future<void> Function()? onUndo) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 6),
        action: onUndo == null
            ? null
            : SnackBarAction(
                label: 'เลิกทำ',
                onPressed: () async {
                  try {
                    if (!mounted) return;
                    await onUndo();
                    if (!mounted) return;
                    _refresh();
                    messenger.showSnackBar(
                      const SnackBar(content: Text('เลิกทำแล้ว')),
                    );
                  } catch (e) {
                    if (mounted) {
                      messenger.showSnackBar(
                        SnackBar(content: Text('เลิกทำไม่สำเร็จ: $e')),
                      );
                    }
                  }
                },
              ),
      ),
    );
  }

  Future<void> _restoreDeletedTask(FarmerTask x) async {
    final api = context.read<ApiSession>().api;
    final body = <String, dynamic>{
      'name': x.name,
      'dueDate': _sd(x.dueDate),
      'status': x.completed ? 'pending' : x.status,
      'description': x.description,
      if (x.isDrone) 'kind': 'drone',
      if (x.isDrone) 'areaRai': x.areaRai,
      if (x.isDrone) 'amount': x.amount,
      if (!x.isDrone && x.cycleId.isNotEmpty) 'cycleId': x.cycleId,
    };
    final created = await api.createTask(body);
    if (x.completed) {
      await api.updateTask(created.id, {'status': 'completed'});
    }
  }

  Future<void> _complete(FarmerTask task) async {
    final result = await _completionDialog(task);
    if (result == null || !mounted) return;
    final note = result['note'] as String;
    final files = result['files'] as List<XFile>;
    try {
      final payload = <String, dynamic>{'status': 'completed'};
      if (note.trim().isNotEmpty) payload['description'] = note.trim();
      await context.read<ApiSession>().api.updateTask(task.id, payload);
      var imageMessage = '';
      if (files.isNotEmpty) {
        try {
          await context.read<ApiSession>().api.uploadAttachments(
            parentType: 'task',
            parentId: task.id,
            files: files,
          );
          imageMessage = ' เพิ่มรูปแล้ว ${files.length} รูป';
        } catch (e) {
          imageMessage = e is OfflineQueuedException
              ? ' รูปถูกเก็บเข้าคิวแล้ว จะซิงค์เมื่อออนไลน์'
              : ' แต่เพิ่มรูปไม่สำเร็จ';
        }
      }
      if (!mounted) return;
      _refresh();
      final message = task.isAutomaticFollowUp
          ? 'ปิดงานติดตามผลแล้ว และอัปเดตสถานะการตรวจแปลงแล้ว$imageMessage'
          : task.isDrone
          ? 'ปิดงานแล้ว • เพิ่มรายรับ ${_taskMoney(task.amount)} บาท$imageMessage'
          : 'บันทึกสำเร็จและบันทึกกิจกรรมอัตโนมัติแล้ว$imageMessage';
      final api = context.read<ApiSession>().api;
      _showUndoSnack(
        message,
        task.isAutomaticFollowUp || task.status == 'completed'
            ? null
            : () => api.updateTask(task.id, {'status': task.status}),
      );
    } catch (e) {
      if (mounted && e is OfflineQueuedException) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'งานถูกบันทึกเข้าคิวแล้ว รูปภาพจะต้องแนบใหม่เมื่อออนไลน์',
            ),
          ),
        );
        _refresh();
      } else if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('บันทึกไม่สำเร็จ: $e')));
      }
    }
  }

  Future<Map<String, dynamic>?> _completionDialog(FarmerTask task) async {
    final controller = TextEditingController();
    final selected = <XFile>[];
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('บันทึกผลการทำงาน'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${task.name}\nกรุณาระบุสิ่งที่ทำและแนบรูปประกอบได้'),
                const SizedBox(height: 14),
                TextField(
                  controller: controller,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'ทำอะไรไป',
                    hintText: 'เช่น ใส่ปุ๋ยแปลงข้าวและตรวจระบบน้ำแล้ว',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final files = await ImagePicker().pickMultiImage(
                            imageQuality: 80,
                            maxWidth: 1600,
                          );
                          if (files.isNotEmpty) {
                            setDialogState(() => selected.addAll(files));
                          }
                        },
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: const Text('เลือกจากคลัง'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final file = await ImagePicker().pickImage(
                            source: ImageSource.camera,
                            imageQuality: 80,
                            maxWidth: 1600,
                          );
                          if (file != null) {
                            setDialogState(() => selected.add(file));
                          }
                        },
                        icon: const Icon(Icons.camera_alt_outlined),
                        label: const Text('ถ่ายรูป'),
                      ),
                    ),
                  ],
                ),
                if (selected.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text('เลือกรูปแล้ว ${selected.length} รูป'),
                  Wrap(
                    spacing: 4,
                    children: [
                      for (var i = 0; i < selected.length; i++)
                        Chip(
                          label: SizedBox(
                            width: 150,
                            child: Text(
                              selected[i].name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          onDeleted: () =>
                              setDialogState(() => selected.removeAt(i)),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('ยกเลิก'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop({
                'note': controller.text,
                'files': List<XFile>.from(selected),
              }),
              child: const Text('บันทึก'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _form(
    List<ProductionCycle> cs, {
    FarmerTask? task,
    bool drone = false,
  }) async {
    if (task?.isDrone ?? drone) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => DroneTaskDialog(task: task),
      );
      if (ok == true) _refresh();
      return;
    }
    List<String> cats = const [];
    try {
      cats = (await context
          .read<ApiSession>()
          .api
          .categories()).activityCategories;
    } catch (_) {}
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => TaskDialog(
        task: task,
        cycles: cs,
        activityCategories: cats,
      ),
    );
    if (ok == true) _refresh();
  }

  Future<void> _addChooser(List<ProductionCycle> cs) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Text(
                  'เพิ่มรายการ',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: kInk,
                  ),
                ),
              ),
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.event_note_outlined, color: kGreen800),
                  title: const Text('งาน'),
                  subtitle: const Text('มีกำหนดส่งและสถานะ · ผูกกับรอบการผลิต'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(sheet, 'task'),
                ),
              ),
              Card(
                margin: const EdgeInsets.only(bottom: 4),
                child: ListTile(
                  leading: const Icon(
                    Icons.airplanemode_active_rounded,
                    color: kBlue,
                  ),
                  title: const Text('บินโดรน'),
                  subtitle: const Text(
                    'ชื่อ วันที่ จำนวนไร่ จำนวนเงิน · ไม่ผูกกับรอบการผลิต',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(sheet, 'drone'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'task') await _form(cs);
    if (choice == 'drone') await _form(cs, drone: true);
  }

  Widget _buildTaskList(BuildContext c) => FutureBuilder<List<ProductionCycle>>(
    future: cf,
    builder: (c, cs) {
      if (!cs.hasData) return const Center(child: CircularProgressIndicator());
      final names = {
        for (final x in cs.data!) x.id: '${x.plotName} • ${x.name}',
      };
      return FutureBuilder<List<FarmerTask>>(
        future: f,
        builder: (c, s) {
          if (s.hasError)
            return FarmerEmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'โหลดไม่สำเร็จ',
              subtitle: '${s.error}',
              actionLabel: 'ลองใหม่',
              actionIcon: Icons.refresh,
              onAction: _refresh,
            );
          if (!s.hasData)
            return const Center(child: CircularProgressIndicator());
          final xs = s.data!;
          return Scaffold(
            floatingActionButton: FloatingActionButton(
              onPressed: () => _addChooser(cs.data!),
              tooltip: 'เพิ่มงาน / บินโดรน',
              child: const Icon(Icons.add),
            ),
            body: xs.isEmpty
                ? FarmerEmptyState(
                    icon: Icons.checklist_outlined,
                    title: 'ยังไม่มีงาน',
                    subtitle: 'กดปุ่ม + เพื่อเพิ่มงานในตาราง',
                    actionLabel: 'เพิ่มงาน',
                    onAction: () => _addChooser(cs.data!),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                    itemCount: xs.length,
                    itemBuilder: (_, i) {
                      final x = xs[i];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: AttachmentThumbnail(
                            parentType: 'task',
                            parentId: x.id,
                            size: 44,
                            previewTitle: x.name,
                            placeholder: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: kGreenSoft,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                x.isDrone
                                    ? (x.completed
                                          ? Icons.check_circle
                                          : Icons.airplanemode_active_rounded)
                                    : x.status == 'completed'
                                    ? Icons.check_circle
                                    : x.status == 'in_progress'
                                    ? Icons.hourglass_bottom
                                    : Icons.assignment_outlined,
                                color: kGreen800,
                                size: 21,
                              ),
                            ),
                          ),
                          title: Text(x.name),
                          subtitle: Text(
                            x.isDrone
                                ? [
                                    'บินโดรน ${x.areaRai == null ? '-' : _taskNumFmt.format(x.areaRai)} ไร่ • ${_taskMoney(x.amount)} บาท',
                                    'ไม่ผูกกับรอบการผลิต • กำหนด ${ThaiDate.format(x.dueDate)}',
                                    if (x.completed && x.incomeTransactionId != null) 'เพิ่มรายรับแล้ว',
                                    if (x.description != null && x.description!.isNotEmpty) x.description!,
                                  ].join('\n')
                                : '${names[x.cycleId] ?? 'ไม่พบรอบผลิต'} • ${ThaiDate.format(x.dueDate)}${x.isAutomaticFollowUp ? '\nงานติดตามผลอัตโนมัติ' : ''}${x.description == null || x.description!.isEmpty ? '' : '\n${x.description}'}',
                          ),
                          isThreeLine: true,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (x.status != 'completed')
                                FilledButton.tonal(
                                  onPressed: () => _complete(x),
                                  child: const Text('สำเร็จ'),
                                ),
                              PopupMenuButton<String>(
                                onSelected: (v) async {
                                  if (v == 'edit') _form(cs.data!, task: x);
                                  if (v == 'status') {
                                    final st = await showDialog<String>(
                                      context: c,
                                      builder: (_) => SimpleDialog(
                                        title: const Text('เปลี่ยนสถานะ'),
                                        children: [
                                          SimpleDialogOption(
                                            onPressed: () =>
                                                Navigator.pop(c, 'pending'),
                                            child: Text('รอดำเนินการ'),
                                          ),
                                          SimpleDialogOption(
                                            onPressed: () =>
                                                Navigator.pop(c, 'in_progress'),
                                            child: Text('กำลังทำ'),
                                          ),
                                          SimpleDialogOption(
                                            onPressed: () =>
                                                Navigator.pop(c, 'completed'),
                                            child: Text('เสร็จแล้ว'),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (st != null) {
                                      try {
                                        final wasCompleted = x.completed;
                                        final oldStatus = x.status;
                                        final api = c.read<ApiSession>().api;
                                        await api.updateTask(x.id, {
                                          'status': st,
                                        });
                                        _refresh();
                                        if (mounted) {
                                          final msg = x.isDrone
                                              ? (st == 'completed'
                                                    ? 'ปิดงานแล้ว • เพิ่มรายรับ ${_taskMoney(x.amount)} บาท'
                                                    : wasCompleted && st != 'completed'
                                                    ? 'อัปเดตสถานะแล้ว • ลบรายรับของงานบินโดรนแล้ว'
                                                    : 'อัปเดตสถานะแล้ว')
                                              : (st == 'completed'
                                                    ? 'อัปเดตสถานะแล้ว • บันทึกกิจกรรมอัตโนมัติแล้ว'
                                                    : wasCompleted && st != 'completed'
                                                    ? 'อัปเดตสถานะแล้ว • ลบกิจกรรมอัตโนมัติแล้ว'
                                                    : 'อัปเดตสถานะแล้ว');
                                          _showUndoSnack(
                                            msg,
                                            oldStatus == st
                                                ? null
                                                : () => api.updateTask(x.id, {
                                                    'status': oldStatus,
                                                  }),
                                          );
                                        }
                                      } catch (e) {
                                        if (mounted)
                                          ScaffoldMessenger.of(c).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'แก้ไขสถานะไม่สำเร็จ: $e',
                                              ),
                                            ),
                                          );
                                      }
                                    }
                                  }
                                  if (v == 'delete' && await _sc(c, x.name)) {
                                    try {
                                      await c.read<ApiSession>().api.delete(
                                        '/tasks/${x.id}',
                                      );
                                      _refresh();
                                      if (mounted) {
                                        _showUndoSnack(
                                          'ลบงานแล้ว',
                                          () => _restoreDeletedTask(x),
                                        );
                                      }
                                    } catch (e) {
                                      if (mounted)
                                        ScaffoldMessenger.of(c).showSnackBar(
                                          SnackBar(
                                            content: Text('ลบไม่สำเร็จ: $e'),
                                          ),
                                        );
                                    }
                                  }
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: Text('แก้ไข'),
                                  ),
                                  PopupMenuItem(
                                    value: 'status',
                                    child: Text('เปลี่ยนสถานะ'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text('ลบ'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          );
        },
      );
    },
  );
  @override
  Widget build(BuildContext context) => _buildTaskList(context);
}

Widget _taskDetailsToggle({
  required Key key,
  required bool expanded,
  required VoidCallback onTap,
}) => Material(
  color: Colors.transparent,
  child: InkWell(
    key: key,
    borderRadius: BorderRadius.circular(12),
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: kGreen25,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kLine),
      ),
      child: Row(
        children: [
          const Icon(Icons.tune_rounded, size: 16, color: kGreen800),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'รายละเอียดเพิ่มเติม (ไม่บังคับ)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: kInk,
              ),
            ),
          ),
          Icon(
            expanded
                ? Icons.keyboard_arrow_up_rounded
                : Icons.keyboard_arrow_down_rounded,
            size: 20,
            color: kGreen800,
          ),
        ],
      ),
    ),
  ),
);

class TaskDialog extends StatefulWidget {
  final FarmerTask? task;
  final List<ProductionCycle> cycles;
  final List<String> activityCategories;
  const TaskDialog({
    super.key,
    this.task,
    required this.cycles,
    this.activityCategories = const [],
  });
  @override
  State<TaskDialog> createState() => TaskDialogState();
}

class TaskDialogState extends State<TaskDialog> {
  late TextEditingController desc;
  late DateTime date;
  String? name;
  String? cycle;
  String? status = 'pending';
  bool saving = false;
  bool _showDetails = false;
  final sts = {
    'pending': 'รอดำเนินการ',
    'in_progress': 'กำลังทำ',
    'completed': 'เสร็จแล้ว',
  };

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    name = t?.name;
    if (name == null || name!.trim().isEmpty) {
      name = widget.activityCategories.isNotEmpty
          ? widget.activityCategories.first
          : null;
    }
    desc = TextEditingController(text: t?.description ?? '');
    date = t?.dueDate ?? DateTime.now();
    if (t != null && sts.containsKey(t.status)) status = t.status;
    cycle = widget.cycles.any((x) => x.id == t?.cycleId)
        ? t!.cycleId
        : (widget.cycles.isEmpty ? null : widget.cycles.first.id);
  }

  @override
  void dispose() {
    desc.dispose();
    super.dispose();
  }

  List<String> get _nameChoices {
    final list = <String>[...widget.activityCategories];
    final current = name?.trim() ?? '';
    final existing = widget.task?.name.trim() ?? '';
    if (existing.isNotEmpty && !list.contains(existing)) list.insert(0, existing);
    if (current.isNotEmpty && !list.contains(current)) list.add(current);
    if (list.isEmpty) list.add('งาน');
    return list;
  }

  Future<void> _pickDate() async {
    final x = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (x != null) setState(() => date = x);
  }

  Future<void> save() async {
    if (name == null || name!.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กรุณาเลือกชื่องาน')),
      );
      return;
    }
    if (cycle == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กรุณาเลือกรอบการผลิต')),
      );
      return;
    }
    setState(() => saving = true);
    final note = desc.text.trim();
    final b = <String, dynamic>{
      'name': name!.trim(),
      'cycleId': cycle,
      'dueDate': _sd(date),
      'status': status ?? 'pending',
      'description': note.isEmpty ? null : note,
    };
    try {
      final a = context.read<ApiSession>().api;
      if (widget.task == null) {
        await a.createTask(b);
      } else {
        await a.updateTask(widget.task!.id, b);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted && e is OfflineQueuedException) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
        Navigator.pop(context, true);
      } else if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('บันทึกไม่สำเร็จ: $e')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget _nameChip(String category) {
    final selected = name == category;
    return Material(
      key: ValueKey('task-name-$category'),
      color: Colors.transparent,
      child: InkWell(
        onTap: saving ? null : () => setState(() => name = category),
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? kGreen700 : Colors.white,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: selected ? kGreen700 : kLine),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _taskTypeIcon(category),
                size: 14,
                color: selected ? Colors.white : kMuted,
              ),
              const SizedBox(width: 5),
              Text(
                category,
                style: TextStyle(
                  fontSize: 11.6,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? Colors.white : kInk,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) => AlertDialog(
    title: Text(widget.task == null ? 'เพิ่มงาน' : 'แก้ไขงาน'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text(
                'ชื่องาน',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: kInk,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'แตะเลือกจากประเภทกิจกรรม',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10.6, color: kMuted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [for (final x in _nameChoices) _nameChip(x)],
          ),
          const SizedBox(height: 12),
          if (widget.cycles.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: kAmberSoft,
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Text(
                'ยังไม่มีรอบการผลิต — ต้องสร้างรอบการผลิตก่อนบันทึกงานทั่วไป (หรือใช้เมนู "บินโดรน" ซึ่งไม่ผูกกับรอบการผลิต)',
                style: TextStyle(
                  fontSize: 11.4,
                  fontWeight: FontWeight.w600,
                  color: kAmber,
                  height: 1.4,
                ),
              ),
            )
          else
            DropdownButtonFormField<String>(
              value: cycle,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'รอบการผลิต'),
              items: widget.cycles
                  .map(
                    (x) => DropdownMenuItem(
                      value: x.id,
                      child: Text(
                        '${x.plotName} • ${x.name}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: saving ? null : (x) => setState(() => cycle = x),
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text('กำหนดส่ง: ${_sd(date)}'),
            trailing: const Icon(Icons.calendar_today, size: 18),
            onTap: _pickDate,
          ),
          if (widget.task != null) ...[
            DropdownButtonFormField<String>(
              value: status,
              decoration: const InputDecoration(labelText: 'สถานะ'),
              items: sts.entries
                  .map(
                    (x) =>
                        DropdownMenuItem(value: x.key, child: Text(x.value)),
                  )
                  .toList(),
              onChanged: saving ? null : (x) => setState(() => status = x),
            ),
            const SizedBox(height: 10),
          ],
          _taskDetailsToggle(
            key: const Key('task-toggle-details'),
            expanded: _showDetails,
            onTap: () => setState(() => _showDetails = !_showDetails),
          ),
          if (_showDetails) ...[
            const SizedBox(height: 8),
            TextField(
              key: const Key('task-desc'),
              controller: desc,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'รายละเอียดเพิ่มเติม',
                hintText: 'เช่น ใส่ปุ๋ยรอบที่ 2 หลังฝนตก',
              ),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(c),
        child: const Text('ยกเลิก'),
      ),
      FilledButton(
        onPressed: saving ? null : save,
        child: const Text('บันทึก'),
      ),
    ],
  );
}

class DroneTaskDialog extends StatefulWidget {
  final FarmerTask? task;
  const DroneTaskDialog({super.key, this.task});
  @override
  State<DroneTaskDialog> createState() => _DroneTaskDialogState();
}

class _DroneTaskDialogState extends State<DroneTaskDialog> {
  late TextEditingController name, area, amount, desc;
  late DateTime date;
  String? status = 'pending';
  bool saving = false;
  bool _showDetails = false;
  final sts = {
    'pending': 'รอดำเนินการ',
    'in_progress': 'กำลังทำ',
    'completed': 'เสร็จแล้ว',
  };

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    name = TextEditingController(text: t?.name ?? '');
    area = TextEditingController(text: _droneNumInput(t?.areaRai));
    amount = TextEditingController(text: _droneNumInput(t?.amount));
    desc = TextEditingController(text: t?.description ?? '');
    date = t?.dueDate ?? DateTime.now();
    if (t != null && sts.containsKey(t.status)) status = t.status;
  }

  String _droneNumInput(double? v) {
    if (v == null) return '';
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
  }

  @override
  void dispose() {
    name.dispose();
    area.dispose();
    amount.dispose();
    desc.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final x = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (x != null) setState(() => date = x);
  }

  Future<void> save() async {
    final nameText = name.text.trim();
    final areaVal = double.tryParse(area.text.trim());
    final amountVal = double.tryParse(amount.text.trim());
    if (nameText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กรุณากรอกชื่อ')),
      );
      return;
    }
    if (areaVal == null || areaVal <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กรุณากรอกจำนวนไร่มากกว่า 0')),
      );
      return;
    }
    if (amountVal == null || amountVal <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กรุณากรอกจำนวนเงินมากกว่า 0')),
      );
      return;
    }
    setState(() => saving = true);
    final note = desc.text.trim();
    final b = <String, dynamic>{
      'name': nameText,
      'dueDate': _sd(date),
      'status': status ?? 'pending',
      'description': note.isEmpty ? null : note,
      'kind': 'drone',
      'areaRai': areaVal,
      'amount': amountVal,
    };
    try {
      final a = context.read<ApiSession>().api;
      if (widget.task == null) {
        await a.createTask(b);
      } else {
        await a.updateTask(widget.task!.id, b);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted && e is OfflineQueuedException) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
        Navigator.pop(context, true);
      } else if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('บันทึกไม่สำเร็จ: $e')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext c) => AlertDialog(
    title: Text(widget.task == null ? 'เพิ่มบินโดรน' : 'แก้ไขบินโดรน'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            key: const Key('drone-name'),
            controller: name,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'ชื่อ',
              hintText: 'เช่น บินโดรนแปลงข้าวลุงสมชาย',
              border: OutlineInputBorder(),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text('วันที่: ${_sd(date)}'),
            trailing: const Icon(Icons.calendar_today, size: 18),
            onTap: _pickDate,
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('drone-area'),
                  controller: area,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'จำนวนไร่',
                    suffixText: 'ไร่',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  key: const Key('drone-amount'),
                  controller: amount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'จำนวนเงิน',
                    suffixText: 'บาท',
                  ),
                ),
              ),
            ],
          ),
          if (widget.task != null) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: status,
              decoration: const InputDecoration(labelText: 'สถานะ'),
              items: sts.entries
                  .map(
                    (x) =>
                        DropdownMenuItem(value: x.key, child: Text(x.value)),
                  )
                  .toList(),
              onChanged: saving ? null : (x) => setState(() => status = x),
            ),
          ],
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: kGreen25,
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Text(
              'งานบินโดรนไม่ผูกกับรอบการผลิต • ปิดงานแล้วเพิ่มรายรับอัตโนมัติ',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: kGreen800,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 10),
          _taskDetailsToggle(
            key: const Key('drone-toggle-details'),
            expanded: _showDetails,
            onTap: () => setState(() => _showDetails = !_showDetails),
          ),
          if (_showDetails) ...[
            const SizedBox(height: 8),
            TextField(
              key: const Key('drone-desc'),
              controller: desc,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'รายละเอียดเพิ่มเติม',
                hintText: 'เช่น บินพ่นยาแปลงนา 12 ไร่',
              ),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(c),
        child: const Text('ยกเลิก'),
      ),
      FilledButton(
        onPressed: saving ? null : save,
        child: const Text('บันทึก'),
      ),
    ],
  );
}
