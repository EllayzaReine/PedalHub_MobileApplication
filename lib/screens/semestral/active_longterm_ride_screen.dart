import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../config/app_theme.dart';
import '../../config/longterm_config.dart';
import '../../services/semestral_window_timer.dart';
import '../../config/supabase_config.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:http/http.dart' as http;
import 'renewal_application_screen_version2.dart';
import 'renewal_status_screen_version2.dart';
import 'return_bike_screen.dart';
import '../../screens/main/main_navigation.dart';
import 'package:share_plus/share_plus.dart';

class PDFViewerScreen extends StatelessWidget {
  final String pdfPath;
  final String title;
  const PDFViewerScreen({Key? key, required this.pdfPath, required this.title})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.whiteColor,
      // NEW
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
        actions: [
          IconButton(
            icon: Icon(Icons.download_rounded, color: AppTheme.darkColor),
            tooltip: 'Download PDF',
            onPressed: () async {
              try {
                await Share.shareXFiles([XFile(pdfPath)], subject: title);
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Could not download PDF.'),
                    backgroundColor: AppTheme.redColor,
                  ),
                );
              }
            },
          ),
        ],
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

class ActiveLongTermRideScreen extends StatefulWidget {
  final int sessionId;
  final String bikeNumber;
  final int applicationId;
  final String userId;

  const ActiveLongTermRideScreen({
    Key? key,
    required this.sessionId,
    required this.bikeNumber,
    required this.applicationId,
    required this.userId,
  }) : super(key: key);

  @override
  State<ActiveLongTermRideScreen> createState() =>
      _LongTermSemestralRideScreenState();
}

class _LongTermSemestralRideScreenState extends State<ActiveLongTermRideScreen>
    with SingleTickerProviderStateMixin {
  bool _isLoading = true;
  DateTime? _startTime;
  DateTime? _endDate;
  bool _isPersonnel = false;
  String _sessionStatus = '';

  bool _hasPendingRenewal = false;
  int? _existingRenewalId;
  String? _existingRenewalStatus;

  // ── Status transition guards — prevent repeated DB writes ─────────────────
  bool _overdueStatusSynced = false;
  bool _terminatedStatusSynced = false;
  bool _statusSyncInProgress = false;
  bool _isReturnedTerminated = false;
  String _penaltyStatus = '';
  bool _isRenewalRejected = false;
  String _rejectionStatus = '';
  Timer? _renewalCheckTimer;
  Timer? _uiTimer;
  Timer? _terminationPollTimer;
  bool _terminationModalShown = false;
  bool _renewalWindowNotifSent = false;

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
          final suspensionEndDate = LongTermConfig.isTestMode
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
                'termination_status': (currentCount + 1) >= 2
                    ? 'permanently_terminated'
                    : appPenaltyStatus,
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

          // Close the session so it no longer appears in the active filter
          await SupabaseConfig.client
              .from('borrowing_sessions')
              .update({'status': 'completed'})
              .eq('id', widget.sessionId);

          debugPrint(
            '✅ Synced termination to users: $appPenaltyStatus, count: ${currentCount + 1}',
          );

          // Insert liability now that admin has confirmed termination
          try {
            final appData = await SupabaseConfig.client
                .from('borrowing_applications_version2')
                .select(
                  'first_name, last_name, id_no, college_office, '
                  'user_type, campus, assigned_bike_number',
                )
                .eq('id', widget.applicationId)
                .single();

            String? bikeNumber = appData['assigned_bike_number'] as String?;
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
                '${appData['first_name'] ?? ''} ${appData['last_name'] ?? ''}'
                    .trim();

            final existing = await SupabaseConfig.client
                .from('liabilities_version2')
                .select('id')
                .eq('application_id', widget.applicationId)
                .maybeSingle();

            if (existing == null) {
              await SupabaseConfig.client.from('liabilities_version2').insert({
                'application_id': widget.applicationId,
                'session_id': widget.sessionId,
                'user_id': widget.userId,
                'borrower_name': borrowerName,
                'id_no': appData['id_no'],
                'campus': appData['campus'] ?? '',
                'user_type': appData['user_type'] ?? 'student',
                'college_office': appData['college_office'],
                'bike_number': bikeNumber,
                'reason': 'Late return — grace period exceeded',
                'penalty_status': appPenaltyStatus!,
                'forwarded_by': widget.userId,
                'tagged_at': now.toIso8601String(),
              });
              debugPrint('✅ Liability inserted after admin confirmation');
            } else {
              await SupabaseConfig.client
                  .from('liabilities_version2')
                  .update({
                    'penalty_status': appPenaltyStatus!,
                    'tagged_at': now.toIso8601String(),
                  })
                  .eq('application_id', widget.applicationId);
              debugPrint('✅ Liability updated after admin confirmation');
            }
          } catch (e) {
            debugPrint('❌ Liability insert error: $e');
          }

          _terminationModalShown = true;
          _terminationPollTimer?.cancel();
          if (mounted) _showTerminationModal(appPenaltyStatus!);
          return;
        }

        // Fallback: check users.termination_status
        final user = await SupabaseConfig.client
            .from('users')
            .select('termination_status, suspension_end_date')
            .eq('id', widget.userId)
            .maybeSingle();

        final userStatus = user?['termination_status'] as String?;
        final suspEndRaw = user?['suspension_end_date'];
        final suspExpired =
            suspEndRaw != null &&
            DateTime.now().toUtc().isAfter(
              DateTime.parse(suspEndRaw.toString()).toUtc(),
            );

        if (userStatus == 'permanently_terminated' ||
            (userStatus == 'suspended_1_semester' && !suspExpired)) {
          _terminationModalShown = true;
          _terminationPollTimer?.cancel();
          if (mounted) _showTerminationModal(userStatus!);
        }
      } catch (e) {
        print('❌ Termination poll error: $e');
      }
    });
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
  Future<void> _checkStatusTransitions() async {
    if (_endDate == null || _statusSyncInProgress) return;
    if (_isReturnedTerminated) return;
    if (_penaltyStatus == 'missing_bike') return;
    if (_penaltyStatus == 'suspended_1_semester') return;
    if (_penaltyStatus == 'permanently_terminated') return;
    if (_sessionStatus == 'forwarded_discipline') return;
    if (_sessionStatus == 'forwarded_hrmo') return;
    if (_sessionStatus == 'missing_bike') return;
    final needsOverdue = _isOverdueLive && !_overdueStatusSynced;
    final needsTerminated = _isGraceExpiredLive && !_terminatedStatusSynced;
    if (needsOverdue || needsTerminated) {
      debugPrint(
        '⚠️ [Transition] needsOverdue=$needsOverdue needsTerminated=$needsTerminated '
        '_isOverdueLive=$_isOverdueLive _isGraceExpiredLive=$_isGraceExpiredLive '
        '_overdueStatusSynced=$_overdueStatusSynced _terminatedStatusSynced=$_terminatedStatusSynced '
        'endDate=$_endDate',
      );
    }
    // Fire renewal window notification once
    if (_showRenewalLive && !_renewalWindowNotifSent && !_hasPendingRenewal) {
      _renewalWindowNotifSent = true;
      () async {
        try {
          await SupabaseConfig.client.from('notifications').insert({
            'user_id': widget.userId,
            'title': '🔔 Renewal Window Now Open',
            'message':
                'You can now apply for renewal. Tap to renew before your period ends.',
            'type': 'ride_alert',
            'related_type': 'longterm_application',
            'related_id': widget.applicationId,
            'is_read': false,
          });
          await SupabaseConfig.client.functions.invoke(
            'send-push',
            body: {
              'user_id': widget.userId,
              'title': '🔔 Renewal Window Now Open',
              'body':
                  'You can now apply for renewal. Tap to renew before your period ends.',
            },
          );
        } catch (e) {
          debugPrint('❌ Renewal notif error: $e');
        }
      }();
    }

    if (!needsOverdue && !needsTerminated) return;
    _statusSyncInProgress = true;
    try {
      if (needsOverdue) {
        if (_renewalProtectsFromOverdue) {
          _overdueStatusSynced = true;
          _terminatedStatusSynced = true;
          print(
            '⏭️ [Status] Skipping overdue — renewal at protected stage: $_existingRenewalStatus',
          );
          return;
        }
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
        if (_renewalProtectsFromOverdue) {
          _terminatedStatusSynced = true;
          print(
            '⏭️ [Status] Skipping terminated — renewal at protected stage: $_existingRenewalStatus',
          );
          return;
        }

        print('💀 [Status] Writing for_termination to DB...');

        // If renewal was in progress but not yet at bike stage, cancel it
        final Map<String, dynamic> appUpdate = {
          'penalty_status': 'for_termination',
        };
        if (_hasPendingRenewal && !_renewalProtectsFromOverdue) {
          appUpdate['status'] = 'renewal_cancelled';
          print(
            '🚫 [Status] Cancelling early-stage renewal: $_existingRenewalStatus',
          );
        }

        await SupabaseConfig.client
            .from('borrowing_applications_version2')
            .update(appUpdate)
            .eq('id', widget.applicationId);
        await SupabaseConfig.client
            .from('borrowing_sessions')
            .update({'status': 'for_termination'})
            .eq('id', widget.sessionId);

        _terminatedStatusSynced = true;
        print(
          '✅ [Status] for_termination written — liability deferred to admin confirmation',
        );
        await SemestralWindowTimer.instance.reset();
        if (mounted) setState(() {});
      }
    } catch (e, stack) {
      print('❌ [Status] Error syncing status: $e');
      print('❌ [Status] Stack: $stack');
    } finally {
      _statusSyncInProgress = false;
    }
  }

  // ── Load Data ─────────────────────────────────────────────────────────────

  Future<void> _loadSessionDetails() async {
    _uiTimer?.cancel(); // stop timer during load

    setState(() => _isLoading = true);
    try {
      await LongTermConfig.initFromDB();

      print('🔧 [ActiveSemestral] isTestMode=${LongTermConfig.isTestMode}');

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
          .select('gso_date_signed, user_type, status, penalty_status')
          .eq('id', widget.applicationId)
          .single();

      print(
        '📦 [Application] bike_collected_at=${application['bike_collected_at']}  '
        'user_type=${application['user_type']}  '
        'status=${application['status']}',
      );

      const renewalStatuses = [
        'renewal_applied',
        'renewal_hrmo_approved',
        'renewal_osd_approved',
        'active_renewal',
        'renewal_medical_scheduled',
        'renewal_medical_approved',
        'renewal_medical_reassessment',
        'renewal_medical_reassessment_approved',
        'renewal_bike_checked',
        'renewal_bike_returned',
        'renewal_bike_damaged',
        'renewal_bike_damage_reported',
        'renewal_pending_next_sem',
        'forwarded_discipline',
        'forwarded_hrmo',
        // NOTE: renewal_osd_rejected, renewal_hrmo_rejected, renewal_medical_rejected
        // are intentionally excluded — rejected renewals are NOT active renewals
      ];
      final appStatus0 = application['status'] as String? ?? '';
      const rejectionStatuses = [
        'renewal_osd_rejected',
        'renewal_hrmo_rejected',
        'renewal_medical_rejected',
        'renewal_health_rejected_final',
      ];

      final existingRenewal = renewalStatuses.contains(appStatus0)
          ? {'id': widget.applicationId, 'status': appStatus0}
          : null;
      final isRenewalRejected = rejectionStatuses.contains(appStatus0);
      final rejectionStatus = isRenewalRejected ? appStatus0 : '';
      print('🔄 [Renewal] existing=${existingRenewal?['status'] ?? 'none'}');
      final isPersonnel =
          (application['user_type'] as String? ?? 'student') == 'personnel';
      print('👤 [User] isPersonnel=$isPersonnel');

      final sessionStart = session['start_time'] != null
          ? DateTime.parse(session['start_time']).toUtc()
          : (application['gso_date_signed'] != null
                ? DateTime.parse(application['gso_date_signed']).toUtc()
                : null);
      print(
        '⏱️ [Base] sessionStart (UTC)=$sessionStart '
        '(source: ${session['start_time'] != null ? 'start_time' : 'bike_collected_at'})',
      );

      DateTime? endDate;

      if (LongTermConfig.isTestMode) {
        // Trust stored expected_return_time if it exists
        if (session['expected_return_time'] != null) {
          endDate = DateTime.parse(session['expected_return_time']).toUtc();
          print('✅ [TestMode] Reusing stored endDate (UTC)=$endDate');
        } else if (sessionStart != null) {
          // Only calculate + save if there's no stored value yet
          endDate = LongTermConfig.calculateEndDate(
            startDate: sessionStart,
            isPersonnel: isPersonnel,
          ).toUtc();
          print(
            '🆕 [TestMode] Calculated endDate from start_time (UTC)=$endDate',
          );
          await SupabaseConfig.client
              .from('borrowing_sessions')
              .update({'expected_return_time': endDate.toIso8601String()})
              .eq('id', widget.sessionId);
          print('💾 [TestMode] endDate saved to DB');
        } else {
          print('⚠️ [TestMode] sessionStart is null — cannot compute endDate');
        }
      } else {
        // Real mode: trust stored value; only compute+save if missing
        if (session['expected_return_time'] != null) {
          endDate = DateTime.parse(session['expected_return_time']).toUtc();
          print('✅ [RealMode] Reusing stored endDate (UTC)=$endDate');
        } else if (sessionStart != null) {
          endDate = LongTermConfig.calculateEndDate(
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
      final appStatus = application['status'] as String? ?? '';
      final penaltyStatus = application['penalty_status'] as String? ?? '';
      var sessionStatus = session['status'] as String? ?? '';
      // ── Force-write overdue if live but DB not yet updated ────────────────
      final now2 = DateTime.now().toUtc();
      final endDateForCheck = endDate;
      const overdueProtectedStatuses = [
        'renewal_bike_checked',
        'renewal_bike_returned',
        'renewal_bike_damaged',
        'renewal_bike_damage_reported',
        'renewal_pending_next_sem',
        // 'active_renewal' intentionally removed —
        // once claimed, the new cycle must track overdue/termination normally
        'forwarded_discipline',
        'forwarded_hrmo',
      ];
      if (endDateForCheck != null &&
          now2.isAfter(endDateForCheck) &&
          sessionStatus != 'overdue' &&
          sessionStatus != 'for_termination' &&
          penaltyStatus != 'for_termination' &&
          penaltyStatus != 'returned_terminated' &&
          penaltyStatus != 'returned_overdue' &&
          penaltyStatus != 'suspended_1_semester' &&
          penaltyStatus != 'permanently_terminated' &&
          penaltyStatus != 'missing_bike' &&
          sessionStatus != 'forwarded_discipline' &&
          sessionStatus != 'forwarded_hrmo' &&
          sessionStatus != 'missing_bike') {
        // Check if renewal is active before force-writing
        if (!overdueProtectedStatuses.contains(appStatus)) {
          debugPrint('🔥 [Load] Force-writing overdue on load...');
          try {
            await SupabaseConfig.client
                .from('borrowing_applications_version2')
                .update({'penalty_status': 'overdue'})
                .eq('id', widget.applicationId);
            await SupabaseConfig.client
                .from('borrowing_sessions')
                .update({
                  'status': 'overdue',
                  'is_overdue': true,
                  'overdue_minutes': now2.difference(endDateForCheck).inMinutes,
                })
                .eq('id', widget.sessionId);
            sessionStatus =
                'overdue'; // sync local var so setState below picks it up
            debugPrint('✅ [Load] Force-wrote overdue on load');
          } catch (e) {
            debugPrint('❌ [Load] Force-write overdue failed: $e');
          }
        }
      }
      // Fix session status if app is already overdue but session wasn't updated
      if (penaltyStatus == 'overdue' &&
          sessionStatus != 'overdue' &&
          sessionStatus != 'for_termination' &&
          sessionStatus != 'completed' &&
          !overdueProtectedStatuses.contains(appStatus)) {
        try {
          final now3 = DateTime.now().toUtc();
          await SupabaseConfig.client
              .from('borrowing_sessions')
              .update({
                'status': 'overdue',
                'is_overdue': true,
                'overdue_minutes': endDateForCheck != null
                    ? now3.difference(endDateForCheck).inMinutes
                    : 0,
              })
              .eq('id', widget.sessionId);
          sessionStatus =
              'overdue'; // sync local var so setState below picks it up
          debugPrint('✅ [Load] Fixed session status to overdue');
        } catch (e) {
          debugPrint('❌ [Load] Failed to fix session status: $e');
        }
      }

      if (penaltyStatus == 'overdue' ||
          penaltyStatus == 'for_termination' ||
          penaltyStatus == 'missing_bike' ||
          penaltyStatus == 'suspended_1_semester' ||
          penaltyStatus == 'permanently_terminated' ||
          sessionStatus == 'forwarded_discipline' ||
          sessionStatus == 'forwarded_hrmo' ||
          sessionStatus == 'missing_bike') {
        _overdueStatusSynced = true;
        // Only lock termination if already AT or BEYOND for_termination.
        // If still just 'overdue', leave _terminatedStatusSynced = false
        // so the grace-period timer can still promote it to for_termination.
        if (penaltyStatus != 'overdue') {
          _terminatedStatusSynced = true;
        }
      }
      // If renewal is in progress, suppress termination entirely

      if (overdueProtectedStatuses.contains(appStatus)) {
        _overdueStatusSynced = true;
        _terminatedStatusSynced = true;
      }

      // active_renewal is a live cycle — reset guards so the new period
      // can naturally progress to overdue → for_termination if needed
      if (appStatus == 'active_renewal' &&
          penaltyStatus != 'overdue' &&
          penaltyStatus != 'for_termination') {
        _overdueStatusSynced = false;
        _terminatedStatusSynced = false;
      }
      if (penaltyStatus == 'for_termination' || sessionStatus == 'terminated') {
        if (overdueProtectedStatuses.contains(appStatus)) {
          // Only restore session if renewal is at bike stage or beyond
          await SupabaseConfig.client
              .from('borrowing_sessions')
              .update({'status': 'active', 'is_overdue': false})
              .eq('id', widget.sessionId);
          _overdueStatusSynced = true;
          _terminatedStatusSynced = true;
          print(
            '✅ [Fix] Session restored to active — renewal at protected stage: $appStatus',
          );
        } else {
          _terminatedStatusSynced = true;
        }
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
        _sessionStatus = sessionStatus;
        _hasPendingRenewal = existingRenewal != null;
        _existingRenewalId = existingRenewal != null
            ? existingRenewal['id'] as int
            : null;
        final rawRenewalStatus = existingRenewal != null
            ? existingRenewal['status'] as String?
            : null;
        // active_renewal = completed cycle, treat as no pending renewal
        _existingRenewalStatus = rawRenewalStatus == 'active_renewal'
            ? null
            : rawRenewalStatus;
        _hasPendingRenewal =
            existingRenewal != null && rawRenewalStatus != 'active_renewal';
        _penaltyStatus = penaltyStatus;
        _isRenewalRejected = isRenewalRejected;
        _rejectionStatus = rejectionStatus;
        _isReturnedTerminated =
            penaltyStatus == 'returned_terminated' ||
            penaltyStatus == 'returned_overdue';
        // If already returned_terminated, mark all transition guards as done
        // so _checkStatusTransitions never overwrites it
        if (_isReturnedTerminated) {
          _overdueStatusSynced = true;
          _terminatedStatusSynced = true;
        }

        _isLoading = false;

        // Start polling for discipline decision if returned_terminated
        // Start polling for discipline decision if returned_terminated or missing_bike
        if ((_isReturnedTerminated ||
                penaltyStatus == 'missing_bike' ||
                sessionStatus == 'forwarded_discipline' ||
                sessionStatus == 'forwarded_hrmo') &&
            !_terminationModalShown) {
          _startTerminationPoll();
        }
      });
      _animController.forward(from: 0);
      // Restart timer after load completes
      _uiTimer?.cancel();
      _uiTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) {
          setState(() {});
          _checkStatusTransitions();
        }
      });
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

    if (LongTermConfig.isTestMode) {
      final time =
          '${ph.hour.toString().padLeft(2, '0')}:'
          '${ph.minute.toString().padLeft(2, '0')}';
      return '$date $time';
    }
    return date;
  }

  Color get _statusColor {
    if (_isReturnedTerminated) return const Color(0xFF78716C);
    if (_penaltyStatus == 'missing_bike') return const Color(0xFF7F1D1D);
    if (_existingRenewalStatus == 'forwarded_discipline' ||
        _existingRenewalStatus == 'forwarded_hrmo')
      return Colors.orange.shade700;
    if (_isGraceExpiredLive) return const Color(0xFF7F1D1D);
    if (_isOverdueLive) return const Color(0xFFDC2626);
    return const Color(0xFF16A34A);
  }

  String get _statusLabel {
    if (_isReturnedTerminated) return 'RETURNED';
    if (_penaltyStatus == 'missing_bike') return 'MISSING';
    if (_existingRenewalStatus == 'forwarded_discipline' ||
        _existingRenewalStatus == 'forwarded_hrmo')
      return 'FORWARDED';
    if (_isGraceExpiredLive) return 'TERMINATED';
    if (_isOverdueLive) return 'OVERDUE';
    return 'ACTIVE';
  }

  IconData get _statusIcon {
    if (_isReturnedTerminated) return Icons.check_circle_outline_rounded;
    if (_penaltyStatus == 'missing_bike') return Icons.search_off_rounded;
    if (_existingRenewalStatus == 'forwarded_discipline' ||
        _existingRenewalStatus == 'forwarded_hrmo')
      return Icons.gavel_rounded;
    if (_isGraceExpiredLive) return Icons.block_rounded;
    if (_isOverdueLive) return Icons.warning_amber_rounded;
    return Icons.directions_bike_rounded;
  }

  String get _rejectionContactMessage {
    switch (_rejectionStatus) {
      case 'renewal_medical_rejected':
      case 'renewal_health_rejected_final':
        return 'Your renewal was rejected due to medical assessment. Please contact the Medical/Health Office for more information.';
      case 'renewal_hrmo_rejected':
        return 'Your renewal was rejected. Please contact HRMO for more information.';
      case 'renewal_osd_rejected':
      default:
        return _isPersonnel
            ? 'Your renewal was rejected. Please contact HRMO for more information.'
            : 'Your renewal was rejected. Please contact the OSD for more information.';
    }
  }

  // ── Live computed values ──────────────────────────────────────────────────
  bool get _isOverdueLive {
    if (_endDate == null) return false;
    return DateTime.now().toUtc().isAfter(_endDate!.toUtc());
  }

  /// Only block overdue/termination if the renewal is at bike-check stage or later.
  /// Early stages like renewal_medical_approved still deserve penalty tracking.
  bool get _renewalProtectsFromOverdue {
    const protectedStatuses = [
      'renewal_bike_checked',
      'renewal_bike_returned',
      'renewal_bike_damaged',
      'renewal_bike_damage_reported',
      'renewal_pending_next_sem',
      'forwarded_discipline',
      'forwarded_hrmo',
    ];
    return protectedStatuses.contains(_existingRenewalStatus);
  }

  bool get _showRenewalLive {
    if (_endDate == null) return false;
    if (_isOverdueLive) return false;
    return LongTermConfig.shouldShowRenewalButton(
      endDate: _endDate!,
      isPersonnel: _isPersonnel,
    );
  }

  // TEST MODE: 3 min grace = 3 days real life | REAL MODE: 3 days
  Duration get _gracePeriod => LongTermConfig.isTestMode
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
      const renewalStatuses = [
        'renewal_applied',
        'renewal_hrmo_approved',
        'renewal_osd_approved',
        'renewal_medical_scheduled',
        'renewal_medical_approved',
        'renewal_medical_reassessment',
        'renewal_medical_reassessment_approved',
        'renewal_bike_checked',
        'renewal_bike_returned',
        'renewal_bike_damaged',
        'renewal_bike_damage_reported',
        'renewal_pending_next_sem',
        'forwarded_discipline',
        'forwarded_hrmo',
        'active_renewal',
        // rejection statuses intentionally excluded
      ];
      final appData = await SupabaseConfig.client
          .from('borrowing_applications_version2')
          .select('status')
          .eq('id', widget.applicationId)
          .single();
      final appStatus = appData['status'] as String? ?? '';
      final existingRenewal = renewalStatuses.contains(appStatus)
          ? {'id': widget.applicationId, 'status': appStatus}
          : null;

      if (!mounted) return;
      if (Navigator.canPop(context)) Navigator.pop(context);

      if (existingRenewal != null) {
        if (existingRenewal['status'] == 'active_renewal') {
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
            builder: (_) => RenewalStatusScreenVersion2(
              renewalApplicationId: existingRenewal['id'] as int,
              sessionId: widget.sessionId, // ← add this
            ),
          ),
        ).then((_) => _loadSessionDetails());
      } else {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => RenewalApplicationScreenVersion2(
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
          .from('borrowing_applications_version2')
          .select('renewal_pdf_url')
          .eq('id', widget.applicationId)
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
                              Flexible(
                                child: Text(
                                  _statusLabel,
                                  style: const TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    letterSpacing: 0.5,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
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
                            LongTermConfig.isTestMode ? 'Ends at' : 'Ends',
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
                          if (LongTermConfig.isTestMode && !_isOverdueLive) ...[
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
    final isOverdue = _isOverdueLive;
    final isGraceExpired = _isGraceExpiredLive;
    final showRenewal = _showRenewalLive;
    if (_penaltyStatus == 'bike_returned') {
      return _buildBikeReturnedWithRenewalCard();
    }

    if (_penaltyStatus == 'missing_bike') {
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
                    Icons.search_off_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Bike Reported Missing',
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
                  ? 'Your assigned bike has been flagged as missing. '
                        'Please report to HRMO immediately to resolve this matter.'
                  : 'Your assigned bike has been flagged as missing. '
                        'Please report to the Discipline Office immediately to resolve this matter.',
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
                          ? 'Office: HRMO\nStatus: Pending investigation'
                          : 'Office: Discipline Office\nStatus: Pending investigation',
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

    if (_isReturnedTerminated) {
      return Column(
        children: [
          _buildReturnedTerminatedCard(),
          if (_isRenewalRejected)
            _buildAlertCard(
              color: const Color(0xFFFFF1F2),
              borderColor: const Color(0xFFDC2626),
              icon: Icons.cancel_rounded,
              iconColor: const Color(0xFFDC2626),
              title: 'Renewal Application Rejected',
              subtitle: _rejectionContactMessage,
              action: TextButton(
                onPressed: () {
                  if (_existingRenewalId != null) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => RenewalStatusScreenVersion2(
                          renewalApplicationId: _existingRenewalId!,
                          sessionId: widget.sessionId,
                        ),
                      ),
                    ).then((_) => _loadSessionDetails());
                  }
                },
                child: const Text(
                  'View →',
                  style: TextStyle(
                    color: Color(0xFFDC2626),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      );
    }

    if (_existingRenewalStatus == 'forwarded_discipline' ||
        _existingRenewalStatus == 'forwarded_hrmo' ||
        _sessionStatus == 'forwarded_discipline' ||
        _sessionStatus == 'forwarded_hrmo') {
      return Column(
        children: [
          _buildAlertCard(
            color: const Color(0xFFFFF3E0),
            borderColor: Colors.orange.shade600,
            icon: Icons.gavel_rounded,
            iconColor: Colors.orange.shade700,
            title: 'Case Forwarded for Review',
            subtitle: _isPersonnel
                ? 'Your case has been forwarded to HRMO for review.'
                : 'Your case has been forwarded to the Discipline Office for review.',
            action: null,
          ),
        ],
      );
    }

    if (_penaltyStatus == 'for_termination' || isGraceExpired) {
      return Column(
        children: [
          _buildTerminatedCard(),
          if (_isRenewalRejected)
            _buildAlertCard(
              color: const Color(0xFFFFF1F2),
              borderColor: const Color(0xFFDC2626),
              icon: Icons.cancel_rounded,
              iconColor: const Color(0xFFDC2626),
              title: 'Renewal Application Rejected',
              subtitle: _rejectionContactMessage,
              action: TextButton(
                onPressed: () {
                  if (_existingRenewalId != null) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => RenewalStatusScreenVersion2(
                          renewalApplicationId: _existingRenewalId!,
                          sessionId: widget.sessionId,
                        ),
                      ),
                    ).then((_) => _loadSessionDetails());
                  }
                },
                child: const Text(
                  'View →',
                  style: TextStyle(
                    color: Color(0xFFDC2626),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      );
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
      return Column(
        children: [
          _buildEndedChoiceCard(),
          if (_isRenewalRejected)
            _buildAlertCard(
              color: const Color(0xFFFFF1F2),
              borderColor: const Color(0xFFDC2626),
              icon: Icons.cancel_rounded,
              iconColor: const Color(0xFFDC2626),
              title: 'Renewal Application Rejected',
              subtitle: _rejectionContactMessage,
              action: null,
            ),
        ],
      );
    }

    if (_isRenewalRejected) {
      return _buildAlertCard(
        color: const Color(0xFFFFF1F2),
        borderColor: const Color(0xFFDC2626),
        icon: Icons.cancel_rounded,
        iconColor: const Color(0xFFDC2626),
        title: 'Renewal Application Rejected',
        subtitle: _isPersonnel
            ? 'Your renewal was rejected. Please contact HRMO for more information.'
            : 'Your renewal was rejected. Please contact the OSD for more information.',
        action: null,
      );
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
                    builder: (_) => RenewalStatusScreenVersion2(
                      renewalApplicationId: _existingRenewalId!,
                      sessionId: widget.sessionId, // ← add this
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

      if (_existingRenewalStatus == 'active_renewal') {
        // Clear renewal state so user can apply fresh
        if (_hasPendingRenewal) {
          setState(() {
            _hasPendingRenewal = false;
            _existingRenewalId = null;
            _existingRenewalStatus = null;
          });
        }
        // Fall through to normal renewal window logic below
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

  Widget _buildBikeReturnedWithRenewalCard() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF3B82F6), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF3B82F6).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.check_circle_outline_rounded,
                  color: Color(0xFF3B82F6),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Bike Returned — Renewal Continuing',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF3B82F6),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _isPersonnel
                ? 'Your bike has been returned. Your renewal application is still being processed.'
                : 'Your bike has been returned. Your renewal for next semester is still being processed.',
            style: TextStyle(
              fontSize: 13,
              color: const Color(0xFF1E3A5F),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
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
      if (LongTermConfig.isTestMode) {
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
                  _isPersonnel ? 'Six (6) Months' : 'One Semester',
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
    } else if (LongTermConfig.isTestMode) {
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
            icon: LongTermConfig.isTestMode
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
              fontSize: 10,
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
        // ── TEMP: Force Renewal Button (remove before production) ────────────
        if (!LongTermConfig.isTestMode)
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                if (_hasPendingRenewal && _existingRenewalId != null) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RenewalStatusScreenVersion2(
                        renewalApplicationId: _existingRenewalId!,
                        sessionId: widget.sessionId,
                      ),
                    ),
                  ).then((_) => _loadSessionDetails());
                } else {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RenewalApplicationScreenVersion2(
                        sessionId: widget.sessionId,
                        applicationId: widget.applicationId,
                        bikeNumber: widget.bikeNumber,
                        endDate: _endDate ?? DateTime.now(),
                        isPersonnel: _isPersonnel,
                      ),
                    ),
                  ).then((_) => _loadSessionDetails());
                }
              },
              icon: const Icon(Icons.refresh_rounded, size: 20),
              label: Text(
                _hasPendingRenewal
                    ? '[DEV] View Renewal Status'
                    : '[DEV] Apply for Renewal',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.purple.shade700,
                side: BorderSide(color: Colors.purple.shade700, width: 1.5),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),

        // ── END TEMP ──────────────────────────────────────────────────────────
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

        if (!_isReturnedTerminated &&
            _penaltyStatus != 'for_termination' &&
            !_isGraceExpiredLive)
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
