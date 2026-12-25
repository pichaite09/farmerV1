import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../utils/thai_date.dart';
import '../models/api_models.dart';
import '../widgets/farmer_ui.dart';
import '../services/api_session.dart';
import '../services/offline_queue.dart' show OfflineQueuedException;
import '../services/quick_draft.dart';
import '../providers/category_provider.dart';
import '../widgets/quick_form.dart';

String _fd(DateTime d) => d.toIso8601String().split('T').first;

const kFuelTypeChoices = [
  'ดีเซล',
  'เบนซิน',
  'แก๊สโซฮอล์ 95',
  'แก๊สโซฮอล์ 91',
  'ไบโอดีเซล B20',
  'อื่นๆ',
];

IconData _vehicleIconFor(String category) {
  final c = category.toLowerCase();
  if (c.contains('มอเตอร์ไซค์') || c.contains('motorcycle') || c.contains('จักรยาน')) {
    return Icons.two_wheeler_outlined;
  }
  if (c.contains('ไถ') || c.contains('tractor') || c.contains('เกษตร')) {
    return Icons.agriculture_outlined;
  }
  if (c.contains('กระบะ') || c.contains('บรรทุก') || c.contains('truck')) {
    return Icons.local_shipping_outlined;
  }
  return Icons.directions_car_outlined;
}
final _fuelNum = NumberFormat('#,##0.##', 'en');
String _fm(dynamic v) {
  final n = v is num ? v : num.tryParse('${v ?? ''}');
  return n == null ? '${v ?? 0}' : _fuelNum.format(n);
}

Future<bool> _fc(BuildContext c, String m) => showDialog<bool>(
  context: c,
  builder: (x) => AlertDialog(
    title: const Text('ยืนยันการลบ'),
    content: Text(m),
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

Future<bool?> showNewFuelDialog(BuildContext context) async {
  final vehicles = await context.read<ApiSession>().api.vehicles();
  if (!context.mounted) return false;
  if (vehicles.isEmpty) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('กรุณาเพิ่มยานพาหนะก่อน')));
    return false;
  }
  final res = await showQuickPage<bool>(
    context,
    FuelFormDialog(vehicles: vehicles),
  );
  return res ?? false;
}

class FuelManagementScreen extends StatelessWidget {
  const FuelManagementScreen({super.key});
  @override
  Widget build(BuildContext c) => DefaultTabController(
    length: 3,
    child: Column(
      children: [
        const FarmerTabBar(
          tabs: [
            Tab(
              height: 36,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.local_gas_station, size: 16),
                  SizedBox(width: 6),
                  Text('รายการ'),
                ],
              ),
            ),
            Tab(
              height: 36,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.directions_car, size: 16),
                  SizedBox(width: 6),
                  Text('ยานพาหนะ'),
                ],
              ),
            ),
            Tab(
              height: 36,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.insights, size: 16),
                  SizedBox(width: 6),
                  Text('สรุป'),
                ],
              ),
            ),
          ],
        ),
        Expanded(
          child: TabBarView(
            children: const [
              FuelRecordsListTab(),
              VehiclesListTab(),
              FuelSummaryTab(),
            ],
          ),
        ),
      ],
    ),
  );
}

class VehiclesListTab extends StatefulWidget {
  const VehiclesListTab({super.key});
  @override
  State<VehiclesListTab> createState() => _VehiclesState();
}

class _VehiclesState extends State<VehiclesListTab> {
  late Future<List<Vehicle>> f;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => f = context.read<ApiSession>().api.vehicles();
  void _refresh() => setState(_load);
  Future<void> _form({Vehicle? v}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => VehicleFormDialog(vehicle: v),
    );
    if (ok == true) _refresh();
  }

  @override
  Widget build(BuildContext c) => FutureBuilder<List<Vehicle>>(
    future: f,
    builder: (c, s) {
      if (s.hasError) return Center(child: Text('โหลดไม่สำเร็จ: ${s.error}'));
      if (!s.hasData) return const Center(child: CircularProgressIndicator());
      final xs = s.data!;
      return Scaffold(
        floatingActionButton: FloatingActionButton(
          onPressed: () => _form(),
          child: const Icon(Icons.add),
        ),
        body: xs.isEmpty
            ? FarmerEmptyState(
                icon: Icons.directions_car_outlined,
                title: 'ยังไม่มียานพาหนะ',
                subtitle: 'กดปุ่ม + เพื่อเพิ่มยานพาหนะคันแรก',
                actionLabel: 'เพิ่มยานพาหนะ',
                onAction: () => _form(),
              )
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                itemCount: xs.length,
                itemBuilder: (_, i) {
                  final v = xs[i];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      leading: FarmerSquareIcon(icon: _vehicleIconFor(v.category)),
                      title: Text(v.name),
                      subtitle: Text(
                        '${v.category} • ${v.fuelType}${v.licensePlate == null ? '' : ' • ${v.licensePlate}'}',
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (x) async {
                          if (x == 'edit') _form(v: v);
                          if (x == 'delete' && await _fc(c, 'ลบ ${v.name}?')) {
                            try {
                              await c.read<ApiSession>().api.delete(
                                '/vehicles/${v.id}',
                              );
                              _refresh();
                            } catch (e) {
                              if (mounted)
                                ScaffoldMessenger.of(c).showSnackBar(
                                  SnackBar(content: Text('ลบไม่สำเร็จ: $e')),
                                );
                            }
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('แก้ไข')),
                          PopupMenuItem(value: 'delete', child: Text('ลบ')),
                        ],
                      ),
                    ),
                  );
                },
              ),
      );
    },
  );
}

class VehicleFormDialog extends StatefulWidget {
  final Vehicle? vehicle;
  const VehicleFormDialog({this.vehicle});
  @override
  State<VehicleFormDialog> createState() => VehicleFormDialogState();
}

class VehicleFormDialogState extends State<VehicleFormDialog> {
  late TextEditingController n, p, col, d;
  String cat = 'รถยนต์';
  String fuelType = 'ดีเซล';
  bool saving = false;
  @override
  void initState() {
    super.initState();
    final v = widget.vehicle;
    n = TextEditingController(text: v?.name ?? '');
    p = TextEditingController(text: v?.licensePlate ?? '');
    col = TextEditingController(text: v?.color ?? '');
    d = TextEditingController(text: v?.details ?? '');
    if (v != null) cat = v.category;
    if (v != null && v.fuelType.trim().isNotEmpty) fuelType = v.fuelType;
  }

  @override
  void dispose() {
    n.dispose();
    p.dispose();
    col.dispose();
    d.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (n.text.trim().isEmpty) return;
    setState(() => saving = true);
    final b = {
      'name': n.text.trim(),
      'category': cat,
      'fuelType': fuelType,
      'licensePlate': p.text.trim().isEmpty ? null : p.text.trim(),
      'color': col.text.trim().isEmpty ? null : col.text.trim(),
      'details': d.text.trim().isEmpty ? null : d.text.trim(),
    };
    try {
      final a = context.read<ApiSession>().api;
      if (widget.vehicle == null)
        await a.createVehicle(b);
      else
        await a.updateVehicle(widget.vehicle!.id, b);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('บันทึกไม่สำเร็จ: $e')));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext c) => AlertDialog(
    title: Text(widget.vehicle == null ? 'เพิ่มยานพาหนะ' : 'แก้ไขยานพาหนะ'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          TextField(
            controller: n,
            decoration: const InputDecoration(labelText: 'ชื่อยานพาหนะ'),
          ),
          Builder(
            builder: (context) {
              final configured = context
                  .watch<CategoryProvider>()
                  .vehicleCategories;
              final values = [
                ...configured,
                if (!configured.contains(cat)) cat,
              ];
              return DropdownButtonFormField<String>(
                value: values.contains(cat) ? cat : null,
                decoration: const InputDecoration(labelText: 'หมวดหมู่'),
                items: values
                    .map((x) => DropdownMenuItem(value: x, child: Text(x)))
                    .toList(),
                onChanged: (x) => setState(() => cat = x ?? cat),
              );
            },
          ),
          const SizedBox(height: 12),
          Builder(
            builder: (_) {
              final values = [
                ...kFuelTypeChoices,
                if (!kFuelTypeChoices.contains(fuelType)) fuelType,
              ];
              return DropdownButtonFormField<String>(
                value: values.contains(fuelType) ? fuelType : null,
                decoration: const InputDecoration(labelText: 'ชนิดน้ำมันที่ใช้'),
                items: values
                    .map((x) => DropdownMenuItem(value: x, child: Text(x)))
                    .toList(),
                onChanged: (x) => setState(() => fuelType = x ?? fuelType),
              );
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: p,
            decoration: const InputDecoration(labelText: 'เลขทะเบียนรถ'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: col,
            decoration: const InputDecoration(labelText: 'สี'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: d,
            decoration: const InputDecoration(labelText: 'รายละเอียด'),
          ),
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

class FuelRecordsListTab extends StatefulWidget {
  const FuelRecordsListTab({super.key});
  @override
  State<FuelRecordsListTab> createState() => _FuelState();
}

class _FuelState extends State<FuelRecordsListTab> {
  late Future<List<FuelRecord>> f;
  late Future<List<Vehicle>> vf;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    f = context.read<ApiSession>().api.fuelRecords();
    vf = context.read<ApiSession>().api.vehicles();
  }

  void _refresh() => setState(_load);
  Future<void> _form(List<Vehicle> vs, {FuelRecord? r}) async {
    if (vs.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('กรุณาเพิ่มยานพาหนะก่อน')));
      return;
    }
    final ok = await showQuickPage<bool>(
      context,
      FuelFormDialog(record: r, vehicles: vs),
    );
    if (ok == true) _refresh();
  }

  @override
  Widget build(BuildContext c) => FutureBuilder<List<Vehicle>>(
    future: vf,
    builder: (c, vs) {
      if (!vs.hasData) return const Center(child: CircularProgressIndicator());
      final map = {for (final v in vs.data!) v.id: v};
      return FutureBuilder<List<FuelRecord>>(
        future: f,
        builder: (c, s) {
          if (s.hasError)
            return Center(child: Text('โหลดไม่สำเร็จ: ${s.error}'));
          if (!s.hasData)
            return const Center(child: CircularProgressIndicator());
          final xs = s.data!;
          return Scaffold(
            floatingActionButton: FloatingActionButton(
              onPressed: () => _form(vs.data!),
              child: const Icon(Icons.add),
            ),
            body: xs.isEmpty
                ? FarmerEmptyState(
                    icon: Icons.local_gas_station_outlined,
                    title: 'ยังไม่มีการบันทึกการเติมน้ำมัน',
                    subtitle: 'กดปุ่ม + เพื่อบันทึกการเติมน้ำมันครั้งแรก',
                    actionLabel: 'เติมน้ำมัน',
                    onAction: () => _form(vs.data!),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                    itemCount: xs.length,
                    itemBuilder: (_, i) {
                      final r = xs[i];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: const FarmerSquareIcon(
                            icon: Icons.local_gas_station_outlined,
                            bg: kAmberSoft,
                            fg: kAmberInk,
                          ),
                          title: Text(
                            map[r.vehicleId]?.name ?? 'ไม่พบยานพาหนะ',
                          ),
                          subtitle: Text(
                            '${r.fuelType} • ${ThaiDate.format(r.date)}${r.details == null ? '' : ' • ${r.details}'}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${_fm(r.amount)} บาท',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: kInk,
                                ),
                              ),
                              PopupMenuButton<String>(
                                onSelected: (x) async {
                                  if (x == 'edit') _form(vs.data!, r: r);
                                  if (x == 'delete' &&
                                      await _fc(c, 'ลบบันทึกนี้?')) {
                                    try {
                                      await c.read<ApiSession>().api.delete(
                                        '/fuel-records/${r.id}',
                                      );
                                      _refresh();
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
}

class FuelFormDialog extends StatefulWidget {
  final FuelRecord? record;
  final List<Vehicle> vehicles;
  final String? initialVehicleId;
  const FuelFormDialog({
    this.record,
    required this.vehicles,
    this.initialVehicleId,
  });
  @override
  State<FuelFormDialog> createState() => FuelFormDialogState();
}

class FuelFormDialogState extends State<FuelFormDialog> {
  static const _draftKey = 'fuel';
  late TextEditingController amount, details, odometer, liters, price;
  late final DraftWriter _draft;
  late DateTime date;
  String? vehicle;
  String fuel = 'ดีเซล';
  bool saving = false;
  bool _showDetails = false;
  bool _draftRestored = false;
  bool _savedAny = false;
  String? _amountError, _odoError, _litersError, _priceError;
  bool _amountAuto = false;
  bool _litersAuto = false;
  bool _odoPrefilled = false;
  List<FuelRecord> _records = const [];
  double? _prevOdo;
  DateTime? _prevDate;
  void _syncFuelFromVehicle() {
    final picked = widget.vehicles.where((x) => x.id == vehicle).firstOrNull;
    final f = picked?.fuelType.trim() ?? '';
    fuel = f.isEmpty ? 'ดีเซล' : f;
  }

  @override
  void initState() {
    super.initState();
    final r = widget.record;
    _showDetails = (r?.details ?? '').trim().isNotEmpty;
    amount = TextEditingController(text: r?.amount.toString() ?? '');
    details = TextEditingController(text: r?.details ?? '');
    odometer = TextEditingController(
      text: r?.odometer == null ? '' : _fuelNum.format(r!.odometer),
    );
    liters = TextEditingController(
      text: r?.liters == null ? '' : _fuelNum.format(r!.liters),
    );
    price = TextEditingController(
      text: r?.pricePerLiter == null ? '' : _fuelNum.format(r!.pricePerLiter),
    );
    date = r?.date ?? DateTime.now();
    final preferredVehicle = r?.vehicleId ?? widget.initialVehicleId;
    vehicle = widget.vehicles.any((v) => v.id == preferredVehicle)
        ? preferredVehicle!
        : widget.vehicles.first.id;
    _syncFuelFromVehicle();
    _draft = DraftWriter(_draftKey);
    if (r == null) {
      amount.addListener(_touchDraft);
      details.addListener(_touchDraft);
      odometer.addListener(_touchDraft);
      liters.addListener(_touchDraft);
      price.addListener(_touchDraft);
      _restoreDraft();
    }
    _loadPrevious();
  }

  Future<void> _loadPrevious() async {
    try {
      final all = await context.read<ApiSession>().api.fuelRecords();
      if (!mounted) return;
      _records = all;
      _updatePrev();
    } catch (_) {}
  }

  void _updatePrev() {
    final prev =
        _records
            .where(
              (r) =>
                  r.vehicleId == vehicle &&
                  r.odometer != null &&
                  r.id != widget.record?.id,
            )
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    if (!mounted) return;
    final prevOdo = prev.firstOrNull?.odometer;
    setState(() {
      _prevOdo = prevOdo;
      _prevDate = prev.firstOrNull?.date;
      if (widget.record == null &&
          !_draftRestored &&
          (odometer.text.trim().isEmpty || _odoPrefilled)) {
        if (prevOdo != null) {
          odometer.text = _fuelNum.format(prevOdo);
          _odoPrefilled = true;
        } else if (_odoPrefilled) {
          odometer.clear();
          _odoPrefilled = false;
        }
      }
    });
  }

  Future<void> _restoreDraft() async {
    final d = await QuickDraft.load(_draftKey);
    if (!mounted) return;
    if (d != null) {
      final savedVehicle = d['vehicleId'];
      if (savedVehicle is String &&
          widget.vehicles.any((v) => v.id == savedVehicle)) {
        vehicle = savedVehicle;
      }
      _syncFuelFromVehicle();
      amount.text = (d['amount'] as String?) ?? '';
      odometer.text = (d['odometer'] as String?) ?? '';
      liters.text = (d['liters'] as String?) ?? '';
      price.text = (d['price'] as String?) ?? '';
      details.text = (d['details'] as String?) ?? '';
      date = DateTime.tryParse((d['date'] as String?) ?? '') ?? date;
      _showDetails = d['showDetails'] == true || _showDetails;
      _draftRestored = true;
      _updatePrev();
    }
    _draft.enabled = true;
  }

  @override
  void dispose() {
    if (widget.record == null) {
      amount.removeListener(_touchDraft);
      details.removeListener(_touchDraft);
      odometer.removeListener(_touchDraft);
      liters.removeListener(_touchDraft);
      price.removeListener(_touchDraft);
      _draft.dispose();
    }
    amount.dispose();
    details.dispose();
    odometer.dispose();
    liters.dispose();
    price.dispose();
    super.dispose();
  }

  Map<String, dynamic> _draftMap() => {
    'vehicleId': vehicle,
    'fuel': fuel,
    'amount': amount.text,
    'odometer': odometer.text,
    'liters': liters.text,
    'price': price.text,
    'details': details.text,
    'date': date.toIso8601String(),
    'showDetails': _showDetails,
  };

  void _touchDraft() => _draft.schedule(_draftMap);

  String _fmtFuelNum(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(2);

  void _recalcVolume() {
    final l = double.tryParse(liters.text.trim());
    final p = double.tryParse(price.text.trim());
    if (l != null && p != null && l > 0 && p > 0) {
      final value = l * p;
      if (amount.text.trim().isEmpty || _amountAuto) {
        amount.text = _fmtFuelNum(value);
        _amountAuto = true;
      }
    }
  }

  void _recalcLiters() {
    final a = double.tryParse(amount.text.trim());
    final p = double.tryParse(price.text.trim());
    if (a != null &&
        a > 0 &&
        p != null &&
        p > 0 &&
        (liters.text.trim().isEmpty || _litersAuto)) {
      liters.text = _fmtFuelNum(a / p);
      _litersAuto = true;
    }
  }

  void _recalcFromPrice() {
    final p = double.tryParse(price.text.trim());
    if (p == null || p <= 0) return;
    final l = double.tryParse(liters.text.trim());
    final a = double.tryParse(amount.text.trim());
    if (l != null && l > 0 && (amount.text.trim().isEmpty || _amountAuto)) {
      amount.text = _fmtFuelNum(l * p);
      _amountAuto = true;
    } else if (a != null &&
        a > 0 &&
        (liters.text.trim().isEmpty || _litersAuto)) {
      liters.text = _fmtFuelNum(a / p);
      _litersAuto = true;
    }
  }

  Future<void> _pickVehicle() async {
    if (widget.vehicles.length < 2) return;
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final x in widget.vehicles)
              ListTile(
                leading: FarmerSquareIcon(icon: _vehicleIconFor(x.category)),
                title: Text(x.name),
                subtitle: Text(
                  x.category.trim().isEmpty
                      ? x.fuelType
                      : '${x.category} • ${x.fuelType}',
                ),
                trailing: x.id == vehicle
                    ? const Icon(Icons.check_circle_rounded, color: kGreen800)
                    : null,
                onTap: () => Navigator.pop(sheet, x.id),
              ),
          ],
        ),
      ),
    );
    if (v != null) {
      setState(() {
        vehicle = v;
        _syncFuelFromVehicle();
      });
      _updatePrev();
      _touchDraft();
    }
  }

  Future<void> _resetForm({bool removeDraft = true}) async {
    if (removeDraft) await _draft.clear();
    _draft.reset();
    _draft.enabled = widget.record == null;
    if (!mounted) return;
    setState(() {
      amount.clear();
      odometer.clear();
      liters.clear();
      price.clear();
      details.clear();
      _amountError = null;
      _odoError = null;
      _litersError = null;
      _priceError = null;
      _amountAuto = false;
      _litersAuto = false;
      _odoPrefilled = false;
      _draftRestored = false;
      _showDetails = false;
      date = DateTime.now();
    });
  }

  Future<void> _save() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final n = double.tryParse(amount.text.trim());
    final odoText = odometer.text.trim().replaceAll(',', '');
    final odo = odoText.isEmpty ? null : double.tryParse(odoText);
    final litersText = liters.text.trim();
    final litersVal = double.tryParse(litersText);
    final priceText = price.text.trim();
    final priceVal = double.tryParse(priceText);
    setState(() {
      _amountError = (n == null || n <= 0) ? 'กรอกจำนวนเงินมากกว่า 0' : null;
      _odoError = (odoText.isNotEmpty && (odo == null || odo < 0))
          ? 'เลขไมล์ต้องเป็นตัวเลขไม่ติดลบ'
          : null;
      _litersError =
          (litersText.isNotEmpty && (litersVal == null || litersVal <= 0))
          ? 'กรอกปริมาณมากกว่า 0'
          : null;
      _priceError =
          (priceText.isNotEmpty && (priceVal == null || priceVal <= 0))
          ? 'กรอกราคาต่อลิตรมากกว่า 0'
          : null;
      if (_odoError != null || _litersError != null || _priceError != null) {
        _showDetails = true;
      }
    });
    if (vehicle == null ||
        _amountError != null ||
        _odoError != null ||
        _litersError != null ||
        _priceError != null) {
      return;
    }
    setState(() => saving = true);
    final b = {
      'vehicleId': vehicle,
      'date': _fd(date),
      'fuelType': fuel,
      'amount': n,
      'details': details.text.trim().isEmpty ? null : details.text.trim(),
      'odometer': odo,
      'liters': litersText.isEmpty ? null : litersVal,
      'pricePerLiter': priceText.isEmpty ? null : priceVal,
    };
    final messenger = ScaffoldMessenger.of(context);
    try {
      final a = context.read<ApiSession>().api;
      if (widget.record == null) {
        await a.createFuelRecord(b);
      } else {
        await a.updateFuelRecord(widget.record!.id, b);
      }
      await _draft.clear();
      _savedAny = true;
      if (!mounted) return;
      setState(() => saving = false);
      final vName = widget.vehicles
          .where((v) => v.id == vehicle)
          .firstOrNull
          ?.name;
      final action = await showQuickSavedSheet(
        context,
        title: widget.record == null
            ? 'บันทึกการเติมน้ำมันแล้ว'
            : 'อัปเดตบันทึกแล้ว',
        subtitle:
            '${vName ?? ''} • ${_fuelNum.format(n)} บาท${odo == null ? '' : ' • ${_fuelNum.format(odo)} กม.'}${litersVal == null ? '' : ' • ${_fuelNum.format(litersVal)} ลิตร'}\n$fuel • ${ThaiDate.format(date)}',
        canContinue: widget.record == null,
      );
      if (!mounted) return;
      if (action == QuickSavedAction.again && widget.record == null) {
        await _resetForm(removeDraft: false);
      } else {
        Navigator.pop(context, true);
      }
    } on OfflineQueuedException {
      await _draft.clear();
      _savedAny = true;
      if (!mounted) return;
      Navigator.pop(context, true);
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'ออฟไลน์: บันทึกการเติมน้ำมันเข้าคิวแล้ว จะซิงค์เมื่อออนไลน์',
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
    final v = widget.vehicles.where((x) => x.id == vehicle).firstOrNull;
    final odoText = odometer.text.trim().replaceAll(',', '');
    final odoVal = double.tryParse(odoText);
    final lowerThanPrev =
        _prevOdo != null && odoVal != null && odoVal < _prevOdo!;
    final prevHint = _prevOdo == null
        ? 'ยังไม่มีเลขไมล์เดิมของรถคันนี้'
        : 'ครั้งก่อน ${_fuelNum.format(_prevOdo)} กม.${_prevDate == null ? '' : ' (${ThaiDate.format(_prevDate!)})'}';
    final isEdit = widget.record != null;
    return PopScope(
      canPop: !_savedAny,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) Navigator.pop(c, true);
      },
      child: QuickFormFrame(
        title: isEdit ? 'แก้ไขบันทึกการเติมน้ำมัน' : 'บันทึกการเติมน้ำมัน',
        contextIcon: Icons.local_gas_station_outlined,
        contextLabel: 'ยานพาหนะ',
        contextValue: v == null ? 'เลือกรถ' : '${v.name} · $fuel',
        onContextTap: _pickVehicle,
        submitLabel: isEdit ? 'บันทึกการแก้ไข' : 'บันทึกการเติมน้ำมัน',
        footerCaption: isEdit
            ? null
            : 'ระบบสร้างรายการค่าเชื้อเพลิงในบัญชีให้อัตโนมัติ',
        saving: saving,
        onSubmit: _save,
        onBack: () => Navigator.pop(c, _savedAny ? true : null),
        children: [
          if (_draftRestored) QuickDraftBanner(onClear: () => _resetForm()),
          if (widget.vehicles.length > 1)
            QuickSection(
              label: 'ยานพาหนะ',
              child: QuickChips(
                options: widget.vehicles.map((x) => x.name).toList(),
                value: v?.name,
                onChanged: (name) {
                  final pick = widget.vehicles
                      .where((x) => x.name == name)
                      .firstOrNull;
                  if (pick == null) return;
                  setState(() {
                    vehicle = pick.id;
                    _syncFuelFromVehicle();
                  });
                  _updatePrev();
                  _touchDraft();
                },
              ),
            ),
          QuickSection(
            label: 'จำนวนเงิน',
            child: QuickAmountField(
              controller: amount,
              errorText: _amountError,
              label: 'จำนวนเงิน (บาท)',
              onChanged: (_) {
                _amountAuto = false;
                setState(_recalcLiters);
              },
            ),
          ),
          QuickSection(
            label: 'วันที่เติม',
            child: QuickDateChips(
              value: date,
              onChanged: (d) {
                setState(() => date = d);
                _touchDraft();
              },
            ),
          ),
          QuickExpander(
            title: 'รายละเอียดเพิ่มเติม (ไม่บังคับ)',
            subtitle: () {
              final parts = <String>[
                if (liters.text.trim().isNotEmpty) '${liters.text.trim()} ลิตร',
                if (price.text.trim().isNotEmpty)
                  '${price.text.trim()} บาท/ลิตร',
                if (odometer.text.trim().isNotEmpty)
                  '${odometer.text.trim()} กม.',
                if (details.text.trim().isNotEmpty) details.text.trim(),
              ];
              return parts.isEmpty
                  ? 'ลิตร · ราคา/ลิตร · เลขไมล์ · โน้ต (ไม่จำเป็น)'
                  : parts.join(' · ');
            }(),
            expanded: _showDetails,
            onToggle: () {
              setState(() => _showDetails = !_showDetails);
              _touchDraft();
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: liters,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'ปริมาณ',
                          suffixText: 'ลิตร',
                          errorText: _litersError,
                        ),
                        onChanged: (_) {
                          _litersAuto = false;
                          setState(_recalcVolume);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: price,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'ราคาต่อลิตร',
                          suffixText: 'บาท',
                          errorText: _priceError,
                        ),
                        onChanged: (_) => setState(_recalcFromPrice),
                      ),
                    ),
                  ],
                ),
                if ((double.tryParse(liters.text.trim()) ?? 0) > 0 &&
                    (double.tryParse(price.text.trim()) ?? 0) > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, left: 2),
                    child: Text(
                      'ลิตร × ราคา/ลิตร = ${_fuelNum.format((double.tryParse(liters.text.trim()) ?? 0) * (double.tryParse(price.text.trim()) ?? 0))} บาท'
                      '${_amountAuto ? ' (กรอกจำนวนเงินให้แล้ว)' : ''}'
                      '${_litersAuto ? ' · คำนวณปริมาณจากจำนวนเงิน' : ''}',
                      style: const TextStyle(
                        fontSize: 11.3,
                        fontWeight: FontWeight.w600,
                        color: kMuted,
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: odometer,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'เลขไมล์บนหน้าปัด',
                    hintText: _prevOdo == null
                        ? 'เช่น 12500'
                        : 'มากกว่า ${_fuelNum.format(_prevOdo)}',
                    suffixText: 'กม.',
                    errorText: _odoError,
                  ),
                  onChanged: (_) {
                    setState(() {
                      _odoError = null;
                      _odoPrefilled = false;
                    });
                  },
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 2),
                  child: Text(
                    lowerThanPrev
                        ? 'น้อยกว่าครั้งก่อน (${_fuelNum.format(_prevOdo)} กม.) — ตรวจอีกครั้ง'
                        : prevHint,
                    style: TextStyle(
                      fontSize: 11.3,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                      color: lowerThanPrev ? kAmber : kMuted,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: details,
                  maxLines: 2,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'โน้ต / สถานที่เติม (ไม่บังคับ)',
                    hintText: 'เช่น เติมเต็มถัง ที่ปั๊มหน้าโรงเรียน',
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

class FuelSummaryTab extends StatefulWidget {
  const FuelSummaryTab({super.key});
  @override
  State<FuelSummaryTab> createState() => _FuelSummaryState();
}

class _FuelSummaryState extends State<FuelSummaryTab> {
  String period = 'month';
  String? vehicleId;
  DateTime selectedDate = DateTime.now();
  late Future<List<Vehicle>> vehicles;
  late Future<Map<String, dynamic>> report;

  @override
  void initState() {
    super.initState();
    vehicles = context.read<ApiSession>().api.vehicles();
    _reload();
  }

  String _date(DateTime d) => d.toIso8601String().split('T').first;
  String get _periodLabel {
    if (period == 'day')
      return DateFormat('d MMMM y', 'th').format(selectedDate);
    if (period == 'year') return DateFormat('y', 'th').format(selectedDate);
    return DateFormat('MMMM y', 'th').format(selectedDate);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: period == 'day'
          ? 'เลือกวันที่'
          : period == 'year'
          ? 'เลือกปี'
          : 'เลือกเดือน',
    );
    if (picked == null || !mounted) return;
    setState(() {
      selectedDate = period == 'year'
          ? DateTime(picked.year, 1, 1)
          : period == 'month'
          ? DateTime(picked.year, picked.month, 1)
          : picked;
      _reload();
    });
  }

  ({String from, String to}) _range() {
    final now = DateTime.now();
    final from = switch (period) {
      'day' => DateTime(
        selectedDate.year,
        selectedDate.month,
        selectedDate.day,
      ),
      'year' => DateTime(selectedDate.year),
      _ => DateTime(selectedDate.year, selectedDate.month),
    };
    final to = period == 'day'
        ? from
        : period == 'year'
        ? DateTime(selectedDate.year, 12, 31)
        : DateTime(selectedDate.year, selectedDate.month + 1, 0);
    return (from: _date(from), to: _date(to.isAfter(now) ? now : to));
  }

  void _reload() {
    final r = _range();
    report = context.read<ApiSession>().api.fuelReport(
      from: r.from,
      to: r.to,
      vehicleId: vehicleId,
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Vehicle>>(
    future: vehicles,
    builder: (context, vehicleSnapshot) {
      final vs = vehicleSnapshot.data ?? const <Vehicle>[];
      final names = {for (final v in vs) v.id: v.name};
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: period,
                    decoration: const InputDecoration(labelText: 'ช่วงเวลา'),
                    items: const [
                      DropdownMenuItem(value: 'day', child: Text('รายวัน')),
                      DropdownMenuItem(value: 'month', child: Text('รายเดือน')),
                      DropdownMenuItem(value: 'year', child: Text('รายปี')),
                    ],
                    onChanged: (v) => setState(() {
                      period = v ?? 'month';
                      _reload();
                    }),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    value: vehicleId,
                    decoration: const InputDecoration(labelText: 'ยานพาหนะ'),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('ทุกคัน'),
                      ),
                      ...vs.map(
                        (v) => DropdownMenuItem<String?>(
                          value: v.id,
                          child: Text(v.name, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() {
                      vehicleId = v;
                      _reload();
                    }),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Card(
              child: ListTile(
                leading: const Icon(Icons.calendar_month),
                title: Text(_periodLabel),
                subtitle: Text(
                  period == 'day'
                      ? 'วันที่'
                      : period == 'month'
                      ? 'เดือนที่เลือก'
                      : 'ปีที่เลือก',
                ),
                trailing: const Icon(Icons.edit_calendar),
                onTap: _pickDate,
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<Map<String, dynamic>>(
              future: report,
              builder: (context, snapshot) {
                if (snapshot.hasError)
                  return Center(
                    child: Text('โหลดไม่สำเร็จ: ${snapshot.error}'),
                  );
                if (!snapshot.hasData)
                  return const Center(child: CircularProgressIndicator());
                final data = snapshot.data!;
                final byVehicle = List<Map<String, dynamic>>.from(
                  data['byVehicle'] ?? const [],
                );
                return ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    FarmerCard(
                      padding: EdgeInsets.zero,
                      child: ListTile(
                        leading: const FarmerSquareIcon(
                          icon: Icons.local_gas_station_outlined,
                          bg: kAmberSoft,
                          fg: kAmberInk,
                        ),
                        title: Text(
                          'สรุป${period == 'day'
                              ? 'รายวัน'
                              : period == 'year'
                              ? 'รายปี'
                              : 'รายเดือน'}',
                        ),
                        subtitle: const Text('ยอดค่าเชื้อเพลิงรวม'),
                        trailing: Text(
                          '${_fm(data['totalAmount'])} บาท',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: kInk,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Padding(
                      padding: EdgeInsets.only(top: 4, bottom: 2),
                      child: Text(
                        'แยกตามยานพาหนะ',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: kInk,
                        ),
                      ),
                    ),
                    if (byVehicle.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(
                          child: Text(
                            'ยังไม่มีข้อมูลในช่วงเวลานี้',
                            style: TextStyle(fontSize: 12.5, color: kMuted),
                          ),
                        ),
                      )
                    else
                      ...byVehicle.map(
                        (x) => Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: const FarmerSquareIcon(
                              icon: Icons.directions_car_outlined,
                            ),
                            title: Text(
                              names[x['vehicleId']] ?? 'ไม่พบยานพาหนะ',
                            ),
                            trailing: Text(
                              '${_fm(x['amount'])} บาท',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: kMuted,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      );
    },
  );
}
