import 'package:flutter/material.dart';
import '../widgets/farmer_ui.dart';
import 'plots_screen.dart';
import 'cycles_screen.dart';
import 'activities_screen.dart';
import 'field_inspections_screen.dart';
import 'schedule_screen.dart';

class WorkScreen extends StatelessWidget {
  const WorkScreen({super.key});
  Widget build(BuildContext c) => DefaultTabController(
    length: 5,
    child: Column(
      children: [
        const FarmerTabBar(
          scrollable: true,
          tabs: [
            Tab(text: 'รอบผลิต'),
            Tab(text: 'กิจกรรม'),
            Tab(text: 'ตรวจแปลง'),
            Tab(text: 'ตารางงาน'),
            Tab(text: 'แปลงเกษตร'),
          ],
        ),
        Expanded(
          child: TabBarView(
            children: const [
              CyclesScreen(),
              ActivitiesScreen(),
              FieldInspectionsScreen(),
              ScheduleScreen(),
              PlotsScreen(),
            ],
          ),
        ),
      ],
    ),
  );
}
