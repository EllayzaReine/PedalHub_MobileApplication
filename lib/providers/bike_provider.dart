import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:math' show sin, cos, asin, sqrt;
import '../config/supabase_config.dart';
import '../models/bike_model.dart';
import '../models/docking_station_model.dart';
import '../models/borrowing_session_model.dart';
import '../models/borrowing_application_model.dart';
import '../config/semestral_config.dart';

class BikeProvider extends ChangeNotifier {
  final SupabaseClient _supabase = SupabaseConfig.client;

  List<BikeModel> _bikes = [];
  List<Map<String, dynamic>> _rawBikes = [];
  List<DockingStationModel> _dockingStations = [];
  BorrowingSessionModel? _activeSession;
  BorrowingApplicationModel? _activeApplication;

  // NEW
  Map<String, dynamic>? _activeSemestralApplication;
  Map<String, dynamic>? _activeLongtermApplication;
  bool _isLoading = false;

  bool _isLongtermOpen = false;
  bool get isLongtermOpen => _isLongtermOpen;

  List<BikeModel> get bikes => _bikes;
  List<Map<String, dynamic>> get rawBikes => _rawBikes;
  List<DockingStationModel> get dockingStations => _dockingStations;

  DockingStationModel? get mainStation {
    try {
      return _dockingStations.firstWhere((s) => s.isMainStation);
    } catch (_) {
      return _dockingStations.isNotEmpty ? _dockingStations.first : null;
    }
  }

  BorrowingSessionModel? get activeSession => _activeSession;
  BorrowingApplicationModel? get activeApplication => _activeApplication;

  // NEW
  Map<String, dynamic>? get activeSemestralApplication =>
      _activeSemestralApplication;
  Map<String, dynamic>? get activeLongtermApplication =>
      _activeLongtermApplication;
  bool get hasActiveLongtermApplication => _activeLongtermApplication != null;
  bool get hasActiveSemestralApplication {
    if (_activeSemestralApplication == null) return false;
    if (_activeSession != null) {
      final s = _activeSession!.status;
      if (s == 'overdue' || s == 'terminated' || s == 'returned_terminated') {
        return false;
      }
    }
    return true;
  }

  bool get isLoading => _isLoading;

  int get totalAvailableBikes =>
      _bikes.where((b) => b.status == 'available').length;

  int get totalBikes => _bikes.length;

  int getBikesAtStation(int stationId, {String status = 'available'}) {
    return _bikes
        .where((b) => b.currentStationId == stationId && b.status == status)
        .length;
  }

  bool get hasActiveSession =>
      _activeSession != null &&
      (_activeSession!.status == 'active' ||
          _activeSession!.status == 'active_renewal' ||
          _activeSession!.status == 'qr_generated' ||
          _activeSession!.status == 'bike_released' ||
          _activeSession!.status == 'parked' ||
          _activeSession!.status == 'return_initiated' ||
          _activeSession!.status == 'overdue' ||
          _activeSession!.status == 'for_termination' ||
          _activeSession!.status == 'forwarded_discipline' ||
          _activeSession!.status == 'forwarded_hrmo' ||
          _activeSession!.status == 'missing_bike' ||
          _activeSession!.status == 'terminated' ||
          _activeSession!.status == 'returned_terminated');
  bool get hasActiveApplication =>
      _activeApplication != null &&
      ![
        'rejected',
        'cancelled',
        'completed',
      ].contains(_activeApplication!.status);

  // ── Safe notifyListeners — defers if called during a build frame ─────────
  void _safeNotify() {
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      // We're in the middle of a build — defer to next frame
      SchedulerBinding.instance.addPostFrameCallback((_) {
        notifyListeners();
      });
    } else {
      notifyListeners();
    }
  }

  Future<void> loadSystemSettings() async {
    try {
      final result = await _supabase
          .from('system_settings')
          .select('is_longterm_open')
          .single();
      _isLongtermOpen = result['is_longterm_open'] as bool? ?? false;
    } catch (e) {
      debugPrint('Error loading system settings: $e');
    }
  }

  // ── Bikes ─────────────────────────────────────────────────────────────────
  Future<void> loadBikes() async {
    try {
      final response = await _supabase
          .from('bikes')
          .select()
          .order('bike_number');

      _bikes = (response as List)
          .map((json) => BikeModel.fromJson(json as Map<String, dynamic>))
          .toList();
      _rawBikes = List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('Error loading bikes: $e');
    }
  }

  // ── Docking stations ───────────────────────────────────────────────────────
  Future<void> loadDockingStations() async {
    try {
      // Table doesn't exist yet — skip loading
      _dockingStations = [];
      return;
    } catch (e) {
      // Table might not exist yet — swallow gracefully
      debugPrint('Error loading docking stations: $e');
    }
  }

  // ── Active session ────────────────────────────────────────────────────────
  Future<void> loadActiveSession(String userId) async {
    try {
      final response = await _supabase
          .from('borrowing_sessions')
          .select('*, bikes(bike_number), expected_return_time')
          .eq('user_id', userId)
          .inFilter('status', [
            'qr_generated',
            'active',
            'active_renewal',

            'parked',
            'return_initiated',
            'bike_released',
            'overdue',
            'for_termination',
            'forwarded_discipline',
            'forwarded_hrmo',
            'missing_bike',
            'terminated',
            'returned_terminated',
          ])
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .maybeSingle();

      _activeSession = response != null
          ? BorrowingSessionModel.fromJson(response)
          : null;
      debugPrint('📦 loadActiveSession status: ${_activeSession?.status}');
    } catch (e) {
      debugPrint('Error loading active session: $e');
      _activeSession = null;
    }
  }

  // ── Active borrowing application ──────────────────────────────────────────
  Future<void> loadActiveApplication(String userId) async {
    try {
      final response = await _supabase
          .from('borrowing_applications')
          .select()
          .eq('user_id', userId)
          .not(
            'status',
            'in',
            '(rejected,cancelled,completed,overdue,terminated,'
                'returned_terminated,ride_completed)',
          )
          .order('created_at', ascending: false)
          .maybeSingle();

      _activeApplication = response != null
          ? BorrowingApplicationModel.fromJson(response)
          : null;
    } catch (e) {
      debugPrint('Error loading active application: $e');
      _activeApplication = null;
    }
  }

  // ── Active semestral application ──────────────────────────────────────────
  Future<void> loadActiveSemestralApplication(String userId) async {
    try {
      // Keep SemestralConfig in sync on every home refresh
      await SemestralConfig.initFromDB();

      final List result = await _supabase.rpc(
        'get_semestral_application_status',
        params: {'p_user_id': userId},
      );

      _activeSemestralApplication = result.isNotEmpty
          ? Map<String, dynamic>.from(result.first)
          : null;
      debugPrint(
        '✅ Semestral application check: '
        '${result.isNotEmpty ? "Found" : "None"}',
      );
    } catch (e) {
      debugPrint('Error checking semestral application: $e');
      _activeSemestralApplication = null;
    }
  }

  // NEW - add this method right after
  Future<void> loadActiveLongtermApplication(String userId) async {
    try {
      // Only show during initial application flow — not during active session or renewal
      final result = await _supabase
          .from('borrowing_applications_version2')
          .select(
            '*, medical_appointments_version2(id, status, appointment_date, appointment_time)',
          )
          .eq('user_id', userId)
          .inFilter('status', [
            'pending_application',
            'hrmo_approved',
            'osd_approved',
            'medical_scheduled',
            'medical_no_show',
            'fit_to_use',
            'for_release',
          ])
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      // Flatten the latest appointment id for easy access
      if (result != null) {
        final appointments = result['medical_appointments_version2'] as List?;
        if (appointments != null && appointments.isNotEmpty) {
          result['current_appointment_id'] = appointments.first['id'];
          result['appointment_date'] = appointments.first['appointment_date'];
          result['appointment_time'] = appointments.first['appointment_time'];
        }
      }
      _activeLongtermApplication = result;
      debugPrint(
        '✅ Longterm application check: '
        '${result != null ? "Found (${result['status']})" : "None"}',
      );
    } catch (e) {
      debugPrint('Error checking longterm application: $e');
      _activeLongtermApplication = null;
    }
  }

  // ── Refresh all home data ─────────────────────────────────────────────────
  /// Loads everything in parallel, then fires a single notifyListeners.
  /// Using _safeNotify avoids the "setState called during build" crash.
  Future<void> refreshHomeData(String userId) async {
    _isLoading = true;
    _safeNotify();

    // NEW
    await Future.wait([
      loadBikes(),
      loadDockingStations(),
      loadActiveSession(userId),
      loadActiveApplication(userId),
      loadActiveSemestralApplication(userId),
      loadActiveLongtermApplication(userId),
      loadSystemSettings(),
    ]);

    _isLoading = false;
    _safeNotify();
  }

  // ── Update session status ─────────────────────────────────────────────────
  Future<bool> updateSessionStatus(int sessionId, String status) async {
    try {
      await _supabase
          .from('borrowing_sessions')
          .update({
            'status': status,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', sessionId);

      if (_activeSession?.id == sessionId) {
        _activeSession = BorrowingSessionModel.fromJson({
          ..._activeSession!.toJson(),
          'status': status,
        });
        _safeNotify();
      }

      return true;
    } catch (e) {
      debugPrint('Error updating session status: $e');
      return false;
    }
  }

  // ── Medical appointment ───────────────────────────────────────────────────
  Future<Map<String, dynamic>?> getMedicalAppointmentDetails(
    int applicationId,
  ) async {
    try {
      return await _supabase
          .from('medical_appointments')
          .select()
          .eq('application_id', applicationId)
          .eq('status', 'scheduled')
          .maybeSingle();
    } catch (e) {
      debugPrint('Error getting medical appointment: $e');
      return null;
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────
  String getApplicationStatusDisplay(String status) {
    switch (status) {
      case 'pending':
        return 'Pending Review';
      case 'under_review':
        return 'Under Review';
      case 'approved_pending_medical':
        return 'Approved - Book Medical';
      case 'medical_scheduled':
        return 'Medical Scheduled';
      case 'medical_approved':
        return 'Medical Approved';
      case 'approved':
        return 'Fully Approved';
      case 'active':
        return 'Active';
      case 'rejected':
        return 'Rejected';
      case 'completed':
        return 'Completed';
      case 'cancelled':
        return 'Cancelled';
      default:
        return status;
    }
  }

  Color getApplicationStatusColor(String status) {
    switch (status) {
      case 'pending':
      case 'under_review':
        return Colors.orange;
      case 'approved_pending_medical':
      case 'medical_scheduled':
        return Colors.blue;
      case 'medical_approved':
      case 'approved':
      case 'active':
        return const Color(0xFF4CAF50);
      case 'rejected':
      case 'cancelled':
        return const Color(0xFFAA2A2A);
      case 'completed':
        return Colors.grey;
      default:
        return Colors.grey;
    }
  }

  bool applicationNeedsAction(String status) =>
      status == 'approved_pending_medical' || status == 'approved';

  List<BikeModel> getAvailableBikesAtStation(int stationId) {
    return _bikes
        .where(
          (b) => b.status == 'available' && b.currentStationId == stationId,
        )
        .toList()
      ..sort(
        (a, b) => (a.slotPosition ?? 999).compareTo(b.slotPosition ?? 999),
      );
  }

  BikeModel? getNextBikeInQueueAtStation(int stationId) {
    final bikes = getAvailableBikesAtStation(stationId);
    return bikes.isNotEmpty ? bikes.first : null;
  }

  Map<DockingStationModel, List<BikeModel>> getBikesByStation() {
    return {
      for (var station in _dockingStations)
        if (getAvailableBikesAtStation(station.id).isNotEmpty)
          station: getAvailableBikesAtStation(station.id),
    };
  }

  double calculateDistanceFromBase(double lat, double lng) {
    const baseLat = 13.7565;
    const baseLng = 121.0583;
    const earthRadius = 6371.0;

    final dLat = _toRad(lat - baseLat);
    final dLng = _toRad(lng - baseLng);

    final a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRad(baseLat)) * cos(_toRad(lat)) * sin(dLng / 2) * sin(dLng / 2);

    return earthRadius * 2 * asin(sqrt(a));
  }

  double _toRad(double deg) => deg * (3.14159265359 / 180);
}

// ── Extension so updateSessionStatus can re-build the model ──────────────────
extension BorrowingSessionModelExtension on BorrowingSessionModel {
  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'full_name': fullName,
    'bike_id': bikeId,
    'bike_number': bikeNumber,
    'application_id': applicationId,
    'session_type': sessionType,
    'start_time': startTime.toIso8601String(),
    'end_time': endTime?.toIso8601String(),
    'duration_minutes': durationMinutes,
    'destination_address': destinationAddress,
    'qr_code_data': qrCodeData,
    'qr_code_generated_at': qrCodeGeneratedAt?.toIso8601String(),
    'qr_code_expires_at': qrCodeExpiresAt?.toIso8601String(),
    'qr_code_scanned': qrCodeScanned,
    'status': status,
    'total_distance_km': totalDistanceKm,
    'is_parked': isParked,
    'park_start_time': parkStartTime?.toIso8601String(),
    'park_end_time': parkEndTime?.toIso8601String(),
    'start_date': startDate?.toIso8601String(),
  };
}
