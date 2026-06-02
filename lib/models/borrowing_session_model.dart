class BorrowingSessionModel {
  final int id;
  final String userId;
  final String? fullName;
  final int bikeId;
  final String?
  bikeNumber; // e.g. "BIKE 5" — populated via join with bikes table
  final int? applicationId;
  final String sessionType;
  final DateTime startTime;
  final DateTime? endTime;
  final int? durationMinutes;
  final double? startLocationLat;
  final double? startLocationLng;
  final double? endLocationLat;
  final double? endLocationLng;
  final String? destinationAddress;
  final String? qrCodeData; // ← nullable (semestral sessions won't have this)
  final DateTime? qrCodeGeneratedAt; // ← nullable
  final DateTime? qrCodeExpiresAt; // ← nullable
  final bool qrCodeScanned;
  final String status;
  final double totalDistanceKm;
  final bool isParked;
  final DateTime? parkStartTime;
  final DateTime? parkEndTime;
  final DateTime? startDate;

  BorrowingSessionModel({
    required this.id,
    required this.userId,
    this.fullName,
    required this.bikeId,
    this.bikeNumber,
    this.applicationId,
    required this.sessionType,
    required this.startTime,
    this.endTime,
    this.durationMinutes,
    this.startLocationLat,
    this.startLocationLng,
    this.endLocationLat,
    this.endLocationLng,
    this.destinationAddress,
    this.qrCodeData,
    this.qrCodeGeneratedAt,
    this.qrCodeExpiresAt,
    this.qrCodeScanned = false,
    required this.status,
    this.totalDistanceKm = 0,
    this.isParked = false,
    this.parkStartTime,
    this.parkEndTime,
    this.startDate,
  });

  factory BorrowingSessionModel.fromJson(Map<String, dynamic> json) {
    return BorrowingSessionModel(
      id: json['id'] as int,
      userId: (json['user_id'] as String?) ?? '',
      fullName: json['full_name'] as String?,
      bikeId: json['bike_id'] as int,
      bikeNumber:
          (json['bikes'] as Map<String, dynamic>?)?['bike_number'] as String? ??
          json['bike_number'] as String?,
      applicationId: json['application_id'] as int?,
      sessionType: (json['session_type'] as String?) ?? 'short_term',
      startTime: json['start_time'] != null
          ? DateTime.parse(json['start_time'] as String)
          : DateTime.now(),
      endTime: json['end_time'] != null
          ? DateTime.parse(json['end_time'] as String)
          : null,
      durationMinutes: json['duration_minutes'] as int?,
      startLocationLat: (json['start_location_lat'] as num?)?.toDouble(),
      startLocationLng: (json['start_location_lng'] as num?)?.toDouble(),
      endLocationLat: (json['end_location_lat'] as num?)?.toDouble(),
      endLocationLng: (json['end_location_lng'] as num?)?.toDouble(),
      destinationAddress: json['destination_address'] as String?,
      qrCodeData: json['qr_code_data'] as String?,
      qrCodeGeneratedAt: json['qr_code_generated_at'] != null
          ? DateTime.parse(json['qr_code_generated_at'] as String)
          : null,
      qrCodeExpiresAt: json['qr_code_expires_at'] != null
          ? DateTime.parse(json['qr_code_expires_at'] as String)
          : null,
      qrCodeScanned: (json['qr_code_scanned'] as bool?) ?? false,
      status: (json['status'] as String?) ?? 'active',
      totalDistanceKm: (json['total_distance_km'] as num?)?.toDouble() ?? 0.0,
      isParked: (json['is_parked'] as bool?) ?? false,
      parkStartTime: json['park_start_time'] != null
          ? DateTime.parse(json['park_start_time'] as String)
          : null,
      parkEndTime: json['park_end_time'] != null
          ? DateTime.parse(json['park_end_time'] as String)
          : null,
      startDate: json['start_date'] != null
          ? DateTime.parse(json['start_date'] as String)
          : null,
    );
  }

  /// Safe — won't throw even if qrCodeExpiresAt is null (semestral sessions)
  bool get isQRCodeExpired {
    if (qrCodeExpiresAt == null) return true;
    return DateTime.now().isAfter(qrCodeExpiresAt!);
  }

  Duration get rideDuration {
    final end = endTime ?? DateTime.now();
    return end.difference(startTime);
  }
}
