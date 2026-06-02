// DOCKING STATION MODEL
class DockingStationModel {
  final int id;
  final String stationName;
  final String stationCode; // 'MAIN', 'LIB', etc.
  final double locationLat;
  final double locationLng;
  final String locationAddress;
  final String campus; // 'Alangilan', 'Pablo Borbon', etc.
  final int totalSlots;
  final int availableBikes;
  final int bikesInUse;
  final int bikesInMaintenance;
  final bool isMainStation;
  final String status;
  final bool qrScannerActive;

  DockingStationModel({
    required this.id,
    required this.stationName,
    required this.stationCode,
    required this.locationLat,
    required this.locationLng,
    required this.locationAddress,
    this.campus = 'Alangilan',
    required this.totalSlots,
    required this.availableBikes,
    this.bikesInUse = 0,
    this.bikesInMaintenance = 0,
    this.isMainStation = false,
    required this.status,
    this.qrScannerActive = true,
  });

  factory DockingStationModel.fromJson(Map<String, dynamic> json) {
    return DockingStationModel(
      id: json['id'],
      stationName: json['station_name'],
      stationCode: json['station_code'],
      locationLat: json['location_lat'].toDouble(),
      locationLng: json['location_lng'].toDouble(),
      locationAddress: json['location_address'],
      campus: json['campus'] ?? 'Alangilan',
      totalSlots: json['total_slots'],
      availableBikes: json['available_bikes'],
      bikesInUse: json['bikes_in_use'] ?? 0,
      bikesInMaintenance: json['bikes_in_maintenance'] ?? 0,
      isMainStation: json['is_main_station'] ?? false,
      status: json['status'],
      qrScannerActive: json['qr_scanner_active'] ?? true,
    );
  }

  int get occupiedSlots => bikesInUse + bikesInMaintenance;
  int get availableSlots => totalSlots - occupiedSlots;
  double get occupancyPercentage =>
      totalSlots > 0 ? (occupiedSlots / totalSlots) * 100 : 0;
}
