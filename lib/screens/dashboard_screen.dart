import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/api_models.dart';
import '../services/api_session.dart';
import '../services/offline_queue.dart';
import '../utils/thai_date.dart';
import '../providers/active_cycle.dart';
import '../providers/completeness_provider.dart';
import '../widgets/farmer_ui.dart';
import '../widgets/attachment_thumbnail.dart';
import '../widgets/completeness_actions.dart';
import '../widgets/quick_form.dart';
import 'completeness_screen.dart';
import 'fuel_management_screen.dart' show showNewFuelDialog;
import 'schedule_screen.dart' show showNewDroneTaskDialog;
import 'field_inspections_screen.dart' show showNewFieldInspectionDialog;
import 'finance_screen.dart';
import 'activities_screen.dart';
import 'notification_screen.dart';
import 'settings_screen.dart';
import 'work_hub_screen.dart';

final _thousands = NumberFormat('#,##0.##', 'en');

String _clean(dynamic v) => v == null ? '' : v.toString().trim();

String _fmtNum(dynamic v) {
  if (v == null) return '0';
  final n = v is num ? v : num.tryParse(v.toString());
  if (n == null) return v.toString();
  return _thousands.format(n);
}

double _toDouble(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse(v?.toString() ?? '') ?? 0;
}

DateTime? _parseDate(dynamic v) {
  if (v == null) return null;
  final dt = DateTime.tryParse(v.toString());
  if (dt == null) return null;
  return DateTime(dt.year, dt.month, dt.day);
}

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

String _shortDate(DateTime d) =>
    '${DateFormat('d MMM', 'th').format(d)} ${d.year + 543}';

String _timeAgo(DateTime t) {
  final diff = DateTime.now().difference(t);
  if (diff.inMinutes < 1) return 'เมื่อสักครู่';
  if (diff.inHours < 1) return '${diff.inMinutes} นาทีที่แล้ว';
  if (diff.inHours < 24) return '${diff.inHours} ชม.ที่แล้ว';
  if (diff.inDays < 7) return '${diff.inDays} วันที่แล้ว';
  return _shortDate(t);
}

String _bucket(DateTime? due, DateTime today) {
  if (due == null) return 'later';
  final diff = due.difference(today).inDays;
  if (diff < 0) return 'overdue';
  if (diff == 0) return 'today';
  if (diff == 1) return 'tomorrow';
  return 'later';
}

class _HomeData {
  final Map<String, dynamic> d;
  final List<FarmerNotification> notifications;
  const _HomeData(this.d, this.notifications);
}

enum _FeedFilter { all, task, activity, inspection, finance, fuel }

const _feedLabels = <_FeedFilter, String>{
  _FeedFilter.all: 'ทั้งหมด',
  _FeedFilter.task: 'งาน',
  _FeedFilter.activity: 'กิจกรรม',
  _FeedFilter.inspection: 'ตรวจแปลง',
  _FeedFilter.finance: 'การเงิน',
  _FeedFilter.fuel: 'เชื้อเพลิง',
};

enum _SideKind { normal, income, expense, warn }

class _FeedEntry {
  final _FeedFilter type;
  final String title;
  final String meta;
  final String side;
  final _SideKind sideKind;
  final DateTime sortDate;
  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final String? imageParentType, imageParentId;
  final String? imageFallbackParentType, imageFallbackParentId;
  final String kindLabel;
  final Color kindBg;
  final Color kindFg;
  const _FeedEntry({
    required this.type,
    required this.title,
    required this.meta,
    required this.side,
    required this.sideKind,
    required this.sortDate,
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    this.imageParentType,
    this.imageParentId,
    this.imageFallbackParentType,
    this.imageFallbackParentId,
    this.kindLabel = 'รายการ',
    this.kindBg = kGreen25,
    this.kindFg = kGreen800,
  });
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardState();
}

class _DashboardState extends State<DashboardScreen> {
  late Future<_HomeData> future;
  _FeedFilter _feedFilter = _FeedFilter.all;
  int _bellToken = 0;

  @override
  void initState() {
    super.initState();
    future = _load();
  }

  Future<_HomeData> _load() async {
    final api = context.read<ApiSession>().api;
    final dash = await api.dashboard();
    var notes = const <FarmerNotification>[];
    try {
      notes = await api.notifications();
    } catch (_) {
      // ภาพรวมต้องแสดงได้แม้โหลดแจ้งเตือนไม่สำเร็จ
    }
    return _HomeData(dash, notes);
  }

  void _reloadData() {
    setState(() {
      future = _load();
      _bellToken++;
    });
  }

  Future<void> _refresh() async {
    _reloadData();
    _syncCompleteness();
    await future;
  }

  Future<void> _openCompleteness() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const CompletenessScreen()));
    if (mounted) _reloadData();
  }

  Future<void> _quickForm(Future<bool?> Function() open) async {
    final ok = await open();
    if (ok == true && mounted) {
      _reloadData();
      await maybeRead<CompletenessController>(context)?.load();
    }
  }

  Future<void> _syncCompleteness() async {
    await maybeRead<CompletenessController>(context)?.load();
  }

  Future<void> _openNotifications() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const NotificationScreen()));
    if (mounted) _reloadData();
  }

  void _openFinance() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: const FarmerAppBar(title: 'การเงิน'),
          body: const FinanceScreen(),
        ),
      ),
    );
  }

  Future<void> _openWork() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const Scaffold(body: WorkHubScreen())),
    );
    if (mounted) _reloadData();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_HomeData>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'โหลดภาพรวมไม่สำเร็จ\n${snapshot.error}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: kMuted, fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: _reloadData,
                    child: const Text('ลองใหม่'),
                  ),
                ],
              ),
            ),
          );
        }
        final data = snapshot.data!;
        final session = context.watch<ApiSession>();
        return SafeArea(
          bottom: false,
          child: Column(
            children: [
              _hero(context, session),
              Expanded(
                child: Transform.translate(
                  offset: const Offset(0, -30),
                  child: RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        _todoCard(context, data, session),
                        const SizedBox(height: 12),
                        CompletenessCard(
                          maxGaps: 3,
                          onViewAll: _openCompleteness,
                          onChanged: () async => _reloadData(),
                        ),
                        const SizedBox(height: 12),
                        _quickShortcuts(context),
                        const SizedBox(height: 12),
                        _kpiGrid(data.d),
                        const SizedBox(height: 12),
                        _financeCard(data.d),
                        const SizedBox(height: 12),
                        _feedCard(data.d),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------- hero
  Widget _hero(BuildContext context, ApiSession session) {
    final email = session.user?.email ?? '';
    final profileName = session.user?.firstName?.trim() ?? '';
    final emailName = email.contains('@') ? email.split('@').first : email;
    final displayName = profileName.isNotEmpty
        ? profileName
        : (emailName.isEmpty ? 'เกษตรกร' : emailName);
    final date = ThaiDate.format(DateTime.now(), includeWeekday: true);
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 12, 42),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0A7A4B), Color(0xFF17995F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  date,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xD9FFFFFF),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              NotificationBell(
                key: ValueKey('bell-$_bellToken'),
                iconColor: Colors.white,
              ),
              PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                tooltip: 'เมนูบัญชี',
                icon: const Icon(Icons.more_vert, color: Colors.white),
                onSelected: (value) {
                  if (value == 'sync') session.syncOfflineQueue();
                  if (value == 'settings') {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SettingsScreen()),
                    );
                  }
                  if (value == 'logout') session.logout();
                },
                itemBuilder: (_) => [
                  if (session.pendingQueueCount > 0)
                    const PopupMenuItem(
                      value: 'sync',
                      child: Text('ซิงค์รายการค้าง'),
                    ),
                  const PopupMenuItem(
                    value: 'settings',
                    child: Text('ตั้งค่า'),
                  ),
                  const PopupMenuItem(
                    value: 'logout',
                    child: Text('ออกจากระบบ'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 0),
          Text(
            'สวัสดี, คุณ$displayName',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 21.5,
              fontWeight: FontWeight.w800,
              height: 1.35,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'ภาพรวมฟาร์มและการแจ้งเตือนของคุณ',
            style: TextStyle(
              color: Color(0xF2FFFFFF),
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),
          _heroCycleChip(context),
        ],
      ),
    );
  }

  Widget _heroCycleChip(BuildContext context) {
    final ctl = context.watch<ActiveCycleController>();
    final active = ctl.active;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: active == null
            ? null
            : () async {
                final picked = await pickCycleId(
                  context,
                  cycles: ctl.cycles,
                  selectedId: active.id,
                );
                if (picked == null || picked.isEmpty) return;
                await ctl.select(picked);
                if (mounted) _reloadData();
              },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          ),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.agriculture_outlined,
                  size: 16,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'รอบปัจจุบัน · แตะเพื่อสลับรอบ',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.80),
                        fontSize: 10.4,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                    Text(
                      active == null
                          ? 'ยังไม่มีรอบการผลิต'
                          : '${active.name} · ${active.plotName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.2,
                        fontWeight: FontWeight.w800,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              if (active != null)
                const Icon(
                  Icons.expand_more_rounded,
                  color: Colors.white,
                  size: 20,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickShortcuts(BuildContext context) {
    Widget item(
      IconData icon,
      Color bg,
      Color fg,
      String label,
      Future<bool?> Function() open,
    ) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(15),
            onTap: () => _quickForm(open),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: kLine),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FarmerSquareIcon(
                    icon: icon,
                    bg: bg,
                    fg: fg,
                    size: 34,
                    iconSize: 18,
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 11.2,
                        fontWeight: FontWeight.w700,
                        color: kInk,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Row(
      children: [
        item(
          Icons.eco_outlined,
          kGreenSoft,
          kGreen800,
          'กิจกรรม',
          () => showNewActivityDialog(context),
        ),
        item(
          Icons.account_balance_wallet_outlined,
          kAmberSoft,
          kAmberInk,
          'การเงิน',
          () => showNewTransactionDialog(context),
        ),
        item(
          Icons.local_gas_station_outlined,
          kBlueSoft,
          kBlue,
          'เติมน้ำมัน',
          () => showNewFuelDialog(context),
        ),
        item(
          Icons.airplanemode_active_rounded,
          kBlueSoft,
          kBlue,
          'บินโดรน',
          () => showNewDroneTaskDialog(context),
        ),
        item(
          Icons.fact_check_outlined,
          kGreenSoft,
          kGreen800,
          'ตรวจแปลง',
          () => showNewFieldInspectionDialog(context),
        ),
      ],
    );
  }

  // -------------------------------------------------------------- to-do
  Widget _todoCard(BuildContext context, _HomeData data, ApiSession session) {
    final today = _today();
    final tasks =
        List<Map<String, dynamic>>.from(data.d['recentTasks'] ?? const [])
            .where(
              (t) => t['status'] != 'completed' && t['status'] != 'cancelled',
            )
            .toList()
          ..sort(
            (a, b) => (a['dueDate'] ?? '').toString().compareTo(
              (b['dueDate'] ?? '').toString(),
            ),
          );
    final counts = <String, int>{
      'overdue': 0,
      'today': 0,
      'tomorrow': 0,
      'later': 0,
    };
    for (final t in tasks) {
      final b = _bucket(_parseDate(t['dueDate']), today);
      counts[b] = (counts[b] ?? 0) + 1;
    }
    final unread = data.notifications.where((n) => !n.isRead).toList();
    final hasQueue = session.pendingQueueCount > 0;
    final children = <Widget>[];

    children.add(
      Row(
        children: [
          _secIcon(Icons.notifications_none_rounded),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ต้องทำ',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: kInk,
                    height: 1.3,
                    letterSpacing: -0.1,
                  ),
                ),
                SizedBox(height: 1),
                Text(
                  'งานค้างและการแจ้งเตือนของคุณ',
                  style: TextStyle(fontSize: 11.5, color: kMuted, height: 1.4),
                ),
              ],
            ),
          ),
          _pill(
            tasks.isEmpty ? 'ครบแล้ว' : '${tasks.length} งานค้าง',
            bg: kGreen50,
            fg: kGreen800,
          ),
        ],
      ),
    );

    if (tasks.isEmpty) {
      children.add(
        const Padding(
          padding: EdgeInsets.fromLTRB(2, 12, 2, 10),
          child: Row(
            children: [
              _SquareIcon(
                icon: Icons.check_rounded,
                bg: kGreenSoft,
                fg: kGreen800,
                size: 32,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ไม่มีงานค้างแล้ว',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: kInk,
                      ),
                    ),
                    SizedBox(height: 1),
                    Text(
                      'งานในตารางถูกบันทึกผลครบทุกอย่าง',
                      style: TextStyle(fontSize: 11, color: kMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _countChip(
                'เลยกำหนด',
                counts['overdue']!,
                bg: kRedSoft,
                fg: kRed,
                dot: const Color(0xFFD9534F),
              ),
              _countChip(
                'วันนี้',
                counts['today']!,
                bg: kAmberSoft,
                fg: kAmber,
                dot: const Color(0xFFD99A26),
              ),
              _countChip(
                'พรุ่งนี้',
                counts['tomorrow']!,
                bg: kGreenSoft,
                fg: kGreen800,
                dot: const Color(0xFF2E9C6B),
              ),
              if (counts['later']! > 0)
                _countChip(
                  'ล่วงหน้า',
                  counts['later']!,
                  bg: kGreen50,
                  fg: kGreen800,
                  dot: kSubtle,
                ),
            ],
          ),
        ),
      );
      for (var i = 0; i < tasks.length; i++) {
        if (i > 0) {
          children.add(const Divider(height: 1, color: kLineSoft));
        }
        children.add(_taskRow(tasks[i], today));
      }
    }

    if (unread.isNotEmpty || hasQueue) {
      children.add(
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Divider(height: 1),
        ),
      );
      children.add(
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(
            'การแจ้งเตือน',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: kSubtle,
              letterSpacing: 0.3,
            ),
          ),
        ),
      );
      var first = true;
      for (final n in unread.take(2)) {
        if (!first) children.add(const Divider(height: 1));
        first = false;
        children.add(_notificationRow(context, n));
      }
      if (hasQueue) {
        if (!first) children.add(const Divider(height: 1));
        children.add(_queueRow(context, session));
      }
    }

    children.add(
      const Padding(
        padding: EdgeInsets.only(top: 4),
        child: Divider(height: 1),
      ),
    );
    children.add(
      Center(
        child: TextButton(
          onPressed: _openNotifications,
          style: _linkStyle,
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('ดูการแจ้งเตือนทั้งหมด'),
              SizedBox(width: 2),
              Icon(Icons.chevron_right_rounded, size: 16),
            ],
          ),
        ),
      ),
    );

    return Card(
      margin: EdgeInsets.zero,
      elevation: 4,
      shadowColor: const Color(0x33093F25),
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: kLine),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }

  Widget _taskRow(Map<String, dynamic> t, DateTime today) {
    final due = _parseDate(t['dueDate']);
    final b = _bucket(due, today);
    final IconData icon;
    final Color bg;
    final Color fg;
    final Color pillBg;
    final Color pillFg;
    switch (b) {
      case 'overdue':
        icon = Icons.warning_amber_rounded;
        bg = kRedSoft;
        fg = const Color(0xFFC04646);
        pillBg = kRedSoft;
        pillFg = kRed;
      case 'today':
        icon = Icons.schedule_rounded;
        bg = kAmberSoft;
        fg = kAmberInk;
        pillBg = kAmberSoft;
        pillFg = kAmber;
      case 'tomorrow':
        icon = Icons.event_available_rounded;
        bg = kGreenSoft;
        fg = kGreen800;
        pillBg = kGreenSoft;
        pillFg = kGreen800;
      default:
        icon = Icons.event_note_rounded;
        bg = kGreenSoft;
        fg = kGreen800;
        pillBg = kGreenSoft;
        pillFg = kGreen800;
    }
    final String pill;
    if (b == 'overdue' && due != null) {
      pill = 'เลยกำหนด ${today.difference(due).inDays} วัน';
    } else if (b == 'today') {
      pill = 'วันนี้';
    } else if (b == 'tomorrow') {
      pill = 'พรุ่งนี้';
    } else {
      pill = due == null ? 'ไม่มีกำหนด' : _shortDate(due);
    }
    final drone = _clean(t['kind']) == 'drone';
    final plot = _clean(t['plotName']);
    final meta = drone
        ? [
            'บินโดรน ${_fmtNum(t['areaRai'])} ไร่ • ${_fmtNum(t['amount'])} บาท',
            if (due != null) 'กำหนด ${_shortDate(due)}',
          ].join(' · ')
        : [
            if (plot.isNotEmpty) plot,
            if (due != null) 'กำหนด ${_shortDate(due)}',
          ].join(' · ');
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _completeDashboardTask(t),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_clean(t['id']).isEmpty)
              _SquareIcon(
                icon: drone ? Icons.airplanemode_active_rounded : icon,
                bg: bg,
                fg: fg,
                size: 32,
              )
            else
              SizedBox(
                width: 32,
                height: 32,
                child: AttachmentThumbnail(
                  parentType: 'task',
                  parentId: _clean(t['id']),
                  size: 32,
                  previewTitle: _clean(t['name']),
                  placeholder: _SquareIcon(
                    icon: drone ? Icons.airplanemode_active_rounded : icon,
                    bg: bg,
                    fg: fg,
                    size: 32,
                  ),
                ),
              ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _clean(t['name']).isEmpty ? 'งาน' : _clean(t['name']),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: kInk,
                      height: 1.35,
                    ),
                  ),
                  if (meta.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: kMuted,
                          height: 1.45,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 2.5,
                ),
                decoration: BoxDecoration(
                  color: pillBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  pill,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: pillFg,
                    height: 1.4,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 2),
            Tooltip(
              message: 'ปิดงาน',
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => _completeDashboardTask(t),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(
                    Icons.check_circle_outline_rounded,
                    size: 21,
                    color: kGreen700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _notificationRow(BuildContext context, FarmerNotification n) {
    final isAnnounce = n.announcementType != null;
    final source = isAnnounce ? 'ประกาศจากผู้ดูแลระบบ' : 'แจ้งเตือนจากตารางงาน';
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: _openNotifications,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SquareIcon(
              icon: isAnnounce
                  ? Icons.campaign_outlined
                  : Icons.notifications_active_outlined,
              bg: kBlueSoft,
              fg: kBlue,
              size: 30,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    n.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: kInk,
                      height: 1.4,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      '$source · ยังไม่อ่าน · ${_timeAgo(n.createdAt)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: kMuted,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Container(
              width: 7,
              height: 7,
              margin: const EdgeInsets.only(top: 5),
              decoration: const BoxDecoration(
                color: Color(0xFFE5484D),
                shape: BoxShape.circle,
              ),
            ),
            TextButton(
              onPressed: _openNotifications,
              style: TextButton.styleFrom(
                foregroundColor: kGreen700,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('อ่าน'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _queueRow(BuildContext context, ApiSession session) {
    final pending = session.pendingQueueCount;
    final blocked = session.blockedQueueCount;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SquareIcon(
            icon: Icons.cloud_sync_outlined,
            bg: kAmberSoft,
            fg: kAmberInk,
            size: 30,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ข้อมูลรอซิงค์ $pending รายการ',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: kInk,
                    height: 1.4,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Text(
                    blocked > 0
                        ? 'มีรายการซิงค์ติดปัญหา $blocked รายการ · ต้องแก้ไขแล้วลองใหม่'
                        : 'บันทึกตอนออฟไลน์ · จะส่งเมื่อออนไลน์',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: kMuted,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () async {
              await session.syncOfflineQueue();
              if (mounted) _reloadData();
            },
            style: TextButton.styleFrom(
              foregroundColor: kGreen700,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const Text('ซิงค์ตอนนี้'),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- KPI
  Widget _kpiGrid(Map<String, dynamic> d) => Row(
    children: [
      Expanded(
        child: _kpiTile(
          icon: Icons.map_outlined,
          label: 'แปลงเกษตร',
          value: _fmtNum(d['plots']),
          unit: 'แปลง',
          note: 'ทั้งหมดในบัญชี',
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: _kpiTile(
          icon: Icons.crop_square_rounded,
          label: 'พื้นที่รวม',
          value: _fmtNum(d['totalArea']),
          unit: 'ไร่',
          note: 'รวมทุกแปลง',
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: _kpiTile(
          icon: Icons.autorenew_rounded,
          label: 'รอบที่ทำอยู่',
          value: _fmtNum(d['activeCycles']),
          unit: 'รอบ',
          note: 'กำลังดำเนินการ',
        ),
      ),
    ],
  );

  Widget _kpiTile({
    required IconData icon,
    required String label,
    required String value,
    required String unit,
    required String note,
    Color valueColor = kInk,
  }) => Container(
    padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: kLine),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 14, color: kGreen700),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: kMuted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                    letterSpacing: -0.4,
                    color: valueColor,
                  ),
                ),
                TextSpan(
                  text: ' $unit',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: kMuted,
                  ),
                ),
              ],
            ),
            maxLines: 1,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          note,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 10.5, color: kSubtle, height: 1.35),
        ),
      ],
    ),
  );

  // ------------------------------------------------------------ finance
  Widget _financeCard(Map<String, dynamic> d) {
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, 1);
    final period =
        '${from.day}–${now.day} ${DateFormat('MMM', 'th').format(now)} ${now.year + 543}';
    final cats = List<Map<String, dynamic>>.from(
      d['expenseByCategory'] ?? const [],
    );
    final total = cats.fold<double>(0, (s, e) => s + _toDouble(e['amount']));
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _secIcon(Icons.account_balance_wallet_outlined),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'การเงินเดือนนี้',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: kInk,
                        height: 1.3,
                        letterSpacing: -0.1,
                      ),
                    ),
                    SizedBox(height: 1),
                    Text(
                      'สรุปรายรับและรายจ่ายของฟาร์ม',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: kMuted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              _pill(period, bg: kGreen25, fg: kMuted),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _finTile(
                  income: true,
                  amount: _fmtNum(d['income']),
                  sub: 'ทั้งหมดในช่วงนี้',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _finTile(
                  income: false,
                  amount: _fmtNum(d['expense']),
                  sub: 'รวมน้ำมันเชื้อเพลิง ${_fmtNum(d['fuelSpend'])} บาท',
                ),
              ),
            ],
          ),
          if (cats.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 14, 2, 2),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'รายจ่ายตามหมวด',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: kInk,
                      ),
                    ),
                  ),
                  Text(
                    'สัดส่วนของรายจ่ายทั้งหมด',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: kSubtle,
                    ),
                  ),
                ],
              ),
            ),
            for (final e in cats) _barRow(e, total),
          ],
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Divider(height: 1),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _openFinance,
              style: _linkStyle.copyWith(
                padding: const WidgetStatePropertyAll(EdgeInsets.zero),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('ดูรายละเอียดการเงิน'),
                  SizedBox(width: 2),
                  Icon(Icons.chevron_right_rounded, size: 16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _finTile({
    required bool income,
    required String amount,
    required String sub,
  }) {
    final labelColor = income
        ? const Color(0xFF156640)
        : const Color(0xFFA83E3E);
    final amountColor = income ? const Color(0xFF0F7C51) : kRed;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 9),
      decoration: BoxDecoration(
        color: income ? const Color(0xFFEAF6EE) : const Color(0xFFFDEFEF),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                income
                    ? Icons.arrow_downward_rounded
                    : Icons.arrow_upward_rounded,
                size: 13,
                color: labelColor,
              ),
              const SizedBox(width: 5),
              Text(
                income ? 'รายรับ' : 'รายจ่าย',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: labelColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 1),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: amount,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                      color: amountColor,
                    ),
                  ),
                  const TextSpan(
                    text: ' บาท',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: kMuted,
                    ),
                  ),
                ],
              ),
              maxLines: 1,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                color: kMuted,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _barRow(Map<String, dynamic> e, double total) {
    final label = _clean(e['category']).isEmpty
        ? 'อื่น ๆ'
        : _clean(e['category']);
    final amt = _toDouble(e['amount']);
    final pct = total > 0 ? amt / total : 0.0;
    final pctText = (pct * 100).round();
    final barValue = pct > 1 ? 1.0 : pct;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF2F4338),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${_fmtNum(e['amount'])} บาท · $pctText%',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: kMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: barValue,
              minHeight: 6,
              backgroundColor: kLineSoft,
              valueColor: const AlwaysStoppedAnimation<Color>(kBarGreen),
            ),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- feed
  Widget _feedCard(Map<String, dynamic> d) {
    final entries = _buildFeed(d);
    final filtered = _feedFilter == _FeedFilter.all
        ? entries
        : entries.where((e) => e.type == _feedFilter).toList();
    final children = <Widget>[
      Row(
        children: [
          _secIcon(Icons.eco_outlined),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ความเคลื่อนไหวล่าสุด',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: kInk,
                    height: 1.3,
                    letterSpacing: -0.1,
                  ),
                ),
                SizedBox(height: 1),
                Text(
                  'งาน กิจกรรม ตรวจแปลง การเงิน และเชื้อเพลิง',
                  style: TextStyle(fontSize: 11.5, color: kMuted, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final f in _FeedFilter.values)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _filterChip(f),
              ),
          ],
        ),
      ),
      const SizedBox(height: 2),
      if (filtered.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 18),
          child: Center(
            child: Text(
              'ไม่มีความเคลื่อนไหวในหมวดนี้',
              style: TextStyle(fontSize: 12.5, color: kMuted),
            ),
          ),
        )
      else
        for (var i = 0; i < filtered.length; i++) ...[
          if (i > 0) const Divider(height: 1),
          _feedRow(filtered[i]),
        ],
      const Divider(height: 1),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: _openWork,
          style: _linkStyle.copyWith(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('ดูกิจกรรมทั้งหมด'),
              SizedBox(width: 2),
              Icon(Icons.chevron_right_rounded, size: 16),
            ],
          ),
        ),
      ),
    ];
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  List<_FeedEntry> _buildFeed(Map<String, dynamic> d) {
    final now = DateTime.now();
    final entries = <_FeedEntry>[];
    for (final t in List<Map<String, dynamic>>.from(
      d['recentTasks'] ?? const [],
    )) {
      final due = _parseDate(t['dueDate']);
      final created = _parseDate(t['createdAt']);
      final status = _clean(t['status']);
      final done = status == 'completed';
      final overdue = !done && due != null && due.isBefore(_today());
      final plot = _clean(t['plotName']);
      final desc = _clean(t['description']);
      final parts = <String>[
        done ? 'เสร็จแล้ว' : 'งานค้าง',
        if (plot.isNotEmpty) plot,
        if (desc.isNotEmpty) desc,
      ];
      entries.add(
        _FeedEntry(
          type: _FeedFilter.task,
          title: _clean(t['name']).isEmpty ? 'งาน' : _clean(t['name']),
          meta: parts.join(' · '),
          side: done
              ? 'เสร็จแล้ว'
              : (overdue ? 'เลยกำหนด' : (due != null ? _shortDate(due) : '')),
          sideKind: overdue ? _SideKind.warn : _SideKind.normal,
          sortDate: due ?? created ?? now,
          icon: Icons.checklist_rounded,
          iconBg: kAmberSoft,
          iconFg: kAmberInk,
          imageParentType: 'task',
          imageParentId: _clean(t['id']),
          kindLabel: 'งาน',
          kindBg: kAmberSoft,
          kindFg: kAmberInk,
        ),
      );
    }
    for (final a in List<Map<String, dynamic>>.from(
      d['recentActivities'] ?? const [],
    )) {
      final date = _parseDate(a['date']);
      final created = _parseDate(a['createdAt']);
      final type = _clean(a['type']);
      final desc = _clean(a['description']);
      final plot = _clean(a['plotName']);
      final fromTask = _clean(a['taskId']).isNotEmpty;
      final parts = <String>[
        if (type.isNotEmpty) type,
        if (plot.isNotEmpty) plot,
        if (type.isEmpty && plot.isEmpty) 'บันทึกกิจกรรม',
      ];
      entries.add(
        _FeedEntry(
          type: _FeedFilter.activity,
          title: desc.isNotEmpty ? desc : (type.isNotEmpty ? type : 'กิจกรรม'),
          meta: parts.join(' · '),
          side: date == null ? '' : _shortDate(date),
          sideKind: _SideKind.normal,
          sortDate: date ?? created ?? now,
          icon: Icons.eco_outlined,
          iconBg: kGreenSoft,
          iconFg: kGreen800,
          imageParentType: 'activity',
          imageParentId: _clean(a['id']),
          imageFallbackParentType: fromTask ? 'task' : null,
          imageFallbackParentId: _clean(a['taskId']),
          kindLabel: fromTask ? 'กิจกรรม · จากงาน' : 'กิจกรรม',
          kindBg: kGreenSoft,
          kindFg: kGreen800,
        ),
      );
    }
    for (final i in List<Map<String, dynamic>>.from(
      d['recentInspections'] ?? const [],
    )) {
      final date = _parseDate(i['inspectionDate']);
      final created = _parseDate(i['createdAt']);
      final status = _clean(i['overallStatus']);
      final statusTh = status == 'good' ? 'สภาพปกติ' : status;
      final plot = _clean(i['plotName']);
      final cycle = _clean(i['cycleName']);
      final notes = _clean(i['notes']);
      final parts = <String>[
        if (statusTh.isNotEmpty) statusTh,
        if (plot.isNotEmpty) plot,
        if (cycle.isNotEmpty) cycle,
        if (notes.isNotEmpty) notes,
      ];
      entries.add(
        _FeedEntry(
          type: _FeedFilter.inspection,
          title: 'ตรวจแปลง',
          meta: parts.isEmpty ? 'บันทึกการตรวจแปลง' : parts.join(' · '),
          side: date == null ? '' : _shortDate(date),
          sideKind: _SideKind.normal,
          sortDate: date ?? created ?? now,
          icon: Icons.visibility_outlined,
          iconBg: kBlueSoft,
          iconFg: kBlue,
          kindLabel: 'ตรวจแปลง',
          kindBg: kBlueSoft,
          kindFg: kBlue,
        ),
      );
    }
    for (final x in List<Map<String, dynamic>>.from(
      d['recentTransactions'] ?? const [],
    )) {
      final date = _parseDate(x['date']);
      final created = _parseDate(x['createdAt']);
      final income = _clean(x['type']) == 'income';
      final item = _clean(x['item']);
      final cat = _clean(x['category']);
      final plot = _clean(x['plotName']);
      final sourceTaskId = _clean(x['sourceTaskId']);
      final parts = <String>[
        income ? 'รายรับ' : 'รายจ่าย',
        if (cat.isNotEmpty) cat,
        if (plot.isNotEmpty) plot,
      ];
      entries.add(
        _FeedEntry(
          type: _FeedFilter.finance,
          title: item.isNotEmpty
              ? item
              : (cat.isNotEmpty ? cat : (income ? 'รายรับ' : 'รายจ่าย')),
          meta: parts.join(' · '),
          side: '${income ? '+' : '−'}${_fmtNum(x['amount'])}',
          sideKind: income ? _SideKind.income : _SideKind.expense,
          imageParentType: 'transaction',
          imageParentId: _clean(x['id']),
          imageFallbackParentType: sourceTaskId.isNotEmpty ? 'task' : null,
          imageFallbackParentId: sourceTaskId,
          kindLabel: income ? 'รายรับ' : 'รายจ่าย',
          kindBg: income ? kGreenSoft : kRedSoft,
          kindFg: income ? const Color(0xFF0F7C51) : kRed,
          sortDate: date ?? created ?? now,
          icon: Icons.account_balance_wallet_outlined,
          iconBg: const Color(0xFFE4F4F1),
          iconFg: const Color(0xFF0F7C6B),
        ),
      );
    }
    for (final f in List<Map<String, dynamic>>.from(
      d['recentFuelRecords'] ?? const [],
    )) {
      final date = _parseDate(f['date']);
      final vehicle = _clean(f['vehicleName']);
      final fuelType = _clean(f['fuelType']);
      final details = _clean(f['details']);
      final parts = <String>[
        if (vehicle.isNotEmpty) vehicle,
        if (details.isNotEmpty) details,
      ];
      entries.add(
        _FeedEntry(
          type: _FeedFilter.fuel,
          title: 'เติมน้ำมัน${fuelType.isEmpty ? '' : fuelType}',
          meta: parts.isEmpty ? 'บันทึกเชื้อเพลิง' : parts.join(' · '),
          side: '−${_fmtNum(f['amount'])}',
          sideKind: _SideKind.expense,
          sortDate: date ?? now,
          icon: Icons.local_gas_station_outlined,
          iconBg: const Color(0xFFFBEFE3),
          iconFg: const Color(0xFFA05A1E),
          kindLabel: 'เติมน้ำมัน',
          kindBg: const Color(0xFFFBEFE3),
          kindFg: const Color(0xFFA05A1E),
        ),
      );
    }
    entries.sort((a, b) => b.sortDate.compareTo(a.sortDate));
    return entries;
  }

  Widget _feedRow(_FeedEntry e) {
    final sideColor = switch (e.sideKind) {
      _SideKind.income => const Color(0xFF0F7C51),
      _SideKind.expense => kRed,
      _SideKind.warn => const Color(0xFFB5811F),
      _SideKind.normal => kSubtle,
    };
    final sideWeight = e.sideKind == _SideKind.normal
        ? FontWeight.w600
        : FontWeight.w800;
    final sideSize = e.sideKind == _SideKind.normal ? 11.0 : 12.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child:
                (e.imageParentType != null &&
                    (e.imageParentId ?? '').isNotEmpty)
                ? AttachmentThumbnail(
                    parentType: e.imageParentType!,
                    parentId: e.imageParentId!,
                    size: 32,
                    fallbackParentType: e.imageFallbackParentType,
                    fallbackParentId: e.imageFallbackParentId,
                    previewTitle: e.title,
                    placeholder: _SquareIcon(
                      icon: e.icon,
                      bg: e.iconBg,
                      fg: e.iconFg,
                      size: 32,
                    ),
                  )
                : _SquareIcon(
                    icon: e.icon,
                    bg: e.iconBg,
                    fg: e.iconFg,
                    size: 32,
                  ),
          ),
          const SizedBox(width: 10),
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
                        color: e.kindBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        e.kindLabel,
                        style: TextStyle(
                          fontSize: 9.2,
                          fontWeight: FontWeight.w800,
                          color: e.kindFg,
                          height: 1.25,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        e.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.2,
                          fontWeight: FontWeight.w600,
                          color: kInk,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Text(
                    e.meta,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: kMuted,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (e.side.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 10, top: 2),
              child: Text(
                e.side,
                style: TextStyle(
                  fontSize: sideSize,
                  fontWeight: sideWeight,
                  color: sideColor,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _filterChip(_FeedFilter f) {
    final selected = _feedFilter == f;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () => setState(() => _feedFilter = f),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? kGreen800 : Colors.white,
          border: Border.all(color: selected ? kGreen800 : kLine),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          _feedLabels[f] ?? '',
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected ? Colors.white : const Color(0xFF4E6358),
            height: 1.5,
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ shared
  ButtonStyle get _linkStyle => TextButton.styleFrom(
    foregroundColor: kGreen700,
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    minimumSize: Size.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
  );

  Widget _card({required Widget child}) => Card(
    margin: EdgeInsets.zero,
    elevation: 0,
    color: Colors.white,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: kLine),
    ),
    child: Padding(padding: const EdgeInsets.all(14), child: child),
  );

  Widget _secIcon(IconData icon) => Container(
    width: 34,
    height: 34,
    decoration: BoxDecoration(
      color: kGreen50,
      borderRadius: BorderRadius.circular(11),
    ),
    child: Icon(icon, size: 19, color: kGreen800),
  );

  Widget _pill(String text, {required Color bg, required Color fg}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: fg,
            height: 1.2,
          ),
        ),
      );

  Widget _countChip(
    String label,
    int count, {
    required Color bg,
    required Color fg,
    required Color dot,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          '$label $count',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: fg,
            height: 1.5,
          ),
        ),
      ],
    ),
  );

  // -------------------------------------------------------- task dialog
  Future<void> _completeDashboardTask(Map<String, dynamic> item) async {
    final id = item['id']?.toString();
    if (id == null || id.isEmpty) return;
    final result = await _completionDialog(item);
    if (result == null || !mounted) return;
    final note = result['note'] as String;
    final files = result['files'] as List<XFile>;
    try {
      final previousStatus = _clean(item['status']).isEmpty
          ? 'pending'
          : _clean(item['status']);
      final payload = <String, dynamic>{'status': 'completed'};
      if (note.trim().isNotEmpty) payload['description'] = note.trim();
      final api = context.read<ApiSession>().api;
      await api.updateTask(id, payload);
      var uploadMessage = '';
      if (files.isNotEmpty) {
        try {
          await context.read<ApiSession>().api.uploadAttachments(
            parentType: 'task',
            parentId: id,
            files: files,
          );
          uploadMessage = ' เพิ่มรูปแล้ว ${files.length} รูป';
        } catch (e) {
          uploadMessage = e is OfflineQueuedException
              ? ' รูปถูกเก็บเข้าคิวแล้ว จะซิงค์เมื่อออนไลน์'
              : ' แต่เพิ่มรูปไม่สำเร็จ';
        }
      }
      if (!mounted) return;
      _reloadData();
      final drone = _clean(item['kind']) == 'drone';
      final msg = drone
          ? 'ปิดงานแล้ว • เพิ่มรายรับ ${_fmtNum(item['amount'])} บาท$uploadMessage'
          : 'ปิดงานแล้ว • บันทึกกิจกรรมอัตโนมัติแล้ว$uploadMessage';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          duration: const Duration(seconds: 6),
          action: previousStatus == 'completed'
              ? null
              : SnackBarAction(
                  label: 'เลิกทำ',
                  onPressed: () async {
                    try {
                      if (!mounted) return;
                      await api.updateTask(id, {'status': previousStatus});
                      if (!mounted) return;
                      _reloadData();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('เลิกทำแล้ว')),
                      );
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('เลิกทำไม่สำเร็จ: $e')),
                        );
                      }
                    }
                  },
                ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('บันทึกไม่สำเร็จ: $e')));
      }
    }
  }

  Future<Map<String, dynamic>?> _completionDialog(
    Map<String, dynamic> item,
  ) async {
    final noteController = TextEditingController();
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
                Text(
                  '${item['name'] ?? 'งาน'}\nกรุณาระบุสิ่งที่ทำและแนบรูปประกอบได้',
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: noteController,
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
                          try {
                            final file = await ImagePicker().pickImage(
                              source: ImageSource.camera,
                              imageQuality: 80,
                              maxWidth: 1600,
                            );
                            if (file != null) {
                              setDialogState(() => selected.add(file));
                            }
                          } catch (e) {
                            if (mounted) {
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                SnackBar(
                                  content: Text('ถ่ายรูปไม่สำเร็จ: $e'),
                                ),
                              );
                            }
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
                'note': noteController.text,
                'files': List<XFile>.from(selected),
              }),
              child: const Text('บันทึก'),
            ),
          ],
        ),
      ),
    );
    noteController.dispose();
    return result;
  }
}

class _SquareIcon extends StatelessWidget {
  final IconData icon;
  final Color bg;
  final Color fg;
  final double size;
  const _SquareIcon({
    required this.icon,
    required this.bg,
    required this.fg,
    this.size = 32,
  });
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Icon(icon, size: 17, color: fg),
  );
}
