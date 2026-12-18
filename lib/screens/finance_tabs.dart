import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/api_models.dart';
import '../providers/completeness_provider.dart';
import '../services/api_session.dart';
import '../utils/thai_date.dart';
import '../widgets/farmer_ui.dart';
import '../widgets/quick_form.dart';
import 'finance_screen.dart' show showNewTransactionDialog;
import 'fuel_management_screen.dart'
    show FuelFormDialog, VehiclesListTab, showNewFuelDialog;

final _p2Num = NumberFormat('#,##0.##', 'en');
String _p2Money(num? value) => _p2Num.format(value ?? 0);
double _p2Double(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
String _p2RangeFrom(String period) {
  final now = DateTime.now();
  return switch (period) {
    'month' => '${now.year}-${now.month.toString().padLeft(2, '0')}-01',
    'year' => '${now.year}-01-01',
    _ => '2000-01-01',
  };
}

String _p2RangeTo(String period) {
  final now = DateTime.now();
  return switch (period) {
    'month' =>
      '${now.year}-${now.month.toString().padLeft(2, '0')}-${DateTime(now.year, now.month + 1, 0).day}',
    'year' => '${now.year}-12-31',
    _ =>
      '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
  };
}

String _p2PeriodLabel(String period) {
  final now = DateTime.now();
  if (period == 'month') {
    final parts = ThaiDate.format(DateTime(now.year, now.month, 1)).split(' ');
    return parts.skip(1).join(' ');
  }
  if (period == 'year') return 'ปี ${now.year + 543}';
  return 'ทั้งหมด';
}

class _OverviewBundle {
  final Map<String, dynamic> report;
  final List<FarmerTransaction> transactions;
  final List<ProductionCycle> cycles;
  const _OverviewBundle(this.report, this.transactions, this.cycles);
}

class FinanceOverviewTab extends StatefulWidget {
  const FinanceOverviewTab({super.key});
  @override
  State<FinanceOverviewTab> createState() => _FinanceOverviewTabState();
}

class _FinanceOverviewTabState extends State<FinanceOverviewTab> {
  String period = 'month';
  late Future<_OverviewBundle> future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final api = context.read<ApiSession>().api;
    future =
        Future.wait<dynamic>([
          api.report(
            'finance',
            query: {'from': _p2RangeFrom(period), 'to': _p2RangeTo(period)},
          ),
          api.transactions(),
          api.cycles(),
        ]).then(
          (v) => _OverviewBundle(
            v[0] as Map<String, dynamic>,
            v[1] as List<FarmerTransaction>,
            v[2] as List<ProductionCycle>,
          ),
        );
  }

  void _reload() => setState(_load);

  Future<void> _assignCycle(
    FarmerTransaction tx,
    List<ProductionCycle> cycles,
  ) async {
    final picked = await pickCycleId(
      context,
      cycles: cycles,
      selectedId: tx.cycleId,
      title: 'เลือกรอบให้รายการนี้',
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    try {
      await context.read<ApiSession>().api.updateTransaction(tx.id, {
        'cycleId': picked,
      });
      if (!mounted) return;
      _reload();
      await maybeRead<CompletenessController>(context)?.load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('จัดเข้ารอบไม่สำเร็จ: $e')));
      }
    }
  }

  Widget _periodChips() => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final entry in const {
        'month': 'เดือนนี้',
        'year': 'ปีนี้',
        'all': 'ทั้งหมด',
      }.entries)
        QuickChipButton(
          label: entry.value,
          selected: period == entry.key,
          onTap: () {
            if (period == entry.key) return;
            setState(() {
              period = entry.key;
              _load();
            });
          },
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<_OverviewBundle>(
    future: future,
    builder: (context, snap) {
      if (snap.hasError) {
        return FarmerEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'โหลดสรุปไม่สำเร็จ',
          subtitle: '${snap.error}',
          actionLabel: 'ลองใหม่',
          actionIcon: Icons.refresh,
          onAction: _reload,
        );
      }
      if (!snap.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final b = snap.data!;
      final income = _p2Double(b.report['income']);
      final expense = _p2Double(b.report['expense']);
      final profit = _p2Double(b.report['profit']);
      final cats = b.report['byCategory'] is List
          ? (b.report['byCategory'] as List)
          : const [];
      final total = cats.fold<double>(
        0,
        (a, e) => a + (e is Map ? _p2Double(e['amount']) : 0),
      );
      final unlinked = b.transactions.where((t) => t.cycleId == null).toList();
      return RefreshIndicator(
        onRefresh: () async => _reload(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            _periodChips(),
            const SizedBox(height: 10),
            FarmerCard(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const FarmerSquareIcon(
                        icon: Icons.account_balance_wallet_outlined,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _p2PeriodLabel(period),
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: kInk,
                                height: 1.3,
                              ),
                            ),
                            Text(
                              'รายรับ − รายจ่าย ทุกแหล่ง',
                              style: const TextStyle(
                                fontSize: 11.2,
                                color: kMuted,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => showNewTransactionDialog(context),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('เพิ่ม'),
                        style: TextButton.styleFrom(
                          foregroundColor: kGreen800,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: Size.zero,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _MiniStat(
                          label: 'รายรับ',
                          value: _p2Money(income),
                          color: const Color(0xFF0F7C51),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _MiniStat(
                          label: 'รายจ่าย',
                          value: _p2Money(expense),
                          color: kRed,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _MiniStat(
                          label: 'กำไรสุทธิ',
                          value: _p2Money(profit),
                          color: profit >= 0 ? kInk : kRed,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (unlinked.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 8),
                decoration: BoxDecoration(
                  color: kAmberSoft,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFF0DCB4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          size: 18,
                          color: kAmberInk,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            'รายการรอจัดเข้ารอบ · ${unlinked.length}',
                            style: const TextStyle(
                              fontSize: 13.2,
                              fontWeight: FontWeight.w800,
                              color: kAmber,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 25, top: 2, bottom: 4),
                      child: Text(
                        'ยังไม่ถูกบันทึกในรอบ — เลือกรอบเพื่อเก็บเข้ารอบ',
                        style: TextStyle(
                          fontSize: 11.2,
                          color: kAmber,
                          height: 1.4,
                        ),
                      ),
                    ),
                    for (final t in unlinked.take(4))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${t.item} · ${_p2Money(t.amount)} บาท',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.2,
                                      fontWeight: FontWeight.w700,
                                      color: kText,
                                      height: 1.35,
                                    ),
                                  ),
                                  Text(
                                    ThaiDate.format(t.date),
                                    style: const TextStyle(
                                      fontSize: 10.8,
                                      color: kAmber,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: () => _assignCycle(t, b.cycles),
                              style: TextButton.styleFrom(
                                foregroundColor: kGreen800,
                                backgroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(999),
                                  side: const BorderSide(color: kLine),
                                ),
                              ),
                              child: const Text(
                                'เลือกรอบ',
                                style: TextStyle(
                                  fontSize: 11.2,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (unlinked.length > 4)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          'และอีก ${unlinked.length - 4} รายการ — ดูได้ในแท็บ “รายการ”',
                          style: const TextStyle(fontSize: 11, color: kAmber),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            FarmerCard(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'รายจ่ายตามหมวด',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: kInk,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      'รวม ${_p2Money(total)} บาท (รวมค่าเชื้อเพลิง)',
                      style: const TextStyle(fontSize: 11.2, color: kMuted),
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (cats.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Text(
                        'ยังไม่มียอดตามหมวดหมู่ในช่วงนี้',
                        style: TextStyle(fontSize: 12.5, color: kMuted),
                      ),
                    )
                  else
                    for (final e in cats)
                      _CatRow(
                        label: '${(e is Map ? e['category'] : '') ?? ''}',
                        amount: e is Map ? _p2Double(e['amount']) : 0,
                        total: total,
                      ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
  });
  final String label, value;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(9, 8, 8, 8),
    decoration: BoxDecoration(
      color: kGreen25,
      borderRadius: BorderRadius.circular(13),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 10.6,
            fontWeight: FontWeight.w600,
            color: kMuted,
          ),
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: color,
              height: 1.2,
            ),
          ),
        ),
      ],
    ),
  );
}

class _CatRow extends StatelessWidget {
  const _CatRow({
    required this.label,
    required this.amount,
    required this.total,
  });
  final String label;
  final double amount, total;

  @override
  Widget build(BuildContext context) {
    final ratio = total > 0 ? (amount / total).clamp(0.0, 1.0) : 0.0;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label.isEmpty ? 'อื่น ๆ' : label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: kText,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${_p2Money(amount)} บาท · ${(ratio * 100).round()}%',
                style: const TextStyle(
                  fontSize: 11.5,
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
              value: ratio,
              minHeight: 6,
              backgroundColor: kLineSoft,
              valueColor: const AlwaysStoppedAnimation(kGreen700),
            ),
          ),
        ],
      ),
    );
  }
}

class _FuelTabBundle {
  final Map<String, dynamic> report;
  final List<FuelRecord> records;
  final List<Vehicle> vehicles;
  const _FuelTabBundle(this.report, this.records, this.vehicles);
}

class FuelFinanceTab extends StatefulWidget {
  const FuelFinanceTab({super.key});
  @override
  State<FuelFinanceTab> createState() => _FuelFinanceTabState();
}

class _FuelFinanceTabState extends State<FuelFinanceTab> {
  String period = 'month';
  late Future<_FuelTabBundle> future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final api = context.read<ApiSession>().api;
    future =
        Future.wait<dynamic>([
          api.fuelReport(from: _p2RangeFrom(period), to: _p2RangeTo(period)),
          api.fuelRecords(),
          api.vehicles(),
        ]).then(
          (v) => _FuelTabBundle(
            v[0] as Map<String, dynamic>,
            v[1] as List<FuelRecord>,
            v[2] as List<Vehicle>,
          ),
        );
  }

  void _reload() => setState(_load);

  Future<void> _editFuel(FuelRecord r, List<Vehicle> vehicles) async {
    if (vehicles.isEmpty) return;
    final ok = await showQuickPage<bool>(
      context,
      FuelFormDialog(record: r, vehicles: vehicles),
    );
    if (ok == true && mounted) {
      _reload();
      await maybeRead<CompletenessController>(context)?.load();
    }
  }

  Future<void> _addFuel() async {
    final ok = await showNewFuelDialog(context);
    if (ok == true && mounted) {
      _reload();
      await maybeRead<CompletenessController>(context)?.load();
    }
  }

  void _openVehicles() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: const FarmerAppBar(title: 'ยานพาหนะ'),
          body: const VehiclesListTab(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_FuelTabBundle>(
    future: future,
    builder: (context, snap) {
      if (snap.hasError) {
        return FarmerEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'โหลดข้อมูลเชื้อเพลิงไม่สำเร็จ',
          subtitle: '${snap.error}',
          actionLabel: 'ลองใหม่',
          actionIcon: Icons.refresh,
          onAction: _reload,
        );
      }
      if (!snap.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final b = snap.data!;
      final names = {for (final v in b.vehicles) v.id: v.name};
      final byVehicle = List<Map<String, dynamic>>.from(
        b.report['byVehicle'] ?? const [],
      );
      final sortedRecords = [...b.records]
        ..sort((a, c) => c.date.compareTo(a.date));
      return Stack(
        children: [
          RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in const {
                      'month': 'เดือนนี้',
                      'year': 'ปีนี้',
                      'all': 'ทั้งหมด',
                    }.entries)
                      QuickChipButton(
                        label: e.value,
                        selected: period == e.key,
                        onTap: () {
                          if (period == e.key) return;
                          setState(() {
                            period = e.key;
                            _load();
                          });
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _openVehicles,
                    icon: const Icon(Icons.directions_car_outlined, size: 16),
                    label: const Text('จัดการยานพาหนะ ›'),
                    style: TextButton.styleFrom(
                      foregroundColor: kGreen800,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: Size.zero,
                    ),
                  ),
                ),
                FarmerCard(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: const FarmerSquareIcon(
                      icon: Icons.local_gas_station_outlined,
                      bg: kAmberSoft,
                      fg: kAmberInk,
                    ),
                    title: Text('สรุป${_p2PeriodLabel(period)}'),
                    subtitle: const Text('ยอดค่าเชื้อเพลิงรวม'),
                    trailing: Text(
                      '${_p2Money(_p2Double(b.report['totalAmount']))} บาท',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: kInk,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _InfoPill(
                      icon: Icons.water_drop_outlined,
                      label:
                          'รวม ${_p2Money(_p2Double(b.report['totalLiters']))} ลิตร',
                    ),
                    _InfoPill(
                      icon: Icons.speed_rounded,
                      label: b.report['averageKmPerLiter'] == null
                          ? 'กม./ลิตร: ยังคำนวณไม่ได้'
                          : 'เฉลี่ย ${b.report['averageKmPerLiter']} กม./ลิตร',
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'แยกตามยานพาหนะ',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: kInk,
                  ),
                ),
                const SizedBox(height: 6),
                if (byVehicle.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'ยังไม่มีข้อมูลในช่วงเวลานี้',
                      style: TextStyle(fontSize: 12.5, color: kMuted),
                    ),
                  )
                else
                  for (final x in byVehicle)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const FarmerSquareIcon(
                          icon: Icons.directions_car_outlined,
                        ),
                        title: Text(names[x['vehicleId']] ?? 'ไม่พบยานพาหนะ'),
                        subtitle: Text(() {
                          final parts = <String>[];
                          final liters = _p2Double(x['liters']);
                          if (liters > 0) {
                            parts.add('${_p2Money(liters)} ลิตร');
                          }
                          final kmpl = x['kmPerLiter'];
                          parts.add(
                            kmpl == null
                                ? 'ยังคำนวณ กม./ลิตร ไม่ได้'
                                : '$kmpl กม./ลิตร',
                          );
                          return parts.join(' · ');
                        }()),
                        trailing: Text(
                          '${_p2Money(_p2Double(x['amount']))} บาท',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: kMuted,
                          ),
                        ),
                      ),
                    ),
                const SizedBox(height: 8),
                const Text(
                  'บันทึกการเติมน้ำมันล่าสุด',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: kInk,
                  ),
                ),
                const SizedBox(height: 6),
                if (sortedRecords.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'ยังไม่มีการบันทึกการเติมน้ำมัน',
                      style: TextStyle(fontSize: 12.5, color: kMuted),
                    ),
                  )
                else
                  for (final r in sortedRecords.take(12))
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        onTap: () => _editFuel(r, b.vehicles),
                        leading: const FarmerSquareIcon(
                          icon: Icons.local_gas_station_outlined,
                          bg: kAmberSoft,
                          fg: kAmberInk,
                        ),
                        title: Text(names[r.vehicleId] ?? 'ไม่พบยานพาหนะ'),
                        subtitle: Row(
                          children: [
                            Flexible(
                              child: Text(
                                '${r.fuelType} • ${ThaiDate.format(r.date)}'
                                '${r.liters == null ? '' : ' • ${_p2Num.format(r.liters)} ลิตร'}'
                                '${r.odometer == null ? '' : ' • ${_p2Num.format(r.odometer)} กม.'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if ((r.odometer ?? 0) <= 0) ...[
                              const SizedBox(width: 5),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: kAmberSoft,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const Text(
                                  'ไม่มีเลขไมล์',
                                  style: TextStyle(
                                    fontSize: 9.8,
                                    fontWeight: FontWeight.w800,
                                    color: kAmber,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        trailing: Text(
                          '${_p2Money(r.amount)} บาท',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: kInk,
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
          Positioned(
            right: 14,
            bottom: 14,
            child: FloatingActionButton.extended(
              onPressed: _addFuel,
              icon: const Icon(Icons.local_gas_station_outlined),
              label: const Text('บันทึกเติมน้ำมัน'),
            ),
          ),
        ],
      );
    },
  );
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: kGreen25,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: kLine),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: kGreen700),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.2,
            fontWeight: FontWeight.w700,
            color: kText,
          ),
        ),
      ],
    ),
  );
}
