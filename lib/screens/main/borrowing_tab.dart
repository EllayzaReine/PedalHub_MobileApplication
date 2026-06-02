import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../../providers/auth_provider.dart';
import '../../providers/bike_provider.dart';
import '../borrowing/short_term_active_ride_screen.dart';
import '../semestral/semestral_terms_conditions_screen.dart';
import '../semestral/longterm_status.dart';
import '../semestral/active_longterm_ride_screen.dart';
import '../borrowing/short_term_review_screen.dart';
import '../../config/longterm_config.dart';
import '../../services/semestral_window_timer.dart';
import '../semestral/renewal_claim_bike_screen_version2.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../profile/help_support.dart';

class BorrowingTab extends StatefulWidget {
  const BorrowingTab({Key? key}) : super(key: key);

  @override
  State<BorrowingTab> createState() => _BorrowingTabState();
}

class _BorrowingTabState extends State<BorrowingTab> {
  bool _isCheckingApplication = true;
  Map<String, dynamic>? _activeApplication;
  Map<String, dynamic>? _activeSession;
  Map<String, dynamic>? _activeShortTermRequest;
  bool _isShortTermOpen = true; // default true until loaded
  // Window timer state
  bool _longtermIsOpen = false;
  // Test mode rejection timer
  DateTime? _rejectionBlockedUntil;
  Timer? _rejectionTimer;
  // Student renewal claim state
  Map<String, dynamic>? _pendingRenewalClaim;
  Map<String, dynamic>?
  _slotAvailability; // {availableBikes, pendingCount, hasSlot}
  RealtimeChannel? _slotChannel;
  Timer? _uiTimer;

  RealtimeChannel? _sessionChannel;
  RealtimeChannel? _systemSettingsChannel;

  @override
  void initState() {
    super.initState();
    _activeSession = null;
    _activeApplication = null;
    _activeShortTermRequest = null;
    LongTermConfig.initFromDB().then((_) {
      if (mounted) setState(() {});
    });
    _checkActiveApplicationAndSession();
    _subscribeToSystemSettings();

    // Tick every second so suspension countdown + rejection countdown update live
    _uiTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _uiTimer?.cancel();
    _rejectionTimer?.cancel();
    _sessionChannel?.unsubscribe();
    _slotChannel?.unsubscribe();
    _systemSettingsChannel?.unsubscribe();
    super.dispose();
  }

  void _subscribeToSystemSettings() {
    _systemSettingsChannel = SupabaseConfig.client
        .channel('borrowing_tab_system_settings')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'system_settings',
          callback: (_) {
            if (mounted) _checkActiveApplicationAndSession();
          },
        )
        .subscribe();
  }

  bool _isShortTermRestricted() {
    if (LongTermConfig.isTestMode) return false;
    final now = DateTime.now();
    final hour = now.hour;
    return hour >= 17 || hour < 7;
  }

  Future<void> _checkPendingRenewalClaim(String userId) async {
    try {
      // Look for a renewal that is approved (renewal_gso) and the original
      // application is in returned_terminated or renewal_pending_next_sem
      final renewal = await SupabaseConfig.client
          .from('borrowing_applications_version2')
          .select('id, status, user_type')
          .eq('user_id', userId)
          .eq('status', 'renewal_pending_next_sem')
          .order('updated_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (renewal == null) {
        print('❌ _checkPendingRenewalClaim: no renewal_pending_next_sem found');
        setState(() => _pendingRenewalClaim = null);
        SemestralWindowTimer.instance.pendingRenewalId = null;
        return;
      }

      print(
        '✅ _checkPendingRenewalClaim: found renewal id=${renewal['id']} status=${renewal['status']}',
      );
      // Same row — renewal and original are the same ID
      setState(() => _pendingRenewalClaim = renewal);
      SemestralWindowTimer.instance.pendingRenewalId = renewal['id'] as int;
      SemestralWindowTimer.instance.pendingRenewalOriginalAppId =
          renewal['id'] as int;
    } catch (e) {
      print('❌ BorrowingTab: _checkPendingRenewalClaim error: $e');
    }
  }

  // NEW
  Future<void> _checkLongTermSlotAvailability(
    String campus, {
    bool isPersonnel = false,
  }) async {
    try {
      // Count live available bikes
      final bikesResult = await SupabaseConfig.client
          .from('bikes')
          .select('id')
          .ilike('campus', campus)
          .eq('status', 'available');
      final availableBikes = (bikesResult as List).length;

      final pipelineQueryResult = await SupabaseConfig.client
          .from('borrowing_applications_version2')
          .select('id')
          .ilike('campus', campus)
          .inFilter('status', [
            'pending_application',
            'osd_approved',
            'hrmo_approved',
            'medical_scheduled',
            'reassessment_requested',
            'for_reassessment',
            'fit_to_use',
            'waitlisted',
            'vice_pending',
            'for_release',
          ]);
      final pipelineCount = (pipelineQueryResult as List).length;
      // bikes table status='available' is already the ground truth.
      // Just check pipeline doesn't exceed available slots.
      final hasSlots = availableBikes > pipelineCount;
      bool semesterOpen;
      if (LongTermConfig.isTestMode) {
        semesterOpen = SemestralWindowTimer.instance.isOpen;
      } else {
        // Normal mode: check semester table
        final now = DateTime.now();
        final todayStr = now.toIso8601String().split('T')[0];
        final semResult = await SupabaseConfig.client
            .from('semester')
            .select('start_date, end_date')
            .lte('start_date', todayStr)
            .gt('end_date', todayStr) // strictly AFTER today, not same day
            .limit(1)
            .maybeSingle();
        semesterOpen = semResult != null;
      }

      final isOpen = hasSlots;
      print(
        '📊 Campus $campus → available=$availableBikes pipeline=$pipelineCount '
        'hasSlots=$hasSlots semesterOpen=$semesterOpen isOpen=$isOpen '
        'isPersonnel=$isPersonnel',
      );

      if (mounted) {
        setState(() {
          _longtermIsOpen = isOpen;
          _slotAvailability = {
            'availableBikes': availableBikes,
            'pendingCount': pipelineCount,
            'hasSlot': isOpen,
            'semesterOpen': semesterOpen,
          };
        });
      }

      // Realtime subscription
      _slotChannel?.unsubscribe();
      _slotChannel = SupabaseConfig.client
          .channel('bikes_availability_$campus')
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'bikes',
            callback: (_) {
              if (mounted)
                _checkLongTermSlotAvailability(
                  campus,
                  isPersonnel: isPersonnel,
                );
            },
          )
          .subscribe();
    } catch (e, stack) {
      print('❌ BorrowingTab: _checkLongTermSlotAvailability error: $e');
      print('❌ Stack: $stack');
    }
  }

  Future<void> _handleShortTermTap(BuildContext context) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final user = authProvider.currentUser;
    if (user == null) return;

    // Check is_short_term enabled
    final settings = await SupabaseConfig.client
        .from('system_settings')
        .select('is_short_term')
        .limit(1)
        .maybeSingle();
    final isEnabled = settings?['is_short_term'] == true;
    if (!isEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Short-term borrowing is currently unavailable.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    // Check termination
    final userRecord = await SupabaseConfig.client
        .from('users')
        .select('termination_count, termination_status')
        .eq('id', user.id)
        .maybeSingle();
    final termCount = (userRecord?['termination_count'] as int?) ?? 0;
    final termStatus = userRecord?['termination_status'] as String?;
    if (termCount >= 2 || termStatus == 'permanently_terminated') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You are permanently banned from bike borrowing.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // Terms dialog
    final agreed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Request for Short-Term Borrowing',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: const Text(
                'This borrowing is solely for health and fitness purposes. '
                'Any other use is strictly prohibited and may result in '
                'disciplinary action.',
                style: TextStyle(fontSize: 13, height: 1.6),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'By continuing, you agree to use the bicycle only for '
              'health and fitness activities.',
              style: TextStyle(fontSize: 12, height: 1.5),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Cancel',
              style: TextStyle(color: Colors.grey.shade600),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFA72608),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('I Agree, Submit Request'),
          ),
        ],
      ),
    );

    if (agreed != true) return;

    // Submit request
    setState(() => _isCheckingApplication = true);
    try {
      final inserted = await SupabaseConfig.client
          .from('short_term_borrowing_requests')
          .insert({
            'user_id': user.id,
            'full_name': user.fullName,
            'user_type': user.userType,
            'sr_code': user.srCode,
            'employee_no': user.employeeNo,
            'email_address': user.email,
            'phone_number': user.phoneNumber,
            'campus': user.campus,
            'civil_status': user.civilStatus,
            'sex': user.sex,
            'birthday': user.birthday?.toIso8601String().split('T')[0],
            'location_address': user.locationAddress,
            'profile_pic_url': user.profilePicUrl,
            'destination_name': 'Health/Fitness Activity',
            'destination_address': user.locationAddress ?? '',
            'selected_duration_minutes': 0,
            'borrowing_description': 'Health and fitness purposes.',
            'status': 'pending',
          })
          .select()
          .single();

      if (mounted) {
        setState(() => _isCheckingApplication = false);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                ShortTermReviewScreen(requestId: inserted['id'] as int),
          ),
        ).then((_) => _checkActiveApplicationAndSession());
      }
    } catch (e) {
      debugPrint('❌ Short term submit error: $e');
      if (mounted) setState(() => _isCheckingApplication = false);
    }
  }

  Future<void> _checkActiveApplicationAndSession() async {
    setState(() => _isCheckingApplication = true);

    try {
      // Ensure SemestralConfig is fresh so isTestMode is correct
      await LongTermConfig.initFromDB();
      final stSettings = await SupabaseConfig.client
          .from('system_settings')
          .select('is_short_term')
          .limit(1)
          .maybeSingle();
      if (mounted) {
        setState(() => _isShortTermOpen = stSettings?['is_short_term'] == true);
      }
      if (!mounted) return;
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final userId = authProvider.currentUser?.id;
      print('🔍 BorrowingTab - Checking for user: $userId');

      if (userId != null) {
        // Init window timer with user type
        final userRecord = await SupabaseConfig.client
            .from('users')
            .select('user_type, employee_no, campus')
            .eq('id', userId)
            .maybeSingle();
        final isPersonnel =
            userRecord?['employee_no'] != null ||
            (userRecord?['user_type'] as String? ?? 'student') == 'personnel';
        await SemestralWindowTimer.instance.init(isPersonnel: isPersonnel);
        // Check for pending renewal claim (student returned bike, renewal approved)
        if (!isPersonnel) {
          await _checkPendingRenewalClaim(userId);
        }
        // Check slot availability for all users
        final campus = userRecord?['campus'] as String? ?? '';
        if (campus.isNotEmpty) {
          print('🏫 Campus passed to slot check: $campus');
          await _checkLongTermSlotAvailability(
            campus,
            isPersonnel: isPersonnel,
          );
        }

        print('📋 BorrowingTab - Checking active sessions...');
        final activeSession = await _checkActiveSession(userId);
        if (activeSession != null) {
          print(
            '✅ BorrowingTab - Active session found: ${activeSession['sessionType']}',
          );
          if (!mounted) return;
          setState(() {
            _activeSession = activeSession;
            _isCheckingApplication = false;
          });
          // Only subscribe for short_term — long_term manages its own state
          if (activeSession['sessionType'] != 'long_term' &&
              activeSession['sessionType'] != 'semestral') {
            _subscribeToSessionChanges(
              userId: userId,
              sessionId: activeSession['sessionId'],
            );
          }
          return;
        }
        // Clear subscriptions if no active session
        _sessionChannel?.unsubscribe();
        print('❌ BorrowingTab - No active session found');

        print('📋 BorrowingTab - Checking short-term requests...');
        final shortTermRequest = await _checkShortTermRequest(userId);

        if (shortTermRequest != null) {
          print('✅ BorrowingTab - Short-term request found');
          if (!mounted) return;
          setState(() {
            _activeShortTermRequest = shortTermRequest;
            _isCheckingApplication = false;
          });
          return;
        }

        print('📋 BorrowingTab - Checking semestral applications...');
        try {
          dynamic result;
          try {
            result = await SupabaseConfig.client
                .rpc(
                  'get_longterm_application_status',
                  params: {'p_user_id': userId},
                )
                .maybeSingle();
          } on PostgrestException catch (e) {
            if (e.code == 'PGRST116' || e.code == '406') {
              result = null; // No active application — treat as no result
            } else {
              rethrow;
            }
          } catch (e) {
            result = null;
          }

          print('🔍 BorrowingTab - RPC result: $result');

          if (result != null) {
            final status = result['status'] as String;

            print('🔍 BorrowingTab - Found application with status: $status');
            print('🔍 BorrowingTab - Application ID: ${result['id']}');

            final isRejectedSdoViceChancellor =
                status == 'rejected_sdo' ||
                status == 'rejected_vice' ||
                status == 'rejected_chancellor';

            // v2 rejection statuses — should show borrowing options with banner
            final isRejectedV2 =
                status == 'osd_rejected' ||
                status == 'hrmo_rejected' ||
                status == 'vice_rejected' ||
                status == 'health_rejected' ||
                status == 'health_reject_final';

            final shouldShowBorrowingOptions =
                isRejectedSdoViceChancellor ||
                isRejectedV2 ||
                status == 'renewal_pending_next_sem' ||
                status == 'completed';
            // Note: renewal_medical_no_show is handled by _checkActiveSession
            // (session is still active) → routes to ActiveLongTermRideScreen automatically.
            // medical_no_show is caught by the fallback query above → LongTermStatusScreen.
            if (shouldShowBorrowingOptions) {
              print(
                '⚠️ BorrowingTab - Status $status, showing borrowing options instead',
              );
            } else {
              final termCheck = await SupabaseConfig.client
                  .from('users')
                  .select('termination_status, suspension_end_date')
                  .eq('id', userId)
                  .maybeSingle();
              final termStatus = termCheck?['termination_status'] as String?;

              // Suspended users should see borrowing options (with suspension banner), not status screen
              if (termStatus == 'suspended_1_semester') {
                final endRaw = termCheck?['suspension_end_date'];
                final endDate = endRaw != null
                    ? DateTime.parse(endRaw.toString()).toUtc()
                    : null;
                if (endDate == null ||
                    DateTime.now().toUtc().isBefore(endDate)) {
                  print(
                    '⏭️ BorrowingTab - User suspended — showing borrowing options',
                  );
                  if (!mounted) return;
                  setState(() => _isCheckingApplication = false);
                  return;
                }
              }

              final termCount = (termCheck?['termination_count'] as int? ?? 0);
              if (termStatus == 'permanently_terminated' || termCount >= 2) {
                // Auto-update to permanently_terminated if not yet set
                if (termStatus != 'permanently_terminated') {
                  await SupabaseConfig.client
                      .from('users')
                      .update({'termination_status': 'permanently_terminated'})
                      .eq('id', userId);
                }
                print(
                  '⏭️ BorrowingTab - User permanently terminated — skipping application screen',
                );
                if (!mounted) return;
                setState(() => _isCheckingApplication = false);
                return;
              }
              print(
                '✅ BorrowingTab - Active application found: ${result['id']} with status: $status',
              );
              if (!mounted) return;
              setState(() {
                _activeApplication = result;
                _isCheckingApplication = false;
              });
              return;
            }
          } else {
            print(
              '❌ BorrowingTab - RPC returned null, trying direct fallback...',
            );
            // Fallback: directly check for active non-terminal statuses
            try {
              final fallback = await SupabaseConfig.client
                  .from('borrowing_applications_version2')
                  .select('id, status')
                  .eq('user_id', userId)
                  .inFilter('status', [
                    'pending_application',
                    'hrmo_approved',
                    'osd_approved',
                    'medical_scheduled',
                    'medical_no_show', // ← shows LongTermStatusScreen with reschedule
                    'reassessment_requested',
                    'for_reassessment',
                    'fit_to_use',
                    'waitlisted',
                    'vice_pending',
                    'for_release',
                    'active',
                    // rejected statuses intentionally excluded —
                    // they fall through to borrowing options with banner
                  ])
                  .order('created_at', ascending: false)
                  .limit(1)
                  .maybeSingle();

              if (fallback != null) {
                // Don't show application screen if user is suspended/terminated
                final termCheck = await SupabaseConfig.client
                    .from('users')
                    .select('termination_status')
                    .eq('id', userId)
                    .maybeSingle();
                final termStatus = termCheck?['termination_status'] as String?;
                if (termStatus == 'permanently_terminated') {
                  print(
                    '⏭️ BorrowingTab - User permanently terminated — skipping application screen',
                  );
                  if (!mounted) return;
                  setState(() => _isCheckingApplication = false);
                  return;
                }
                print(
                  '✅ BorrowingTab - Fallback found application: ${fallback['id']} status: ${fallback['status']}',
                );
                if (!mounted) return;
                setState(() {
                  _activeApplication = fallback;
                  _isCheckingApplication = false;
                });
                return;
              }
            } catch (e) {
              print('❌ BorrowingTab - Fallback query error: $e');
            }
          }
          print('❌ BorrowingTab - No active application found');
          print('❌ BorrowingTab - No active application found');
        } catch (e) {
          print('❌ BorrowingTab - RPC error: $e');
        }
      } else {
        print('❌ BorrowingTab - No userId found');
      }
    } catch (e, stackTrace) {
      print('❌ BorrowingTab - Error checking application/session: $e');
      print('Stack trace: $stackTrace');
    }

    print('🏠 BorrowingTab - Showing borrowing options');
    if (!mounted) return;
    setState(() => _isCheckingApplication = false);
  }

  Future<Map<String, dynamic>?> _checkShortTermRequest(String userId) async {
    try {
      final response = await SupabaseConfig.client
          .from('short_term_borrowing_requests')
          .select('*')
          .eq('user_id', userId)
          .inFilter('status', ['pending', 'approved'])
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (response != null) {
        final requestId = response['id'];
        final status = response['status'];

        if (status == 'approved') {
          final recentSession = await SupabaseConfig.client
              .from('borrowing_sessions')
              .select('id')
              .eq('user_id', userId)
              .eq('session_type', 'short_term')
              .gte('created_at', response['created_at'])
              .maybeSingle();

          if (recentSession != null) return null;
        }

        return {'requestId': requestId, 'status': status};
      }
      return null;
    } catch (e) {
      print('Error checking short-term request: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> _checkActiveSession(String userId) async {
    try {
      print('🔍 BorrowingTab - Querying borrowing_sessions for user: $userId');

      final response = await SupabaseConfig.client
          .from('borrowing_sessions')
          .select(
            'id, session_type, destination_address, bike_id, selected_duration_minutes, application_id, status',
          )
          .eq('user_id', userId)
          .inFilter('status', [
            'active',
            'active_renewal',
            'bike_released',
            'parked',
            'return_initiated',
            'overdue',
            'for_termination',
            'forwarded_discipline',
            'forwarded_hrmo',
            'missing_bike',
          ])
          .order('start_time', ascending: false)
          .limit(1)
          .maybeSingle();

      print('📦 BorrowingTab - Query response: $response');

      if (response == null) {
        print('✅ BorrowingTab - No active session found');
        return null;
      }

      // Always check termination status regardless of session status
      final userRecord = await SupabaseConfig.client
          .from('users')
          .select('termination_status, suspension_end_date')
          .eq('id', userId)
          .maybeSingle();
      final termStatus = userRecord?['termination_status'] as String?;
      if (termStatus == 'permanently_terminated' ||
          ((userRecord?['termination_count'] as int? ?? 0) >= 2)) {
        await SemestralWindowTimer.instance.reset();
        return null;
      }
      if (termStatus == 'suspended_1_semester') {
        final endRaw = userRecord?['suspension_end_date'];
        final endDate = endRaw != null
            ? DateTime.parse(endRaw.toString()).toUtc()
            : null;
        if (endDate == null || DateTime.now().toUtc().isBefore(endDate)) {
          // Close the session so it no longer blocks the borrowing tab
          await SupabaseConfig.client
              .from('borrowing_sessions')
              .update({'status': 'completed'})
              .eq('user_id', userId)
              .inFilter('status', [
                'forwarded_discipline',
                'forwarded_hrmo',
                'for_termination',
              ]);
          await SemestralWindowTimer.instance.reset();
          return null;
        }
        // suspension expired — fall through
      }
      // Also check penalty_status on the active application
      // If penalty makes the session non-rideable, don't show active ride screen
      final penaltyCheck = await SupabaseConfig.client
          .from('borrowing_applications_version2')
          .select('penalty_status')
          .eq('user_id', userId)
          .inFilter('status', ['active', 'overdue', 'terminated'])
          .order('updated_at', ascending: false)
          .limit(1)
          .maybeSingle();
      final penaltyStatus = penaltyCheck?['penalty_status'] as String?;
      if (penaltyStatus == 'returned_terminated' ||
          penaltyStatus == 'returned_overdue') {
        return null;
      }
      // for_termination and missing_bike should still show the active screen
      print(
        '📦 BorrowingTab - Active session found: ${response['id']} - Type: ${response['session_type']} - Status: ${response['status']}',
      );

      final bikeResponse = await SupabaseConfig.client
          .from('bikes')
          .select('bike_number')
          .eq('id', response['bike_id'])
          .maybeSingle();

      if (bikeResponse == null) {
        print('⚠️ BorrowingTab - Bike not found, using fallback bike number');
        return {
          'sessionId': response['id'],
          'sessionType': response['session_type'],
          'sessionStatus': response['status'],
          'destination': response['destination_address'],
          'bikeNumber': 'BIKE ${response['bike_id']}',
          'durationMinutes': response['selected_duration_minutes'],
          'applicationId': response['application_id'],
        };
      }

      print('🚲 BorrowingTab - Bike: ${bikeResponse['bike_number']}');

      final result = {
        'sessionId': response['id'],
        'sessionType': response['session_type'],
        'sessionStatus': response['status'],
        'destination': response['destination_address'],
        'bikeNumber': bikeResponse['bike_number'],
        'durationMinutes': response['selected_duration_minutes'],
        'applicationId': response['application_id'],
      };

      print('✅ BorrowingTab - Returning session data: $result');
      return result;
    } catch (e, stackTrace) {
      print('❌ BorrowingTab - Error checking active session: $e');
      print('Stack trace: $stackTrace');
      return null;
    }
  }

  Widget _buildSlotAvailabilityBanner() {
    if (_slotAvailability == null) return const SizedBox.shrink();
    if (_pendingRenewalClaim != null) return const SizedBox.shrink();
    final hasSlot = _slotAvailability!['hasSlot'] as bool;
    if (hasSlot) {
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.blue.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.blue.shade300, width: 1.5),
        ),
        child: Row(
          children: [
            Icon(
              Icons.directions_bike_rounded,
              color: Colors.blue.shade700,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Slots available for Long Term Borrowing on your campus',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.blue.shade800,
                ),
              ),
            ),
          ],
        ),
      );
    } else {
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.red.shade300, width: 1.5),
        ),
        child: Row(
          children: [
            Icon(Icons.group_off_rounded, color: Colors.red.shade700, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (LongTermConfig.isTestMode ||
                            (_slotAvailability!['semesterOpen'] as bool? ??
                                true))
                        ? 'No slots available on your campus'
                        : 'Semester has ended',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.red.shade800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    (LongTermConfig.isTestMode ||
                            (_slotAvailability!['semesterOpen'] as bool? ??
                                true))
                        ? 'No available bikes on your campus.'
                        : 'Long term borrowing is closed for the current semester.',
                    style: TextStyle(fontSize: 11, color: Colors.red.shade700),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
  }

  Future<Map<String, dynamic>> _getRejectionInfo(String userId) async {
    try {
      final userRecord = await SupabaseConfig.client
          .from('users')
          .select('rejection_count')
          .eq('id', userId)
          .maybeSingle();
      final count = (userRecord?['rejection_count'] as int?) ?? 0;

      // Permanently banned = count >= 2, always blocked regardless of semester
      if (count >= 2) {
        return {
          'count': count,
          'hasRejection': true,
          'isPermanentlyBanned': true,
          'blockedUntil': null,
        };
      }

      // count == 1: only blocked if there's still an active rejection this semester
      final rejected = await SupabaseConfig.client
          .from('borrowing_applications_version2')
          .select('status')
          .eq('user_id', userId)
          .inFilter('status', [
            'osd_rejected',
            'hrmo_rejected',
            'vice_rejected',
            // health_rejected excluded — user still has reassessment chance
            'health_reject_final',
          ])
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (rejected == null) {
        return {
          'count': count,
          'hasRejection': false,
          'isPermanentlyBanned': false,
          'blockedUntil': null,
        };
      }

      // Has active rejection
      if (LongTermConfig.isTestMode) {
        // If timer already expired — treat as new semester, unblocked
        if (_rejectionBlockedUntil != null &&
            DateTime.now().isAfter(_rejectionBlockedUntil!)) {
          // Don't reset _rejectionBlockedUntil to null here —
          // keep it as a sentinel so we don't restart the timer
          return {
            'count': count,
            'hasRejection': false,
            'isPermanentlyBanned': false,
            'blockedUntil': null,
          };
        }

        // Timer already running — just return current state
        if (_rejectionTimer != null && _rejectionTimer!.isActive) {
          return {
            'count': count,
            'hasRejection': true,
            'isPermanentlyBanned': false,
            'blockedUntil': _rejectionBlockedUntil,
          };
        }

        // First time seeing this rejection — start timer
        if (_rejectionBlockedUntil == null) {
          final settings = await SupabaseConfig.client
              .from('system_settings')
              .select('test_cycle_minutes')
              .limit(1)
              .maybeSingle();
          final cycleMinutes = (settings?['test_cycle_minutes'] as int?) ?? 2;
          _rejectionBlockedUntil = DateTime.now().add(
            Duration(minutes: cycleMinutes),
          );
        }

        // Start periodic UI refresh timer
        _rejectionTimer?.cancel();
        _rejectionTimer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (!mounted) {
            _rejectionTimer?.cancel();
            return;
          }
          if (_rejectionBlockedUntil != null &&
              DateTime.now().isAfter(_rejectionBlockedUntil!)) {
            _rejectionTimer?.cancel();
            // Don't null out _rejectionBlockedUntil — keep expired sentinel
            if (mounted) setState(() {});
          } else {
            if (mounted) setState(() {});
          }
        });

        return {
          'count': count,
          'hasRejection': true,
          'isPermanentlyBanned': false,
          'blockedUntil': _rejectionBlockedUntil,
        };
      }

      // Normal mode: blocked as long as active rejection exists
      return {
        'count': count,
        'hasRejection': true,
        'isPermanentlyBanned': false,
        'blockedUntil': null,
      };
    } catch (e) {
      print('Error checking rejection info: $e');
      return {
        'count': 0,
        'hasRejection': false,
        'isPermanentlyBanned': false,
        'blockedUntil': null,
      };
    }
  }

  Future<Map<String, dynamic>?> _getTerminationStatus() async {
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final userId = authProvider.currentUser?.id;
      if (userId == null) return null;

      final response = await SupabaseConfig.client
          .from('users')
          .select(
            'termination_status, suspension_end_date, '
            'termination_count, has_prior_suspension',
          )
          .eq('id', userId)
          .maybeSingle();

      return response;
    } catch (e) {
      print('Error checking termination status: $e');
      return null;
    }
  }

  bool _isSuspensionActive(Map<String, dynamic> status) {
    if (status['termination_status'] != 'suspended_1_semester') return false;
    final endRaw = status['suspension_end_date'];
    if (endRaw == null) return true;
    final endDate = DateTime.parse(endRaw.toString()).toUtc();
    return DateTime.now().toUtc().isBefore(endDate);
  }

  void _subscribeToSessionChanges({
    required String userId,
    required int sessionId,
  }) {
    _sessionChannel?.unsubscribe();

    _sessionChannel = SupabaseConfig.client
        .channel('borrowing_session_$sessionId')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'borrowing_sessions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: sessionId,
          ),
          callback: (payload) {
            print('🔄 BorrowingTab: borrowing_session changed — refreshing');
            if (mounted) _checkActiveApplicationAndSession();
          },
        )
        .subscribe();
  }

  String _suspensionCountdown(Map<String, dynamic> status) {
    final endRaw = status['suspension_end_date'];
    if (endRaw == null) return '';
    final endDate = DateTime.parse(endRaw.toString()).toUtc();
    final diff = endDate.difference(DateTime.now().toUtc());
    if (diff.isNegative) return 'Suspension expired — refresh to update';

    if (LongTermConfig.isTestMode) {
      final mins = diff.inMinutes;
      final secs = diff.inSeconds % 60;
      return '${mins}m ${secs.toString().padLeft(2, '0')}s remaining';
    } else {
      final days = diff.inDays;
      final months = (days / 30).floor();
      if (months > 0) return '$months month${months > 1 ? 's' : ''} remaining';
      return '$days day${days != 1 ? 's' : ''} remaining';
    }
  }

  Future<bool> _isPersonnelEligible() async {
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final userId = authProvider.currentUser?.id;
      if (userId == null) return false;

      final response = await SupabaseConfig.client
          .from('users')
          .select('start_date')
          .eq('id', userId)
          .maybeSingle();

      if (response == null || response['start_date'] == null) return false;

      final startDate = DateTime.parse(response['start_date'].toString());
      final monthsEmployed = DateTime.now().difference(startDate).inDays / 30;

      return monthsEmployed >= 12;
    } catch (e) {
      print('Error checking personnel eligibility: $e');
      return false;
    }
  }

  void _showNotEligibleDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.info_outline, color: AppTheme.redColor),
            SizedBox(width: 8),
            Text('Not Eligible', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          'Personnel must be employed for at least one (1) year to qualify for Long Term Borrowing.',
          style: TextStyle(fontSize: 14, height: 1.5),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.redColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isCheckingApplication) {
      return Scaffold(
        backgroundColor: AppTheme.whiteColor,
        appBar: AppBar(
          backgroundColor: AppTheme.whiteColor,
          elevation: 0,
          automaticallyImplyLeading: false,
          title: Text(
            'Borrow a Bike',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkColor,
            ),
          ),
        ),
        body: Center(
          child: CircularProgressIndicator(color: AppTheme.redColor),
        ),
      );
    }

    // Render active session screens inline — no pushing
    if (_activeSession != null) {
      debugPrint(
        '🔀 Routing session type: ${_activeSession!['sessionType']} status: ${_activeSession!['sessionStatus']}',
      );

      debugPrint(
        '🔀 RAW sessionType value: "${_activeSession!['sessionType']}"',
      );
      if (_activeSession!['sessionType'] == 'semestral' ||
          _activeSession!['sessionType'] == 'long_term') {
        return ActiveLongTermRideScreen(
          sessionId: _activeSession!['sessionId'],
          bikeNumber: _activeSession!['bikeNumber'],
          applicationId: _activeSession!['applicationId'] ?? 0,
          userId: SupabaseConfig.client.auth.currentUser!.id,
        );
      } else {
        return ShortTermActiveRideScreen(
          destination: _activeSession!['destination'] ?? 'Unknown',
          bikeNumber: _activeSession!['bikeNumber'],
          sessionId: _activeSession!['sessionId'],
          selectedDurationMinutes: _activeSession!['durationMinutes'] ?? 240,
        );
      }
    }
    if (_activeShortTermRequest != null) {
      return ShortTermReviewScreen(
        requestId: _activeShortTermRequest!['requestId'],
      );
    }

    if (_activeApplication != null) {
      return LongTermStatusScreen(
        applicationId: _activeApplication!['id'] as int,
      );
    }

    return _buildBorrowingOptions();
  }

  Future<bool> _isNewSemesterStarted() async {
    try {
      if (LongTermConfig.isTestMode) {
        if (_pendingRenewalClaim == null) return false;
        return SemestralWindowTimer.instance.isOpen;
      }

      // Need to know WHEN the renewal_pending_next_sem was set
      if (_pendingRenewalClaim == null) return false;

      final renewalId = _pendingRenewalClaim!['id'] as int;
      final renewalData = await SupabaseConfig.client
          .from('borrowing_applications_version2')
          .select('updated_at')
          .eq('id', renewalId)
          .single();

      final renewalUpdatedAt = renewalData['updated_at'] as String;

      final todayStr = DateTime.now().toIso8601String().split('T')[0];
      final result = await SupabaseConfig.client
          .from('semester')
          .select('start_date, end_date')
          .lte('start_date', todayStr)
          .gt('end_date', todayStr)
          .limit(1)
          .maybeSingle();

      if (result == null) return false;

      // A "new" semester only if it started AFTER the renewal was processed
      final semStartDate = result['start_date'] as String;
      return semStartDate.compareTo(renewalUpdatedAt.split('T')[0]) > 0;
    } catch (e) {
      return false;
    }
  }

  Widget _buildBorrowingOptions() {
    final authProvider = Provider.of<AuthProvider>(context);
    final bikeProvider = Provider.of<BikeProvider>(context);
    final shortTermBikesAvailable = bikeProvider.bikes
        .where(
          (bike) =>
              bike.status == 'available' && bike.borrowingType == 'short_term',
        )
        .length;
    final user = authProvider.currentUser;
    final isShortTermRestricted = _isShortTermRestricted();
    // Debug log to verify
    debugPrint(
      '🕐 isTestMode=${LongTermConfig.isTestMode} isShortTermRestricted=$isShortTermRestricted',
    );
    return Scaffold(
      backgroundColor: AppTheme.whiteColor,
      appBar: AppBar(
        backgroundColor: AppTheme.whiteColor,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Text(
          'Borrow a Bike',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: AppTheme.darkColor,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: AppTheme.darkColor),
            onPressed: () {
              setState(() => _isCheckingApplication = true);
              _checkActiveApplicationAndSession();
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Health Rejection Warning
            FutureBuilder<Map<String, dynamic>>(
              future: _getRejectionInfo(user?.id ?? ''),
              builder: (context, snapshot) {
                final info = snapshot.data;
                final hasRejection = (info?['hasRejection'] as bool?) ?? false;
                final isPermanentlyBanned =
                    (info?['isPermanentlyBanned'] as bool?) ?? false;
                final rejectionCount = (info?['count'] as int?) ?? 0;

                if (!hasRejection && rejectionCount == 0)
                  return const SizedBox.shrink();

                // If unblocked but has rejection history — show warning only
                if (!hasRejection && rejectionCount > 0) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.orange.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.orange.withOpacity(0.5),
                        width: 2,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          color: Colors.orange.shade700,
                          size: 32,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Rejection Record — Warning',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.orange.shade800,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'You have $rejectionCount rejection${rejectionCount > 1 ? 's' : ''} on record ($rejectionCount/2). '
                                'You may apply again this semester, but 1 more rejection will result in a permanent ban.',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppTheme.darkColor.withOpacity(0.8),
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
                return Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.red.withOpacity(0.5),
                      width: 2,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        isPermanentlyBanned
                            ? Icons.block
                            : Icons.health_and_safety,
                        color: Colors.red,
                        size: 32,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isPermanentlyBanned
                                  ? 'Permanently Banned from Bike Borrowing'
                                  : 'Application Rejected — Borrowing Unavailable',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.red,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              isPermanentlyBanned
                                  ? 'You have reached 2 rejections. All bike borrowing privileges have been permanently revoked. Please contact the university administration.'
                                  : 'Your application was not approved. Both short-term and long-term bike borrowing are currently unavailable. ($rejectionCount/2 rejections)',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppTheme.darkColor.withOpacity(0.8),
                                height: 1.4,
                              ),
                            ),
                            if (!isPermanentlyBanned) ...[
                              const SizedBox(height: 8),
                              Text(
                                '⚠️ 1 more rejection will result in a permanent ban.',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.red.shade700,
                                ),
                              ),
                              // Test mode countdown
                              if (LongTermConfig.isTestMode &&
                                  info?['blockedUntil'] != null) ...[
                                const SizedBox(height: 6),
                                Builder(
                                  builder: (_) {
                                    final until =
                                        info!['blockedUntil'] as DateTime;
                                    final diff = until.difference(
                                      DateTime.now(),
                                    );
                                    final mins = diff.inMinutes;
                                    final secs = diff.inSeconds % 60;
                                    return Text(
                                      '🧪 Test mode: unblocks in ${mins}m ${secs.toString().padLeft(2, '0')}s',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.red.shade400,
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),

            // Time Restriction Notice
            FutureBuilder<Map<String, dynamic>>(
              future: _getRejectionInfo(user?.id ?? ''),
              builder: (context, snapshot) {
                final hasHealthRejection =
                    (snapshot.data?['hasRejection'] as bool?) ?? false;
                if (!hasHealthRejection && isShortTermRestricted) {
                  return Container(
                    margin: EdgeInsets.only(bottom: 16),
                    padding: EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.orange.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.orange.withOpacity(0.3),
                        width: 2,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.schedule, color: Colors.orange, size: 28),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Short-Term Borrowing Closed',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.darkColor,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Available from 7:00 AM to 4:59 PM only',
                                style: TextStyle(
                                  fontSize: 13,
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
                return SizedBox.shrink();
              },
            ),

            // Welcome Banner
            Container(
              padding: EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    const Color.fromARGB(255, 185, 20, 20),
                    const Color.fromARGB(255, 196, 35, 30).withOpacity(0.8),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(Icons.pedal_bike, size: 48, color: AppTheme.whiteColor),
                  SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ready to ride?',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.whiteColor,
                          ),
                        ),
                        SizedBox(height: 4),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 24),

            Text(
              'Choose Borrowing Type',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkColor,
              ),
            ),
            SizedBox(height: 16),

            // Short-Term Borrowing Card
            if (_isShortTermOpen)
              _buildBorrowingOptionCard(
                context: context,
                title: 'Short-Term Borrowing',
                subtitle: 'Quick rides for students and personnel',
                description: 'Perfect for quick trips around campus',
                icon: Icons.access_time,
                color: AppTheme.redColor,
                features: [
                  'Available for all users',
                  'Borrow for a few hours',
                  'No application needed',
                  'Instant access with QR code',
                ],
                enabled: shortTermBikesAvailable > 0 && !isShortTermRestricted,
                badge: isShortTermRestricted ? 'Closed' : null,
                onTap: () async {
                  final info = await _getRejectionInfo(user?.id ?? '');
                  final hasRejection = info['hasRejection'] as bool;
                  if (hasRejection) {
                    final isPermanentlyBanned =
                        info['isPermanentlyBanned'] as bool;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isPermanentlyBanned
                              ? 'You are permanently banned from bike borrowing.'
                              : 'Bike borrowing is unavailable while your application is rejected.',
                        ),
                        backgroundColor: Colors.red,
                        duration: const Duration(seconds: 4),
                      ),
                    );
                    return;
                  }
                  if (isShortTermRestricted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Short-term borrowing is only available from 7:00 AM to 4:59 PM',
                        ),
                        backgroundColor: Colors.orange,
                        duration: Duration(seconds: 3),
                      ),
                    );
                  } else {
                    _handleShortTermTap(context);
                  }
                },
              )
            else
              GestureDetector(
                onTap: () => showDialog(
                  context: context,
                  builder: (_) => AlertDialog(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    title: Row(
                      children: [
                        Icon(Icons.lock_outline, color: AppTheme.redColor),
                        const SizedBox(width: 8),
                        const Text(
                          'Short-Term Borrowing Closed',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.red.shade200),
                          ),
                          child: const Text(
                            'Short-term borrowing is currently disabled and can only be opened by administrators.',
                            style: TextStyle(fontSize: 13, height: 1.6),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Please contact the PedalHub team or visit the GSO office to request access.',
                          style: TextStyle(fontSize: 12, height: 1.5),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                    actions: [
                      FilledButton(
                        onPressed: () => Navigator.pop(context),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.redColor,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text('Got it'),
                      ),
                    ],
                  ),
                ),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.grey.shade200, width: 2),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.access_time,
                          color: Colors.grey.shade500,
                          size: 32,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Short-Term Borrowing',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.grey.shade500,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.grey.shade400,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'CLOSED',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Currently unavailable — tap for details',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade400,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.lock_outline, color: Colors.grey.shade400),
                    ],
                  ),
                ),
              ),
            SizedBox(height: 16),

            if (_pendingRenewalClaim != null)
              FutureBuilder<bool>(
                future: _isNewSemesterStarted(),
                builder: (context, snapshot) {
                  final semesterStarted = snapshot.data ?? false;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: semesterStarted
                          ? Colors.green.shade50
                          : Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: semesterStarted
                            ? Colors.green.shade400
                            : Colors.orange.shade400,
                        width: 2,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          semesterStarted
                              ? Icons.directions_bike_rounded
                              : Icons.hourglass_top_rounded,
                          color: semesterStarted
                              ? Colors.green.shade700
                              : Colors.orange.shade700,
                          size: 28,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                semesterStarted
                                    ? 'New Semester Started — Claim Your Bike!'
                                    : 'Bike Ready for Next Semester',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: semesterStarted
                                      ? Colors.green.shade800
                                      : Colors.orange.shade800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                semesterStarted
                                    ? 'Go to GSO to scan your QR and claim your bike for the new semester.'
                                    : 'Your bike is reserved at GSO. You can claim it once the new semester begins.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: semesterStarted
                                      ? Colors.green.shade700
                                      : Colors.orange.shade700,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            _buildSlotAvailabilityBanner(), const SizedBox(height: 8),
            // Long Term Borrowing Card
            // Long Term Borrowing Card
            FutureBuilder<List<dynamic>>(
              future: Future.wait([
                _getRejectionInfo(user?.id ?? ''),
                _getTerminationStatus(),
              ]),
              builder: (context, snapshot) {
                final rejectionInfo =
                    snapshot.data?[0] as Map<String, dynamic>?;
                final hasRejection =
                    (rejectionInfo?['hasRejection'] as bool?) ?? false;
                final termStatus = snapshot.data?[1] as Map<String, dynamic>?;
                final isPermanentlyTerminated =
                    termStatus?['termination_status'] ==
                    'permanently_terminated';
                final isSuspended =
                    termStatus != null && _isSuspensionActive(termStatus);
                final hasPriorSuspension =
                    termStatus?['has_prior_suspension'] == true;

                final hasSlot =
                    _slotAvailability != null &&
                    (_slotAvailability!['hasSlot'] as bool? ?? false);

                // Determine the reason long term is disabled
                String? disabledReason;
                if (!_longtermIsOpen && !hasSlot) {
                  disabledReason = null; // banner already shows this
                } else if (!_longtermIsOpen) {
                  disabledReason =
                      'Long term borrowing is currently closed on your campus.';
                } else if (hasRejection) {
                  disabledReason = null; // already handled by badge/snackbar
                } else if (isPermanentlyTerminated || isSuspended) {
                  disabledReason = null; // already handled
                }
                final hasPendingRenewal = _pendingRenewalClaim != null;
                final isLongTermEnabled =
                    !hasRejection &&
                    !isPermanentlyTerminated &&
                    !isSuspended &&
                    (hasPendingRenewal || (_longtermIsOpen && hasSlot));
                String subtitle;
                String description;
                String? badge;

                if (isPermanentlyTerminated) {
                  subtitle = 'Permanently terminated';
                  description =
                      'Your bike borrowing privileges have been permanently revoked '
                      'due to violation of borrowing policies. Please contact the '
                      'university administration for more information.';
                  badge = 'Banned';
                } else if (isSuspended) {
                  final endRaw = termStatus['suspension_end_date'];
                  final endDate = endRaw != null
                      ? DateTime.parse(endRaw.toString())
                      : null;
                  subtitle = 'Suspended for 1 semester';
                  description = endDate != null
                      ? 'You are suspended until '
                            '${endDate.month}/${endDate.day}/${endDate.year}. '
                            'You may apply again after your suspension ends.'
                      : 'You are currently suspended for 1 semester.';
                  badge = 'Suspended';
                } else if (hasRejection) {
                  subtitle = 'Application was rejected';
                  description =
                      'Your previous application was not approved. '
                      'Please try again next semester.';
                  badge = 'Rejected';
                } else {
                  subtitle = 'Long-term access for students and personnel';
                  description = 'Use a bike for the entire semester';
                  badge = null;
                }

                return Column(
                  children: [
                    // Prior suspension warning
                    if (hasPriorSuspension &&
                        !isPermanentlyTerminated &&
                        !isSuspended)
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.amber.shade400,
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              color: Colors.amber.shade700,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '⚠️ Warning: You have a prior suspension on record. '
                                'Any future termination will result in a permanent ban '
                                'from bike borrowing.',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.amber.shade900,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    if (isSuspended)
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.orange.shade400,
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.orange.withOpacity(0.15),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.timer_outlined,
                                color: Colors.orange.shade700,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Suspension ends in:',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.orange.shade700,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _suspensionCountdown(termStatus),
                                    style: TextStyle(
                                      fontSize: LongTermConfig.isTestMode
                                          ? 18
                                          : 14,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.orange.shade800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                    _buildBorrowingOptionCard(
                      context: context,
                      title: 'Long Term Borrowing',
                      subtitle: subtitle,
                      description: description,
                      icon: Icons.calendar_month,
                      color: AppTheme.redColor,
                      features: [
                        'Available for students and personnel',
                        'Semester-long access',
                        'Application & medical required',
                        'Can park temporarily',
                      ],
                      enabled: isLongTermEnabled,
                      badge: badge,
                      onTap: () async {
                        if (isPermanentlyTerminated) {
                          showDialog(
                            context: context,
                            builder: (_) => AlertDialog(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              title: Row(
                                children: [
                                  Icon(Icons.block, color: Colors.red.shade700),
                                  const SizedBox(width: 8),
                                  const Text('Permanently Banned'),
                                ],
                              ),
                              content: const Text(
                                'Your bike borrowing privileges have been permanently revoked. '
                                'Please contact the university administration for more information.',
                              ),
                              actions: [
                                ElevatedButton(
                                  onPressed: () => Navigator.pop(context),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.red.shade700,
                                    foregroundColor: Colors.white,
                                  ),
                                  child: const Text('OK'),
                                ),
                              ],
                            ),
                          );
                          return;
                        }

                        if (isSuspended) {
                          final endRaw = termStatus['suspension_end_date'];
                          final endDate = endRaw != null
                              ? DateTime.parse(endRaw.toString())
                              : null;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                endDate != null
                                    ? 'You are suspended until '
                                          '${endDate.month}/${endDate.day}/${endDate.year}.'
                                    : 'You are currently suspended for 1 semester.',
                              ),
                              backgroundColor: Colors.orange.shade700,
                              duration: const Duration(seconds: 4),
                            ),
                          );
                          return;
                        }

                        if (hasRejection) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: const Text(
                                'Your previous application was not approved. '
                                'Please try again next semester.',
                              ),
                              backgroundColor: AppTheme.redColor,
                              duration: const Duration(seconds: 4),
                            ),
                          );
                          return;
                        }

                        // Check 1-year employment rule for personnel
                        final authProvider = Provider.of<AuthProvider>(
                          context,
                          listen: false,
                        );
                        final isPersonnel =
                            authProvider.currentUser?.userType == 'personnel';

                        if (isPersonnel) {
                          final eligible = await _isPersonnelEligible();
                          if (!eligible) {
                            _showNotEligibleDialog();
                            return;
                          }
                        }

                        // If student has a pending renewal claim → go to claim screen
                        if (_pendingRenewalClaim != null) {
                          bool semesterStarted;
                          if (LongTermConfig.isTestMode) {
                            final settings = await SupabaseConfig.client
                                .from('system_settings')
                                .select('is_longterm_open')
                                .limit(1)
                                .maybeSingle();
                            semesterStarted =
                                settings?['is_longterm_open'] == true;
                          } else {
                            semesterStarted = await _isNewSemesterStarted();
                          }

                          if (!semesterStarted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'The new semester has not started yet. Please wait until the semester start date to claim your bike.',
                                ),
                                backgroundColor: Colors.orange,
                                duration: Duration(seconds: 4),
                              ),
                            );
                            return;
                          }
                          final authProvider = Provider.of<AuthProvider>(
                            context,
                            listen: false,
                          );
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => RenewalClaimBikeScreen(
                                renewalApplicationId:
                                    _pendingRenewalClaim!['id'] as int,
                                originalApplicationId:
                                    _pendingRenewalClaim!['id'] as int,
                                userId: authProvider.currentUser!.id,
                              ),
                            ),
                          ).then((_) => _checkActiveApplicationAndSession());
                          return;
                        }

                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => SemestralTermsConditionsScreen(),
                          ),
                        ).then((_) => _checkActiveApplicationAndSession());
                      },
                    ),
                    if (disabledReason != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 16,
                              color: Colors.grey.shade600,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                disabledReason,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade700,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    // View Rejection Details button
                    if (hasRejection) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final response = await SupabaseConfig.client
                              .from('borrowing_applications_version2')
                              .select('id')
                              .eq('user_id', user?.id ?? '')
                              .inFilter('status', [
                                'osd_rejected',
                                'hrmo_rejected',
                                'vice_rejected',
                                'health_rejected',
                                'health_reject_final',
                              ])
                              .order('created_at', ascending: false)
                              .limit(1)
                              .maybeSingle();

                          if (response != null) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => LongTermStatusScreen(
                                  applicationId: response['id'] as int,
                                ),
                              ),
                            );
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('No rejection details found.'),
                                backgroundColor: Colors.red,
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.info_outline),
                        label: const Text('View Rejection Details'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                          side: const BorderSide(color: Colors.red, width: 2),
                          minimumSize: const Size(double.infinity, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
            SizedBox(height: 24),

            _buildInfoSection(),
            SizedBox(height: 24),

            _buildHelpCard(context),
          ],
        ),
      ),
    );
  }

  Widget _buildBorrowingOptionCard({
    required BuildContext context,
    required String title,
    required String subtitle,
    required String description,
    required IconData icon,
    required Color color,
    required List<String> features,
    required bool enabled,
    String? badge,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppTheme.whiteColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: enabled
                ? color.withOpacity(0.3)
                : Colors.grey.withOpacity(0.2),
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.1),
              blurRadius: 15,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 32),
                ),
                SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: enabled
                                    ? AppTheme.darkColor
                                    : Colors.grey,
                              ),
                            ),
                          ),
                          if (badge != null)
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.orange,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                badge,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.whiteColor,
                                ),
                              ),
                            ),
                        ],
                      ),
                      SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: enabled
                              ? AppTheme.darkColor.withOpacity(0.6)
                              : Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 16),
            Text(
              description,
              style: TextStyle(
                fontSize: 14,
                color: enabled
                    ? AppTheme.darkColor.withOpacity(0.7)
                    : Colors.grey,
                height: 1.4,
              ),
            ),
            SizedBox(height: 16),
            Divider(color: color.withOpacity(0.2)),
            SizedBox(height: 12),
            ...features.map(
              (feature) => Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.check_circle,
                      color: enabled ? color : Colors.grey,
                      size: 18,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        feature,
                        style: TextStyle(
                          fontSize: 13,
                          color: enabled
                              ? AppTheme.darkColor.withOpacity(0.7)
                              : Colors.grey,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: enabled ? onTap : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: color,
                  padding: EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  disabledBackgroundColor: Colors.grey.withOpacity(0.3),
                ),
                child: Text(
                  enabled ? 'Get Started' : 'Not Available',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoSection() {
    return Container(
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.whiteColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.greenLightColor.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline, color: AppTheme.greenLightColor),
              SizedBox(width: 8),
              Text(
                'Important Information',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                ),
              ),
            ],
          ),
          SizedBox(height: 12),
          _buildInfoItem('All bikes are equipped with safety features'),
          _buildInfoItem('Return bikes to the docking station'),
          _buildInfoItem('Report any issues immediately'),
          _buildInfoItem('Follow campus traffic rules'),
        ],
      ),
    );
  }

  Widget _buildInfoItem(String text) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '•',
            style: TextStyle(
              fontSize: 20,
              color: const Color(0xFF800000),
              height: 1.2,
            ),
          ),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                color: AppTheme.darkColor.withOpacity(0.7),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHelpCard(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const HelpSupportScreen()),
      ),
      child: Container(
        padding: EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.redColor.withOpacity(0.1),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(Icons.help_outline, color: AppTheme.redColor, size: 32),
            SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Need Help?',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.darkColor,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Contact support for assistance with borrowing',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.darkColor.withOpacity(0.6),
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios, color: AppTheme.redColor, size: 18),
          ],
        ),
      ),
    );
  }
}
