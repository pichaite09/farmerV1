import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:farmer/models/api_models.dart';
import 'package:farmer/screens/schedule_screen.dart';
import 'package:farmer/widgets/photo_preview.dart';
import 'package:farmer/services/api_session.dart';
import 'package:farmer/services/farmer_api.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('task dialog creates drone task without cycle', (tester) async {
    final requests = <http.Request>[];
    final api = FarmerApi(
      baseUrl: 'http://test',
      client: _FakeClient((req) async {
        final r = req as http.Request;
        requests.add(r);
        final b = jsonDecode(r.body) as Map<String, dynamic>;
        return _jsonResponse(200, {'id': 'd1', ...b});
      }),
    );
    final session = ApiSession(api: api);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: session,
        child: const MaterialApp(home: DroneTaskDialog()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('เพิ่มบินโดรน'), findsOneWidget);
    expect(find.text('ชื่อ'), findsOneWidget);
    expect(find.byKey(const ValueKey('task-name-เตรียมดิน')), findsNothing);
    expect(find.byKey(const ValueKey('task-name-ใส่ปุ๋ย')), findsNothing);
    expect(find.text('ชื่องาน'), findsNothing);
    expect(find.text('รอบการผลิต'), findsNothing);
    expect(find.text('สถานะ'), findsNothing);
    expect(find.textContaining('ไม่ผูกกับรอบการผลิต'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('drone-name')),
      'บินโดรนแปลงนา 3',
    );
    await tester.enterText(find.byKey(const Key('drone-area')), '12.5');
    await tester.enterText(find.byKey(const Key('drone-amount')), '3500');
    await tester.tap(find.widgetWithText(FilledButton, 'บันทึก'));
    await tester.pumpAndSettle();

    expect(requests, hasLength(1));
    final r = requests.single;
    expect(r.method, 'POST');
    expect(r.url.path, '/api/v1/tasks');
    final body = jsonDecode(r.body) as Map<String, dynamic>;
    expect(body['name'], 'บินโดรนแปลงนา 3');
    expect(body['kind'], 'drone');
    expect(body['areaRai'], 12.5);
    expect(body['amount'], 3500);
    expect(body['status'], 'pending');
    expect(body.containsKey('cycleId'), isFalse);
  });

  testWidgets('task dialog is separate from drone and uses category chips', (
    tester,
  ) async {
    final requests = <http.Request>[];
    final api = FarmerApi(
      baseUrl: 'http://test',
      client: _FakeClient((req) async {
        final r = req as http.Request;
        requests.add(r);
        final b = jsonDecode(r.body) as Map<String, dynamic>;
        return _jsonResponse(200, {'id': 't1', ...b});
      }),
    );
    final session = ApiSession(api: api);
    final cycle = ProductionCycle(
      id: 'c1',
      name: 'รอบ 1',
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
        value: session,
        child: MaterialApp(
          home: TaskDialog(
            cycles: [cycle],
            activityCategories: const ['เตรียมดิน', 'ใส่ปุ๋ย'],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('เพิ่มงาน'), findsOneWidget);
    expect(find.text('บินโดรน'), findsNothing);
    expect(find.text('งานทั่วไป'), findsNothing);
    expect(find.text('สถานะ'), findsNothing);
    expect(find.byKey(const ValueKey('task-name-เตรียมดิน')), findsOneWidget);
    expect(find.byKey(const ValueKey('task-name-ใส่ปุ๋ย')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('task-name-ใส่ปุ๋ย')));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'บันทึก'));
    await tester.pumpAndSettle();
    expect(requests, hasLength(1));
    final body = jsonDecode(requests.single.body) as Map<String, dynamic>;
    expect(requests.single.method, 'POST');
    expect(requests.single.url.path, '/api/v1/tasks');
    expect(body['name'], 'ใส่ปุ๋ย');
    expect(body['cycleId'], 'c1');
    expect(body['status'], 'pending');
    expect(body.containsKey('areaRai'), isFalse);
    expect(body.containsKey('amount'), isFalse);
  });


  testWidgets('photo preview dialog opens a larger image and closes', (
    tester,
  ) async {
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => ElevatedButton(
              onPressed: () =>
                  showPhotoPreview(c, png, title: 'งานทดสอบ'),
              child: const Text('open-photo'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open-photo'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('photo-preview-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('photo-preview-image')), findsOneWidget);
    expect(find.text('งานทดสอบ'), findsOneWidget);
    await tester.tap(find.byTooltip('ปิด'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('photo-preview-dialog')), findsNothing);
  });
}
