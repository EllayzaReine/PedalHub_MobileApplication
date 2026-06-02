// lib/dev/services/geodesic_service.dart

import 'dart:math';
import '../models/test_location_record.dart';

/// Pure math utilities — no Flutter dependencies.
class GeodesicService {
  static const double _earthRadiusMeters = 6371000.0;

  // ──────────────────────────────────────────────────────────
  // Haversine formula  →  distance in METRES
  // ──────────────────────────────────────────────────────────
  static double haversineMeters({
    required double lat1,
    required double lon1,
    required double lat2,
    required double lon2,
  }) {
    final dLat = _toRad(lat2 - lat1);
    final dLon = _toRad(lon2 - lon1);

    final a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRad(lat1)) * cos(_toRad(lat2)) * sin(dLon / 2) * sin(dLon / 2);

    final c = 2 * asin(sqrt(a));
    return _earthRadiusMeters * c;
  }

  static double _toRad(double deg) => deg * pi / 180.0;

  // ──────────────────────────────────────────────────────────
  // Statistical helpers
  // ──────────────────────────────────────────────────────────

  /// Mean of a list of doubles. Returns 0 if empty.
  static double mean(List<double> values) {
    if (values.isEmpty) return 0;
    return values.reduce((a, b) => a + b) / values.length;
  }

  /// Population standard deviation. Returns 0 if < 2 values.
  static double stddev(List<double> values) {
    if (values.length < 2) return 0;
    final m = mean(values);
    final variance =
        values.map((v) => pow(v - m, 2).toDouble()).reduce((a, b) => a + b) /
        values.length;
    return sqrt(variance);
  }

  // ──────────────────────────────────────────────────────────
  // Compute stats from a list of records
  // ──────────────────────────────────────────────────────────
  static EnvironmentStats computeStats({
    required String environment,
    required List<TestLocationRecord> records,
  }) {
    final totalAttempts = records.length;

    // ✅ Only records WITH GPS fix
    final fixRecords = records.where((r) => r.hasFix == true).toList();
    final fixCount = fixRecords.length;

    final gpsFixRate = totalAttempts == 0
        ? 0.0
        : (fixCount / totalAttempts) * 100.0;
    // ── Delay (only valid fixes)
    final List<double> delays = fixRecords
        .where((r) => r.delaySeconds != null)
        .map((r) => (r.delaySeconds ?? 0).toDouble())
        .toList();
    final avgDelay = delays.isEmpty ? 0.0 : mean(delays).toDouble();
    // ── Success rate (ONLY among fixes)
    final successCount = fixRecords.where((r) => r.success == true).length;

    final successRate = fixCount == 0 ? 0.0 : (successCount / fixCount) * 100.0;
    // ── Error stats (only fixes)
    final List<double> errors = fixRecords
        .where((r) => r.errorDistance != null)
        .map((r) => (r.errorDistance ?? 0).toDouble())
        .toList();

    final meanError = mean(errors);
    final stddevError = stddev(errors);

    return EnvironmentStats(
      environment: environment,
      totalTrials: totalAttempts,
      meanError: meanError,
      stddevError: stddevError,
      avgDelay: avgDelay,
      successRate: successRate,

      // ✅ NEW
      gpsFixRate: gpsFixRate,
      fixCount: fixCount,
      totalAttempts: totalAttempts,
    );
  }

  static String gpsQualityLabel(TestLocationRecord r) {
    final t = r.delaySeconds ?? 0.0;
    if (r.hasFix == true && t <= 3) {
      return "good";
    }

    if (r.hasFix == true && t <= 10) {
      return "medium";
    }

    if (r.hasFix == true) {
      return "weak";
    }

    if (t <= 10) {
      return "searching";
    }

    return "dead_zone";
  }

  // ──────────────────────────────────────────────────────────
  // Annotate a record with its error_distance given a reference
  // ──────────────────────────────────────────────────────────
  static double computeError({
    required TestLocationRecord record,
    required double referenceLat,
    required double referenceLon,
  }) {
    return haversineMeters(
      lat1: referenceLat,
      lon1: referenceLon,
      lat2: record.latitude,
      lon2: record.longitude,
    );
  }
}
