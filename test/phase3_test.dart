import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:farmer/models/api_models.dart';
import 'package:farmer/providers/category_provider.dart';
import 'package:farmer/screens/cycles_screen.dart';
import 'package:farmer/screens/fuel_management_screen.dart';
import 'package:farmer/services/api_session.dart';
import 'package:farmer/services/farmer_api.dart';
import 'package:farmer/utils/thai_date.dart';
import 'package:farmer/utils/uuid.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('newUuidV4 returns unique RFC4122 v4 ids', () {
    final ids = List.generate(50, (_) => newUuidV4());
    expect(ids.toSet(), hasLength(50));
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    expect(ids.every(pattern.hasMatch), isTrue);
  });

  testWidgets('fuel form auto-calculates amount from liters × price and '
      'sends liters/pricePerLiter', (tester) async {
    final rec = _Recorder({
      'GET /api/v1/vehicles': (_) => [
        {'id': 'v1', 'name': 'รถไถ Kubota', 'category': 'รถไถ'},
      ],
      'GET /api/v1/fuel-records': (_) => [],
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
    await tester.tap(find.text('รายละเอียดเพิ่มเติม (ไม่บังคับ)'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    expect(fields, findsAtLeast(4));
    // 0 = amount, 1 = liters, 2 = price per liter, 3 = odometer.
    await tester.enterText(fields.at(1), '20');
    await tester.enterText(fields.at(2), '35');
    await tester.pump();
    expect(find.textContaining('= 700 บาท'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'บันทึกการเติมน้ำมัน'));
    await tester.pumpAndSettle();
    expect(find.text('บันทึกการเติมน้ำมันแล้ว'), findsOneWidget);
    final body = rec.bodiesFor('POST /api/v1/fuel-records').single;
    expect(body['amount'], 700);
    expect(body['liters'], 20);
    expect(body['pricePerLiter'], 35);
    expect(body['date'], ThaiDate.toIsoDate(DateTime.now()));
  });

  testWidgets('cycle form sends date-only startDate and phase 3 optional '
      'fields', (tester) async {
    Map<String, dynamic>? result;
    final session = ApiSession(api: _Recorder({}).api);
    final cat = CategoryProvider(session)
      ..cropTypes = ['ข้าว']
      ..plantingTypes = ['หว่าน'];
    final plot = Plot(
      id: 'p1',
      name: 'แปลงนา 3',
      area: 5.5,
      soil: 'ดินร่วน',
      imageUrl: null,
    );
    final existing = ProductionCycle(
      id: 'c1',
      name: 'รอบเดิม',
      plotId: 'p1',
      plotName: 'แปลงนา 3',
      cropType: 'ข้าว',
      variety: 'กข6',
      plantingMethod: 'หว่าน',
      startDate: DateTime(2026, 10, 1),
      status: 'active',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: cat,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => ElevatedButton(
                onPressed: () async {
                  result = await showDialog<Map<String, dynamic>>(
                    context: c,
                    builder: (_) =>
                        CycleFormDialog(plots: [plot], cycle: existing),
                  );
                },
                child: const Text('open-cycle'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open-cycle'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    expect(fields, findsAtLeast(4));
    // 0 = name, 1 = variety, 2 = yield amount, 3 = budget.
    await tester.enterText(fields.at(2), '500');
    await tester.enterText(fields.at(3), '12000');
    await tester.pump();
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'บันทึก'));
    await tester.tap(find.widgetWithText(FilledButton, 'บันทึก'));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!['startDate'], ThaiDate.toIsoDate(DateTime(2026, 10, 1)));
    expect(
      result!['startDate'].toString(),
      matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')),
    );
    expect(result!['yieldAmount'], 500);
    expect(result!['yieldUnit'], 'กก.');
    expect(result!['budgetAmount'], 12000);
  });
}
