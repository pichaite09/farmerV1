import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/api_models.dart';
import '../services/api_session.dart';

/// Holds the farmer's current production cycle ("รอบปัจจุบัน") used as the
/// default context for every quick-entry form.
class ActiveCycleController extends ChangeNotifier {
  ActiveCycleController(this.session);
  final ApiSession session;
  static const prefKey = 'farmer_active_cycle_id';

  List<ProductionCycle> cycles = [];
  String? selectedId;
  bool loading = false;
  bool loaded = false;

  /// Selected cycle, falling back to the first active cycle, then any cycle.
  ProductionCycle? get active {
    if (cycles.isEmpty) return null;
    final id = selectedId;
    if (id != null) {
      final match = cycles.where((c) => c.id == id).firstOrNull;
      if (match != null) return match;
    }
    return cycles.where((c) => c.status == 'active').firstOrNull ??
        cycles.first;
  }

  Future<void> load() async {
    if (loading) return;
    loading = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      selectedId = prefs.getString(prefKey);
    } catch (_) {}
    try {
      cycles = await session.api.cycles();
      loaded = true;
    } catch (_) {
      // keep previous list on transient errors
    }
    loading = false;
    notifyListeners();
  }

  Future<void> select(String? id) async {
    selectedId = id;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (id == null) {
        await prefs.remove(prefKey);
      } else {
        await prefs.setString(prefKey, id);
      }
    } catch (_) {}
  }
}
