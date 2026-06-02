import 'dart:async';
import 'package:flutter/foundation.dart';
import '../config/semestral_config.dart';
import '../config/longterm_config.dart';
import '../config/supabase_config.dart';

/// Singleton that manages the Long Term Borrowing open/closed cycle.
/// Rules:
///   - Staff: always open (isOpen = true, no timer)
///   - Student test mode: 5 min CLOSED → 15 min OPEN → repeat
///   - Student real mode: always open
/// Reset triggers: call [reset] when borrow ends or test mode toggled.
class SemestralWindowTimer extends ChangeNotifier {
  SemestralWindowTimer._();
  static final SemestralWindowTimer instance = SemestralWindowTimer._();

  bool _isPersonnel = false;
  bool _isOpen = false;
  DateTime? _phaseStartedAt;
  bool _inOpenPhase = false; // false = closed, true = open
  Timer? _ticker;

  // Whether the current user is a student with an approved renewal awaiting claim
  // Set by BorrowingTab after checking renewal_applications
  int? pendingRenewalId; // renewal_applications.id
  int? pendingRenewalOriginalAppId; // original_application_id

  bool get isOpen => _isOpen;
  bool get inOpenPhase => _inOpenPhase;
  DateTime? get phaseStartedAt => _phaseStartedAt;

  int get openMinutes => SemestralConfig.semestralOpenMinutes;
  int get closedMinutes => SemestralConfig.semestralClosedMinutes;

  /// Call on app start or when user logs in.
  Future<void> init({required bool isPersonnel}) async {
    _isPersonnel = isPersonnel;

    if (_isPersonnel) {
      // Personnel: always open, no timer needed
      _isOpen = true;
      _ticker?.cancel();
      notifyListeners();
      return;
    }

    if (!SemestralConfig.isTestMode) {
      // Student real mode: open/close is driven by semester dates, not a timer.
      // LongTermConfig must already be initialized before calling this.
      _isOpen = LongTermConfig.isApplicationPeriodOpen(isPersonnel: false);
      _ticker?.cancel();
      notifyListeners();
      return;
    }

    // Student test mode: cycle timer
    // ... rest of existing test mode code unchanged

    // Check if there's a persisted reset timestamp in system_settings
    try {
      final row = await SupabaseConfig.client
          .from('system_settings')
          .select('semestral_window_reset_at')
          .order('updated_at', ascending: false)
          .limit(1)
          .maybeSingle();
      final raw = row?['semestral_window_reset_at'] as String?;
      if (raw != null) {
        _phaseStartedAt = DateTime.parse(raw).toUtc();
      }
    } catch (_) {}

    _phaseStartedAt ??= DateTime.now().toUtc();
    _startTicker();
  }

  /// Call when borrow ends or test mode toggled.
  Future<void> reset() async {
    _ticker?.cancel();
    final now = DateTime.now().toUtc();
    _phaseStartedAt = now;
    _inOpenPhase = false;
    _isOpen = false;
    pendingRenewalId = null;
    pendingRenewalOriginalAppId = null;

    // Persist reset time so it survives app restarts
    try {
      await SupabaseConfig.client
          .from('system_settings')
          .update({'semestral_window_reset_at': now.toIso8601String()})
          .neq('id', 0); // update all rows (only 1 row exists)
    } catch (_) {}

    if (!_isPersonnel && SemestralConfig.isTestMode) {
      _startTicker();
    } else {
      _isOpen = true;
    }
    notifyListeners();
  }

  void _startTicker() {
    _ticker?.cancel();
    _computePhase();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      _computePhase();
    });
  }

  void _computePhase() {
    if (_phaseStartedAt == null) return;
    final elapsed = DateTime.now().toUtc().difference(_phaseStartedAt!);
    final totalCycle = Duration(minutes: closedMinutes + openMinutes);
    final posInCycle = Duration(
      seconds: elapsed.inSeconds % totalCycle.inSeconds,
    );

    final wasOpen = _inOpenPhase;
    final wasIsOpen = _isOpen;

    if (posInCycle.inSeconds < Duration(minutes: closedMinutes).inSeconds) {
      // CLOSED phase
      _inOpenPhase = false;
      _isOpen = false;
    } else {
      // OPEN phase
      _inOpenPhase = true;
      _isOpen = true;
    }

    // Check if unclaimed window just closed — mark renewal as unclaimed
    if (wasOpen && !_inOpenPhase && pendingRenewalId != null) {
      _markUnclaimed(pendingRenewalId!);
      pendingRenewalId = null;
      pendingRenewalOriginalAppId = null;
    }

    if (wasIsOpen != _isOpen) notifyListeners();
  }

  Duration get timeUntilNextPhaseChange {
    if (_phaseStartedAt == null) return Duration.zero;
    final elapsed = DateTime.now().toUtc().difference(_phaseStartedAt!);
    final totalCycle = Duration(minutes: closedMinutes + openMinutes);
    final posInCycle = Duration(
      seconds: elapsed.inSeconds % totalCycle.inSeconds,
    );

    if (!_inOpenPhase) {
      // In closed phase — time until open
      final remaining = Duration(minutes: closedMinutes) - posInCycle;
      return remaining.isNegative ? Duration.zero : remaining;
    } else {
      // In open phase — time until closed
      final openStart = Duration(minutes: closedMinutes);
      final posInOpen = posInCycle - openStart;
      final remaining = Duration(minutes: openMinutes) - posInOpen;
      return remaining.isNegative ? Duration.zero : remaining;
    }
  }

  Future<void> _markUnclaimed(int renewalId) async {
    try {
      await SupabaseConfig.client
          .from('renewal_applications')
          .update({'status': 'unclaimed'})
          .eq('id', renewalId)
          .eq('status', 'renewal_gso'); // only if still waiting
      debugPrint('⏰ SemestralWindowTimer: renewal $renewalId marked unclaimed');
    } catch (e) {
      debugPrint('❌ SemestralWindowTimer: failed to mark unclaimed: $e');
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}
