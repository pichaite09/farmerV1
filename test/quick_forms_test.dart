import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:farmer/models/api_models.dart';
import 'package:farmer/providers/category_provider.dart';
import 'package:farmer/screens/activities_screen.dart';
import 'package:farmer/screens/field_inspections_screen.dart';
import 'package:farmer/screens/finance_screen.dart';
import 'package:farmer/screens/fuel_management_screen.dart';
import 'package:farmer/services/api_session.dart';
import 'package:farmer/services/farmer_api.dart';
import 'package:farmer/services/quick_draft.dart';
import 'package:farmer/utils/thai_date.dart';

class _FakeClient extends http.BaseClient {
  _FakeClient(this.handler);
  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      handler(request);
}

http.StreamedResponse _jsonResponse(int status, Object data) =>
    http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(jsonEncode(data))),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

class _Recorder {
  _Recorder(this.handlers) {
    api = FarmerApi(
      baseUrl: 'http://test',
      client: _FakeClient((req) async {
        final r = req as http.Request;
        requests.add(r);
        final key = '${r.method} ${r.url.path}';
        final handler = handlers[key];
        if (handler == null) {
          return _jsonResponse(404, {'message': 'no mock for $key'});
        }
        return _jsonResponse(200, handler(r));
      }),
    );
  }

  final Map<String, Object Function(http.Request)> handlers;
  final requests = <http.Request>[];
  late final FarmerApi api;

  List<Map<String, dynamic>> bodiesFor(String methodPath) => requests
      .where((r) => '${r.method} ${r.url.path}' == methodPath)
      .map((r) => Map<String, dynamic>.from(jsonDecode(r.body)))
      .toList();
}

ProductionCycle _cycle(String id, String plotId) => ProductionCycle(
  id: id,
  name: 'รอบ 1',
  plotId: plotId,
  plotName: 'แปลงนา 3',
  cropType: 'ข้าว',
  variety: 'กข6',
  plantingMethod: 'หว่าน',
  startDate: DateTime(2026, 10, 1),
  status: 'active',
);

Map<String, dynamic> _cycleJson(String id, String plotId) => {
  'id': id,
  'name': 'รอบ 1',
  'plotId': plotId,
  'plotName': 'แปลงนา 3',
  'cropType': 'ข้าว',
  'variety': 'กข6',
  'plantingMethod': 'หว่าน',
  'startDate': '2026-10-01',
  'status': 'active',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('QuickDraft saves, loads and clears', () async {
    await QuickDraft.save('probe', {'a': 1, 'b': 'ทดสอบ'});
    expect(await QuickDraft.load('probe'), {'a': 1, 'b': 'ทดสอบ'});
    await QuickDraft.clear('probe');
    expect(await QuickDraft.load('probe'), isNull);
  });

  testWidgets('activity quick form validates, saves date-only payload and '
      'supports บันทึกต่อ', (tester) async {
    final rec = _Recorder({
      'POST /api/v1/activities': (r) {
        final b = jsonDecode(r.body) as Map<String, dynamic>;
        return {
          'id': 'a1',
          'cycleId': b['cycleId'],
          'type': b['type'],
          'description': b['description'],
          'date': b['date'],
          'createdAt': '2026-12-17T10:00:00Z',
          'imageUrl': null,
        };
      },
    });
    final session = ApiSession(api: rec.api);
    final cat = CategoryProvider(session)
      ..activityCategories = ['ใส่ปุ๋ย', 'ฉีดพ่นยา'];
    final cycle = _cycle('c1', 'p1');
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: session),
          ChangeNotifierProvider.value(value: cat),
        ],
        child: MaterialApp(
          home: ActivityFormDialog(cycles: [cycle], initialCycleId: 'c1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('รอบ 1'), findsWidgets);

    await tester.tap(find.widgetWithText(FilledButton, 'บันทึกกิจกรรม'));
    await tester.pump();
    expect(find.text('เลือกประเภทกิจกรรมก่อนบันทึก'), findsOneWidget);
    expect(rec.bodiesFor('POST /api/v1/activities'), isEmpty);

    await tester.tap(find.text('ใส่ปุ๋ย'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'บันทึกกิจกรรม'));
    await tester.pumpAndSettle();

    expect(find.text('บันทึกกิจกรรมแล้ว'), findsOneWidget);
    final bodies = rec.bodiesFor('POST /api/v1/activities');
    expect(bodies, hasLength(1));
    expect(bodies.single['cycleId'], 'c1');
    expect(bodies.single['type'], 'ใส่ปุ๋ย');
    expect(bodies.single['completeCycle'], false);
    expect(bodies.single['date'], ThaiDate.toIsoDate(DateTime.now()));

    await tester.tap(find.text('บันทึกต่อ'));
    await tester.pumpAndSettle();
    expect(find.text('บันทึกต่อ'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'บันทึกกิจกรรม'), findsOneWidget);
  });

  testWidgets('money quick form validates, saves with current cycle and '
      'amount', (tester) async {
    final rec = _Recorder({
      'GET /api/v1/cycles': (_) => [_cycleJson('c1', 'p1')],
      'GET /api/v1/settings/categories': (_) => {
        'activityCategories': ['ใส่ปุ๋ย'],
        'expenseCategories': ['ปุ๋ย', 'เมล็ดพันธุ์'],
        'incomeCategories': ['ขายข้าว'],
        'soilTypes': [],
        'plantingTypes': [],
        'cropTypes': [],
        'vehicleCategories': [],
      },
      'POST /api/v1/transactions': (r) {
        final b = jsonDecode(r.body) as Map<String, dynamic>;
        return {'id': 't1', ...b};
      },
    });
    final session = ApiSession(api: rec.api);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: session,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => Center(
                child: ElevatedButton(
                  onPressed: () =>
                      showNewTransactionDialog(c, initialCycleId: 'c1'),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('บันทึกรายรับ–รายจ่าย'), findsOneWidget);
    expect(find.textContaining('รอบ 1'), findsWidgets);

    // Submit with empty fields → validation errors, no request.
    await tester.tap(find.widgetWithText(FilledButton, 'บันทึกรายการ'));
    await tester.pump();
    expect(find.text('กรอกจำนวนเงินมากกว่า 0'), findsOneWidget);
    expect(find.text('ชื่อรายการ'), findsNothing);
    expect(find.text('หมวดหมู่'), findsOneWidget);
    expect(find.text('โน้ตเพิ่มเติม'), findsOneWidget);
    expect(rec.bodiesFor('POST /api/v1/transactions'), isEmpty);

    final fields = find.byType(TextFormField);
    expect(fields, findsAtLeast(2));
    // 0 = amount, 1 = optional note (blank → category is used as item).
    await tester.enterText(fields.at(0), '1500');
    await tester.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, -220),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('เมล็ดพันธุ์'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'บันทึกรายการ'));
    await tester.pumpAndSettle();

    expect(find.text('บันทึกรายการแล้ว'), findsOneWidget);
    final body = rec.bodiesFor('POST /api/v1/transactions').single;
    expect(body['type'], 'expense');
    expect(body['category'], 'เมล็ดพันธุ์');
    expect(body['item'], 'เมล็ดพันธุ์');
    expect(body['amount'], 1500);
    expect(body['cycleId'], 'c1');
    expect(body['date'], ThaiDate.toIsoDate(DateTime.now()));

    await tester.tap(find.text('ดูรายการ'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('fuel quick form shows previous odometer helper and saves '
      'odometer', (tester) async {
    final rec = _Recorder({
      'GET /api/v1/vehicles': (_) => [
        {'id': 'v1', 'name': 'รถไถ Kubota', 'category': 'รถไถ'},
      ],
      'GET /api/v1/fuel-records': (_) => [
        {
          'id': 'f0',
          'vehicleId': 'v1',
          'date': '2026-12-10',
          'fuelType': 'ดีเซล',
          'amount': 900,
          'details': null,
          'odometer': 12000,
        },
      ],
      'POST /api/v1/fuel-records': (r) {
        final b = jsonDecode(r.body) as Map<String, dynamic>;
        return {'id': 'f1', ...b};
      },
    });
    final session = ApiSession(api: rec.api);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: session,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => Center(
                child: ElevatedButton(
                  onPressed: () => showNewFuelDialog(c),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('บันทึกการเติมน้ำมัน'), findsWidgets);
    await tester.tap(find.text('รายละเอียดเพิ่มเติม (ไม่บังคับ)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ครั้งก่อน 12,000 กม.'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '500');
    await tester.enterText(fields.at(3), '12500');
    await tester.pump();
    expect(find.textContaining('น้อยกว่าครั้งก่อน'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'บันทึกการเติมน้ำมัน'));
    await tester.pumpAndSettle();

    expect(find.text('บันทึกการเติมน้ำมันแล้ว'), findsOneWidget);
    final body = rec.bodiesFor('POST /api/v1/fuel-records').single;
    expect(body['vehicleId'], 'v1');
    expect(body['fuelType'], 'ดีเซล');
    expect(body['amount'], 500);
    expect(body['odometer'], 12500);
    expect(body['date'], ThaiDate.toIsoDate(DateTime.now()));
  });

  testWidgets('inspection quick form requires full checklist and saves '
      'all-normal checks', (tester) async {
    final rec = _Recorder({
      'GET /api/v1/plots': (_) => [
        {'id': 'p1', 'name': 'แปลงนา 3', 'area': 5.5, 'soil': 'ดินร่วน'},
      ],
      'GET /api/v1/cycles': (_) => [_cycleJson('c1', 'p1')],
      'POST /api/v1/field-inspections': (r) {
        final b = jsonDecode(r.body) as Map<String, dynamic>;
        return {
          'id': 'fi1',
          ...b,
          'followUpRequired': b['followUpRequired'] ?? false,
        };
      },
    });
    final session = ApiSession(api: rec.api);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: session,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => Center(
                child: ElevatedButton(
                  onPressed: () =>
                      showNewFieldInspectionDialog(c, initialCycleId: 'c1'),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('ตรวจแปลง'), findsWidgets);
    expect(find.text('ทุกรายการปกติ'), findsNothing);
    expect(find.text('ยังไม่ได้ตรวจ 4 ข้อ (กดเพื่อเปิด)'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'บันทึกการตรวจ'));
    await tester.pumpAndSettle();
    expect(
      find.text('ตรวจเช็กลิสต์ให้ครบทั้ง 4 ข้อก่อนบันทึก'),
      findsOneWidget,
    );
    expect(rec.bodiesFor('POST /api/v1/field-inspections'), isEmpty);

    await tester.ensureVisible(find.text('ทุกรายการปกติ'));
    await tester.pump();
    await tester.tap(find.text('ทุกรายการปกติ'));
    await tester.pump();
    expect(find.text('4/4 ปกติ'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'บันทึกการตรวจ'));
    await tester.pumpAndSettle();

    expect(find.text('บันทึกการตรวจแปลงแล้ว'), findsOneWidget);
    final body = rec.bodiesFor('POST /api/v1/field-inspections').single;
    expect(body['plotId'], 'p1');
    expect(body['cycleId'], 'c1');
    expect(body['overallStatus'], 'good');
    expect(body['inspectionDate'], ThaiDate.toIsoDate(DateTime.now()));
    expect(body['checklist'], {
      'cropHealth': true,
      'soilMoisture': true,
      'pests': true,
      'irrigation': true,
    });
    expect(body['followUpRequired'], false);
    expect(body.containsKey('followUpDate'), isFalse);

    await tester.tap(find.text('ดูรายการ'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });
}
