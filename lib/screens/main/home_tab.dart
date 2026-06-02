import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../../config/longterm_config.dart';
import '../../providers/auth_provider.dart';
import '../../providers/bike_provider.dart';
import '../../widgets/weather_widget.dart';
import '../../widgets/bike_availability_widget.dart';
import '../../widgets/active_ride_card.dart';
import '../../widgets/application_status_card.dart';
import '../profile/ride_history.dart';
import '../../widgets/profile_completion_overlay.dart';
import '../../widgets/active_longterm_card.dart';
import '../../widgets/pending_request_card.dart';
import '../semestral/renewal_status_screen_version2.dart';
import '../../widgets/longterm_application_status_card.dart';

class HomeTab extends StatefulWidget {
  final Function(int)? onNavigateToTab;

  const HomeTab({Key? key, this.onNavigateToTab}) : super(key: key);

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  bool _isLoading = true;
  int? _renewalId;
  String? _renewalStatus;
  bool _terminationModalShown = false;

  RealtimeChannel? _sessionChannel;
  RealtimeChannel? _applicationChannel;
  RealtimeChannel? _systemSettingsChannel;

  @override
  void initState() {
    super.initState();
    _loadData();
    _subscribeToSystemSettings();
  }

  @override
  void dispose() {
    _sessionChannel?.unsubscribe();
    _applicationChannel?.unsubscribe();
    _systemSettingsChannel?.unsubscribe();
    super.dispose();
  }

  void _subscribeToSystemSettings() {
    _systemSettingsChannel = SupabaseConfig.client
        .channel('home_tab_system_settings')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'system_settings',
          callback: (_) {
            if (mounted) _silentRefresh();
          },
        )
        .subscribe();
  }

  Future<void> _loadData() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final bikeProvider = Provider.of<BikeProvider>(context, listen: false);

    if (authProvider.currentUser != null) {
      await bikeProvider.refreshHomeData(authProvider.currentUser!.id);
      await _fetchRenewalStatus(authProvider.currentUser!.id);
      _subscribeToChanges(authProvider.currentUser!.id);
      _checkTerminationModal(authProvider.currentUser!.id);
    }

    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _fetchRenewalStatus(String userId) async {
    try {
      const allRenewalStatuses = [
        ...LongTermConfig.renewalStatuses,
        'renewal_osd_rejected',
        'renewal_hrmo_rejected',
        'renewal_medical_rejected',
        'renewal_health_rejected_final',
      ];

      final result = await SupabaseConfig.client
          .from('borrowing_applications_version2')
          .select('id, status')
          .eq('user_id', userId)
          .inFilter('status', allRenewalStatuses)
          .gt('renewal_count', 0) // exclude fresh active sessions
          .order('updated_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (mounted) {
        setState(() {
          _renewalId = result?['id'] as int?;
          _renewalStatus = result?['status'] as String?;
        });
      }
    } catch (e) {
      debugPrint('❌ HomeTab: renewal fetch error: $e');
    }
  }

  // ── Realtime subscriptions ────────────────────────────────────────────────

  void _subscribeToChanges(String userId) {
    // Unsubscribe from any existing channels first
    _sessionChannel?.unsubscribe();
    _applicationChannel?.unsubscribe();

    // Watch borrowing_sessions for this user
    _sessionChannel = SupabaseConfig.client
        .channel('home_sessions_$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'borrowing_sessions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) {
            debugPrint('🔄 HomeTab: borrowing_sessions changed');
            // Only refresh if not in an active long_term session
            final newStatus = payload.newRecord['status'] as String?;
            if (newStatus == 'active' || newStatus == null) return;
            if (mounted) _silentRefresh();
          },
        )
        .subscribe();

    // Watch borrowing_applications_version2 for this user
    _applicationChannel = SupabaseConfig.client
        .channel('home_applications_$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'borrowing_applications_version2',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) {
            debugPrint('🔄 HomeTab: borrowing_applications_version2 changed');
            // Only refresh on meaningful status changes
            final oldStatus = payload.oldRecord['status'] as String?;
            final newStatus = payload.newRecord['status'] as String?;
            if (oldStatus == newStatus) return;
            if (mounted) _silentRefresh();
          },
        )
        .subscribe();

    // _renewalChannel removed — renewal is now in borrowing_applications_version2
  }

  Future<void> _silentRefresh() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final bikeProvider = Provider.of<BikeProvider>(context, listen: false);

    if (authProvider.currentUser != null) {
      await bikeProvider.refreshHomeData(authProvider.currentUser!.id);
      await _fetchRenewalStatus(authProvider.currentUser!.id);
      _checkTerminationModal(authProvider.currentUser!.id);
    }
  }

  Future<void> _checkTerminationModal(String userId) async {
    if (_terminationModalShown) return;
    try {
      // If users.termination_status is already set, the penalty was already
      // acknowledged — don't show the modal again
      final userRecord = await SupabaseConfig.client
          .from('users')
          .select('termination_status')
          .eq('id', userId)
          .maybeSingle();
      final alreadySynced = userRecord?['termination_status'] as String?;
      if (alreadySynced == 'suspended_1_semester' ||
          alreadySynced == 'permanently_terminated') {
        _terminationModalShown = true;
        return;
      }

      final app = await SupabaseConfig.client
          .from('borrowing_applications_version2')
          .select('penalty_status, user_type')
          .eq('user_id', userId)
          .inFilter('penalty_status', [
            'suspended_1_semester',
            'permanently_terminated',
          ])
          .maybeSingle();

      if (app == null) return;
      final penaltyStatus = app['penalty_status'] as String?;
      if (penaltyStatus == null) return;
      final isSuspended = penaltyStatus == 'suspended_1_semester';

      if (!mounted) return;
      _terminationModalShown = true;
      showDialog(
        context: context,
        useRootNavigator: true,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Icon(
                isSuspended ? Icons.timer_off_rounded : Icons.block_rounded,
                color: isSuspended
                    ? Colors.orange.shade700
                    : Colors.red.shade700,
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
              onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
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
    } catch (e) {
      debugPrint('❌ HomeTab termination modal error: $e');
    }
  }

  /// Pull-to-refresh / manual refresh button — shows spinner.
  Future<void> _handleRefresh() async {
    await _silentRefresh();
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final bikeProvider = Provider.of<BikeProvider>(context);
    final user = authProvider.currentUser;

    return ProfileCompletionOverlay(
      child: Scaffold(
        backgroundColor: AppTheme.whiteColor,
        appBar: AppBar(
          backgroundColor: AppTheme.whiteColor,
          elevation: 0,
          automaticallyImplyLeading: false,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Welcome back,',
                style: TextStyle(
                  fontSize: 14,
                  color: AppTheme.darkColor.withOpacity(0.6),
                  fontWeight: FontWeight.normal,
                ),
              ),
              Text(
                user?.fullName.split(' ').first ?? 'User',
                style: TextStyle(
                  fontSize: 20,
                  color: AppTheme.darkColor,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: Icon(Icons.history, color: AppTheme.darkColor),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => RideHistoryScreen()),
                );
              },
            ),
            IconButton(
              icon: Icon(Icons.refresh, color: AppTheme.darkColor),
              onPressed: _handleRefresh,
            ),
          ],
        ),
        body: _isLoading
            ? Center(child: CircularProgressIndicator(color: AppTheme.redColor))
            : RefreshIndicator(
                color: AppTheme.redColor,
                onRefresh: _handleRefresh,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Weather Widget
                      WeatherWidget(),
                      const SizedBox(height: 16),

                      // Pending Request Card
                      if (user != null) PendingRequestCard(userId: user.id),

                      if (bikeProvider.hasActiveLongtermApplication) ...[
                        LongtermApplicationStatusCard(
                          application: bikeProvider.activeLongtermApplication!,
                        ),
                        const SizedBox(height: 16),
                      ] else if (_renewalStatus != null ||
                          (bikeProvider.hasActiveSession &&
                              bikeProvider.activeSession!.status !=
                                  'returned_terminated' &&
                              (bikeProvider.activeSession!.sessionType ==
                                      'semestral' ||
                                  bikeProvider.activeSession!.sessionType ==
                                      'long_term'))) ...[
                        if (bikeProvider.hasActiveSession &&
                            (bikeProvider.activeSession!.sessionType ==
                                    'semestral' ||
                                bikeProvider.activeSession!.sessionType ==
                                    'long_term'))
                          ActiveSemestralCard(
                            session: bikeProvider.activeSession!,
                          ),
                        const SizedBox(height: 12),
                        _buildRenewalWidget(bikeProvider),
                      ] else if (bikeProvider.hasActiveSession &&
                          bikeProvider.activeSession!.sessionType ==
                              'short_term' &&
                          bikeProvider.activeSession!.status !=
                              'ride_completed') ...[
                        ActiveRideCard(session: bikeProvider.activeSession!),
                        const SizedBox(height: 16),
                      ] else if (bikeProvider.activeSession == null) ...[
                        if (bikeProvider.hasActiveLongtermApplication)
                          LongtermApplicationStatusCard(
                            application:
                                bikeProvider.activeLongtermApplication!,
                          )
                        else if (bikeProvider.hasActiveApplication &&
                            !const [
                              'suspended_1_semester',
                              'permanently_terminated',
                              'returned_terminated',
                            ].contains(bikeProvider.activeApplication!.status))
                          ApplicationStatusCard(
                            application: bikeProvider.activeApplication!,
                          ),
                        const SizedBox(height: 16),
                      ],
                      _buildTerminationRecord(user?.id ?? ''),
                      const SizedBox(height: 8),

                      // Bike Availability
                      BikeAvailabilityWidget(
                        totalAvailable: bikeProvider.totalAvailableBikes,
                        bikes: bikeProvider.rawBikes,
                        userCampus: user?.campus,
                      ),
                      const SizedBox(height: 16),

                      // Quick Actions
                      _buildQuickActions(context, user?.userType ?? 'student'),
                      const SizedBox(height: 16),

                      // Tips Card
                      _buildTipsCard(),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildRenewalWidget(BikeProvider bikeProvider) {
    // No active semestral session = nothing to show
    if (!bikeProvider.hasActiveSession ||
        (bikeProvider.activeSession!.sessionType != 'semestral' &&
            bikeProvider.activeSession!.sessionType != 'long_term')) {
      return const SizedBox.shrink();
    }

    final session = bikeProvider.activeSession!;
    // Don't show renewal widget for overdue/terminated/returned_terminated
    final sessionStatus = bikeProvider.activeSession!.status;
    final isPersonnel =
        (bikeProvider.activeSemestralApplication?['user_type'] as String? ??
            'student') ==
        'personnel';

    if (sessionStatus == 'missing_bike') {
      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF450A0A),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF7F1D1D), width: 1.5),
        ),
        child: Row(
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
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                isPersonnel
                    ? 'Your assigned bike has been flagged as missing. Report to HRMO immediately.'
                    : 'Your assigned bike has been flagged as missing. Report to the Discipline Office immediately.',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withOpacity(0.9),
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (sessionStatus == 'for_termination') {
      return Column(
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF450A0A),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF7F1D1D), width: 1.5),
            ),
            child: Row(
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
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    isPersonnel
                        ? 'Account flagged for termination. Report to HRMO and return bike to GSO.'
                        : 'Account flagged for termination. Report to Discipline Office and return bike to GSO.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withOpacity(0.9),
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_renewalId != null &&
              const [
                'renewal_osd_rejected',
                'renewal_hrmo_rejected',
                'renewal_medical_rejected',
                'renewal_health_rejected_final',
              ].contains(_renewalStatus))
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.red.shade300, width: 1.5),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.red.shade700.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.cancel_rounded,
                      color: Colors.red.shade700,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Renewal Application Rejected',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.red.shade700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isPersonnel
                              ? 'Your renewal was rejected. Please contact HRMO.'
                              : 'Your renewal was rejected. Please contact the OSD.',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.red.shade700.withOpacity(0.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_renewalId != null)
                    TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => RenewalStatusScreenVersion2(
                            renewalApplicationId: _renewalId!,
                            sessionId: session.id,
                          ),
                        ),
                      ).then((_) => _silentRefresh()),
                      child: Text(
                        'View →',
                        style: TextStyle(
                          color: Colors.red.shade700,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      );
    }
    if (sessionStatus == 'returned_terminated') {
      return FutureBuilder<Map<String, dynamic>?>(
        future: SupabaseConfig.client
            .from('users')
            .select('termination_status')
            .eq('id', SupabaseConfig.client.auth.currentUser!.id)
            .maybeSingle(),
        builder: (context, snapshot) {
          final termStatus = snapshot.data?['termination_status'] as String?;
          if (termStatus == 'suspended_1_semester' ||
              termStatus == 'permanently_terminated') {
            return const SizedBox.shrink();
          }
          return Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF1C1917),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF44403C), width: 1.5),
            ),
            child: Row(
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
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    isPersonnel
                        ? 'Bike returned. Liability pending — proceed to HRMO to resolve.'
                        : 'Bike returned. Liability pending — proceed to Discipline Office to resolve.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withOpacity(0.9),
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    }

    if (sessionStatus == 'overdue' ||
        sessionStatus == 'terminated' ||
        sessionStatus == 'forwarded_discipline') {
      return const SizedBox.shrink();
    }

    // Has an ongoing renewal — show tracker
    // Rejected renewal — show notice with View button
    const rejectionStatuses = [
      'renewal_osd_rejected',
      'renewal_hrmo_rejected',
      'renewal_medical_rejected',
      'renewal_health_rejected_final',
    ];
    if (_renewalId != null && rejectionStatuses.contains(_renewalStatus)) {
      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.red.shade300, width: 1.5),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.shade700.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.cancel_rounded,
                color: Colors.red.shade700,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Renewal Application Rejected',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Colors.red.shade700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isPersonnel
                        ? 'Your renewal was rejected. Please contact HRMO.'
                        : 'Your renewal was rejected. Please contact the OSD.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.red.shade700.withOpacity(0.8),
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => RenewalStatusScreenVersion2(
                    renewalApplicationId: _renewalId!,
                    sessionId: session.id,
                  ),
                ),
              ).then((_) => _silentRefresh()),
              child: Text(
                'View →',
                style: TextStyle(
                  color: Colors.red.shade700,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Has an ongoing renewal — show tracker
    if (_renewalId != null) {
      final isApproved = _renewalStatus == 'active_renewal';
      final isPendingNextSem = _renewalStatus == 'renewal_pending_next_sem';

      final color = isApproved
          ? Colors.green.shade700
          : isPendingNextSem
          ? Colors.teal.shade700
          : Colors.blue.shade700;
      final bgColor = isApproved
          ? Colors.green.shade50
          : isPendingNextSem
          ? Colors.teal.shade50
          : Colors.blue.shade50;
      final borderColor = isApproved
          ? Colors.green.shade300
          : isPendingNextSem
          ? Colors.teal.shade300
          : Colors.blue.shade200;
      final icon = isApproved
          ? Icons.check_circle_rounded
          : isPendingNextSem
          ? Icons.hourglass_top_rounded
          : Icons.loop_rounded;
      final title = isApproved
          ? 'Renewal Approved!'
          : isPendingNextSem
          ? 'Waiting for Next Semester'
          : 'Renewal Under Review';
      final subtitle = isApproved
          ? 'Your new borrowing period is now active.'
          : isPendingNextSem
          ? 'Bike returned. Admin will activate your ride next semester.'
          : 'Track the progress of your renewal application.';
      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor, width: 1.5),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 20),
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
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: color.withOpacity(0.8),
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => RenewalStatusScreenVersion2(
                    renewalApplicationId: _renewalId!,
                    sessionId: session.id, // ← required param
                  ),
                ),
              ).then((_) => _silentRefresh()),
              child: Text(
                isApproved ? 'View →' : 'Track →',
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (_renewalId == null) return const SizedBox.shrink();

    return const SizedBox.shrink();
  }

  // ── Quick Actions ─────────────────────────────────────────────────────────
  Widget _buildTerminationRecord(String userId) {
    if (userId.isEmpty) return const SizedBox.shrink();
    return FutureBuilder<Map<String, dynamic>?>(
      future: SupabaseConfig.client
          .from('users')
          .select(
            'termination_status, termination_count, suspension_end_date, rejection_count',
          )
          .eq('id', userId)
          .maybeSingle(),
      builder: (context, snapshot) {
        final count = (snapshot.data?['termination_count'] as int?) ?? 0;
        final status = snapshot.data?['termination_status'] as String?;
        final rejectionCount = (snapshot.data?['rejection_count'] as int?) ?? 0;
        if (count == 0 && rejectionCount == 0) return const SizedBox.shrink();
        final isPermanent = status == 'permanently_terminated';
        final isSuspended = status == 'suspended_1_semester';
        final color = (isPermanent)
            ? Colors.red.shade700
            : Colors.orange.shade700;
        final bgColor = (isPermanent)
            ? Colors.red.shade50
            : Colors.orange.shade50;
        final borderColor = (isPermanent)
            ? Colors.red.shade300
            : Colors.orange.shade300;

        return Column(
          children: [
            // ── Termination Record ──────────────────────────────────
            if (count > 0 && status != null)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor, width: 1.5),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: color.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        isPermanent
                            ? Icons.block_rounded
                            : Icons.warning_amber_rounded,
                        color: color,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isPermanent
                                ? 'Permanently Banned'
                                : isSuspended
                                ? 'Account Suspended'
                                : 'Termination Record',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: color,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Termination count: $count of 2',
                            style: TextStyle(
                              fontSize: 12,
                              color: color.withOpacity(0.85),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            // ── Rejection Record ────────────────────────────────────
            if (rejectionCount > 0)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.red.shade300, width: 1.5),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.red.shade700.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        rejectionCount >= 2
                            ? Icons.block_rounded
                            : Icons.cancel_outlined,
                        color: Colors.red.shade700,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rejectionCount >= 2
                                ? 'Permanently Banned (Rejections)'
                                : 'Application Rejection Record',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: Colors.red.shade700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            rejectionCount >= 2
                                ? 'All borrowing permanently revoked.'
                                : 'Rejection count: $rejectionCount of 2 — 1 more = permanent ban.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.red.shade700.withOpacity(0.85),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildQuickActions(BuildContext context, String userType) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.whiteColor,
        border: Border.all(color: const Color(0xFFA72608), width: 2),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppTheme.darkColor.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quick Actions',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkColor,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildQuickActionButton(
                  icon: Icons.pedal_bike,
                  label: 'Borrow',
                  color: AppTheme.redColor,
                  onTap: () => widget.onNavigateToTab?.call(2),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildQuickActionButton(
                  icon: Icons.report_problem,
                  label: 'Report',
                  color: Colors.orange.shade600,
                  onTap: () => widget.onNavigateToTab?.call(3),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppTheme.darkColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Tips Card ─────────────────────────────────────────────────────────────

  Widget _buildTipsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.greenLightColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.greenLightColor.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.lightbulb_outline, color: Colors.yellow, size: 32),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Biking Tip',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Always check the bike condition before riding. Report any issues immediately.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.darkColor.withOpacity(0.7),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
