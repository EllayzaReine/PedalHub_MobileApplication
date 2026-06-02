import 'package:supabase_flutter/supabase_flutter.dart';

class LongTermConfig {
  static Map<String, dynamic>? _semester;
  static Map<String, dynamic>? _settings;

  static Future<void> initFromDB() async {
    final client = Supabase.instance.client;

    _semester = await client.from('semester').select().limit(1).maybeSingle();

    final rows = await client
        .from('system_settings')
        .select()
        .order('updated_at', ascending: false)
        .limit(1);

    _settings = rows.isNotEmpty ? Map<String, dynamic>.from(rows.first) : null;
  }

  static bool get isTestMode => _settings?['is_test_mode'] == true;

  static int get testCycleMinutes =>
      (_settings?['test_cycle_minutes'] as int?) ?? 10;

  static int get shortTermReturnMinutes =>
      (_settings?['return_minutes'] as int?) ?? 5;

  static int get renewalMinutesBeforeEnd =>
      (_settings?['renewal_minutes_before_end'] as int?) ?? 5;

  static int get semestralOpenMinutes =>
      _settings?['semestral_open_minutes'] as int? ?? 15;

  static int get semestralClosedMinutes =>
      _settings?['return_minutes'] as int? ?? 5;

  static int get suspensionMinutes =>
      (_settings?['suspension_minutes'] as int?) ?? 15;

  static const int studentDurationWeeks = 18;
  static const int personnelDurationMonths = 6;
  // studentRenewalThresholdWeeks is still used for renewal button logic — keep it.
  // For the application open/close cutoff we now use a 20% fraction instead.
  static const int studentRenewalThresholdWeeks = 4;

  /// Fraction of the semester that must remain before long-term applications close.
  /// 0.20 = last 20% of the semester → applications closed.
  static const double studentApplicationCloseFraction = 0.20;
  static const int personnelRenewalThresholdDays = 30;

  static DateTime? get semesterStart {
    if (isTestMode) return null;
    final raw = _semester?['start_date'];
    return raw != null ? DateTime.parse(raw.toString()).toLocal() : null;
  }

  static DateTime? get semesterEnd {
    if (isTestMode) return null;
    final raw = _semester?['end_date'];
    return raw != null ? DateTime.parse(raw.toString()).toLocal() : null;
  }

  static DateTime calculateEndDate({
    required DateTime startDate,
    required bool isPersonnel,
  }) {
    if (isTestMode) {
      return startDate.toUtc().add(Duration(minutes: testCycleMinutes));
    }
    if (!isPersonnel) {
      return semesterEnd ??
          startDate.add(Duration(days: studentDurationWeeks * 7));
    }
    // ✅ Fixed month overflow using DateTime normalization
    return DateTime(
      startDate.year,
      startDate.month + personnelDurationMonths,
      startDate.day,
    );
  }

  static DateTime calculateRenewalEndDate({required DateTime returnDate}) {
    if (isTestMode) {
      return returnDate.toUtc().add(Duration(minutes: testCycleMinutes));
    }
    return DateTime(
      returnDate.year,
      returnDate.month + personnelDurationMonths,
      returnDate.day,
    );
  }

  static bool isApplicationPeriodOpen({required bool isPersonnel}) {
    if (isPersonnel) return true;

    if (isTestMode) {
      if (_semester == null) return false;
      final startRaw = _semester!['start_date'];
      if (startRaw == null) return false;
      final start = DateTime.parse(startRaw.toString()).toUtc();
      final closeAt = start.add(Duration(minutes: semestralOpenMinutes));
      final now = DateTime.now().toUtc();
      return now.isAfter(start) && now.isBefore(closeAt);
    }

    if (_semester == null) return false;
    final start = semesterStart;
    final end = semesterEnd;
    if (start == null || end == null) return false;

    final totalDuration = end.difference(start);
    final cutoffDuration = Duration(
      seconds: (totalDuration.inSeconds * studentApplicationCloseFraction)
          .round(),
    );
    final closeAt = end.subtract(cutoffDuration);

    final now = DateTime.now();
    return now.isAfter(start) && now.isBefore(closeAt);
  }

  static bool shouldShowRenewalButton({
    required DateTime endDate,
    required bool isPersonnel,
  }) {
    final now = DateTime.now().toUtc();
    if (now.isAfter(endDate.toUtc())) return false;

    if (isTestMode) {
      final renewalOpens = endDate.toUtc().subtract(
        Duration(minutes: renewalMinutesBeforeEnd),
      );
      return now.isAfter(renewalOpens) && now.isBefore(endDate.toUtc());
    }

    if (isPersonnel) {
      // Personnel: fixed 30-day window before their personal end date
      final renewalOpens = endDate.subtract(
        Duration(days: personnelRenewalThresholdDays),
      );
      return now.isAfter(renewalOpens.toUtc()) && now.isBefore(endDate.toUtc());
    }

    // Student: renewal opens at the same point applications CLOSE —
    // i.e. the last 20% of the semester (based on semester start → end_date).
    // If semester data is unavailable, fall back to the hardcoded threshold.
    final start = semesterStart;
    final end = semesterEnd;
    if (start == null || end == null) {
      // Fallback
      final renewalOpens = endDate.subtract(
        Duration(days: studentRenewalThresholdWeeks * 7),
      );
      return now.isAfter(renewalOpens.toUtc()) && now.isBefore(endDate.toUtc());
    }

    final totalDuration = end.difference(start);
    final cutoffDuration = Duration(
      seconds: (totalDuration.inSeconds * studentApplicationCloseFraction)
          .round(),
    );
    // Renewal opens when applications close (last 20% of semester)
    final renewalOpens = end.subtract(cutoffDuration);
    return now.isAfter(renewalOpens.toUtc()) && now.isBefore(end.toUtc());
  }

  static DateTime calculateExpectedReturn(DateTime startTime) {
    if (isTestMode) {
      return startTime.toUtc().add(Duration(minutes: shortTermReturnMinutes));
    }
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, 17, 0, 0);
  }

  static const List<String> renewalStatuses = [
    'renewal_applied',
    'renewal_osd_approved',
    'renewal_hrmo_approved',
    'renewal_medical_scheduled',
    'renewal_medical_approved',
    'renewal_medical_reassessment',
    'renewal_medical_reassessment_approved',
    'renewal_pending_next_sem',
    'renewal_bike_checked',
    'renewal_bike_damage_reported',
    'renewal_bike_damaged',
    'forwarded_discipline',
    'forwarded_hrmo',
    'active_renewal',
  ];
  static const List<String> terminationStatuses = [
    'forwarded_discipline',
    'forwarded_hmo',
    'suspended_1_semester',
    'terminated',
  ];
}
