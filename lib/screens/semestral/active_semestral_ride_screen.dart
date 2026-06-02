import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../config/app_theme.dart';
import '../../config/semestral_config.dart';
import '../../services/semestral_window_timer.dart';
import '../../config/supabase_config.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:http/http.dart' as http;
import 'renewal_application_screen.dart';
import 'renewal_status_screen.dart';
import 'return_bike_screen.dart';
import '../../screens/main/main_navigation.dart';

class PDFViewerScreen extends StatelessWidget {
  final String pdfPath;
  final String title;
  const PDFViewerScreen({Key? key, required this.pdfPath, required this.title})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.whiteColor,
      appBar: AppBar(
        backgroundColor: AppTheme.whiteColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: AppTheme.darkColor),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          title,
          style: TextStyle(
            color: AppTheme.darkColor,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: Container(
        margin: EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.whiteColor,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: AppTheme.darkColor.withOpacity(0.1),
              blurRadius: 10,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: PDFView(
            filePath: pdfPath,
            enableSwipe: true,
            swipeHorizontal: false,
            autoSpacing: false,
            pageFling: true,
            pageSnap: true,
            onError: (error) => print('PDF View Error: $error'),
            onPageError: (page, error) =>
                print('PDF Page Error: $page - $error'),
          ),
        ),
      ),
    );
  }
}

class ActiveSemestralRideScreen extends StatefulWidget {
  final int sessionId;
  final String bikeNumber;
  final int applicationId;
  final String userId;

  const ActiveSemestralRideScreen({
    Key? key,
    required this.sessionId,
    required this.bikeNumber,
    required this.applicationId,
    required this.userId,
  }) : super(key: key);

  @override
  State<ActiveSemestralRideScreen> createState() =>
      _ActiveSemestralRideScreenState();
}

class _ActiveSemestralRideScreenState extends State<ActiveSemestralRideScreen>
    with SingleTickerProviderStateMixin {
  bool _isLoading = true;
  DateTime? _startTime;
  DateTime? _endDate;
  bool _isPersonnel = false;

  bool _hasPendingRenewal = false;
  int? _existingRenewalId;
  String? _existingRenewalStatus;

  // ── Status transition guards — prevent repeated DB writes ─────────────────
  bool _overdueStatusSynced = false;
  bool _terminatedStatusSynced = false;
  bool _statusSyncInProgress = false;
  bool _isReturnedTerminated = false;
  String _penaltyStatus = '';

  Timer? _renewalCheckTimer;
  Timer? _uiTimer;
  Timer? _terminationPollTimer;
  bool _terminationModalShown = false;
  late AnimationController _animController;
  late Animation<double> _fadeAnim;
  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _loadSessionDetails();

    // Reload once per day (real mode date changes)
    _renewalCheckTimer = Timer.periodic(const Duration(hours: 24), (_) {
      if (mounted) _loadSessionDetails();
    });

    // 1-second UI tick — rebuilds countdown + checks status transitions
    _uiTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
        _checkStatusTransitions();
      }
    });
  }

  @override
  void dispose() {
    _renewalCheckTimer?.cancel();
    _uiTimer?.cancel();
    _terminationPollTimer?.cancel();
    _animController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
  }

  // ── Navigate to Home ──────────────────────────────────────────────────────
  void _goHome() {
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => MainNavigation(initialIndex: 0)),
      (route) => false,
    );
  }

  void _startTerminationPoll() {
    _terminationPollTimer?.cancel();
    _terminationPollTimer = Timer.periodic(const Duration(seconds: 5), (
      _,
    ) async {
      if (!mounted || _terminationModalShown) return;
      try {
        final app = await SupabaseConfig.client
            .from('borrowing_applications_version2')
            .select('penalty_status')
            .eq('id', widget.applicationId)
            .maybeSingle();

        final appPenaltyStatus = app?['penalty_status'] as String?;

        if (appPenaltyStatus == 'suspended_1_semester' ||
            appPenaltyStatus == 'permanently_terminated') {
          // ✅ Calculate suspension end date
          final now = DateTime.now().toUtc();
          final suspensionEndDate = SemestralConfig.isTestMode
              ? now.add(const Duration(minutes: 5))
              : now.add(const Duration(days: 126)); // 18 weeks

          // ✅ Fetch current termination count
          final userRecord = await SupabaseConfig.client
              .from('users')
              .select('termination_count, has_prior_suspension')
              .eq('id', widget.userId)
              .maybeSingle();

          final currentCount = (userRecord?['termination_count'] as int?) ?? 0;
          final hasPriorSuspension =
              userRecord?['has_prior_suspension'] as bool? ?? false;

          // ✅ Sync to users table with count + end date
          await SupabaseConfig.client
              .from('users')
              .update({
                'termination_status': appPenaltyStatus,
                'termination_count': currentCount + 1,
                'suspension_end_date':
                    appPenaltyStatus == 'suspended_1_semester'
                    ? suspensionEndDate.toIso8601String()
                    : null,
                'has_prior_suspension':
                    appPenaltyStatus == 'suspended_1_semester'
                    ? true
                    : hasPriorSuspension,
              })
              .eq('id', widget.userId);

          debugPrint(
            '✅ Synced termination to users: $appPenaltyStatus, count: ${currentCount + 1}',
          );

          _terminationModalShown = true;
          _terminationPollTimer?.cancel();
          if (mounted) _showTerminationModal(appPenaltyStatus!);
          return;
        }

        // Fallback: check users.termination_status
        final user = await SupabaseConfig.client
            .from('users')
            .select('termination_status')
            .eq('id', widget.userId)
            .maybeSingle();

        final userStatus = user?['termination_status'] as String?;
        if (userStatus == 'suspended_1_semester' ||
            userStatus == 'permanently_terminated') {
          _terminationModalShown = true;
          _terminationPollTimer?.cancel();
          if (mounted) _showTerminationModal(userStatus!);
        }
      } catch (e) {
        print('❌ Termination poll error: $e');
      }
    });
  }

  void _showForTerminationModal() {
    showDialog(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red.shade700),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Account Flagged for Termination',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ],
        ),
        content: Text(
          _isPersonnel
              ? 'You failed to return the bike within the grace period. '
                    'Your account is flagged for termination. '
                    'Please return the bike to GSO and report to HRMO immediately.'
              : 'You failed to return the bike within the grace period. '
                    'Your account is flagged for termination. '
                    'Please return the bike to GSO and report to the Discipline Office immediately.',
          style: const TextStyle(fontSize: 14, height: 1.5),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('I Understand — Return Now'),
          ),
        ],
      ),
    );
  }

  void _showTerminationModal(String status) {
    final isSuspended = status == 'suspended_1_semester';
    showDialog(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(
              isSuspended ? Icons.timer_off_rounded : Icons.block_rounded,
              color: isSuspended ? Colors.orange.shade700 : Colors.red.shade700,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isSuspended ? 'Account Suspended' : 'Permanently Banned',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          isSuspended
              ? 'Your account has been suspended for 1 semester due to late return. '
                    'You may apply again after your suspension period ends.'
              : 'Your bike borrowing privileges have been permanently revoked '
                    'due to repeated violations. Please contact the university '
                    'administration for more information.',
          style: const TextStyle(fontSize: 14, height: 1.5),
        ),
        actions: [
          FilledButton(
            onPressed: () {
              Navigator.of(context, rootNavigator: true).pop();
              _goHome();
            },
            style: FilledButton.styleFrom(
              backgroundColor: isSuspended
                  ? Colors.orange.shade700
                  : Colors.red.shade700,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('OK, I understand'),
          ),
        ],
      ),
    );
  }

  // ── Status transition: overdue → terminated ───────────────────────────────
  /// Called every second from _uiTimer. Guards prevent multiple DB writes.
  Future<void> _checkStatusTransitions() async {
    if (_endDate == null || _statusSyncInProgress) return;
    if (_isReturnedTerminated) return; // already returned, stop all transitions
    final needsOverdue = _isOverdueLive && !_overdueStatusSynced;
    final needsTerminated = _isGraceExpiredLive && !_terminatedStatusSynced;
    if (!needsOverdue && !needsTerminated) return;

    _statusSyncInProgress = true;
    try {
      if (needsOverdue) {
        print('⚠️ [Status] Writing overdue to DB...');
        await SupabaseConfig.client
            .from('borrowing_applications_version2')
            .update({'penalty_status': 'overdue'})
            .eq('id', widget.applicationId);
        await SupabaseConfig.client
            .from('borrowing_sessions')
            .update({
              'status': 'overdue',
              'is_overdue': true,
              'overdue_minutes': DateTime.now()
                  .toUtc()
                  .difference(_endDate!.toUtc())
                  .inMinutes,
            })
            .eq('id', widget.sessionId);
        _overdueStatusSynced = true;
        print('✅ [Status] overdue written');
      }

      if (needsTerminated) {
        print('💀 [Status] Writing terminated to DB...');
        final now = DateTime.now().toUtc();

        // 1. Update borrowing_applications and borrowing_sessions
        await SupabaseConfig.client
            .from('borrowing_applications_version2')
            .update({'penalty_status': 'for_termination'})
            .eq('id', widget.applicationId);
        await SupabaseConfig.client
            .from('borrowing_sessions')
            .update({'status': 'terminated'})
            .eq('id', widget.sessionId);

        // 2. Fetch application data needed for liabilities
        // 2. Fetch application data needed for liabilities
        final app = await SupabaseConfig.client
            .from('borrowing_applications_version2')
            .select(
              'first_name, last_name, middle_name, sr_code, employee_no, '
              'office, user_type, campus, assigned_bike_number',
            )
            .eq('id', widget.applicationId)
            .single();

        // Get bike number — prefer application's assigned_bike_number,
        // fall back to session's bike_id → bikes table, then widget.bikeNumber
        String? bikeNumber = app['assigned_bike_number'] as String?;
        if (bikeNumber == null || bikeNumber.isEmpty) {
          try {
            final sessionBike = await SupabaseConfig.client
                .from('borrowing_sessions')
                .select('bike_id, bikes(bike_number)')
                .eq('id', widget.sessionId)
                .single();
            bikeNumber =
                sessionBike['bikes']?['bike_number'] as String? ??
                widget.bikeNumber;
          } catch (_) {
            bikeNumber = widget.bikeNumber;
          }
        }

        final borrowerName =
            '${app['first_name'] ?? ''} ${app['last_name'] ?? ''}'.trim();
        final overdueMinutes = now.difference(_endDate!.toUtc()).inMinutes;
        // In test mode 1 minute = 1 day in real life
        final daysOverdue = SemestralConfig.isTestMode
            ? overdueMinutes
            : now.difference(_endDate!.toUtc()).inDays;
        // 3. Check if liability already exists for this application
        final existing = await SupabaseConfig.client
            .from('liabilities')
            .select('id')
            .eq('application_id', widget.applicationId)
            .maybeSingle();

        if (existing == null) {
          // Insert new liability
          await SupabaseConfig.client.from('liabilities').insert({
            'application_id': widget.applicationId,
            'borrower_name': borrowerName,
            'sr_code': app['sr_code'],
            'employee_no': app['employee_no'],
            'office': app['office'],
            'user_type': app['user_type'] ?? 'student',
            'campus': app['campus'],
            'bike_number': bikeNumber,
            'due_date': _endDate!.toIso8601String(),
            'days_overdue': daysOverdue,
            'status': 'pending',
            'tagged_at': now.toIso8601String(),
          });
          print('✅ [Status] liability inserted');
        } else {
          // Update existing liability
          await SupabaseConfig.client
              .from('liabilities')
              .update({
                'days_overdue': daysOverdue,
                'status': 'pending',
                'tagged_at': now.toIso8601String(),
              })
              .eq('application_id', widget.applicationId);
          print('✅ [Status] liability updated');
        }

        _terminatedStatusSynced = true;
        print('✅ [Status] terminated written');
        // Reset the semestral window timer — this borrow has ended
        await SemestralWindowTimer.instance.reset();
        if (mounted) setState(() {});
      }
    } catch (e) {
      print('❌ [Status] Error syncing status: $e');
    } finally {
      _statusSyncInProgress = false;
    }
  }

  // ── Load Data ─────────────────────────────────────────────────────────────

  Future<void> _loadSessionDetails() async {
    setState(() => _isLoading = true);
    try {
      await SemestralConfig.initFromDB();

      print('🔧 [ActiveSemestral] isTestMode=${SemestralConfig.isTestMode}');

      final session = await SupabaseConfig.client
          .from('borrowing_sessions')
          .select(
            'start_time, bike_id, expected_return_time, is_overdue, status',
          )
          .eq('id', widget.sessionId)
          .single();

      print(
        '📦 [Session] start_time=${session['start_time']}  '
        'expected_return_time=${session['expected_return_time']}  '
        'is_overdue=${session['is_overdue']}  '
        'status=${session['status']}',
      );

      final application = await SupabaseConfig.client
          .from('borrowing_applications_version2')
          .select(
            'bike_collected_at, user_type, employee_no, status, penalty_status',
          )
          .eq('id', widget.applicationId)
          .single();

      print(
        '📦 [Application] bike_collected_at=${application['bike_collected_at']}  '
        'user_type=${application['user_type']}  '
        'status=${application['status']}',
      );

      final existingRenewal = await SupabaseConfig.client
          .from('renewal_applications')
          .select('id, status, activated_at')
          .eq('original_application_id', widget.applicationId)
          .not(
            'status',
            'in',
            '(renewal_health_rejected,renewal_hrmo_rejected,'
                'renewal_chancellor_rejected,renewal_gso_rejected)',
          )
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      print(
        '🔄 [Renewal] existing=${existingRenewal != null ? existingRenewal['status'] : 'none'}  '
        'activated_at=${existingRenewal?['activated_at']}',
      );

      final isPersonnel =
          application['employee_no'] != null ||
          (application['user_type'] as String? ?? 'student') == 'personnel';

      print('👤 [User] isPersonnel=$isPersonnel');

      final sessionStart = session['start_time'] != null
          ? DateTime.parse(session['start_time']).toUtc()
          : (application['bike_collected_at'] != null
                ? DateTime.parse(application['bike_collected_at']).toUtc()
                : null);

      print(
        '⏱️ [Base] sessionStart (UTC)=$sessionStart '
        '(source: ${session['start_time'] != null ? 'start_time' : 'bike_collected_at'})',
      );

      DateTime? endDate;

      if (SemestralConfig.isTestMode) {
        // Always recalculate from start_time — never trust stale stored value
        if (sessionStart != null) {
          endDate = SemestralConfig.calculateEndDate(
            startDate: sessionStart,
            isPersonnel: isPersonnel,
          ).toUtc();
          print(
            '🔁 [TestMode] Recalculated endDate from start_time (UTC)=$endDate',
          );
          await SupabaseConfig.client
              .from('borrowing_sessions')
              .update({'expected_return_time': endDate.toIso8601String()})
              .eq('id', widget.sessionId);
          print('💾 [TestMode] endDate overwritten in DB');
        } else {
          print('⚠️ [TestMode] sessionStart is null — cannot compute endDate');
        }
      } else {
        // Real mode: trust stored value; only compute+save if missing
        if (session['expected_return_time'] != null) {
          endDate = DateTime.parse(session['expected_return_time']).toUtc();
          print('✅ [RealMode] Reusing stored endDate (UTC)=$endDate');
        } else if (sessionStart != null) {
          endDate = SemestralConfig.calculateEndDate(
            startDate: sessionStart,
            isPersonnel: isPersonnel,
          ).toUtc();
          print(
            '🆕 [RealMode] Calculated endDate (UTC)=$endDate  Writing to DB...',
          );
          await SupabaseConfig.client
              .from('borrowing_sessions')
              .update({'expected_return_time': endDate.toIso8601String()})
              .eq('id', widget.sessionId);
          print('💾 [RealMode] endDate saved to DB');
        }
      }

      // Sync guard: if DB already shows overdue/terminated, mark as synced
      final penaltyStatus = application['penalty_status'] as String? ?? '';
      final sessionStatus = session['status'] as String? ?? '';
      if (penaltyStatus == 'overdue' || penaltyStatus == 'for_termination') {
        _overdueStatusSynced = true;
      }
      if (penaltyStatus == 'for_termination' || sessionStatus == 'terminated') {
        _terminatedStatusSynced = true;
      }

      final now = DateTime.now().toUtc();
      print('🕐 [Now UTC] $now');
      if (endDate != null) {
        final diff = endDate.difference(now);
        print(
          '⏳ [Diff] ${diff.inMinutes}m ${diff.inSeconds % 60}s '
          '(${diff.isNegative ? "OVERDUE" : "remaining"})',
        );
      }

      if (!mounted) return;
      setState(() {
        _startTime = session['start_time'] != null
            ? DateTime.parse(session['start_time']).toLocal()
            : null;
        _endDate = endDate;
        _isPersonnel = isPersonnel;
        _hasPendingRenewal = existingRenewal != null;
        _existingRenewalId = existingRenewal != null
            ? existingRenewal['id'] as int
            : null;
        _existingRenewalStatus = existingRenewal != null
            ? existingRenewal['status'] as String?
            : null;
        _penaltyStatus = penaltyStatus;
        _isReturnedTerminated =
            penaltyStatus == 'returned_terminated' ||
            penaltyStatus == 'returned_overdue';

        // If already returned, mark all transition guards as done
        // so _checkStatusTransitions never overwrites it
        if (_isReturnedTerminated) {
          _overdueStatusSynced = true;
          _terminatedStatusSynced = true;
        }

        _isLoading = false;

        // Start polling for discipline decision if returned_terminated
        // Start polling for discipline decision if returned_terminated
        if (_isReturnedTerminated && !_terminationModalShown) {
          _startTerminationPoll();
        }
        // Show immediate modal if already flagged for_termination on load
        if (penaltyStatus == 'for_termination' && !_terminationModalShown) {
          _terminationModalShown = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _showForTerminationModal();
          });
        }
      });
      _animController.forward(from: 0);
    } catch (e) {
      print('❌ [ActiveSemestral] Error loading session: $e');
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  DateTime _toPH(DateTime dt) => dt.toUtc().add(const Duration(hours: 8));

  String _formatDate(DateTime dt) {
    final ph = _toPH(dt);
    final date =
        '${ph.day.toString().padLeft(2, '0')}/'
        '${ph.month.toString().padLeft(2, '0')}/'
        '${ph.year}';

    if (SemestralConfig.isTestMode) {
      final time =
          '${ph.hour.toString().padLeft(2, '0')}:'
          '${ph.minute.toString().padLeft(2, '0')}';
      return '$date $time';
    }
    return date;
  }

  Color get _statusColor {
    if (_isReturnedTerminated) return const Color(0xFF78716C);
    if (_isGraceExpiredLive) return const Color(0xFF7F1D1D);
    if (_isOverdueLive) return const Color(0xFFDC2626);
    return const Color(0xFF16A34A);
  }

  String get _statusLabel {
    if (_isReturnedTerminated) return 'RETURNED';
    if (_isGraceExpiredLive) return 'TERMINATED';
    if (_isOverdueLive) return 'OVERDUE';
    return 'ACTIVE';
  }

  IconData get _statusIcon {
    if (_isReturnedTerminated) return Icons.check_circle_outline_rounded;
    if (_isGraceExpiredLive) return Icons.block_rounded;
    if (_isOverdueLive) return Icons.warning_amber_rounded;
    return Icons.directions_bike_rounded;
  }

  // ── Live computed values ──────────────────────────────────────────────────

  bool get _isOverdueLive {
    if (_endDate == null) return false;
    return DateTime.now().toUtc().isAfter(_endDate!.toUtc());
  }

  bool get _showRenewalLive {
    if (_endDate == null) return false;
    if (_isOverdueLive) return false;
    return SemestralConfig.shouldShowRenewalButton(
      endDate: _endDate!,
      isPersonnel: _isPersonnel,
    );
  }

  // TEST MODE: 3 min grace = 3 days real life | REAL MODE: 3 days
  Duration get _gracePeriod => SemestralConfig.isTestMode
      ? const Duration(minutes: 3)
      : const Duration(days: 3);

  bool get _isGraceExpiredLive {
    if (_endDate == null) return false;
    return DateTime.now().toUtc().isAfter(_endDate!.toUtc().add(_gracePeriod));
  }

  Duration? get _graceTimeRemainingLive {
    if (_endDate == null || !_isOverdueLive) return null;
    final graceEnd = _endDate!.toUtc().add(_gracePeriod);
    final remaining = graceEnd.difference(DateTime.now().toUtc());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  // ── Renewal tap ───────────────────────────────────────────────────────────

  Future<void> _handleRenewalButtonTap() async {
    if (_endDate == null) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final existing = await SupabaseConfig.client
          .from('renewal_applications')
          .select('id, status, activated_at')
          .eq('original_application_id', widget.applicationId)
          .not(
            'status',
            'in',
            '(renewal_health_rejected,renewal_hrmo_rejected,'
                'renewal_chancellor_rejected,renewal_gso_rejected)',
          )
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (!mounted) return;
      if (Navigator.canPop(context)) Navigator.pop(context);

      if (existing != null) {
        if (existing['status'] == 'renewal_gso') {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Your renewal is approved! It will take effect after your current period ends.',
              ),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 4),
            ),
          );
        }
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => RenewalStatusScreen(
              renewalApplicationId: existing['id'] as int,
            ),
          ),
        ).then((_) => _loadSessionDetails());
      } else {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => RenewalApplicationScreen(
              sessionId: widget.sessionId,
              applicationId: widget.applicationId,
              bikeNumber: widget.bikeNumber,
              endDate: _endDate!,
              isPersonnel: _isPersonnel,
            ),
          ),
        ).then((_) => _loadSessionDetails());
      }
    } catch (e) {
      if (mounted) {
        if (Navigator.canPop(context)) Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Something went wrong. Please try again.'),
            backgroundColor: AppTheme.redColor,
          ),
        );
      }
    }
  }

  // ── PDF Viewer ────────────────────────────────────────────────────────────

  Future<void> _viewCompletePDF() async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: AppTheme.whiteColor,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.12),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppTheme.redColor.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.picture_as_pdf_outlined,
                  color: AppTheme.redColor,
                  size: 32,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Opening Document',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Fetching your application form…',
                style: TextStyle(
                  fontSize: 13,
                  color: AppTheme.darkColor.withOpacity(0.5),
                ),
              ),
              const SizedBox(height: 24),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  minHeight: 6,
                  backgroundColor: AppTheme.redColor.withOpacity(0.12),
                  valueColor: AlwaysStoppedAnimation<Color>(AppTheme.redColor),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    try {
      final applicationData = await SupabaseConfig.client
          .from('borrowing_applications_version2')
          .select('application_pdf_url')
          .eq('id', widget.applicationId)
          .single();

      final completePdfUrl = applicationData['application_pdf_url'] as String?;
      if (completePdfUrl == null || completePdfUrl.isEmpty) {
        throw Exception('PDF not available yet.');
      }

      final response = await http.get(Uri.parse(completePdfUrl));
      if (response.statusCode == 200) {
        final tempDir = await getTemporaryDirectory();
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final file = File(
          '${tempDir.path}/application_complete_$timestamp.pdf',
        );
        await file.writeAsBytes(response.bodyBytes);
        if (Navigator.canPop(context)) Navigator.pop(context);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PDFViewerScreen(
              pdfPath: file.path,
              title: 'Complete Application Form',
            ),
          ),
        );
      } else {
        throw Exception('Failed to download PDF: ${response.statusCode}');
      }
    } catch (e) {
      if (Navigator.canPop(context)) Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to load PDF: ${e.toString()}'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  Future<void> _viewRenewalPDF() async {
    if (_existingRenewalId == null) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: AppTheme.whiteColor,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: Colors.teal.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.picture_as_pdf_outlined,
                  color: Colors.teal.shade700,
                  size: 32,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Opening Renewal Form',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Fetching your renewal form…',
                style: TextStyle(
                  fontSize: 13,
                  color: AppTheme.darkColor.withOpacity(0.5),
                ),
              ),
              const SizedBox(height: 24),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  minHeight: 6,
                  backgroundColor: Colors.teal.withOpacity(0.12),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    Colors.teal.shade700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    try {
      final renewal = await SupabaseConfig.client
          .from('renewal_applications')
          .select('renewal_pdf_url')
          .eq('id', _existingRenewalId!)
          .single();

      final pdfUrl = renewal['renewal_pdf_url'] as String?;
      if (pdfUrl == null || pdfUrl.isEmpty)
        throw Exception('Renewal PDF not available yet.');

      final response = await http.get(Uri.parse(pdfUrl));
      if (response.statusCode == 200) {
        final tempDir = await getTemporaryDirectory();
        final file = File('${tempDir.path}/renewal_${_existingRenewalId}.pdf');
        await file.writeAsBytes(response.bodyBytes);
        if (Navigator.canPop(context)) Navigator.pop(context);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                PDFViewerScreen(pdfPath: file.path, title: 'Renewal Form'),
          ),
        );
      } else {
        throw Exception('Failed to download PDF');
      }
    } catch (e) {
      if (Navigator.canPop(context)) Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to load renewal PDF: $e'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8F7F4),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF8F7F4),
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back, color: AppTheme.darkColor),
            onPressed: _goHome,
          ),
          title: Text(
            'Active Ride',
            style: TextStyle(color: AppTheme.darkColor),
          ),
        ),
        body: Center(
          child: CircularProgressIndicator(color: AppTheme.redColor),
        ),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (!didPop) _goHome();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F7F4),
        body: CustomScrollView(
          slivers: [
            SliverAppBar(
              expandedHeight: 220,
              pinned: true,
              backgroundColor: const Color(0xFFA72608),
              leading: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: _goHome,
              ),
              title: const Text(
                'Active Ride',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              flexibleSpace: FlexibleSpaceBar(background: _buildHeroBanner()),
            ),
            SliverToBoxAdapter(
              child: FadeTransition(
                opacity: _fadeAnim,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                  child: Column(
                    children: [
                      _buildRenewalBanner(),
                      _buildSessionCard(),
                      const SizedBox(height: 16),
                      _buildQuickStats(),
                      const SizedBox(height: 16),
                      _buildRemindersCard(),
                      const SizedBox(height: 20),
                      _buildActionButtons(),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Hero Banner ───────────────────────────────────────────────────────────

  Widget _buildHeroBanner() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _isGraceExpiredLive
              ? [const Color(0xFF450A0A), const Color(0xFF7F1D1D)]
              : _isOverdueLive
              ? [const Color(0xFF7F1D1D), const Color(0xFFDC2626)]
              : [const Color(0xFF7F1205), const Color(0xFFA72608)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -30,
            top: -20,
            child: Container(
              width: 160,
              height: 160,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withOpacity(0.06),
              ),
            ),
          ),
          Positioned(
            right: 40,
            bottom: -40,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withOpacity(0.06),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 56, 20, 20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.white.withOpacity(0.3),
                        width: 1.5,
                      ),
                    ),
                    child: const Icon(
                      Icons.directions_bike_rounded,
                      color: Colors.white,
                      size: 38,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.bikeNumber,
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.4),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(_statusIcon, color: Colors.white, size: 13),
                              const SizedBox(width: 5),
                              Text(
                                _statusLabel,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                  letterSpacing: 0.8,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_endDate != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.3),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            SemestralConfig.isTestMode ? 'Ends at' : 'Ends',
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.white.withOpacity(0.8),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _formatDate(_endDate!),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          if (SemestralConfig.isTestMode &&
                              !_isOverdueLive) ...[
                            const SizedBox(height: 2),
                            Text(
                              _buildCountdown(),
                              style: TextStyle(
                                fontSize: 10,
                                color: Colors.white.withOpacity(0.9),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _buildCountdown() {
    if (_endDate == null) return '';
    final diff = _endDate!.toUtc().difference(DateTime.now().toUtc());
    if (diff.isNegative) return 'ENDED';
    final mins = diff.inMinutes;
    final secs = diff.inSeconds % 60;
    return '${mins}m ${secs.toString().padLeft(2, '0')}s left';
  }

  // ── Renewal Banner ────────────────────────────────────────────────────────

  Widget _buildRenewalBanner() {
    final isOverdue = _isOverdueLive || _penaltyStatus == 'overdue';
    final isGraceExpired =
        _isGraceExpiredLive || _penaltyStatus == 'for_termination';
    final showRenewal = _showRenewalLive;

    // ── RETURNED TERMINATED
    if (_isReturnedTerminated) {
      return _buildReturnedTerminatedCard();
    }

    // ── FOR TERMINATION (explicit guard — catches before grace timer evals)
    if (_penaltyStatus == 'for_termination') {
      return _buildTerminatedCard();
    }

    // ── TERMINATED
    if (isGraceExpired) {
      return _buildTerminatedCard();
    }

    // ── OVERDUE ─────────────────────────────────────────────────────────────
    if (isOverdue) {
      // Staff: renewal approved + overdue — this shouldn't happen since we
      // extend their end date on load, but handle it just in case
      if (_isPersonnel && _existingRenewalStatus == 'renewal_gso') {
        return _buildMandatoryReturnCard(
          title: 'Return Bike to Start Extended Period',
          message:
              'Your renewal is approved! Return your bike to GSO. '
              'Your new 6-month period starts after GSO confirms.',
        );
      }

      // Student: renewal approved or pending — must return, renewal activates next sem
      if (_existingRenewalStatus == 'renewal_gso') {
        return _buildMandatoryReturnCard(
          title: 'Semester Ended — Return Bike',
          message:
              'Your renewal for next semester is approved. '
              'Please return your bike to GSO today. '
              'Your new semester ride will be activated by the admin '
              'at the start of next semester.',
        );
      }

      if (_hasPendingRenewal) {
        return _buildMandatoryReturnCard(
          title: 'Borrowing Period Ended',
          message:
              'Your renewal is still being processed. '
              'You are still required to return your bike to GSO today. '
              'Your renewed period will begin once approved and processed.',
        );
      }

      // No renewal — grace period countdown, return only
      return _buildEndedChoiceCard();
    }

    // ── ACTIVE — renewal window ──────────────────────────────────────────────
    if (showRenewal) {
      if (_hasPendingRenewal) {
        return _buildAlertCard(
          color: const Color(0xFFEFF6FF),
          borderColor: const Color(0xFF3B82F6),
          icon: Icons.loop_rounded,
          iconColor: const Color(0xFF3B82F6),
          title: 'Renewal Under Review',
          subtitle: _isPersonnel
              ? 'Your renewal is being processed.'
              : 'Your renewal for next semester is being processed.',
          action: TextButton(
            onPressed: () {
              if (_existingRenewalId != null) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => RenewalStatusScreen(
                      renewalApplicationId: _existingRenewalId!,
                    ),
                  ),
                ).then((_) => _loadSessionDetails());
              }
            },
            child: const Text(
              'Track →',
              style: TextStyle(
                color: Color(0xFF3B82F6),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );
      }

      if (_existingRenewalStatus == 'renewal_gso') {
        return _buildAlertCard(
          color: const Color(0xFFDCFCE7),
          borderColor: const Color(0xFF16A34A),
          icon: Icons.check_circle_rounded,
          iconColor: const Color(0xFF16A34A),
          title: 'Renewal Approved!',
          subtitle: _isPersonnel
              ? 'Your period has been extended. Enjoy your continued ride!'
              : 'Return bike at semester end. New ride starts next semester.',
          action: TextButton(
            onPressed: () {
              if (_existingRenewalId != null) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => RenewalStatusScreen(
                      renewalApplicationId: _existingRenewalId!,
                    ),
                  ),
                ).then((_) => _loadSessionDetails());
              }
            },
            child: const Text(
              'View →',
              style: TextStyle(
                color: Color(0xFF16A34A),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );
      }

      return _buildAlertCard(
        color: const Color(0xFFFFFBEB),
        borderColor: const Color(0xFFF59E0B),
        icon: Icons.access_time_rounded,
        iconColor: const Color(0xFFF59E0B),
        title: 'Borrowing Period Ending Soon',
        subtitle: _isPersonnel
            ? 'Ends on ${_formatDate(_endDate!)}. Renew to extend your period.'
            : 'Semester ends ${_formatDate(_endDate!)}. Apply for next semester.',
        action: TextButton(
          onPressed: _handleRenewalButtonTap,
          child: const Text(
            'Renew →',
            style: TextStyle(
              color: Color(0xFFF59E0B),
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  // ── Terminated card ───────────────────────────────────────────────────────

  Widget _buildTerminatedCard() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF450A0A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF7F1D1D), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.block_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'For Termination — Pending GSO Action',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _isPersonnel
                ? 'You have failed to return the bike within the grace period. '
                      'Your account is flagged for termination. '
                      'Please report to HRMO immediately and return the bike to GSO.'
                : 'You have failed to return the bike within the grace period. '
                      'Your account is flagged for termination. '
                      'Please report to the Discipline Office immediately and return the bike to GSO.',
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withOpacity(0.85),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _navigateToReturn,
              icon: const Icon(Icons.store_rounded, size: 16),
              label: const Text(
                'Return Bike at GSO',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF7F1D1D),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReturnedTerminatedCard() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1917),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF44403C), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.check_circle_outline_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Bike Returned — Liability Pending',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _isPersonnel
                ? 'Your bike has been returned. However, a liability record has been filed due to late return. '
                      'Please proceed to HRMO to process and resolve your liability.'
                : 'Your bike has been returned. However, a liability record has been filed due to late return. '
                      'Please proceed to the Discipline Office to process and resolve your liability.',
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withOpacity(0.85),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.shade900.withOpacity(0.3),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.amber.shade700),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  color: Colors.amber.shade400,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _isPersonnel
                        ? 'Office: HRMO\nStatus: Pending resolution'
                        : 'Office: Discipline Office\nStatus: Pending resolution',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.amber.shade200,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
  // ── Mandatory return card (renewal + overdue) ─────────────────────────────

  Widget _buildMandatoryReturnCard({
    required String title,
    required String message,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.orange.shade600, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.assignment_return_rounded,
                  color: Colors.orange.shade700,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.orange.shade800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            message,
            style: TextStyle(
              fontSize: 13,
              color: Colors.orange.shade900,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 10),
          _buildGraceBox(),
          const SizedBox(height: 10),
          _buildDisciplineWarning(),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _navigateToReturn,
              icon: const Icon(Icons.store_rounded, size: 16),
              label: const Text(
                'Return Bike at GSO',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.orange.shade700,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Ended card — grace countdown, return only ─────────────────────────────

  Widget _buildEndedChoiceCard() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFDC2626), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFDC2626).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.warning_amber_rounded,
                  color: Color(0xFFDC2626),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Your Borrowing Duration Has Ended',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFDC2626),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _isPersonnel
                ? 'Your 6-month borrowing period is complete. '
                      'You must return the bike to GSO immediately.'
                : 'The semester has ended. '
                      'You must return the bike to GSO immediately.',
            style: TextStyle(
              fontSize: 13,
              color: Colors.red.shade900,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 10),
          _buildGraceBox(),
          const SizedBox(height: 10),
          _buildDisciplineWarning(),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _navigateToReturn,
              icon: const Icon(Icons.store_rounded, size: 16),
              label: const Text(
                'Return Bike at GSO',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1D4ED8),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Grace period box (shared) ─────────────────────────────────────────────

  Widget _buildGraceBox() {
    final graceRemaining = _graceTimeRemainingLive;

    String graceText;
    if (graceRemaining != null) {
      if (SemestralConfig.isTestMode) {
        final mins = graceRemaining.inMinutes;
        final secs = graceRemaining.inSeconds % 60;
        graceText =
            'Return within ${mins}m ${secs.toString().padLeft(2, '0')}s to avoid termination.';
      } else {
        final days = graceRemaining.inDays + 1;
        graceText =
            'Return within $days day${days == 1 ? '' : 's'} to avoid termination.';
      }
    } else {
      graceText = '';
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.orange.shade400),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.timer_outlined, color: Colors.orange.shade700, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Grace Period',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.orange.shade700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  graceText.isNotEmpty ? graceText : 'Grace period is active.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.orange.shade800,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Shared discipline warning ─────────────────────────────────────────────

  Widget _buildDisciplineWarning() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F2),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.red.shade300),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.gavel_rounded, color: Colors.red.shade700, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Failure to return the bike will be subject to disciplinary action.',
              style: TextStyle(
                fontSize: 12,
                color: Colors.red.shade700,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlertCard({
    required Color color,
    required Color borderColor,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    Widget? action,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1.5),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: iconColor,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: iconColor.withOpacity(0.8),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (action != null) action,
        ],
      ),
    );
  }

  // ── Session Card ──────────────────────────────────────────────────────────

  Widget _buildSessionCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: Color(0xFFA72608),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.school_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                const Text(
                  'Semestral Borrowing',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _isPersonnel ? 'Personnel' : 'Student',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _buildDetailRow(
                  Icons.timelapse_rounded,
                  'Duration',
                  _isPersonnel ? 'Six (6) Months' : 'One Semester (18 Weeks)',
                ),
                const SizedBox(height: 12),
                _buildDetailRow(
                  Icons.play_circle_outline_rounded,
                  'Started',
                  _startTime != null ? _formatDate(_startTime!) : 'Just now',
                ),
                if (_endDate != null) ...[
                  const SizedBox(height: 12),
                  _buildDetailRow(
                    Icons.event_rounded,
                    'End Date',
                    _formatDate(_endDate!),
                    valueColor: _isOverdueLive ? const Color(0xFFDC2626) : null,
                  ),
                ],
                const SizedBox(height: 12),
                _buildDetailRow(
                  Icons.schedule_rounded,
                  'Daily Return',
                  'Before 5:00 PM',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(
    IconData icon,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: const Color(0xFFA72608).withOpacity(0.08),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: const Color(0xFFA72608)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.darkColor.withOpacity(0.5),
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: valueColor ?? AppTheme.darkColor,
          ),
        ),
      ],
    );
  }

  // ── Quick Stats ───────────────────────────────────────────────────────────

  Widget _buildQuickStats() {
    final diff = _endDate != null
        ? _endDate!.toUtc().difference(DateTime.now().toUtc())
        : null;
    String timeLeftValue;
    String timeLeftLabel;
    Color timeLeftColor;

    if (diff == null) {
      timeLeftValue = '—';
      timeLeftLabel = 'Time Left';
      timeLeftColor = const Color(0xFFA72608);
    } else if (SemestralConfig.isTestMode) {
      if (diff.isNegative) {
        final over = diff.abs();
        timeLeftValue = '${over.inMinutes}m over';
        timeLeftLabel = 'Time Over';
        timeLeftColor = const Color(0xFFDC2626);
      } else {
        final mins = diff.inMinutes;
        final secs = diff.inSeconds % 60;
        timeLeftValue = '${mins}m ${secs.toString().padLeft(2, '0')}s';
        timeLeftLabel = 'Time Left';
        timeLeftColor = mins <= 2
            ? const Color(0xFFDC2626)
            : const Color(0xFFA72608);
      }
    } else {
      final days = diff.inDays;
      timeLeftValue = days < 0 ? '${days.abs()}d over' : '${days}d';
      timeLeftLabel = 'Days Left';
      timeLeftColor = days < 0
          ? const Color(0xFFDC2626)
          : const Color(0xFFA72608);
    }

    return Row(
      children: [
        Expanded(
          child: _buildStatTile(
            icon: SemestralConfig.isTestMode
                ? Icons.timer_rounded
                : Icons.calendar_today_rounded,
            label: timeLeftLabel,
            value: timeLeftValue,
            color: timeLeftColor,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildStatTile(
            icon: _isGraceExpiredLive
                ? Icons.block_rounded
                : _isOverdueLive
                ? Icons.warning_amber_rounded
                : Icons.info_outline_rounded,
            label: 'Status',
            value: _statusLabel,
            color: _statusColor,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildStatTile(
            icon: Icons.store_rounded,
            label: 'Return',
            value: 'GSO Office',
            color: const Color(0xFF2563EB),
          ),
        ),
      ],
    );
  }

  Widget _buildStatTile({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: color,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: AppTheme.darkColor.withOpacity(0.45),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  // ── Reminders Card ────────────────────────────────────────────────────────

  Widget _buildRemindersCard() {
    final reminders = [
      (Icons.shield_outlined, 'Keep bike in good condition'),
      (Icons.report_problem_outlined, 'Report any issues immediately'),
      (Icons.alarm_rounded, 'Return by 5:00 PM daily'),
      (Icons.build_circle_outlined, 'No unauthorized modifications'),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFA72608).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.info_rounded,
                  color: Color(0xFFA72608),
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'Important Reminders',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A1A1A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...reminders.map(
            (r) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Icon(
                    r.$1,
                    size: 16,
                    color: const Color(0xFFA72608).withOpacity(0.7),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    r.$2,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppTheme.darkColor.withOpacity(0.75),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Action Buttons ────────────────────────────────────────────────────────

  void _navigateToReturn() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReturnBikeScreen(
          sessionId: widget.sessionId,
          applicationId: widget.applicationId,
          userId: widget.userId,
          bikeNumber: widget.bikeNumber,
          isPersonnel: _isPersonnel,
        ),
      ),
    ).then((_) => _loadSessionDetails());
  }

  Widget _buildActionButtons() {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _viewCompletePDF,
            icon: const Icon(Icons.picture_as_pdf_rounded, size: 20),
            label: const Text(
              'View Application Form',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFA72608),
              side: const BorderSide(color: Color(0xFFA72608), width: 1.5),
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),

        if (_existingRenewalId != null) ...[
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _viewRenewalPDF,
              icon: const Icon(Icons.autorenew_rounded, size: 20),
              label: const Text(
                'View Renewal Form',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.teal.shade700,
                side: BorderSide(color: Colors.teal.shade700, width: 1.5),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        if (!_isReturnedTerminated)
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _navigateToReturn,
              icon: const Icon(Icons.assignment_return_rounded, size: 20),
              label: const Text(
                'Return Bike',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1D4ED8),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
