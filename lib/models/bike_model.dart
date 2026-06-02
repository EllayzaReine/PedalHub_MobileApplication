// BIKE MODEL
class BikeModel {
  final int id;
  final String bikeNumber;
  final String status;
  final int batteryLevel;
  final int? currentStationId; // Which station it's currently at
  final int? homeStationId; // Which station it belongs to
  final int? slotPosition; // Position in current station (1-10)
  final String? currentUserId;
  final DateTime? lastMaintenanceDate;
  final double totalDistanceKm;
  final int totalRides;
  final String borrowingType; // 'short_term' or 'semestral'

  BikeModel({
    required this.id,
    required this.bikeNumber,
    required this.status,
    this.batteryLevel = 100,
    this.borrowingType = 'short_term', // ✅ ADD THIS with default value

    this.currentStationId,
    this.homeStationId,
    this.slotPosition,
    this.currentUserId,
    this.lastMaintenanceDate,
    this.totalDistanceKm = 0,
    this.totalRides = 0,
  });

  factory BikeModel.fromJson(Map<String, dynamic> json) {
    return BikeModel(
      id: json['id'],
      bikeNumber: json['bike_number'],
      status: json['status'],
      batteryLevel: json['battery_level'] ?? 100,
      currentStationId: json['current_station_id'],
      borrowingType: json['borrowing_type'] ?? 'short_term', // ✅ ADD THIS
      homeStationId: json['home_station_id'],
      slotPosition: json['slot_position'],
      currentUserId: json['current_user_id'],
      lastMaintenanceDate: json['last_maintenance_date'] != null
          ? DateTime.parse(json['last_maintenance_date'])
          : null,
      totalDistanceKm: json['total_distance_km']?.toDouble() ?? 0,
      totalRides: json['total_rides'] ?? 0,
    );
  }

  bool get isDocked => currentStationId != null && slotPosition != null;
  bool get isAvailable => status == 'available' && isDocked;
  bool get isAtHomeStation => currentStationId == homeStationId;
}
