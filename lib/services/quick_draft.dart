import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Tiny persisted draft store for quick-entry forms (survives app restarts).
class QuickDraft {
  static String _k(String key) => 'farmer_draft_$key';

  static Future<Map<String, dynamic>?> load(String key) async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_k(key));
      if (raw == null || raw.isEmpty) return null;
      final data = jsonDecode(raw);
      return data is Map ? Map<String, dynamic>.from(data) : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(String key, Map<String, dynamic> data) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_k(key), jsonEncode(data));
    } catch (_) {}
  }

  static Future<void> clear(String key) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_k(key));
    } catch (_) {}
  }
}

/// Debounced draft writer; disabled for edit forms and while a draft restores.
class DraftWriter {
  DraftWriter(this.key);
  final String key;
  Timer? _timer;
  Map<String, dynamic>? _pending;
  bool enabled = false;
  bool _cleared = false;

  void schedule(Map<String, dynamic> Function() build) {
    if (!enabled || _cleared) return;
    _pending = build();
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 350), _flush);
  }

  void _flush() {
    final data = _pending;
    _pending = null;
    if (data != null && !_cleared) QuickDraft.save(key, data);
  }

  Future<void> clear() async {
    _cleared = true;
    _timer?.cancel();
    _pending = null;
    await QuickDraft.clear(key);
  }

  /// Re-enable saving after a successful save / reset.
  void reset() {
    _cleared = false;
    _pending = null;
    _timer?.cancel();
  }

  void dispose() {
    _timer?.cancel();
    if (_pending != null && !_cleared) {
      final data = _pending!;
      _pending = null;
      QuickDraft.save(key, data);
    }
  }
}
