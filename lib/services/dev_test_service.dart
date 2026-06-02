// lib/dev/services/dev_test_service.dart

import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/test_location_record.dart';
import 'geodesic_service.dart';

class DevTestService {
  final SupabaseClient _client = Supabase.instance.client;
  static const String _table = 'bike_locations';
  RealtimeChannel? _channel;

  // ──────────────────────────────────────────────────────────
  // Fetch historical records for a given bike + environment
  // ──────────────────────────────────────────────────────────
  Future<List<TestLocationRecord>> fetchRecords({
    required int bikeId,
    required String environment,
    int limit = 200,
  }) async {
    final response = await _client
        .from(_table)
        .select()
        .eq('bike_id', bikeId)
        .eq('environment', environment)
        .not('sent_at', 'is', null)
        .order('created_at', ascending: false)
        .limit(limit);

    return (response as List)
        .map((e) => TestLocationRecord.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // ──────────────────────────────────────────────────────────
  // Real-time subscription — calls onNewRecord for each INSERT
  // ──────────────────────────────────────────────────────────
  void subscribeRealtime({
    required int bikeId,
    required void Function(TestLocationRecord) onNewRecord,
    required double? referenceLat,
    required double? referenceLon,
  }) {
    // Store the channel reference
    _channel = _client
        .channel('dev_bike_$bikeId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: _table,
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'bike_id',
            value: bikeId,
          ),
          callback: (payload) {
            final raw = payload.newRecord;
            if (raw.isEmpty) return;

            var record = TestLocationRecord.fromJson(raw);

            if (referenceLat != null && referenceLon != null) {
              final err = GeodesicService.computeError(
                record: record,
                referenceLat: referenceLat,
                referenceLon: referenceLon,
              );
              record = _patchError(record, err, referenceLat, referenceLon);
              _updateErrorDistance(record.id, err, referenceLat, referenceLon);
            }

            onNewRecord(record);
          },
        )
        .subscribe();
  }

  // ──────────────────────────────────────────────────────────
  // Persist reference + error_distance to database
  // ──────────────────────────────────────────────────────────
  Future<void> _updateErrorDistance(
    int id,
    double errorDistance,
    double refLat,
    double refLon,
  ) async {
    try {
      await _client
          .from(_table)
          .update({
            'error_distance': errorDistance,
            'reference_lat': refLat,
            'reference_lon': refLon,
          })
          .eq('id', id);
    } catch (_) {
      // Non-critical: already logged on UI
    }
  }

  // ──────────────────────────────────────────────────────────
  // Bulk update all records in an environment with error_distance
  // (call after user sets reference point)
  // ──────────────────────────────────────────────────────────
  Future<void> recomputeAllErrors({
    required int bikeId,
    required String environment,
    required double referenceLat,
    required double referenceLon,
    required List<TestLocationRecord> records,
  }) async {
    final futures = records.map((r) {
      final err = GeodesicService.computeError(
        record: r,
        referenceLat: referenceLat,
        referenceLon: referenceLon,
      );
      return _updateErrorDistance(r.id, err, referenceLat, referenceLon);
    });
    await Future.wait(futures);
  }

  // ──────────────────────────────────────────────────────────
  // Clear all test data for a given bike + environment
  // ──────────────────────────────────────────────────────────
  Future<void> clearTestData({
    required int bikeId,
    required String environment,
  }) async {
    await _client
        .from(_table)
        .delete()
        .eq('bike_id', bikeId)
        .eq('environment', environment)
        .not('sent_at', 'is', null);
  }

  void unsubscribe() {
    if (_channel != null) {
      _client.removeChannel(_channel!);
      _channel = null;
    }
  }

  // ──────────────────────────────────────────────────────────
  // Internal: patch errorDistance into record (record is final)
  // ──────────────────────────────────────────────────────────
  TestLocationRecord _patchError(
    TestLocationRecord r,
    double err,
    double refLat,
    double refLon,
  ) {
    return TestLocationRecord(
      id: r.id,
      bikeId: r.bikeId,
      latitude: r.latitude,
      longitude: r.longitude,
      speed: r.speed,
      sentAt: r.sentAt,
      delaySeconds: r.delaySeconds,
      success: r.success,
      environment: r.environment,
      referenceLat: refLat,
      referenceLon: refLon,
      errorDistance: err,

      // NEW
      hasFix: r.hasFix,

      createdAt: r.createdAt,
    );
  }
}
