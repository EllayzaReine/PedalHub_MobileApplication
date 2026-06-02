import 'package:supabase_flutter/supabase_flutter.dart';

class SemestralConfig {
  // ─── Cached DB rows ───────────────────────────────────────────────────────
  static Map<String, dynamic>? _semester;
  static Map<String, dynamic>? _settings;

  /// Call once per screen load to keep config fresh.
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

  // ─── Test mode ────────────────────────────────────────────────────────────
  static bool get isTestMode => _settings?['is_test_mode'] == true;

  static int get testCycleMinutes =>
      (_settings?['test_cycle_minutes'] as int?) ?? 10;

  static int get shortTermReturnMinutes =>
      (_settings?['return_minutes'] as int?) ?? 5;

  static int get renewalMinutesBeforeEnd =>
      (_settings?['renewal_minutes_before_end'] as int?) ?? 5;

  /// Test mode only: how many minutes the semestral application
  /// button stays open from semester start (default 5 min)
  /// Minutes the Long Term Borrowing window stays OPEN (test mode)
  static int get semestralOpenMinutes =>
      _settings?['semestral_open_minutes'] as int? ?? 15;

  /// Minutes the Long Term Borrowing window stays CLOSED between open periods (test mode)
  static int get semestralClosedMinutes =>
      _settings?['return_minutes'] as int? ?? 5;
  static int get suspensionMinutes =>
      (_settings?['suspension_minutes'] as int?) ?? 15;

  /// Test mode only: how many minutes = 1 semester suspension
  // ─── Real durations ───────────────────────────────────────────────────────
  static const int studentDurationWeeks = 18;
  static const int personnelDurationMonths = 6;
  static const int studentRenewalThresholdWeeks = 4;
  static const int personnelRenewalThresholdDays = 30;

  // ─── Semester dates (real mode only) ─────────────────────────────────────
  // In TEST MODE these return null — semester table completely ignored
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

  // ─── End date ─────────────────────────────────────────────────────────────
  /// TEST MODE: both student and staff → start + testCycleMinutes
  /// REAL MODE:
  ///   Student  → semester.end_date
  ///   Staff    → start + 6 months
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
    return DateTime(
      startDate.year,
      startDate.month + personnelDurationMonths,
      startDate.day,
    );
  }

  // ─── Staff renewal end date ───────────────────────────────────────────────
  /// Staff renewal new period starts from return date
  /// TEST MODE: return_date + testCycleMinutes
  /// REAL MODE: return_date + 6 months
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

  // ─── Application window ───────────────────────────────────────────────────
  /// Personnel: always open
  /// TEST MODE: open for first semestralOpenMinutes from semester.start_date
  /// REAL MODE: semester_start → semester_end - 4 weeks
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

    // REAL MODE
    if (_semester == null) return false;
    final start = semesterStart;
    final end = semesterEnd;
    if (start == null || end == null) return false;

    final now = DateTime.now();
    final closeAt = end.subtract(
      Duration(days: studentRenewalThresholdWeeks * 7),
    );
    return now.isAfter(start) && now.isBefore(closeAt);
  }

  // ─── Renewal window ───────────────────────────────────────────────────────
  /// TEST MODE: end_date - renewalMinutesBeforeEnd → end_date
  /// REAL MODE:
  ///   Student  → end_date - 4 weeks → end_date
  ///   Staff    → end_date - 30 days → end_date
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

    final renewalOpens = isPersonnel
        ? endDate.subtract(Duration(days: personnelRenewalThresholdDays))
        : endDate.subtract(Duration(days: studentRenewalThresholdWeeks * 7));

    return now.isAfter(renewalOpens.toUtc()) && now.isBefore(endDate.toUtc());
  }

  // ─── Short-term daily return (not semestral) ──────────────────────────────
  /// TEST MODE: start_time + shortTermReturnMinutes
  /// REAL MODE: 5:00 PM today
  static DateTime calculateExpectedReturn(DateTime startTime) {
    if (isTestMode) {
      return startTime.toUtc().add(Duration(minutes: shortTermReturnMinutes));
    }
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, 17, 0, 0);
  }
}
