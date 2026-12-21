import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../utils/thai_date.dart';
import '../utils/uuid.dart';
import 'package:provider/provider.dart';
import '../models/api_models.dart';
import '../services/api_session.dart';
import '../widgets/farmer_ui.dart';
import '../widgets/attachment_thumbnail.dart';
import '../providers/category_provider.dart';
import '../providers/active_cycle.dart';
import '../services/offline_queue.dart' show OfflineQueuedException;
import '../services/quick_draft.dart';
import '../widgets/quick_form.dart';

Future<bool?> showNewActivityDialog(
  BuildContext context, {
  String? initialCycleId,
  String? prefillDescription,
}) async {
  final api = context.read<ApiSession>().api;
  final cycles = await api.cycles();
  if (!context.mounted) return false;
  if (cycles.isEmpty) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('กรุณาสร้างรอบการผลิตก่อน')));
    return false;
  }
  final activeId =
      initialCycleId ?? maybeRead<ActiveCycleController>(context)?.active?.id;
  final res = await showQuickPage<bool>(
    context,
    ActivityFormDialog(
      cycles: cycles,
      initialCycleId: activeId,
      prefillDescription: prefillDescription,
    ),
  );
  return res ?? false;
}

class ActivitiesScreen extends StatefulWidget {
  const ActivitiesScreen({super.key, this.cycleId});
  final String? cycleId;
  @override
  State<ActivitiesScreen> createState() => _ActivitiesScreenState();
}

class _ActivitiesScreenState extends State<ActivitiesScreen> {
  late Future<List<Activity>> future;
  List<ProductionCycle> cycles = [];
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    future = context.read<ApiSession>().api.activities(cycleId: widget.cycleId);
    context.read<ApiSession>().api.cycles().then((v) {
      if (mounted) setState(() => cycles = v);
    });
  }

  void _reload() => setState(_load);
  Future<void> _form([Activity? activity]) async {
    if (cycles.isEmpty && activity == null) {
      _msg('กรุณาสร้างรอบการผลิตก่อน');
      return;
    }
    final activeId =
        widget.cycleId ?? maybeRead<ActiveCycleController>(context)?.active?.id;
    final ok = await showQuickPage<bool>(
      context,
      ActivityFormDialog(
        activity: activity,
        cycles: cycles,
        initialCycleId: activeId,
      ),
    );
    if (ok == true && mounted) _reload();
  }

  Future<void> _delete(Activity x) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('ยืนยันการลบ'),
        content: const Text('ต้องการลบกิจกรรมนี้หรือไม่?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('ลบ'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    try {
      await context.read<ApiSession>().api.deleteActivity(x.id);
      _reload();
    } catch (e) {
      _msg(e.toString());
    }
  }

  void _msg(String s) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Activity>>(
    future: future,
    builder: (c, s) {
      if (s.connectionState == ConnectionState.waiting)
        return const Center(child: CircularProgressIndicator());
      if (s.hasError) return Center(child: Text('${s.error}'));
      final xs = s.data ?? [];
      if (xs.isEmpty)
        return FarmerEmptyState(
          icon: Icons.task_alt_outlined,
          title: 'ยังไม่มีกิจกรรมที่บันทึกไว้',
          subtitle: 'บันทึกกิจกรรมในแปลงเพื่อดูประวัติและสรุปต้นทุน',
          actionLabel: 'เพิ่มกิจกรรม',
          onAction: () => _form(),
        );
      return Scaffold(
        body: ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
          itemCount: xs.length,
          itemBuilder: (_, i) {
            final x = xs[i];
            final cycle = cycles.where((c) => c.id == x.cycleId).firstOrNull;
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: AttachmentThumbnail(
                  parentType: 'activity',
                  parentId: x.id,
                  fallbackParentType: (x.taskId ?? '').isNotEmpty
                      ? 'task'
                      : null,
                  fallbackParentId: x.taskId,
                  previewTitle: ((x.description ?? '').trim().isNotEmpty
                      ? x.description!
                      : x.type),
                ),
                title: Text(
                  x.type,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: kInk,
                  ),
                ),
                subtitle: Text(
                  '${x.description ?? ''}\n${cycle == null ? 'ไม่ระบุแปลง • ไม่ระบุรอบ' : '${cycle.plotName} • ${cycle.name}'} • ${ThaiDate.format(x.date)}',
                ),
                isThreeLine: true,
                trailing: PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'edit')
                      _form(x);
                    else
                      _delete(x);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('แก้ไข')),
                    PopupMenuItem(value: 'delete', child: Text('ลบ')),
                  ],
                ),
                onTap: () => _chooseImageSource(x),
              ),
            );
          },
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () => _form(),
          tooltip: 'เพิ่มกิจกรรม',
          child: const Icon(Icons.add),
        ),
      );
    },
  );

  Future<void> _chooseImageSource(Activity activity) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('ถ่ายรูป'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('เลือกจากคลังรูปภาพ'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source != null) await _imageAction(activity, source);
  }

  Future<void> _imageAction(Activity activity, ImageSource source) async {
    final files = <XFile>[];
    if (source == ImageSource.camera) {
      final file = await ImagePicker().pickImage(
        source: source,
        imageQuality: 50,
        maxWidth: 800,
      );
      if (file != null) files.add(file);
    } else {
      files.addAll(
        await ImagePicker().pickMultiImage(imageQuality: 50, maxWidth: 800),
      );
    }
    if (files.isEmpty || !mounted) return;
    try {
      final api = context.read<ApiSession>().api;
      final uploaded = await api.uploadAttachments(
        parentType: 'activity',
        parentId: activity.id,
        files: files,
      );
      final bytes = await api.attachmentContent(uploaded.last.id);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          content: Image.memory(bytes, fit: BoxFit.contain),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('ปิด'),
            ),
          ],
        ),
      );
      _reload();
    } catch (e) {
      _msg('อัปโหลด/โหลดรูปภาพไม่สำเร็จ (รูปภาพไม่ถูกเข้าคิว): $e');
    }
  }
}

class ActivityFormDialog extends StatefulWidget {
  final Activity? activity;
  final List<ProductionCycle> cycles;
  final String? initialCycleId;
  final String? prefillDescription;
  const ActivityFormDialog({
    super.key,
    this.activity,
    required this.cycles,
    this.initialCycleId,
    this.prefillDescription,
  });
  @override
  State<ActivityFormDialog> createState() => ActivityFormDialogState();
}

class ActivityFormDialogState extends State<ActivityFormDialog> {
  static const _draftKey = 'activity';
  late final TextEditingController description;
  late final DraftWriter _draft;
  String? _type;
  String? cycleId;
  late DateTime date;
  bool harvest = false;
  bool _showDetails = false;
  bool _draftRestored = false;
  bool saving = false;
  bool _savedAny = false;
  String? _typeError;
  List<XFile> files = [];

  @override
  void initState() {
    super.initState();
    final x = widget.activity;
    _type = x?.type;
    description = TextEditingController(
      text: x?.description ?? widget.prefillDescription ?? '',
    );
    _showDetails = description.text.trim().isNotEmpty;
    final preferred = x?.cycleId ?? widget.initialCycleId;
    if (preferred != null && widget.cycles.any((c) => c.id == preferred)) {
      cycleId = preferred;
    } else if (widget.cycles.isNotEmpty) {
      cycleId =
          widget.cycles.where((c) => c.status == 'active').firstOrNull?.id ??
          widget.cycles.first.id;
    }
    date = x?.date ?? DateTime.now();
    _draft = DraftWriter(_draftKey);
    if (x == null) {
      description.addListener(_touchDraft);
      _restoreDraft();
    }
  }

  Future<void> _restoreDraft() async {
    final d = await QuickDraft.load(_draftKey);
    if (!mounted) return;
    if (d != null) {
      final savedCycle = d['cycleId'] as String?;
      setState(() {
        if (d['type'] is String) _type = d['type'] as String;
        description.text = (d['description'] as String?) ?? '';
        if (savedCycle != null &&
            widget.cycles.any((c) => c.id == savedCycle)) {
          cycleId = savedCycle;
        }
        date = DateTime.tryParse((d['date'] as String?) ?? '') ?? date;
        harvest = d['harvest'] == true;
        _showDetails = d['showDetails'] == true || _showDetails;
      });
      _draftRestored = true;
    }
    _draft.enabled = true;
  }

  @override
  void dispose() {
    if (widget.activity == null) {
      description.removeListener(_touchDraft);
      _draft.dispose();
    }
    description.dispose();
    super.dispose();
  }

  Map<String, dynamic> _draftMap() => {
    'type': _type,
    'description': description.text,
    'cycleId': cycleId,
    'date': date.toIso8601String(),
    'harvest': harvest,
    'showDetails': _showDetails,
  };

  void _touchDraft() => _draft.schedule(_draftMap);

  Future<void> _pickCycle() async {
    final v = await pickCycleId(
      context,
      cycles: widget.cycles,
      selectedId: cycleId,
    );
    if (v == null || v.isEmpty) return;
    setState(() => cycleId = v);
    _touchDraft();
  }

  Future<void> _resetForm({bool removeDraft = true}) async {
    if (removeDraft) await _draft.clear();
    _draft.reset();
    _draft.enabled = widget.activity == null;
    if (!mounted) return;
    setState(() {
      _type = null;
      description.clear();
      harvest = false;
      _showDetails = false;
      date = DateTime.now();
      _typeError = null;
      _draftRestored = false;
      files = [];
    });
  }

  Future<void> _submit() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final type = _type;
    if (type == null || type.isEmpty) {
      setState(() => _typeError = 'เลือกประเภทกิจกรรมก่อนบันทึก');
      return;
    }
    if (cycleId == null) return;
    final targetId = widget.activity?.id ?? newUuidV4();
    final payload = <String, dynamic>{
      if (widget.activity == null) 'id': targetId,
      'cycleId': cycleId,
      'type': type,
      'description': description.text.trim(),
      'date': ThaiDate.toIsoDate(date),
      'completeCycle': harvest,
    };
    setState(() {
      saving = true;
      _typeError = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final api = context.read<ApiSession>().api;
    try {
      if (widget.activity == null) {
        await api.createActivity(payload);
      } else {
        await api.updateActivity(widget.activity!.id, payload);
      }
      var uploadNote = '';
      if (files.isNotEmpty) {
        try {
          await api.uploadAttachments(
            parentType: 'activity',
            parentId: targetId,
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
      final cyc = widget.cycles.where((c) => c.id == cycleId).firstOrNull;
      final action = await showQuickSavedSheet(
        context,
        title: widget.activity == null
            ? 'บันทึกกิจกรรมแล้ว'
            : 'อัปเดตกิจกรรมแล้ว',
        subtitle:
            '${cyc == null ? '' : '${cyc.plotName} • ${cyc.name}\n'}$type • ${ThaiDate.format(date)}$uploadNote',
        canContinue: widget.activity == null,
      );
      if (!mounted) return;
      if (action == QuickSavedAction.again && widget.activity == null) {
        await _resetForm(removeDraft: false);
      } else {
        Navigator.pop(context, true);
      }
    } on OfflineQueuedException {
      var queuedPhotos = 0;
      for (final f in files) {
        try {
          await api.uploadAttachment(
            parentType: 'activity',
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
                ? 'ออฟไลน์: บันทึกกิจกรรมเข้าคิวแล้ว จะซิงค์เมื่อออนไลน์'
                : 'ออฟไลน์: บันทึกกิจกรรมและรูป $queuedPhotos รูปเข้าคิวแล้ว จะซิงค์เมื่อออนไลน์',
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

  @override
  Widget build(BuildContext c) {
    final cats = c.watch<CategoryProvider>().activityCategories;
    final options = [...cats];
    if (_type != null && _type!.isNotEmpty && !options.contains(_type)) {
      options.add(_type!);
    }
    final cyc = widget.cycles.where((x) => x.id == cycleId).firstOrNull;
    final cycLabel = cyc == null
        ? 'เลือกรอบการผลิต'
        : '${cyc.plotName} • ${cyc.name}';
    return PopScope(
      canPop: !_savedAny,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) Navigator.pop(c, true);
      },
      child: QuickFormFrame(
        title: widget.activity == null ? 'บันทึกกิจกรรม' : 'แก้ไขกิจกรรม',
        contextIcon: Icons.agriculture_outlined,
        contextLabel: 'รอบการผลิต',
        contextValue: cycLabel,
        contextAccent: cyc == null,
        onContextTap: _pickCycle,
        submitLabel: widget.activity == null
            ? 'บันทึกกิจกรรม'
            : 'บันทึกการแก้ไข',
        footerCaption: widget.activity == null
            ? 'แนบรูปได้ในฟอร์ม · ถ้าออฟไลน์จะเก็บเข้าคิวให้ทั้งหมด'
            : null,
        saving: saving,
        onSubmit: _submit,
        onBack: () => Navigator.pop(c, _savedAny ? true : null),
        children: [
          if (_draftRestored) QuickDraftBanner(onClear: () => _resetForm()),
          QuickSection(
            label: 'ประเภทกิจกรรม',
            hint: 'เลือก 1 อย่าง',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (options.isEmpty)
                  const Text(
                    'ยังไม่มีหมวดกิจกรรมในระบบ',
                    style: TextStyle(fontSize: 12.5, color: kMuted),
                  )
                else
                  QuickChips(
                    options: options,
                    value: _type,
                    onChanged: (v) {
                      setState(() {
                        _type = v;
                        _typeError = null;
                      });
                      _touchDraft();
                    },
                  ),
                if (_typeError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _typeError!,
                      style: const TextStyle(
                        fontSize: 11.6,
                        color: kRed,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          QuickSection(
            label: 'วันที่ทำกิจกรรม',
            child: QuickDateChips(
              value: date,
              onChanged: (d) {
                setState(() => date = d);
                _touchDraft();
              },
            ),
          ),
          QuickExpander(
            title: 'เพิ่มรายละเอียด',
            subtitle: description.text.trim().isEmpty
                ? 'คำอธิบาย · บันทึกเพิ่มเติม (ไม่บังคับ)'
                : description.text.trim(),
            expanded: _showDetails,
            onToggle: () {
              setState(() => _showDetails = !_showDetails);
              _touchDraft();
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: description,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'คำอธิบาย',
                    hintText: 'เช่น ใส่ปุ๋ยสูตร 46-0-0 อัตรา 25 กก./ไร่',
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  files.isEmpty
                      ? 'รูปภาพ (ไม่บังคับ · เก็บเข้าคิวได้ตอนออฟไลน์)'
                      : 'เลือกรูปแล้ว ${files.length} รูป',
                  style: const TextStyle(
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
                          files.isEmpty ? 'เลือกจากคลัง' : 'เลือกแล้ว',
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
          Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: kLine),
            ),
            clipBehavior: Clip.antiAlias,
            child: CheckboxListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              activeColor: kGreen700,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: const Text(
                'กิจกรรมนี้คือการเก็บเกี่ยวและปิดรอบผลิต',
                style: TextStyle(
                  fontSize: 12.8,
                  fontWeight: FontWeight.w700,
                  color: kInk,
                  height: 1.35,
                ),
              ),
              subtitle: const Text(
                'เมื่อบันทึก ระบบจะเปลี่ยนสถานะรอบผลิตเป็นเก็บเกี่ยวเรียบร้อย',
                style: TextStyle(fontSize: 11.2, color: kMuted, height: 1.4),
              ),
              value: harvest,
              onChanged: (v) {
                setState(() => harvest = v ?? false);
                _touchDraft();
              },
            ),
          ),
        ],
      ),
    );
  }
}
