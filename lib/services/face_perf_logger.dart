// lib/services/face_perf_logger.dart
// ─────────────────────────────────────────────────────────────────────────────
// Lightweight performance logger for face registration & verification flows.
// Toggle with: flutter run --dart-define=FACE_PERF=true
// All methods are no-ops in production builds.
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

class FacePerfLogger {
  static const bool _enabled = bool.fromEnvironment(
    'FACE_PERF',
    defaultValue: false,
  );

  final String _flowName; // 'registration' | 'verification'
  final Map<String, int> _starts = {}; // stage → epoch ms at start
  final Map<String, int> _durations = {}; // stage → elapsed ms
  final List<String> _order = []; // insertion order for report

  FacePerfLogger(this._flowName);

  // ── Public API ──────────────────────────────────────────────────────────────

  /// Mark the start of a stage.
  void begin(String stage) {
    if (!_enabled) return;
    _starts[stage] = DateTime.now().millisecondsSinceEpoch;
    if (!_order.contains(stage)) _order.add(stage);
  }

  /// Mark the end of a stage. Safe to call even if begin() was skipped.
  void end(String stage) {
    if (!_enabled) return;
    final start = _starts[stage];
    if (start == null) return;
    _durations[stage] = DateTime.now().millisecondsSinceEpoch - start;
  }

  /// Record a one-shot instant (no begin/end pair needed).
  void mark(String label) {
    if (!_enabled) return;
    begin(label);
    end(label);
    _durations[label] = 0; // zero-duration marker for timeline
  }

  /// Print a formatted report to debugPrint and write a JSONL line to disk.
  Future<void> report() async {
    if (!_enabled) return;

    final total = _durations['total'] ?? 0;

    debugPrint('');
    debugPrint('══════════════════════════════════════════');
    debugPrint('  FacePerf [$_flowName]  total: ${total}ms');
    debugPrint('──────────────────────────────────────────');
    for (final stage in _order) {
      final ms = _durations[stage] ?? -1;
      final bar = _bar(ms, total);
      debugPrint('  ${stage.padRight(32)} $bar  ${ms}ms');
    }
    debugPrint('══════════════════════════════════════════');
    debugPrint('');

    await _writeToDisk();
  }

  // ── Percentile helper (call after collecting multiple runs) ─────────────────

  /// Given a list of duration maps (one per run), compute p50/p95/p99
  /// for every stage and print a summary table.
  static void aggregateRuns(String flowName, List<Map<String, int>> runs) {
    if (!_enabled || runs.isEmpty) return;

    final stages = runs.first.keys.toList();

    debugPrint('');
    debugPrint('══════════════════════════════════════════');
    debugPrint('  FacePerf AGGREGATE [$flowName]  n=${runs.length}');
    debugPrint('  ${_col('stage', 32)}  p50    p95    p99');
    debugPrint('──────────────────────────────────────────');

    for (final stage in stages) {
      final values = runs.map((r) => r[stage] ?? 0).toList()..sort();

      debugPrint(
        '  ${_col(stage, 32)}'
        '  ${_pct(values, 0.50).toString().padLeft(5)}ms'
        '  ${_pct(values, 0.95).toString().padLeft(5)}ms'
        '  ${_pct(values, 0.99).toString().padLeft(5)}ms',
      );
    }
    debugPrint('══════════════════════════════════════════');
    debugPrint('');
  }

  /// Expose the current duration snapshot for aggregation.
  Map<String, int> get snapshot => Map.unmodifiable(_durations);

  // ── Private ─────────────────────────────────────────────────────────────────

  String _bar(int ms, int total) {
    if (total == 0 || ms <= 0) return '          ';
    final filled = ((ms / total) * 10).round().clamp(0, 10);
    return ('█' * filled).padRight(10);
  }

  static String _col(String s, int width) =>
      s.length >= width ? s.substring(0, width) : s.padRight(width);

  static int _pct(List<int> sorted, double p) {
    if (sorted.isEmpty) return 0;
    final idx = ((sorted.length - 1) * p).round();
    return sorted[idx];
  }

  Future<void> _writeToDisk() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/face_perf_${_flowName}.jsonl');
      final entry = {
        'flow': _flowName,
        'ts': DateTime.now().toIso8601String(),
        'durations': _durations,
      };
      await file.writeAsString('${jsonEncode(entry)}\n', mode: FileMode.append);
    } catch (e) {
      debugPrint('⚠️ FacePerfLogger write failed: $e');
    }
  }
}
