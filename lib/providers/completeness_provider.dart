import 'package:flutter/foundation.dart';
import '../models/api_models.dart';
import '../services/api_session.dart';
import '../utils/thai_date.dart';

class CompletenessGap {
  final String componentKey;
  final String title;
  final String actionLabel;
  final String target;
  final String? refId;
  final int impact;
  const CompletenessGap({
    required this.componentKey,
    required this.title,
    required this.actionLabel,
    required this.target,
    this.refId,
    this.impact = 0,
  });
}

class CompletenessComponent {
  final String key;
  final String label;
  final int weight;
  final int done;
  final int total;
  const CompletenessComponent({
    required this.key,
    required this.label,
    required this.weight,
    required this.done,
    required this.total,
  });
  double get ratio => total <= 0 ? 0 : (done / total).clamp(0.0, 1.0);
  int get points => (weight * ratio).round();
}

class CompletenessResult {
  final int score;
  final List<CompletenessComponent> components;
  final List<CompletenessGap> gaps;
  final Set<String> plotsWithImage;
  const CompletenessResult({
    required this.score,
    required this.components,
    required this.gaps,
    required this.plotsWithImage,
  });
  static const empty = CompletenessResult(
    score: 0,
    components: [],
    gaps: [],
    plotsWithImage: {},
  );
}

String _cleanStr(dynamic v) => v == null ? '' : v.toString().trim();

/// Pure, testable farm completeness calculation (weights sum to 100).
CompletenessResult computeCompleteness({
  required List<Plot> plots,
  required List<Vehicle> vehicles,
  required List<FuelRecord> fuelRecords,
  required List<FieldInspection> inspections,
  required List<Activity> activities,
  required List<FarmerTransaction> transactions,
  required List<ProductionCycle> cycles,
  required Set<String> plotsWithImage,
}) {
  final components = <CompletenessComponent>[];
  final gaps = <CompletenessGap>[];

  // 1) Plot photos (15)
  final plotsDone = plots.where((p) => plotsWithImage.contains(p.id)).length;
  final plotsTotal = plots.isEmpty ? 1 : plots.length;
  components.add(
    CompletenessComponent(
      key: 'plots',
      label: 'รูปแปลงเกษตร',
      weight: 15,
      done: plotsDone,
      total: plotsTotal,
    ),
  );
  if (plots.isEmpty) {
    gaps.add(
      const CompletenessGap(
        componentKey: 'plots',
        title: 'ยังไม่มีแปลงเกษตร',
        actionLabel: 'เพิ่มแปลง',
        target: 'new_plot',
        impact: 15,
      ),
    );
  } else {
    for (final p in plots.where((p) => !plotsWithImage.contains(p.id))) {
      gaps.add(
        CompletenessGap(
          componentKey: 'plots',
          title: '${p.name} · ยังไม่มีรูปแปลง',
          actionLabel: 'เพิ่มรูป',
          target: 'plot_photo',
          refId: p.id,
          impact: 15,
        ),
      );
    }
  }

  // 2) Vehicle registration / colour (15)
  bool vehicleComplete(Vehicle v) =>
      _cleanStr(v.licensePlate).isNotEmpty && _cleanStr(v.color).isNotEmpty;
  final vehDone = vehicles.where(vehicleComplete).length;
  final vehTotal = vehicles.isEmpty ? 1 : vehicles.length;
  components.add(
    CompletenessComponent(
      key: 'vehicles',
      label: 'ข้อมูลยานพาหนะ',
      weight: 15,
      done: vehDone,
      total: vehTotal,
    ),
  );
  if (vehicles.isEmpty) {
    gaps.add(
      const CompletenessGap(
        componentKey: 'vehicles',
        title: 'ยังไม่มียานพาหนะ',
        actionLabel: 'เพิ่ม',
        target: 'new_vehicle',
        impact: 15,
      ),
    );
  } else {
    for (final v in vehicles.where((v) => !vehicleComplete(v))) {
      gaps.add(
        CompletenessGap(
          componentKey: 'vehicles',
          title: '${v.name} · ไม่มีเลขทะเบียน/สี',
          actionLabel: 'แก้ไข',
          target: 'vehicle',
          refId: v.id,
          impact: 15,
        ),
      );
    }
  }

  // 3) Fuel odometer (20)
  final vehicleNames = {for (final v in vehicles) v.id: v.name};
  final fuelDone = fuelRecords.where((r) => (r.odometer ?? 0) > 0).length;
  final fuelTotal = fuelRecords.isNotEmpty
      ? fuelRecords.length
      : (vehicles.isNotEmpty ? vehicles.length : 1);
  components.add(
    CompletenessComponent(
      key: 'fuel',
      label: 'เลขไมล์การเติมน้ำมัน',
      weight: 20,
      done: fuelDone,
      total: fuelTotal,
    ),
  );
  if (fuelRecords.isEmpty) {
    if (vehicles.isEmpty) {
      gaps.add(
        const CompletenessGap(
          componentKey: 'fuel',
          title: 'ยังไม่มีการบันทึกการเติมน้ำมัน',
          actionLabel: 'เพิ่ม',
          target: 'new_fuel',
          impact: 20,
        ),
      );
    } else {
      for (final v in vehicles) {
        gaps.add(
          CompletenessGap(
            componentKey: 'fuel',
            title: '${v.name} · ยังไม่ได้บันทึกเลขไมล์',
            actionLabel: 'เพิ่ม',
            target: 'new_fuel',
            refId: v.id,
            impact: 20,
          ),
        );
      }
    }
  } else {
    for (final r in fuelRecords.where((r) => (r.odometer ?? 0) <= 0)) {
      final name = vehicleNames[r.vehicleId] ?? 'ไม่พบยานพาหนะ';
      gaps.add(
        CompletenessGap(
          componentKey: 'fuel',
          title: '$name · ยังไม่ได้บันทึกเลขไมล์ (${ThaiDate.format(r.date)})',
          actionLabel: 'เพิ่ม',
          target: 'fuel',
          refId: r.id,
          impact: 20,
        ),
      );
    }
  }

  // 4) Inspection checklist (15)
  final plotNames = {for (final p in plots) p.id: p.name};
  bool inspectionComplete(FieldInspection i) => i.checklist.isNotEmpty;
  final inspDone = inspections.where(inspectionComplete).length;
  final inspTotal = inspections.isEmpty ? 1 : inspections.length;
  components.add(
    CompletenessComponent(
      key: 'inspections',
      label: 'เช็กลิสต์ตรวจแปลง',
      weight: 15,
      done: inspDone,
      total: inspTotal,
    ),
  );
  if (inspections.isEmpty) {
    gaps.add(
      const CompletenessGap(
        componentKey: 'inspections',
        title: 'ยังไม่มีผลตรวจแปลง',
        actionLabel: 'ตรวจ',
        target: 'new_inspection',
        impact: 15,
      ),
    );
  } else {
    for (final i in inspections.where((i) => !inspectionComplete(i))) {
      final name = plotNames[i.plotId] ?? 'ไม่ระบุแปลง';
      gaps.add(
        CompletenessGap(
          componentKey: 'inspections',
          title: '$name · เช็กลิสต์ยังว่าง',
          actionLabel: 'ตรวจ',
          target: 'inspection',
          refId: i.id,
          impact: 15,
        ),
      );
    }
  }

  // 5) Transactions linked to a cycle (20)
  final txDone = transactions.where((t) => t.cycleId != null).length;
  final txTotal = transactions.isEmpty ? 1 : transactions.length;
  components.add(
    CompletenessComponent(
      key: 'transactions',
      label: 'รายการเงินผูกกับรอบ',
      weight: 20,
      done: txDone,
      total: txTotal,
    ),
  );
  if (transactions.isEmpty) {
    gaps.add(
      const CompletenessGap(
        componentKey: 'transactions',
        title: 'ยังไม่มีรายการการเงิน',
        actionLabel: 'เพิ่มรายการ',
        target: 'new_tx',
        impact: 20,
      ),
    );
  } else {
    for (final t in transactions.where((t) => t.cycleId == null)) {
      gaps.add(
        CompletenessGap(
          componentKey: 'transactions',
          title: '${t.item} · ยังไม่ผูกรอบ',
          actionLabel: 'เลือกรอบ',
          target: 'tx',
          refId: t.id,
          impact: 20,
        ),
      );
    }
  }

  // 6) Activity descriptions (15)
  bool activityComplete(Activity a) => (a.description ?? '').trim().isNotEmpty;
  final actDone = activities.where(activityComplete).length;
  final actTotal = activities.isEmpty ? 1 : activities.length;
  components.add(
    CompletenessComponent(
      key: 'activities',
      label: 'รายละเอียดกิจกรรม',
      weight: 15,
      done: actDone,
      total: actTotal,
    ),
  );
  if (activities.isEmpty) {
    gaps.add(
      const CompletenessGap(
        componentKey: 'activities',
        title: 'ยังไม่มีกิจกรรมในรอบการผลิต',
        actionLabel: 'เพิ่มกิจกรรม',
        target: 'new_activity',
        impact: 15,
      ),
    );
  } else {
    for (final a in activities.where((a) => !activityComplete(a))) {
      gaps.add(
        CompletenessGap(
          componentKey: 'activities',
          title: '${a.type} · ยังไม่มีรายละเอียดกิจกรรม',
          actionLabel: 'แก้ไข',
          target: 'activity',
          refId: a.id,
          impact: 15,
        ),
      );
    }
  }

  var points = 0.0;
  for (final c in components) {
    points += c.weight * c.ratio;
  }
  var score = points.round().clamp(0, 100);
  gaps.sort((a, b) => b.impact.compareTo(a.impact));
  return CompletenessResult(
    score: score,
    components: List.unmodifiable(components),
    gaps: List.unmodifiable(gaps),
    plotsWithImage: Set.unmodifiable(plotsWithImage),
  );
}

class CompletenessController extends ChangeNotifier {
  CompletenessController(this.session);
  final ApiSession session;

  CompletenessResult result = CompletenessResult.empty;
  List<Plot> plots = const [];
  List<Vehicle> vehicles = const [];
  List<FuelRecord> fuelRecords = const [];
  List<FieldInspection> inspections = const [];
  List<Activity> activities = const [];
  List<FarmerTransaction> transactions = const [];
  List<ProductionCycle> cycles = const [];
  bool loading = false;
  bool loaded = false;
  String? error;

  Future<void> load() async {
    if (loading) return;
    loading = true;
    notifyListeners();
    try {
      final api = session.api;
      final data = await Future.wait<dynamic>([
        api.plots(),
        api.vehicles(),
        api.fuelRecords(),
        api.fieldInspections(),
        api.activities(),
        api.transactions(),
        api.cycles(),
      ]);
      final p = data[0] as List<Plot>;
      final v = data[1] as List<Vehicle>;
      final f = data[2] as List<FuelRecord>;
      final i = data[3] as List<FieldInspection>;
      final a = data[4] as List<Activity>;
      final t = data[5] as List<FarmerTransaction>;
      final c = data[6] as List<ProductionCycle>;
      final withImage = <String>{};
      await Future.wait(
        p.map((plot) async {
          var has = _cleanStr(plot.imageUrl).isNotEmpty;
          if (!has) {
            try {
              final atts = await api.attachments('plot', plot.id);
              has = atts.isNotEmpty;
            } catch (_) {}
          }
          if (has) withImage.add(plot.id);
        }),
      );
      plots = p;
      vehicles = v;
      fuelRecords = f;
      inspections = i;
      activities = a;
      transactions = t;
      cycles = c;
      result = computeCompleteness(
        plots: p,
        vehicles: v,
        fuelRecords: f,
        inspections: i,
        activities: a,
        transactions: t,
        cycles: c,
        plotsWithImage: withImage,
      );
      loaded = true;
      error = null;
    } catch (e) {
      error = e.toString();
    }
    loading = false;
    notifyListeners();
  }
}
