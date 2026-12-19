import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/api_session.dart';
import '../providers/category_provider.dart';
import '../providers/active_cycle.dart';
import '../providers/completeness_provider.dart';
import '../widgets/farmer_ui.dart';
import '../widgets/quick_form.dart';
import 'dashboard_screen.dart';
import 'work_hub_screen.dart';
import 'farm_screen.dart';
import 'finance_screen.dart';
import 'fuel_management_screen.dart';
import 'activities_screen.dart';
import 'schedule_screen.dart';
import 'settings_screen.dart';
import 'field_inspections_screen.dart';
import 'notification_screen.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int index = 0;
  int _refreshEpoch = 0;
  int get pageIndex => index >= 3 ? index - 1 : (index == 2 ? 1 : index);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<CategoryProvider>().load();
      maybeRead<ActiveCycleController>(context)?.load();
      maybeRead<CompletenessController>(context)?.load();
    });
  }

  Future<void> _openAdd() async {
    final active = maybeRead<ActiveCycleController>(context)?.active;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'บันทึกด่วน',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: kInk,
                        height: 1.3,
                      ),
                    ),
                  ),
                  if (active != null)
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: kGreen50,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.agriculture_outlined,
                              size: 13,
                              color: kGreen800,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                active.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.3,
                                  fontWeight: FontWeight.w700,
                                  color: kGreen800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              const Text(
                'เลือกรายการที่ต้องการบันทึก — ฟอร์มตั้งรอบและวันที่ให้ก่อนแล้ว',
                style: TextStyle(fontSize: 12, color: kMuted, height: 1.4),
              ),
              const SizedBox(height: 14),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.5,
                children: [
                  _QuickCaptureCard(
                    icon: Icons.eco_outlined,
                    bg: kGreenSoft,
                    fg: kGreen800,
                    title: 'กิจกรรม',
                    subtitle: 'ใส่ปุ๋ย · ฉีดยา · เก็บเกี่ยว',
                    onTap: () => Navigator.pop(sheetContext, 'activity'),
                  ),
                  _QuickCaptureCard(
                    icon: Icons.account_balance_wallet_outlined,
                    bg: kAmberSoft,
                    fg: kAmberInk,
                    title: 'รายรับ–รายจ่าย',
                    subtitle: 'บันทึกการเงิน',
                    onTap: () => Navigator.pop(sheetContext, 'finance'),
                  ),
                  _QuickCaptureCard(
                    icon: Icons.local_gas_station_outlined,
                    bg: kBlueSoft,
                    fg: kBlue,
                    title: 'เติมน้ำมัน',
                    subtitle: 'จำนวนเงิน · เลขไมล์',
                    onTap: () => Navigator.pop(sheetContext, 'fuel'),
                  ),
                  _QuickCaptureCard(
                    icon: Icons.fact_check_outlined,
                    bg: kGreenSoft,
                    fg: kGreen800,
                    title: 'ตรวจแปลง',
                    subtitle: 'เช็กลิสต์ 4 ข้อ',
                    onTap: () => Navigator.pop(sheetContext, 'inspection'),
                  ),
                  _QuickCaptureCard(
                    icon: Icons.airplanemode_active_rounded,
                    bg: kBlueSoft,
                    fg: kBlue,
                    title: 'บินโดรน',
                    subtitle: 'ชื่อ · ไร่ · เงิน',
                    onTap: () => Navigator.pop(sheetContext, 'drone'),
                  ),
                  _QuickCaptureCard(
                    icon: Icons.event_note_outlined,
                    bg: kGreenSoft,
                    fg: kGreen800,
                    title: 'งาน / นัดหมาย',
                    subtitle: 'วางแผน · กำหนดส่ง',
                    onTap: () => Navigator.pop(sheetContext, 'task'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    var saved = false;
    if (choice == 'finance') {
      saved = await showNewTransactionDialog(context) == true;
    }
    if (choice == 'fuel') saved = await showNewFuelDialog(context) == true;
    if (choice == 'activity')
      saved = await showNewActivityDialog(context) == true;
    if (choice == 'task') saved = await showNewTaskDialog(context) == true;
    if (choice == 'drone')
      saved = await showNewTaskDialog(context, drone: true) == true;
    if (choice == 'inspection') {
      saved = await showNewFieldInspectionDialog(context) == true;
    }
    if (saved && mounted) {
      await maybeRead<CompletenessController>(context)?.load();
      if (mounted) setState(() => _refreshEpoch++);
    }
  }

  final pages = const [
    DashboardScreen(),
    WorkHubScreen(),
    FinanceScreen(),
    FarmScreen(),
  ];
  final titles = const ['วันนี้', 'งาน', 'การเงิน', 'ฟาร์ม'];
  final subtitles = const [
    '',
    '',
    'รายรับ–รายจ่าย รายการ และเชื้อเพลิง',
    'ข้อมูลพื้นฐานและศูนย์ความครบถ้วน',
  ];

  Widget _tabHero(
    BuildContext c,
    ApiSession session,
    String title,
    String subtitle,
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
        padding: const EdgeInsets.fromLTRB(18, 8, 6, 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xD9FFFFFF),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            NotificationBell(
              key: ValueKey('tab-bell-$pageIndex'),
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
      ),
    ),
  );

  Widget build(BuildContext c) {
    final session = c.watch<ApiSession>();
    return Scaffold(
      body: Column(
        children: [
          if (pageIndex >= 2)
            _tabHero(c, session, titles[pageIndex], subtitles[pageIndex]),
          if (pageIndex >= 2 && session.pendingQueueCount > 0)
            MaterialBanner(
              backgroundColor: kAmberSoft,
              leading: const Icon(Icons.cloud_off, color: kAmberInk),
              content: Text(
                session.blockedQueueCount > 0
                    ? 'มีรายการซิงค์ติดปัญหา ${session.blockedQueueCount} รายการ (ต้องแก้ไขแล้วลองใหม่)'
                    : 'มีรายการรอซิงค์ ${session.pendingQueueCount} รายการ',
                style: const TextStyle(fontSize: 12.5, color: kAmber),
              ),
              actions: [
                TextButton(
                  onPressed: session.syncOfflineQueue,
                  child: const Text('ซิงค์ตอนนี้'),
                ),
              ],
            ),
          Expanded(
            child: IndexedStack(
              index: pageIndex,
              children: [
                for (final p in pages)
                  KeyedSubtree(
                    key: ValueKey('${p.runtimeType}-$_refreshEpoch'),
                    child: p,
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) {
          if (i == 2) {
            _openAdd();
          } else {
            setState(() => index = i);
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'วันนี้',
          ),
          NavigationDestination(
            icon: Icon(Icons.agriculture_outlined),
            selectedIcon: Icon(Icons.agriculture),
            label: 'งาน',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline),
            selectedIcon: Icon(Icons.add_circle),
            label: 'บันทึก',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet),
            label: 'การเงิน',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: 'ฟาร์ม',
          ),
        ],
      ),
    );
  }
}

class _QuickCaptureCard extends StatelessWidget {
  const _QuickCaptureCard({
    required this.icon,
    required this.bg,
    required this.fg,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color bg, fg;
  final String title, subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    elevation: 0,
    color: Colors.white,
    surfaceTintColor: Colors.transparent,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: kLine),
    ),
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FarmerSquareIcon(
              icon: icon,
              bg: bg,
              fg: fg,
              size: 34,
              iconSize: 18,
            ),
            const Spacer(),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: kInk,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.8,
                fontWeight: FontWeight.w500,
                color: kMuted,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
