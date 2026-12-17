import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import 'package:farmer/models/api_models.dart';
import 'package:farmer/providers/completeness_provider.dart';
import 'package:farmer/screens/finance_screen.dart';
import 'package:farmer/services/api_session.dart';
import 'package:farmer/services/farmer_api.dart';
import 'package:farmer/widgets/quick_form.dart';

class _FakeClient extends http.BaseClient {
  _FakeClient(this.handler);
  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      handler(request);
}

http.StreamedResponse _json(int status, Object data) => http.StreamedResponse(
  Stream<List<int>>.value(utf8.encode(jsonEncode(data))),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

FarmerApi _mockApi(Map<String, Object Function(http.Request)> handlers) =>
    FarmerApi(
      baseUrl: 'http://test',
      client: _FakeClient((req) async {
        final r = req as http.Request;
        final h = handlers['${r.method} ${r.url.path}'];
        if (h == null) return _json(404, {'message': 'no mock'});
        return _json(200, h(r));
      }),
    );

ProductionCycle _cycle(String id) => ProductionCycle(
  id: id,
  name: 'รอบข้าวนาปี 69',
  plotId: 'p1',
  plotName: 'แปลงนา 3',
  cropType: 'ข้าว',
  variety: 'กข6',
  plantingMethod: 'หว่าน',
  startDate: DateTime(2026, 10, 1),
  status: 'active',
);

Plot _plot(String id) =>
    Plot(id: id, name: 'แปลง $id', area: 3, soil: 'ดินร่วน');

Vehicle _vehicle(String id, {String? plate, String? color}) => Vehicle(
  id: id,
  name: 'รถไถ Kubota',
  category: 'รถไถ',
  licensePlate: plate,
  color: color,
);

FuelRecord _fuel(String id, {double? odometer}) => FuelRecord(
  id: id,
  vehicleId: 'v1',
  date: DateTime(2026, 12, 10),
  fuelType: 'ดีเซล',
  amount: 900,
  odometer: odometer,
);

FieldInspection _inspection(String id, {bool withChecks = true}) =>
    FieldInspection(
      id: id,
      plotId: 'p1',
      cycleId: 'c1',
      inspectionDate: DateTime(2026, 12, 15),
      overallStatus: 'good',
      checklist: withChecks
          ? const {
              'cropHealth': true,
              'soilMoisture': true,
              'pests': true,
              'irrigation': true,
            }
          : const {},
      followUpRequired: false,
    );

Activity _activity(String id, {String? description}) => Activity(
  id: id,
  cycleId: 'c1',
  type: 'ใส่ปุ๋ย',
  description: description,
  date: DateTime(2026, 12, 8),
  createdAt: DateTime(2026, 12, 8),
);

FarmerTransaction _tx(String id, {String? cycleId}) => FarmerTransaction(
  id: id,
  type: 'expense',
  category: 'ปุ๋ย',
  item: 'ปุ๋ย urea',
  amount: 2400,
  date: DateTime(2026, 12, 15),
  cycleId: cycleId,
);

void main() {
  test('completeness: empty farm scores 0 with a gap per component', () {
    final r = computeCompleteness(
      plots: const [],
      vehicles: const [],
      fuelRecords: const [],
      inspections: const [],
      activities: const [],
      transactions: const [],
      cycles: const [],
      plotsWithImage: const {},
    );
    expect(r.score, 0);
    expect(r.components, hasLength(6));
    expect(r.gaps, hasLength(6));
    expect(r.components.fold<int>(0, (s, c) => s + c.weight), 100);
  });

  test('completeness: fully complete farm scores 100 with no gaps', () {
    final r = computeCompleteness(
      plots: [_plot('p1')],
      vehicles: [_vehicle('v1', plate: 'กข 1234', color: 'แดง')],
      fuelRecords: [_fuel('f1', odometer: 12500)],
      inspections: [_inspection('i1')],
      activities: [_activity('a1', description: 'ใส่ปุ๋ยครั้งที่ 1')],
      transactions: [_tx('t1', cycleId: 'c1')],
      cycles: [_cycle('c1')],
      plotsWithImage: const {'p1'},
    );
    expect(r.score, 100);
    expect(r.gaps, isEmpty);
    expect(r.components.every((c) => c.ratio == 1.0), isTrue);
  });

  test('completeness: missing odometer / photo / vehicle info / unlinked tx '
      'produce actionable gaps', () {
    final r = computeCompleteness(
      plots: [_plot('p1'), _plot('p2')],
      vehicles: [_vehicle('v1')],
      fuelRecords: [_fuel('f1', odometer: null)],
      inspections: [_inspection('i1', withChecks: false)],
      activities: [_activity('a1', description: '')],
      transactions: [
        _tx('t1', cycleId: 'c1'),
        _tx('t2'),
      ],
      cycles: [_cycle('c1')],
      plotsWithImage: const {'p1'},
    );
    // plots 1/2*15=7.5, vehicles 0/1=0, fuel 0/1=0, inspections 0/1=0,
    // transactions 1/2*20=10, activities 0/1=0 -> 17.5 -> 18
    expect(r.score, 18);
    final targets = r.gaps.map((g) => g.target).toSet();
    expect(
      targets,
      containsAll({
        'plot_photo',
        'vehicle',
        'fuel',
        'inspection',
        'activity',
        'tx',
      }),
    );
    expect(
      r.gaps.firstWhere((g) => g.target == 'plot_photo').title,
      contains('ยังไม่มีรูปแปลง'),
    );
    expect(r.gaps.firstWhere((g) => g.target == 'tx').actionLabel, 'เลือกรอบ');
    expect(
      r.gaps.firstWhere((g) => g.target == 'inspection').actionLabel,
      'ตรวจ',
    );
  });

  testWidgets('finance 3 tabs render with filters and unlinked box', (
    tester,
  ) async {
    final api = _mockApi({
      'GET /api/v1/cycles': (_) => [
        {
          'id': 'c1',
          'name': 'รอบข้าวนาปี 69',
          'plotId': 'p1',
          'plotName': 'แปลงนา 3',
          'cropType': 'ข้าว',
          'variety': 'กข6',
          'plantingMethod': 'หว่าน',
          'startDate': '2026-10-01',
          'status': 'active',
        },
      ],
      'GET /api/v1/transactions': (_) => [
        {
          'id': 't1',
          'type': 'income',
          'category': 'ขายข้าว',
          'item': 'ขายข้าวเปลือก',
          'amount': 18000,
          'date': '2026-12-13',
          'cycleId': 'c1',
        },
        {
          'id': 't2',
          'type': 'expense',
          'category': 'ปุ๋ย',
          'item': 'ปุ๋ยคอก',
          'amount': 1800,
          'date': '2026-12-07',
          'cycleId': null,
        },
      ],
      'GET /api/v1/reports/finance': (_) => {
        'income': 18000,
        'expense': 1800,
        'profit': 16200,
        'byCategory': [
          {'category': 'ปุ๋ย', 'amount': 1800},
        ],
      },
      'GET /api/v1/reports/fuel': (_) => {
        'totalAmount': 900,
        'byVehicle': [
          {'vehicleId': 'v1', 'amount': 900},
        ],
        'byFuelType': [],
      },
      'GET /api/v1/fuel-records': (_) => [
        {
          'id': 'f1',
          'vehicleId': 'v1',
          'date': '2026-12-10',
          'fuelType': 'ดีเซล',
          'amount': 900,
          'odometer': null,
        },
      ],
      'GET /api/v1/vehicles': (_) => [
        {'id': 'v1', 'name': 'รถไถ Kubota', 'category': 'รถไถ'},
      ],
    });
    final session = ApiSession(api: api);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: session,
        child: const MaterialApp(home: Scaffold(body: FinanceScreen())),
      ),
    );
    await tester.pumpAndSettle();
    // Overview tab
    expect(find.text('รายรับ − รายจ่าย ทุกแหล่ง'), findsOneWidget);
    expect(find.textContaining('รายการรอจัดเข้ารอบ · 1'), findsOneWidget);
    expect(find.text('ปุ๋ยคอก · 1,800 บาท'), findsOneWidget);
    expect(find.text('รายจ่ายตามหมวด'), findsOneWidget);

    // Transactions tab with search + filters
    await tester.tap(find.text('รายการ'));
    await tester.pumpAndSettle();
    expect(find.text('ค้นหารายการ / หมวดหมู่'), findsOneWidget);
    expect(find.text('ขายข้าวเปลือก'), findsOneWidget);
    expect(find.text('ปุ๋ยคอก'), findsOneWidget);
    await tester.tap(find.widgetWithText(QuickChipButton, 'ไม่ระบุรอบ'));
    await tester.pumpAndSettle();
    expect(find.text('ปุ๋ยคอก'), findsOneWidget);
    expect(find.text('ขายข้าวเปลือก'), findsNothing);

    // Fuel tab
    await tester.tap(find.text('เชื้อเพลิง'));
    await tester.pumpAndSettle();
    expect(find.text('แยกตามยานพาหนะ'), findsOneWidget);
    expect(find.text('ไม่มีเลขไมล์'), findsWidgets);
    expect(find.text('บันทึกเติมน้ำมัน'), findsOneWidget);
  });
}
