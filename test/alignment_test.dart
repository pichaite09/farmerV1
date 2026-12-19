import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:farmer/models/api_models.dart';
import 'package:farmer/screens/schedule_screen.dart';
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
        child: MaterialApp(
          home: TaskDialog(
            cycles: const [],
            activityCategories: const ['เตรียมดิน', 'ใส่ปุ๋ย'],
            drone: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('ชื่องาน'), findsOneWidget);
    expect(find.byKey(const ValueKey('task-name-เตรียมดิน')), findsOneWidget);
    expect(find.byKey(const ValueKey('task-name-ใส่ปุ๋ย')), findsOneWidget);
    expect(find.text('รอบการผลิต'), findsNothing);
    expect(find.textContaining('ไม่ผูกกับรอบการผลิต'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('task-name-ใส่ปุ๋ย')));
    await tester.pump();
    final fields = find.byType(TextField);
    expect(fields, findsAtLeast(3));
    // 0 = area rai, 1 = amount, 2 = description.
    await tester.enterText(fields.at(0), '12.5');
    await tester.enterText(fields.at(1), '3500');
    await tester.tap(find.widgetWithText(FilledButton, 'บันทึก'));
    await tester.pumpAndSettle();

    expect(requests, hasLength(1));
    final r = requests.single;
    expect(r.method, 'POST');
    expect(r.url.path, '/api/v1/tasks');
    final body = jsonDecode(r.body) as Map<String, dynamic>;
    expect(body['name'], 'ใส่ปุ๋ย');
    expect(body['kind'], 'drone');
    expect(body['areaRai'], 12.5);
    expect(body['amount'], 3500);
    expect(body['status'], 'pending');
    expect(body.containsKey('cycleId'), isFalse);
  });
}
