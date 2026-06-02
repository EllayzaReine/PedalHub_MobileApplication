// lib/models/test_location_record.dart

class TestLocationRecord {
  final int id;
  final int bikeId;
  final double latitude;
  final double longitude;
  final double? speed;
  final int? sentAt; // Arduino millis() timestamp (ms)
  final double? delaySeconds;
  final bool? success;
  final String environment;
  final double? referenceLat;
  final double? referenceLon;
  final double? errorDistance; // metres

  // NEW FIELDS
  final bool? hasFix;
  final DateTime createdAt;

  const TestLocationRecord({
    required this.id,
    required this.bikeId,
    required this.latitude,
    required this.longitude,
    this.speed,
    this.sentAt,
    this.delaySeconds,
    this.success,
    required this.environment,
    this.referenceLat,
    this.referenceLon,
    this.errorDistance,

    // NEW
    this.hasFix,

    required this.createdAt,
  });

  factory TestLocationRecord.fromJson(Map<String, dynamic> json) {
    return TestLocationRecord(
      id: json['id'] as int,
      bikeId: json['bike_id'] as int,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      speed: (json['speed'] as num?)?.toDouble(),
      sentAt: json['sent_at'] as int?,
      delaySeconds: (json['delay_seconds'] as num?)?.toDouble(),
      success: json['success'] as bool?,
      environment: json['environment'] as String? ?? 'open_sky',
      referenceLat: (json['reference_lat'] as num?)?.toDouble(),
      referenceLon: (json['reference_lon'] as num?)?.toDouble(),
      errorDistance: (json['error_distance'] as num?)?.toDouble(),

      // NEW
      hasFix: json['has_fix'] as bool?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'bike_id': bikeId,
    'latitude': latitude,
    'longitude': longitude,
    'speed': speed,
    'sent_at': sentAt,
    'delay_seconds': delaySeconds,
    'success': success,
    'environment': environment,
    'reference_lat': referenceLat,
    'reference_lon': referenceLon,
    'error_distance': errorDistance,

    // NEW
    'has_fix': hasFix,

    'created_at': createdAt.toIso8601String(),
  };
}

// ── Aggregated stats per environment ─────────────────────────

class EnvironmentStats {
  final String environment;
  final int totalTrials;
  final double meanError; // metres
  final double stddevError; // metres
  final double avgDelay; // seconds
  final double successRate; // 0-100 %

  // NEW
  final double gpsFixRate;
  final int fixCount;
  final int totalAttempts;

  const EnvironmentStats({
    required this.environment,
    required this.totalTrials,
    required this.meanError,
    required this.stddevError,
    required this.avgDelay,
    required this.successRate,

    // NEW
    required this.gpsFixRate,
    required this.fixCount,
    required this.totalAttempts,
  });
}
