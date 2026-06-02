// lib/dev/providers/dev_test_provider.dart

import 'package:flutter/foundation.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../models/test_location_record.dart';
import '../services/dev_test_service.dart';
import '../services/geodesic_service.dart';

enum TestStatus { idle, running, stopped }

class DevTestProvider extends ChangeNotifier {
  final DevTestService _service = DevTestService();

  // ── State ──────────────────────────────────────────────────
  TestStatus status = TestStatus.idle;

  int bikeId = 12;
  String environment = 'open_sky';

  double? referenceLat;
  double? referenceLon;

  final List<TestLocationRecord> records = [];

  // Derived stats (recomputed on every change)
  EnvironmentStats? stats;

  String? errorMessage;

  // ── Public API ─────────────────────────────────────────────

  void setBikeId(int id) {
    bikeId = id;
    notifyListeners();
  }

  void setEnvironment(String env) {
    environment = env;
    notifyListeners();
  }

  void setReferencePoint(double lat, double lon) {
    referenceLat = lat;
    referenceLon = lon;
    _recomputeAllErrors();
    notifyListeners();
  }

  Future<void> startTest() async {
    if (status == TestStatus.running) return;
    status = TestStatus.running;
    errorMessage = null;

    // Load historical records first
    try {
      final historical = await _service.fetchRecords(
        bikeId: bikeId,
        environment: environment,
      );
      records.clear();
      for (final r in historical) {
        _addRecord(r);
      }
    } catch (e) {
      errorMessage = 'Failed to load history: $e';
    }

    // Subscribe to realtime
    _service.subscribeRealtime(
      bikeId: bikeId,
      referenceLat: referenceLat,
      referenceLon: referenceLon,
      onNewRecord: (record) {
        _addRecord(record);
        notifyListeners();
      },
    );

    notifyListeners();
  }

  void stopTest() {
    status = TestStatus.stopped;
    _service.unsubscribe();
    notifyListeners();
  }

  Future<void> clearData() async {
    try {
      await _service.clearTestData(bikeId: bikeId, environment: environment);
      records.clear();
      stats = null;
      errorMessage = null;
      notifyListeners();
    } catch (e) {
      errorMessage = 'Clear failed: $e';
      notifyListeners();
    }
  }

  // ── Getters for UI ─────────────────────────────────────────

  Set<Marker> get markers {
    final Set<Marker> result = {};

    // Reference marker
    if (referenceLat != null && referenceLon != null) {
      result.add(
        Marker(
          markerId: const MarkerId('reference'),
          position: LatLng(referenceLat!, referenceLon!),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
          infoWindow: const InfoWindow(title: '📍 Reference Point'),
        ),
      );
    }

    // GPS markers — green = pass, red = fail
    for (final r in records) {
      final passed = r.success ?? false;
      result.add(
        Marker(
          markerId: MarkerId('rec_${r.id}'),
          position: LatLng(r.latitude, r.longitude),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            passed ? BitmapDescriptor.hueGreen : BitmapDescriptor.hueRed,
          ),
          infoWindow: InfoWindow(
            title: passed ? '✅ Pass' : '❌ Fail',
            snippet:
                'Err: ${r.errorDistance?.toStringAsFixed(2) ?? "–"}m  '
                'Delay: ${r.delaySeconds?.toStringAsFixed(2) ?? "–"}s',
          ),
        ),
      );
    }

    return result;
  }

  LatLng get initialCameraPosition {
    if (referenceLat != null && referenceLon != null) {
      return LatLng(referenceLat!, referenceLon!);
    }
    if (records.isNotEmpty) {
      return LatLng(records.last.latitude, records.last.longitude);
    }
    // Default: BatStateU Lipa
    return const LatLng(13.9411, 121.1631);
  }

  List<TestLocationRecord> get sortedByTrial {
    final sorted = List<TestLocationRecord>.from(records);
    sorted.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return sorted;
  }

  // ── Private ────────────────────────────────────────────────

  void _addRecord(TestLocationRecord record) {
    // Compute error if reference is set and record doesn't have one
    if (referenceLat != null &&
        referenceLon != null &&
        record.errorDistance == null) {
      final err = GeodesicService.computeError(
        record: record,
        referenceLat: referenceLat!,
        referenceLon: referenceLon!,
      );
      records.add(_patchError(record, err));
    } else {
      records.add(record);
    }
    _updateStats();
  }

  void _recomputeAllErrors() {
    if (referenceLat == null || referenceLon == null) return;
    for (var i = 0; i < records.length; i++) {
      final err = GeodesicService.computeError(
        record: records[i],
        referenceLat: referenceLat!,
        referenceLon: referenceLon!,
      );
      records[i] = _patchError(records[i], err);
    }
    _updateStats();
  }

  void _updateStats() {
    stats = GeodesicService.computeStats(
      environment: environment,
      records: records,
    );
  }

  TestLocationRecord _patchError(TestLocationRecord r, double err) {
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
      referenceLat: referenceLat,
      referenceLon: referenceLon,
      errorDistance: err,

      // NEW (preserve values)
      hasFix: r.hasFix,

      createdAt: r.createdAt,
    );
  }

  @override
  void dispose() {
    _service.unsubscribe();
    super.dispose();
  }
}
