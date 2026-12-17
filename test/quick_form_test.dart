import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:farmer/models/api_models.dart';
import 'package:farmer/providers/active_cycle.dart';
import 'package:farmer/services/api_session.dart';
import 'package:farmer/widgets/quick_form.dart';

ProductionCycle _cycle(String id, String status, {String plot = 'p1'}) =>
    ProductionCycle(
      id: id,
      name: 'รอบ $id',
      plotId: plot,
      plotName: 'แปลง $plot',
      cropType: 'ข้าว',
      variety: 'กข6',
      plantingMethod: 'หว่าน',
      startDate: DateTime(2026),
      status: status,
    );

void main() {
  test('ActiveCycleController prefers selected, then active, then first', () {
    final c = ActiveCycleController(ApiSession());
    expect(c.active, isNull);
    c.cycles = [_cycle('done', 'completed'), _cycle('grow', 'active')];
    expect(c.active?.id, 'grow');
    c.selectedId = 'done';
    expect(c.active?.id, 'done');
    c.selectedId = 'missing';
    expect(c.active?.id, 'grow');
  });

  testWidgets('QuickChips selects and reports a value', (tester) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => QuickChips(
              options: const ['ใส่ปุ๋ย', 'ฉีดยา', 'เก็บเกี่ยว'],
              value: picked,
              onChanged: (v) => setState(() => picked = v),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ฉีดยา'));
    await tester.pump();
    expect(picked, 'ฉีดยา');
    expect(tester.takeException(), isNull);
  });

  testWidgets('QuickDateChips shortcuts yesterday and today', (tester) async {
    DateTime? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QuickDateChips(
            value: DateTime.now(),
            onChanged: (d) => picked = d,
          ),
        ),
      ),
    );
    await tester.tap(find.text('เมื่อวาน'));
    await tester.pump();
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    expect(picked?.day, yesterday.day);
  });

  testWidgets('QuickFormFrame shows context chip and fires submit', (
    tester,
  ) async {
    var tapped = 0;
    var submitted = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: QuickFormFrame(
          title: 'ฟอร์มทดสอบ',
          contextIcon: Icons.agriculture_outlined,
          contextLabel: 'รอบการผลิต',
          contextValue: 'แปลง 1 • รอบ 1',
          onContextTap: () => tapped++,
          submitLabel: 'บันทึกกิจกรรม',
          onSubmit: () => submitted++,
          footerCaption: 'แนบรูปได้หลังบันทึก',
          children: const [
            QuickSection(label: 'ประเภทกิจกรรม', child: Text('เนื้อหา')),
          ],
        ),
      ),
    );
    expect(find.text('แปลง 1 • รอบ 1'), findsOneWidget);
    await tester.tap(find.text('แปลง 1 • รอบ 1'));
    await tester.tap(find.text('บันทึกกิจกรรม'));
    await tester.pump();
    expect(tapped, 1);
    expect(submitted, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Saved sheet returns again or view', (tester) async {
    QuickSavedAction? action;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                action = await showQuickSavedSheet(
                  context,
                  title: 'บันทึกกิจกรรมแล้ว',
                  subtitle: 'แปลง 1 • รอบ 1',
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('บันทึกต่อ'), findsOneWidget);
    await tester.tap(find.text('บันทึกต่อ'));
    await tester.pumpAndSettle();
    expect(action, QuickSavedAction.again);
  });
}
