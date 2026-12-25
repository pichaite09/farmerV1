import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/api_models.dart';
import '../providers/active_cycle.dart';
import '../providers/completeness_provider.dart';
import '../services/api_session.dart';
import '../services/farmer_api.dart';
import '../utils/thai_date.dart';
import '../widgets/farmer_ui.dart';
import '../widgets/attachment_thumbnail.dart';
import '../widgets/quick_form.dart';
import 'activities_screen.dart';
import 'cycles_screen.dart';
import 'field_inspections_screen.dart';
import 'notification_screen.dart';
import 'schedule_screen.dart';

final _workNum = NumberFormat('#,##0.##', 'en');
String _workMoney(num? v) => _workNum.format(v ?? 0);

String _cycleStatusLabel(String status) => switch (status) {
  'active' => 'กำลังดำเนินการ',
  'completed' || 'closed' => 'เสร็จสิ้น',
  _ => status.isEmpty ? 'ไม่ระบุสถานะ' : status,
};

String _inspectionStatusLabel(String status) => switch (status) {
  'good' => 'ปกติ',
  'attention' => 'เฝ้าระวัง',
  'critical' => 'พบปัญหา',
  _ => status,
};

String _taskStatusLabel(String status) => switch (status) {
  'pending' => 'รอดำเนินการ',
  'in_progress' => 'กำลังทำ',
  'completed' => 'เสร็จแล้ว',
  _ => status,
};

class _WorkBundle {
  final ProductionCycle cycle;
  final ProductionCycleSummary? summary;
  final List<Activity> activities;
  final List<FieldInspection> inspections;
  final List<FarmerTask> tasks;
  final List<FarmerTransaction> transactions;
  const _WorkBundle({
    required this.cycle,
    required this.summary,
    required this.activities,
    required this.inspections,
    required this.tasks,
    required this.transactions,
  });
}

class WorkHubScreen extends StatefulWidget {
  const WorkHubScreen({super.key});
  @override
  State<WorkHubScreen> createState() => _WorkHubScreenState();
}

class _WorkHubScreenState extends State<WorkHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  int _lastTab = 0;
  String? _selectedId;
  String? _loadedFor;
  Future<_WorkBundle>? _future;
  int _epoch = 0;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _tabs.addListener(_onTabChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctl = maybeRead<ActiveCycleController>(context);
      if (ctl != null && !ctl.loading) ctl.load();
    });
  }

  void _onTabChanged() {
    if (_tabs.indexIsChanging) return;
    final idx = _tabs.index;
    if (idx == 0 && _lastTab != 0) {
      _reloadForCurrent();
    }
    _lastTab = idx;
  }

  @override
  void dispose() {
    _tabs.removeListener(_onTabChanged);
    _tabs.dispose();
    super.dispose();
  }

  Future<_WorkBundle> _loadFor(ProductionCycle cycle) async {
    final api = context.read<ApiSession>().api;
    final results = await Future.wait<dynamic>([
      api.productionCycleSummaries(),
      api.activities(cycleId: cycle.id),
      api.fieldInspections(cycleId: cycle.id),
      api.tasks(cycleId: cycle.id),
      api.transactions(),
    ]);
    final summaries = results[0] as List<ProductionCycleSummary>;
    final summary = summaries.where((s) => s.cycleId == cycle.id).firstOrNull;
    final txs = (results[4] as List<FarmerTransaction>)
        .where((t) => t.cycleId == cycle.id)
        .toList();
    return _WorkBundle(
      cycle: cycle,
      summary: summary,
      activities: results[1] as List<Activity>,
      inspections: results[2] as List<FieldInspection>,
      tasks: results[3] as List<FarmerTask>,
      transactions: txs,
    );
  }

  void _ensure(ProductionCycle? cycle) {
    if (cycle == null) return;
    if (_loadedFor == cycle.id && _future != null) return;
    _loadedFor = cycle.id;
    _future = _loadFor(cycle);
  }

  void _reloadForCurrent() {
    if (_loadedFor == null) return;
    final cycle = maybeRead<ActiveCycleController>(
      context,
    )?.cycles.where((c) => c.id == _loadedFor).firstOrNull;
    if (cycle == null) return;
    setState(() {
      _future = _loadFor(cycle);
      _epoch++;
    });
  }

  Future<void> _selectCycle(ProductionCycle c) async {
    await maybeRead<ActiveCycleController>(context)?.select(c.id);
    if (!mounted) return;
    setState(() => _selectedId = c.id);
  }

  Future<void> _addCycle() async {
    final api = context.read<ApiSession>().api;
    List<Plot> plots = const [];
    try {
      plots = await api.plots();
    } catch (_) {}
    if (!mounted) return;
    if (plots.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('กรุณาสร้างแปลงเกษตรก่อน (อยู่ที่แท็บ “ฟาร์ม”)'),
        ),
      );
      return;
    }
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => CycleFormDialog(plots: plots),
    );
    if (result == null || !mounted) return;
    try {
      final created = await api.createCycle(result);
      final ctl = maybeRead<ActiveCycleController>(context);
      await ctl?.load();
      await ctl?.select(created.id);
      if (mounted) {
        setState(() => _selectedId = created.id);
        _reloadForCurrent();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('สร้างรอบไม่สำเร็จ: $e')));
      }
    }
  }

  Future<void> _addActivity(String cycleId) async {
    final ok = await showNewActivityDialog(context, initialCycleId: cycleId);
    if (ok == true && mounted) {
      _reloadForCurrent();
      await maybeRead<CompletenessController>(context)?.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<ApiSession>();
    final ctl = context.watch<ActiveCycleController>();
    final selected =
        ctl.cycles.where((c) => c.id == _selectedId).firstOrNull ?? ctl.active;
    _ensure(selected);
    return Column(
      children: [
        _hero(context, session, ctl, selected),
        Expanded(
          child: ctl.cycles.isEmpty
              ? (ctl.loading
                    ? const Center(child: CircularProgressIndicator())
                    : FarmerEmptyState(
                        icon: Icons.sync_alt_rounded,
                        title: 'ยังไม่มีรอบการผลิต',
                        subtitle:
                            'สร้างรอบการผลิตเพื่อเชื่อมงาน กิจกรรม และการเงินเข้าด้วยกัน',
                        actionLabel: 'สร้างรอบการผลิต',
                        onAction: _addCycle,
                      ))
              : FutureBuilder<_WorkBundle>(
                  future: _future,
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return FarmerEmptyState(
                        icon: Icons.cloud_off_outlined,
                        title: 'โหลดข้อมูลรอบไม่สำเร็จ',
                        subtitle: '${snap.error}',
                        actionLabel: 'ลองใหม่',
                        actionIcon: Icons.refresh,
                        onAction: _reloadForCurrent,
                      );
                    }
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final b = snap.data!;
                    return Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                          child: _summaryCard(b),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
                          child: FarmerTabBar(
                            controller: _tabs,
                            tabs: const [
                              Tab(text: 'ภาพรวม'),
                              Tab(text: 'กิจกรรม'),
                              Tab(text: 'ตรวจแปลง'),
                              Tab(text: 'ตารางงาน'),
                            ],
                          ),
                        ),
                        Expanded(
                          child: TabBarView(
                            controller: _tabs,
                            children: [
                              _overview(b),
                              KeyedSubtree(
                                key: ValueKey('act-${b.cycle.id}-$_epoch'),
                                child: ActivitiesScreen(cycleId: b.cycle.id),
                              ),
                              KeyedSubtree(
                                key: ValueKey('fi-${b.cycle.id}-$_epoch'),
                                child: FieldInspectionsScreen(
                                  cycleId: b.cycle.id,
                                ),
                              ),
                              KeyedSubtree(
                                key: ValueKey('task-${b.cycle.id}-$_epoch'),
                                child: ScheduleScreen(cycleId: b.cycle.id),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _hero(
    BuildContext context,
    ApiSession session,
    ActiveCycleController ctl,
    ProductionCycle? selected,
  ) => Container(
    width: double.infinity,
    decoration: const BoxDecoration(
      gradient: kHeroGradient,
      borderRadius: BorderRadius.only(
        bottomLeft: Radius.circular(28),
        bottomRight: Radius.circular(28),
      ),
    ),
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 8, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (Navigator.of(context).canPop())
                  IconButton(
                    tooltip: 'ย้อนกลับ',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: Colors.white,
                    ),
                  ),
                const Expanded(
                  child: Text(
                    'งาน',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                      height: 1.35,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'รีเฟรช',
                  onPressed: () {
                    ctl.load();
                    _reloadForCurrent();
                  },
                  icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                ),
                NotificationBell(
                  key: const ValueKey('work-bell'),
                  iconColor: Colors.white,
                ),
                if (session.pendingQueueCount > 0)
                  IconButton(
                    tooltip: 'ซิงค์รายการค้าง',
                    onPressed: session.syncOfflineQueue,
                    icon: const Icon(Icons.sync_problem, color: Colors.white),
                  ),
                IconButton(
                  tooltip: 'ออกจากระบบ',
                  onPressed: session.logout,
                  icon: const Icon(Icons.logout, color: Colors.white),
                ),
              ],
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final c in ctl.cycles)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _cycleChip(c, selected?.id == c.id),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: _addCycle,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.45),
                            ),
                            color: Colors.white.withValues(alpha: 0.10),
                          ),
                          child: const Text(
                            '+ รอบใหม่',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _cycleChip(ProductionCycle c, bool selected) => Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () => _selectCycle(c),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? Colors.white
                : Colors.white.withValues(alpha: 0.30),
          ),
        ),
        child: Text(
          c.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? kGreen800 : Colors.white,
          ),
        ),
      ),
    ),
  );

  List<String> _missingFor(_WorkBundle b, bool hasIncome, bool hasExpense) {
    final missing = <String>[];
    if (b.activities.isEmpty) missing.add('กิจกรรม');
    if (b.inspections.isEmpty) missing.add('ตรวจแปลง');
    if (b.tasks.isEmpty) missing.add('ตารางงาน');
    if (!hasExpense) missing.add('รายจ่าย');
    if (!hasIncome) missing.add('รายรับ');
    return missing;
  }

  Widget _summaryCard(_WorkBundle b) {
    final c = b.cycle;
    final s = b.summary;
    final income = s?.income ?? 0;
    final expense = s?.expense ?? 0;
    final profit = s?.profit ?? (income - expense);
    final age = DateTime.now().difference(c.startDate).inDays;
    final hasIncome = b.transactions.any((t) => t.type == 'income');
    final hasExpense = b.transactions.any((t) => t.type == 'expense');
    final missing = _missingFor(b, hasIncome, hasExpense);
    const totalChecks = 5;
    final done = totalChecks - missing.length;
    final active = c.status == 'active';
    final target = c.targetHarvestDate ?? s?.targetHarvestDate;
    int? targetDays;
    if (target != null) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      targetDays = DateTime(
        target.year,
        target.month,
        target.day,
      ).difference(today).inDays;
    }
    return FarmerCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FarmerSquareIcon(
                icon: Icons.eco_outlined,
                bg: kGreenSoft,
                fg: kGreen800,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: kInk,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${c.cropType} · ${c.variety} · ${c.plotName} · ${c.plantingMethod}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.4,
                        color: kMuted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: active ? kGreenSoft : kLineSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _cycleStatusLabel(c.status),
                  style: TextStyle(
                    fontSize: 10.4,
                    fontWeight: FontWeight.w800,
                    color: active ? kGreen800 : kMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 7,
            runSpacing: 6,
            children: [
              _infoPill('เริ่ม ${ThaiDate.format(c.startDate)}'),
              if (age >= 0) _infoPill('อายุ $age วัน'),
              if (target != null)
                _infoPill(
                  targetDays == null
                      ? 'เก็บเกี่ยวเป้าหมาย ${ThaiDate.format(target)}'
                      : targetDays >= 0
                      ? 'เก็บเกี่ยวเป้าหมาย ${ThaiDate.format(target)} · อีก $targetDays วัน'
                      : 'เลยกำหนดเก็บเกี่ยว ${ThaiDate.format(target)} · ${-targetDays} วัน',
                  bg: targetDays != null && targetDays < 0
                      ? kRedSoft
                      : kAmberSoft,
                  fg: targetDays != null && targetDays < 0 ? kRed : kAmberInk,
                ),
              if (c.yieldAmount != null)
                _infoPill(
                  'ผลผลิต ${_workNum.format(c.yieldAmount)} ${c.yieldUnit ?? ''}',
                ),
              if (c.budgetAmount != null)
                _infoPill('งบ ${_workMoney(c.budgetAmount)} บาท'),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _moneyTile(
                  'รายรับ',
                  _workMoney(income),
                  const Color(0xFF0F7C51),
                  kGreenSoft,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _moneyTile(
                  'รายจ่าย',
                  _workMoney(expense),
                  kRed,
                  kRedSoft,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _moneyTile(
                  'กำไร',
                  _workMoney(profit),
                  profit >= 0 ? kInk : kRed,
                  kGreen25,
                ),
              ),
            ],
          ),
          if (s != null && (s.costPerRai != null || s.yieldAmount != null)) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 6,
              children: [
                if (s.costPerRai != null)
                  _infoPill('ต้นทุน ${_workMoney(s.costPerRai)} บาท/ไร่'),
                if (s.incomePerRai != null)
                  _infoPill('รายได้ ${_workMoney(s.incomePerRai)} บาท/ไร่'),
                if (s.profitPerRai != null)
                  _infoPill('กำไร ${_workMoney(s.profitPerRai)} บาท/ไร่'),
                if (s.yieldAmount != null)
                  _infoPill(
                    'ผลผลิต ${_workNum.format(s.yieldAmount)} ${s.yieldUnit ?? ''}',
                  ),
                if (s.costPerUnit != null)
                  _infoPill(
                    'ต้นทุน/หน่วย ${_workNum.format(s.costPerUnit)} บาท',
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ความครบถ้วนของรอบ $done/$totalChecks',
                      style: const TextStyle(
                        fontSize: 11.6,
                        fontWeight: FontWeight.w700,
                        color: kText,
                      ),
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: done / totalChecks,
                        minHeight: 6,
                        backgroundColor: kLineSoft,
                        valueColor: const AlwaysStoppedAnimation(kGreen700),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 9),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: missing.isEmpty ? kGreenSoft : kAmberSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  missing.isEmpty
                      ? 'ครบแล้ว'
                      : 'ขาด: ${missing.take(2).join(', ')}',
                  style: TextStyle(
                    fontSize: 10.2,
                    fontWeight: FontWeight.w800,
                    color: missing.isEmpty ? kGreen800 : kAmber,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _infoPill(String text, {Color bg = kGreen25, Color fg = kMuted}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 10.8,
            fontWeight: FontWeight.w600,
            color: fg,
          ),
        ),
      );

  Widget _moneyTile(String label, String value, Color color, Color bg) =>
      Container(
        padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.2,
                fontWeight: FontWeight.w600,
                color: kMuted,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 13.2,
                  fontWeight: FontWeight.w800,
                  color: color,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _overview(_WorkBundle b) {
    final items = <_TimelineItem>[];
    for (final a in b.activities) {
      final desc = (a.description ?? '').trim();
      items.add(
        _TimelineItem(
          date: a.date,
          icon: Icons.eco_outlined,
          bg: kGreenSoft,
          fg: kGreen800,
          title: desc.isEmpty ? a.type : desc,
          subtitle: '${(a.taskId ?? '').isNotEmpty ? 'จากงาน · ' : ''}${ThaiDate.format(a.date)}',
          trailing: a.type,
          trailColor: kMuted,
          imageParentType: 'activity',
          imageParentId: a.id,
          imageFallbackParentType: (a.taskId ?? '').isNotEmpty ? 'task' : null,
          imageFallbackParentId: a.taskId,
          kindLabel: (a.taskId ?? '').isNotEmpty
              ? 'กิจกรรม · จากงาน'
              : 'กิจกรรม',
          kindBg: kGreenSoft,
          kindFg: kGreen800,
        ),
      );
    }
    for (final t in b.transactions) {
      final inc = t.type == 'income';
      items.add(
        _TimelineItem(
          date: t.date,
          icon: Icons.receipt_long_outlined,
          bg: kRedSoft,
          fg: inc ? const Color(0xFF0F7C51) : kRed,
          title: t.item,
          subtitle: ThaiDate.format(t.date),
          trailing: '${inc ? '+' : '-'}${_workMoney(t.amount)}',
          trailColor: inc ? const Color(0xFF0F7C51) : kRed,
          imageParentType: 'transaction',
          imageParentId: t.id,
          imageFallbackParentType: (t.sourceTaskId ?? '').isNotEmpty
              ? 'task'
              : null,
          imageFallbackParentId: t.sourceTaskId,
          kindLabel: inc ? 'รายรับ' : 'รายจ่าย',
          kindBg: inc ? kGreenSoft : kRedSoft,
          kindFg: inc ? const Color(0xFF0F7C51) : kRed,
        ),
      );
    }
    for (final i in b.inspections) {
      final note = (i.notes ?? '').trim();
      final statusLabel = _inspectionStatusLabel(i.overallStatus);
      items.add(
        _TimelineItem(
          date: i.inspectionDate,
          icon: Icons.fact_check_outlined,
          bg: kBlueSoft,
          fg: kBlue,
          title: note.isEmpty ? 'ตรวจแปลง · $statusLabel' : note,
          subtitle: ThaiDate.format(i.inspectionDate),
          trailing: statusLabel,
          trailColor: kMuted,
          kindLabel: 'ตรวจแปลง',
          kindBg: kBlueSoft,
          kindFg: kBlue,
        ),
      );
    }
    for (final t in b.tasks) {
      items.add(
        _TimelineItem(
          date: t.dueDate,
          icon: Icons.event_note_outlined,
          bg: kAmberSoft,
          fg: kAmberInk,
          title: t.name,
          subtitle: () {
            final desc = (t.description ?? '').trim();
            final due = 'กำหนด ${ThaiDate.format(t.dueDate)}';
            return desc.isEmpty ? due : '$desc · $due';
          }(),
          trailing: _taskStatusLabel(t.status),
          trailColor: kMuted,
          imageParentType: 'task',
          imageParentId: t.id,
          kindLabel: 'งาน',
          kindBg: kAmberSoft,
          kindFg: kAmberInk,
        ),
      );
    }
    items.sort((a, c) => c.date.compareTo(a.date));
    final recent = items.take(6).toList();
    return RefreshIndicator(
      onRefresh: () async => _reloadForCurrent(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 26),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          FarmerCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'ไทม์ไลน์ล่าสุด',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: kInk,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'กิจกรรม รายการเงิน และผลตรวจของรอบนี้',
                  style: TextStyle(fontSize: 11.2, color: kMuted),
                ),
                const SizedBox(height: 8),
                if (recent.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Text(
                      'ยังไม่มีความเคลื่อนไหวในรอบนี้',
                      style: TextStyle(fontSize: 12.3, color: kMuted),
                    ),
                  )
                else
                  for (var i = 0; i < recent.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          if (recent[i].imageParentType != null &&
                              (recent[i].imageParentId ?? '').isNotEmpty)
                            SizedBox(
                              width: 30,
                              height: 30,
                              child: AttachmentThumbnail(
                                parentType: recent[i].imageParentType!,
                                parentId: recent[i].imageParentId!,
                                size: 30,
                                fallbackParentType:
                                    recent[i].imageFallbackParentType,
                                fallbackParentId:
                                    recent[i].imageFallbackParentId,
                                previewTitle: recent[i].title,
                                placeholder: FarmerSquareIcon(
                                  icon: recent[i].icon,
                                  bg: recent[i].bg,
                                  fg: recent[i].fg,
                                  size: 30,
                                  iconSize: 15,
                                ),
                              ),
                            )
                          else
                            FarmerSquareIcon(
                              icon: recent[i].icon,
                              bg: recent[i].bg,
                              fg: recent[i].fg,
                              size: 30,
                              iconSize: 15,
                            ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: recent[i].kindBg,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Text(
                                        recent[i].kindLabel,
                                        style: TextStyle(
                                          fontSize: 9.0,
                                          fontWeight: FontWeight.w800,
                                          color: recent[i].kindFg,
                                          height: 1.25,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Expanded(
                                      child: Text(
                                        recent[i].title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12.6,
                                          fontWeight: FontWeight.w700,
                                          color: kInk,
                                          height: 1.35,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  recent[i].subtitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 10.8,
                                    color: kMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            recent[i].trailing,
                            style: TextStyle(
                              fontSize: 11.2,
                              fontWeight: FontWeight.w800,
                              color: recent[i].trailColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => _addActivity(b.cycle.id),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text(
                    'บันทึกกิจกรรมในรอบนี้',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kGreen800,
                    side: const BorderSide(color: kGreen800),
                    minimumSize: const Size.fromHeight(44),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    final api = context.read<ApiSession>().api;
                    showDialog<void>(
                      context: context,
                      builder: (_) => _CycleReportDialog(
                        bundle: b,
                        api: api,
                        inspectionCount: b.inspections.length,
                      ),
                    );
                  },
                  icon: const Icon(Icons.ios_share_rounded, size: 17),
                  label: const Text(
                    'รายงานรอบ & ส่งออก CSV',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kInk,
                    side: const BorderSide(color: kLine),
                    minimumSize: const Size.fromHeight(42),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineItem {
  final DateTime date;
  final IconData icon;
  final Color bg, fg, trailColor;
  final String title, subtitle, trailing;
  final String? imageParentType, imageParentId;
  final String? imageFallbackParentType, imageFallbackParentId;
  final String kindLabel;
  final Color kindBg, kindFg;
  const _TimelineItem({
    required this.date,
    required this.icon,
    required this.bg,
    required this.fg,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.trailColor,
    this.imageParentType,
    this.imageParentId,
    this.imageFallbackParentType,
    this.imageFallbackParentId,
    this.kindLabel = 'รายการ',
    this.kindBg = kGreen25,
    this.kindFg = kGreen800,
  });
}

class _CycleReportDialog extends StatefulWidget {
  const _CycleReportDialog({
    required this.bundle,
    required this.api,
    required this.inspectionCount,
  });
  final _WorkBundle bundle;
  final FarmerApi api;
  final int inspectionCount;

  @override
  State<_CycleReportDialog> createState() => _CycleReportDialogState();
}

class _CycleReportDialogState extends State<_CycleReportDialog> {
  bool _busy = false;
  bool _copied = false;

  Future<void> _copyCsv() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final csv = await widget.api.productionCycleCsv(widget.bundle.cycle.id);
      await Clipboard.setData(ClipboardData(text: csv));
      if (!mounted) return;
      setState(() {
        _busy = false;
        _copied = true;
      });
      messenger.showSnackBar(
        const SnackBar(
          content: Text('คัดลอกข้อมูล CSV แล้ว — วางใน Excel หรือ LINE ได้'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      messenger.showSnackBar(
        SnackBar(content: Text('ส่งออกข้อมูลไม่สำเร็จ: $e')),
      );
    }
  }

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 118,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: kMuted, height: 1.4),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 12.6,
              fontWeight: FontWeight.w700,
              color: kInk,
              height: 1.4,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final b = widget.bundle;
    final c = b.cycle;
    final s = b.summary;
    final income = s?.income ?? 0;
    final expense = s?.expense ?? 0;
    final profit = s?.profit ?? (income - expense);
    final target = c.targetHarvestDate ?? s?.targetHarvestDate;
    final targetText = target == null
        ? 'ไม่ได้กำหนด'
        : '${ThaiDate.format(target)}'
              '${() {
                final now = DateTime.now();
                final days = DateTime(target.year, target.month, target.day).difference(DateTime(now.year, now.month, now.day)).inDays;
                return days >= 0 ? ' (อีก $days วัน)' : ' (เลย ${-days} วัน)';
              }()}';
    return AlertDialog(
      title: Text('รายงานรอบ • ${c.name}'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 320,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _row('ช่วงเวลา', 'เริ่ม ${ThaiDate.format(c.startDate)}'),
              _row('สถานะ', _cycleStatusLabel(c.status)),
              _row(
                'แปลง',
                '${c.plotName}${s?.plotArea == null ? '' : ' · ${_workNum.format(s!.plotArea)} ไร่'}',
              ),
              const Divider(height: 20),
              _row('รายรับ', '${_workMoney(income)} บาท'),
              _row('รายจ่าย', '${_workMoney(expense)} บาท'),
              _row('กำไรสุทธิ', '${_workMoney(profit)} บาท'),
              _row(
                'ต้นทุนต่อไร่',
                s?.costPerRai == null
                    ? 'ยังไม่มีข้อมูล'
                    : '${_workMoney(s!.costPerRai)} บาท/ไร่',
              ),
              _row(
                'รายได้ต่อไร่',
                s?.incomePerRai == null
                    ? 'ยังไม่มีข้อมูล'
                    : '${_workMoney(s!.incomePerRai)} บาท/ไร่',
              ),
              _row(
                'ผลตอบแทนต่อไร่',
                s?.profitPerRai == null
                    ? 'ยังไม่มีข้อมูล'
                    : '${_workMoney(s!.profitPerRai)} บาท/ไร่',
              ),
              _row(
                'ผลผลิต',
                c.yieldAmount == null
                    ? 'ยังไม่ได้บันทึก'
                    : '${_workNum.format(c.yieldAmount)} ${c.yieldUnit ?? ''}',
              ),
              _row(
                'ต้นทุนต่อหน่วย',
                s?.costPerUnit == null
                    ? 'ต้องมีผลผลิตก่อน'
                    : '${_workNum.format(s!.costPerUnit)} บาท',
              ),
              _row(
                'งบประมาณ',
                c.budgetAmount == null
                    ? 'ไม่ได้กำหนด'
                    : '${_workMoney(c.budgetAmount)} บาท',
              ),
              _row('เก็บเกี่ยวเป้าหมาย', targetText),
              const Divider(height: 20),
              _row(
                'ความเคลื่อนไหว',
                'กิจกรรม ${b.activities.length} · ตรวจแปลง ${widget.inspectionCount} · งาน ${b.tasks.length} · การเงิน ${b.transactions.length}',
              ),
              const SizedBox(height: 8),
              Text(
                'ส่งออกข้อมูลของรอบนี้เป็น CSV (UTF-8 เปิดใน Excel ได้) เพื่อสำรองหรือส่งต่อ',
                style: const TextStyle(
                  fontSize: 11.4,
                  color: kMuted,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('ปิด'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _copyCsv,
          icon: _busy
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(_copied ? Icons.check : Icons.copy_rounded, size: 17),
          label: Text(_copied ? 'คัดลอกแล้ว' : 'คัดลอก CSV'),
        ),
      ],
    );
  }
}
