import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/api_session.dart';
import '../providers/category_provider.dart';
import '../widgets/farmer_ui.dart';
import 'dashboard_screen.dart';
import 'work_screen.dart';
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
  int get pageIndex => index > 2 ? index - 1 : index;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<CategoryProvider>().load();
    });
  }

  Future<void> _openAdd() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'เพิ่มข้อมูล',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: kInk,
                  ),
                ),
              ),
            ),
            ListTile(
              leading: const FarmerSquareIcon(
                icon: Icons.account_balance_wallet_outlined,
              ),
              title: const Text('เพิ่มรายการการเงิน'),
              onTap: () => Navigator.pop(context, 'finance'),
            ),
            ListTile(
              leading: const FarmerSquareIcon(
                icon: Icons.local_gas_station_outlined,
              ),
              title: const Text('เติมเชื้อเพลิง'),
              onTap: () => Navigator.pop(context, 'fuel'),
            ),
            ListTile(
              leading: const FarmerSquareIcon(icon: Icons.eco_outlined),
              title: const Text('เพิ่มกิจกรรม'),
              onTap: () => Navigator.pop(context, 'activity'),
            ),
            ListTile(
              leading: const FarmerSquareIcon(icon: Icons.event_note_outlined),
              title: const Text('เพิ่มตารางงาน'),
              onTap: () => Navigator.pop(context, 'task'),
            ),
            ListTile(
              leading: const FarmerSquareIcon(icon: Icons.fact_check_outlined),
              title: const Text('เพิ่มการตรวจแปลง'),
              onTap: () => Navigator.pop(context, 'inspection'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'finance') await showNewTransactionDialog(context);
    if (choice == 'fuel') await showNewFuelDialog(context);
    if (choice == 'activity') await showNewActivityDialog(context);
    if (choice == 'task') await showNewTaskDialog(context);
    if (choice == 'inspection') await showNewFieldInspectionDialog(context);
  }

  final pages = const [
    DashboardScreen(),
    WorkScreen(),
    FinanceScreen(),
    FuelManagementScreen(),
  ];
  final titles = const ['หน้าแรก', 'งาน', 'การเงิน', 'จัดการเชื้อเพลิง'];
  final subtitles = const [
    '',
    'รอบผลิต กิจกรรม ตรวจแปลง ตารางงาน และแปลงเกษตร',
    'รายการเคลื่อนไหวและสรุปการเงินของฟาร์ม',
    'บันทึกเชื้อเพลิง ยานพาหนะ และสรุปค่าใช้จ่าย',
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
          if (pageIndex != 0)
            _tabHero(c, session, titles[pageIndex], subtitles[pageIndex]),
          if (pageIndex != 0 && session.pendingQueueCount > 0)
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
            child: IndexedStack(index: pageIndex, children: pages),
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
            label: 'หน้าแรก',
          ),
          NavigationDestination(
            icon: Icon(Icons.agriculture_outlined),
            selectedIcon: Icon(Icons.agriculture),
            label: 'งาน',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline),
            selectedIcon: Icon(Icons.add_circle),
            label: 'เพิ่มข้อมูล',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet),
            label: 'การเงิน',
          ),
          NavigationDestination(
            icon: Icon(Icons.local_gas_station_outlined),
            selectedIcon: Icon(Icons.local_gas_station),
            label: 'เชื้อเพลิง',
          ),
        ],
      ),
    );
  }
}
