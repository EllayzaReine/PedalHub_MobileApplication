import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/notification_model.dart';

class NotificationProvider extends ChangeNotifier {
  final SupabaseClient _supabase = SupabaseConfig.client;

  List<NotificationModel> _notifications = [];
  bool _isLoading = false;
  int _unreadCount = 0;

  // Realtime channels
  RealtimeChannel? _renewalChannel;
  RealtimeChannel? _notificationChannel;
  RealtimeChannel? _shortTermChannel;
  RealtimeChannel? _systemSettingsChannel;
  String? _subscribedUserId;

  List<NotificationModel> get notifications => _notifications;
  bool get isLoading => _isLoading;
  int get unreadCount => _unreadCount;

  List<NotificationModel> get unreadNotifications =>
      _notifications.where((n) => !n.isRead).toList();

  List<NotificationModel> get readNotifications =>
      _notifications.where((n) => n.isRead).toList();

  // ── Load & Subscribe ───────────────────────────────────────────────────────
  Future<void> loadNotifications(String userId) async {
    try {
      _isLoading = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        notifyListeners();
      });
      final response = await _supabase
          .from('notifications')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(50);

      _notifications = (response as List)
          .map((json) => NotificationModel.fromJson(json))
          .toList();

      _unreadCount = _notifications.where((n) => !n.isRead).length;
      _isLoading = false;
      notifyListeners();

      _subscribeToChanges(userId);
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      debugPrint('Error loading notifications: $e');
    }
  }

  // Add new channel field at top of class:
  // NEW
  RealtimeChannel? _semestralChannel;
  RealtimeChannel? _longtermChannel;
  RealtimeChannel? _userStatusChannel;

  void _subscribeToChanges(String userId) {
    if (_subscribedUserId == userId) return;
    _subscribedUserId = userId;

    _renewalChannel?.unsubscribe();
    _notificationChannel?.unsubscribe();
    _semestralChannel?.unsubscribe();
    _userStatusChannel?.unsubscribe();
    _shortTermChannel?.unsubscribe();

    // ── Semestral application status changes ──────────────────────────────
    _semestralChannel = _supabase
        .channel('notif_semestral_$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'borrowing_applications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) async {
            final newRow = payload.newRecord;
            final oldRow = payload.oldRecord;
            final newStatus = newRow['status'] as String?;
            final oldStatus = oldRow['status'] as String?;
            final newPenalty = newRow['penalty_status'] as String?;
            final oldPenalty = oldRow['penalty_status'] as String?;
            final isPersonnel =
                (newRow['user_type'] as String? ?? 'student') == 'personnel';

            if (newStatus != null && newStatus != oldStatus) {
              debugPrint('🔔 Longterm status changed: $oldStatus → $newStatus');
              await _createLongtermNotification(
                userId: userId,
                applicationId: newRow['id'] as int,
                newStatus: newStatus,
                isPersonnel: isPersonnel,
              );
              await _reloadSilently(userId);
            }

            if (newPenalty != null && newPenalty != oldPenalty) {
              debugPrint(
                '🔔 Longterm penalty changed: $oldPenalty → $newPenalty',
              );
              await _createLongtermPenaltyNotification(
                userId: userId,
                applicationId: newRow['id'] as int,
                penaltyStatus: newPenalty,
                isPersonnel: isPersonnel,
              );
              await _reloadSilently(userId);
            }
          },
        )
        .subscribe();

    // ── users table — termination status changes ───────────────────────────
    _userStatusChannel = _supabase
        .channel('notif_user_status_$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'users',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: userId,
          ),
          callback: (payload) async {
            final newRow = payload.newRecord;
            final oldRow = payload.oldRecord;
            final newStatus = newRow['termination_status'] as String?;
            final oldStatus = oldRow['termination_status'] as String?;

            if (newStatus != null && newStatus != oldStatus) {
              debugPrint(
                '🔔 Termination status changed: $oldStatus → $newStatus',
              );
              await _createTerminationNotification(
                userId: userId,
                newStatus: newStatus,
              );
              await _reloadSilently(userId);
            }
          },
        )
        .subscribe();

    // ── Short term borrowing status changes ───────────────────────────────

    // NEW — insert this entire block before the short term channel
    // ── Longterm application status changes ──────────────────────────────
    _longtermChannel = _supabase
        .channel('notif_longterm_$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'borrowing_applications_version2',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) async {
            final newRow = payload.newRecord;
            await _createLongtermNotification(
              userId: userId,
              applicationId: newRow['id'] as int,
              newStatus: 'pending_application',
              isPersonnel:
                  (newRow['user_type'] as String? ?? 'student') == 'personnel',
            );
            await _reloadSilently(userId);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'borrowing_applications_version2',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) async {
            final newRow = payload.newRecord;
            final oldRow = payload.oldRecord;
            final newStatus = newRow['status'] as String?;
            final oldStatus = oldRow['status'] as String?;
            final newPenalty = newRow['penalty_status'] as String?;
            final oldPenalty = oldRow['penalty_status'] as String?;
            final isPersonnel =
                (newRow['user_type'] as String? ?? 'student') == 'personnel';

            // Only notify for meaningful status changes — skip 'active' repeat
            const notifiableStatuses = [
              // Initial application flow
              'pending_application', 'hrmo_approved', 'osd_approved',
              'medical_scheduled', 'fit_to_use', 'waitlisted', 'vice_pending',
              'for_release',
              'active',
              'hrmo_rejected',
              'osd_rejected',
              'vice_rejected',
              'health_rejected',
              'health_reject_final',
              'reassessment_requested',
              'for_reassessment', 'completed',
              'forwarded_discipline', 'forwarded_hrmo',
              // Renewal flow
              'renewal_applied',
              'renewal_hrmo_approved', 'renewal_hrmo_rejected',
              'renewal_osd_approved', 'renewal_osd_rejected',
              'renewal_medical_scheduled',
              'renewal_medical_approved', 'renewal_medical_rejected',
              'renewal_medical_reassessment',
              'renewal_medical_reassessment_approved',
              'renewal_bike_checked',
              'renewal_bike_returned',
              'renewal_bike_damaged', 'renewal_bike_damage_reported',
              'renewal_pending_next_sem',
              'renewal_health_rejected_final',
              'active_renewal',
              'renewal_cancelled',
              'medical_no_show',
              'renewal_medical_no_show',
              'health_reject_final',
              'renewal_health_rejected_final',
            ];

            const notifiablePenalties = [
              'overdue',
              'for_termination',
              'returned_terminated',
              'returned_overdue',
              'missing_bike',
            ];

            if (newStatus != null &&
                newStatus != oldStatus &&
                notifiableStatuses.contains(newStatus)) {
              debugPrint('🔔 Longterm status changed: $oldStatus → $newStatus');

              await _createLongtermNotification(
                userId: userId,
                applicationId: newRow['id'] as int,
                newStatus: newStatus,
                isPersonnel: isPersonnel,
              );
              await _reloadSilently(userId);
            }
            if (newPenalty != null &&
                newPenalty != oldPenalty &&
                notifiablePenalties.contains(newPenalty)) {
              debugPrint(
                '🔔 Longterm penalty changed: $oldPenalty → $newPenalty',
              );
              await _createLongtermPenaltyNotification(
                userId: userId,
                applicationId: newRow['id'] as int,
                penaltyStatus: newPenalty,
                isPersonnel: isPersonnel,
              );
              await _reloadSilently(userId);
            }
          },
        )
        .subscribe();

    // NEW
    // ── Short term borrowing status changes ───────────────────────────────
    _shortTermChannel = _supabase
        .channel('notif_shortterm_$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'short_term_borrowing_requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) async {
            final newRow = payload.newRecord;
            final oldRow = payload.oldRecord;
            final newStatus = newRow['status'] as String?;
            final oldStatus = oldRow['status'] as String?;

            if (newStatus != null && newStatus != oldStatus) {
              debugPrint(
                '🔔 ShortTerm status changed: $oldStatus → $newStatus',
              );
              await _createShortTermNotification(
                userId: userId,
                requestId: newRow['id'] as int,
                newStatus: newStatus,
              );
              await _reloadSilently(userId);
            }
          },
        )
        .subscribe();

    // ── system_settings — is_short_term toggle ────────────────────────────
    _systemSettingsChannel = _supabase
        .channel('notif_system_settings_$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'system_settings',
          callback: (payload) async {
            final newRow = payload.newRecord;
            final oldRow = payload.oldRecord;
            final newShortTerm = newRow['is_short_term'] as bool?;
            final oldShortTerm = oldRow['is_short_term'] as bool?;
            final newTestMode = newRow['is_test_mode'] as bool?;
            final oldTestMode = oldRow['is_test_mode'] as bool?;
            final newLongtermOpen = newRow['is_longterm_open'] as bool?;
            final oldLongtermOpen = oldRow['is_longterm_open'] as bool?;
            // Short term turned ON
            // Short term turned ON
            if (newShortTerm == true && oldShortTerm != true) {
              try {
                await _supabase.from('notifications').insert({
                  'user_id': userId,
                  'title': '🚲 Short-Term Borrowing Now Available',
                  'message':
                      'Short-term borrowing is now open. You can borrow a bike '
                      'for health and fitness activities.',
                  'type': 'short_term',
                  'related_type': 'short_term_request',
                  'is_read': false,
                });
                await _supabase.functions.invoke(
                  'send-push',
                  body: {
                    'user_id': userId,
                    'title': '🚲 Short-Term Borrowing Now Available',
                    'body':
                        'Short-term borrowing is now open. Tap to borrow a bike.',
                  },
                );
              } catch (e) {
                debugPrint('Error inserting short term open notification: $e');
              }
              await _reloadSilently(userId);
            }

            // Short term turned OFF
            if (newShortTerm == false && oldShortTerm == true) {
              try {
                await _supabase.from('notifications').insert({
                  'user_id': userId,
                  'title': '🔒 Short-Term Borrowing Closed',
                  'message':
                      'Short-term borrowing has been closed by the administrator.',
                  'type': 'short_term',
                  'related_type': 'short_term_request',
                  'is_read': false,
                });
                await _supabase.functions.invoke(
                  'send-push',
                  body: {
                    'user_id': userId,
                    'title': '🔒 Short-Term Borrowing Closed',
                    'body': 'Short-term borrowing is no longer available.',
                  },
                );
              } catch (e) {
                debugPrint(
                  'Error inserting short term closed notification: $e',
                );
              }
              await _reloadSilently(userId);
            }

            // Test mode turned ON
            // Test mode turned ON
            if (newTestMode == true && newTestMode != oldTestMode) {
              try {
                final existing = await _supabase
                    .from('notifications')
                    .select('id')
                    .eq('user_id', userId)
                    .eq('title', '🔧 Test Mode Enabled')
                    .gte(
                      'created_at',
                      DateTime.now()
                          .subtract(const Duration(minutes: 1))
                          .toIso8601String(),
                    )
                    .limit(1)
                    .maybeSingle();
                if (existing != null) return;
                await _supabase.from('notifications').insert({
                  'user_id': userId,
                  'title': '🔧 Test Mode Enabled',
                  'message':
                      'Test mode is now active. All time durations are shortened for testing.',
                  'type': 'general',
                  'is_read': false,
                });
                await _supabase.functions.invoke(
                  'send-push',
                  body: {
                    'user_id': userId,
                    'title': '🔧 Test Mode Enabled',
                    'body':
                        'Test mode is now active. All durations are shortened.',
                  },
                );
              } catch (e) {
                debugPrint('Error inserting test mode on notification: $e');
              }
              await _reloadSilently(userId);
            }

            // Test mode turned OFF
            // Long term borrowing opened
            if (newLongtermOpen == true && newLongtermOpen != oldLongtermOpen) {
              try {
                final existing = await _supabase
                    .from('notifications')
                    .select('id')
                    .eq('user_id', userId)
                    .eq('title', '🔄 Long-Term Borrowing Renewal Open')
                    .gte(
                      'created_at',
                      DateTime.now()
                          .subtract(const Duration(minutes: 1))
                          .toIso8601String(),
                    )
                    .limit(1)
                    .maybeSingle();
                if (existing == null) {
                  await _supabase.from('notifications').insert({
                    'user_id': userId,
                    'title': '🔄 Long-Term Borrowing Renewal Open',
                    'message':
                        'The long-term borrowing renewal window is now open! '
                        'If you have a pending renewal, you may now claim your bike at GSO.',
                    'type': 'general',
                    'is_read': false,
                  });
                  await _supabase.functions.invoke(
                    'send-push',
                    body: {
                      'user_id': userId,
                      'title': '🔄 Long-Term Borrowing Renewal Open',
                      'body':
                          'The renewal window is now open. Visit GSO to claim your bike.',
                    },
                  );
                }
              } catch (e) {
                debugPrint('Error inserting longterm open notification: $e');
              }
              await _reloadSilently(userId);
            }

            // Long term borrowing closed
            if (newLongtermOpen == false &&
                newLongtermOpen != oldLongtermOpen) {
              try {
                final existing = await _supabase
                    .from('notifications')
                    .select('id')
                    .eq('user_id', userId)
                    .eq('title', '🔒 Long-Term Borrowing Renewal Closed')
                    .gte(
                      'created_at',
                      DateTime.now()
                          .subtract(const Duration(minutes: 1))
                          .toIso8601String(),
                    )
                    .limit(1)
                    .maybeSingle();
                if (existing == null) {
                  await _supabase.from('notifications').insert({
                    'user_id': userId,
                    'title': '🔒 Long-Term Borrowing Renewal Closed',
                    'message':
                        'The long-term borrowing renewal window has been closed by the administrator.',
                    'type': 'general',
                    'is_read': false,
                  });
                  await _supabase.functions.invoke(
                    'send-push',
                    body: {
                      'user_id': userId,
                      'title': '🔒 Long-Term Borrowing Renewal Closed',
                      'body':
                          'The long-term borrowing renewal window is now closed.',
                    },
                  );
                }
              } catch (e) {
                debugPrint('Error inserting longterm closed notification: $e');
              }
              await _reloadSilently(userId);
            }

            // Test mode turned OFF
            if (newTestMode == false && newTestMode != oldTestMode) {
              try {
                final existing = await _supabase
                    .from('notifications')
                    .select('id')
                    .eq('user_id', userId)
                    .eq('title', '✅ Test Mode Disabled')
                    .gte(
                      'created_at',
                      DateTime.now()
                          .subtract(const Duration(minutes: 1))
                          .toIso8601String(),
                    )
                    .limit(1)
                    .maybeSingle();
                if (existing != null) return;
                await _supabase.from('notifications').insert({
                  'user_id': userId,
                  'title': '✅ Test Mode Disabled',
                  'message':
                      'Test mode has been turned off. All time durations are back to normal.',
                  'type': 'general',
                  'is_read': false,
                });
                await _supabase.functions.invoke(
                  'send-push',
                  body: {
                    'user_id': userId,
                    'title': '✅ Test Mode Disabled',
                    'body':
                        'Test mode is off. Normal durations are now in effect.',
                  },
                );
              } catch (e) {
                debugPrint('Error inserting test mode off notification: $e');
              }
              await _reloadSilently(userId);
            }
          },
        )
        .subscribe();

    _renewalChannel = _supabase
        .channel('notif_renewals_$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'renewal_applications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) async {
            final newRow = payload.newRecord;
            final oldRow = payload.oldRecord;

            final newStatus = newRow['status'] as String?;
            final oldStatus = oldRow['status'] as String?;

            if (newStatus != null && newStatus != oldStatus) {
              debugPrint('🔔 Renewal status changed: $oldStatus → $newStatus');
              await _createRenewalNotification(
                userId: userId,
                renewalId: newRow['id'] as int,
                newStatus: newStatus,
              );
              await _reloadSilently(userId);
            }
          },
        )
        .subscribe();

    _notificationChannel = _supabase
        .channel('notif_inbox_$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) async {
            debugPrint('🔔 New notification received');
            await _reloadSilently(userId);
          },
        )
        .subscribe();
  }

  // NEW
  void unsubscribe() {
    _renewalChannel?.unsubscribe();
    _notificationChannel?.unsubscribe();
    _semestralChannel?.unsubscribe();
    _longtermChannel?.unsubscribe();
    _userStatusChannel?.unsubscribe();
    _shortTermChannel?.unsubscribe();
    _systemSettingsChannel?.unsubscribe();
    _renewalChannel = null;
    _notificationChannel = null;
    _semestralChannel = null;
    _longtermChannel = null;
    _userStatusChannel = null;
    _shortTermChannel = null;
    _systemSettingsChannel = null;
    _subscribedUserId = null;
  }

  // ── Notification creation ─────────────────────────────────────────────────
  Future<void> _createRenewalNotification({
    required String userId,
    required int renewalId,
    required String newStatus,
  }) async {
    final title = _renewalNotifTitle(newStatus);
    final message = _renewalNotifMessage(newStatus);
    if (title == null) return;

    try {
      // Insert into DB
      await _supabase.from('notifications').insert({
        'user_id': userId,
        'title': title,
        'message': message,
        'type': 'renewal_status',
        'related_type': 'renewal_application',
        'related_id': renewalId,
        'is_read': false,
      });

      // 🔥 Trigger FCM via Supabase Edge Function
      await _supabase.functions.invoke(
        'send-push',
        body: {'user_id': userId, 'title': title, 'body': message},
      );
    } catch (e) {
      debugPrint('Error inserting renewal notification: $e');
    }
  }

  Future<void> _createTerminationNotification({
    required String userId,
    required String newStatus,
  }) async {
    String? title;
    String message;

    switch (newStatus) {
      case 'suspended_1_semester':
        title = '🚫 Account Suspended for 1 Semester';
        message =
            'Your account has been suspended for 1 semester due to late return of the bike. '
            'You may apply again after your suspension period ends.';
        break;
      case 'permanently_terminated':
        title = '⛔ Permanently Banned from Bike Borrowing';
        message =
            'Your bike borrowing privileges have been permanently revoked due to repeated violations. '
            'Please contact the university administration for more information.';
        break;
      default:
        return;
    }

    try {
      await _supabase.from('notifications').insert({
        'user_id': userId,
        'title': title,
        'message': message,
        'type': 'application_status',
        'related_type': 'semestral_application',
        'is_read': false,
      });

      await _supabase.functions.invoke(
        'send-push',
        body: {'user_id': userId, 'title': title, 'body': message},
      );
    } catch (e) {
      debugPrint('Error inserting termination notification: $e');
    }
  }

  Future<void> _createShortTermNotification({
    required String userId,
    required int requestId,
    required String newStatus,
  }) async {
    final title = _shortTermNotifTitle(newStatus);
    final message = _shortTermNotifMessage(newStatus);
    if (title == null) return;

    try {
      await _supabase.from('notifications').insert({
        'user_id': userId,
        'title': title,
        'message': message,
        'type': 'short_term',
        'related_type': 'short_term_request',
        'related_id': requestId,
        'is_read': false,
      });

      await _supabase.functions.invoke(
        'send-push',
        body: {'user_id': userId, 'title': title, 'body': message},
      );
    } catch (e) {
      debugPrint('Error inserting short term notification: $e');
    }
  }

  String? _shortTermNotifTitle(String status) {
    switch (status) {
      case 'pending':
        return '📋 Short-Term Request Submitted';
      case 'approved':
        return '✅ Short-Term Request Approved!';
      case 'rejected':
        return '❌ Short-Term Request Rejected';
      case 'active':
        return '🚲 Short-Term Ride Started!';
      case 'completed':
        return '✅ Short-Term Ride Completed';
      case 'overdue':
        return '⚠️ Short-Term Ride Overdue';
      case 'terminated':
        return '🚨 Short-Term Ride Terminated';
      case 'returned_terminated':
        return '✅ Bike Returned — Liability Pending';
      case 'cancelled':
        return '❌ Short-Term Request Cancelled';
      default:
        return null;
    }
  }

  String _shortTermNotifMessage(String status) {
    switch (status) {
      case 'pending':
        return 'Your short-term borrowing request has been submitted and is awaiting GSO approval.';
      case 'approved':
        return 'GSO has approved your request! Go to the Borrowing tab and tap Start Ride to claim your bike.';
      case 'rejected':
        return 'Your short-term borrowing request was not approved. Please contact GSO for more information.';
      case 'active':
        return 'Your short-term ride has started. Remember to return the bike before 5:00 PM.';
      case 'completed':
        return 'Your short-term ride has been completed. Thank you for using PedalHub responsibly!';
      case 'overdue':
        return 'Your short-term borrowing period has ended. Please return the bike to GSO immediately to avoid further action.';
      case 'terminated':
        return 'You have failed to return the bike within the grace period. Your account is flagged for termination. Please report to the Discipline Office and return the bike to GSO.';
      case 'returned_terminated':
        return 'Your bike has been returned. A liability record has been filed due to late return. Please proceed to the Discipline Office to resolve your liability.';
      case 'cancelled':
        return 'Your short-term borrowing request has been cancelled.';
      default:
        return 'Your short-term borrowing request status has been updated.';
    }
  }

  String? _renewalNotifTitle(String status) {
    switch (status) {
      case 'renewal_medical_scheduled':
        return '📅 Medical Appointment Scheduled';
      case 'renewal_health':
        return '✅ Health Services Certified';
      case 'renewal_health_rejected':
        return '❌ Health Services Disapproved';
      case 'renewal_hrmo':
        return '✅ HRMO Certified';
      case 'renewal_hrmo_rejected':
        return '❌ HRMO Disapproved';
      case 'renewal_guidance':
        return '✅ Guidance Office Certified';
      case 'renewal_guidance_rejected':
        return '❌ Guidance Office Disapproved';
      case 'renewal_chancellor':
        return '✅ Chancellor Approved';
      case 'renewal_chancellor_rejected':
        return '❌ Chancellor Disapproved';
      case 'renewal_gso':
        return '🎉 Renewal Fully Approved!';
      case 'renewal_gso_rejected':
        return '❌ Renewal Not Approved';
      default:
        return null;
    }
  }

  String _renewalNotifMessage(String status) {
    switch (status) {
      case 'renewal_medical_scheduled':
        return 'Your medical appointment has been scheduled. Visit the Medical Services Office on your chosen date.';
      case 'renewal_health':
        return 'Health Services has certified your renewal. Your application is now being reviewed by HRMO.';
      case 'renewal_health_rejected':
        return 'Health Services did not approve your renewal. Please check the renewal status screen for details.';
      case 'renewal_hrmo':
        return 'HRMO has certified your renewal. Awaiting Guidance Office certification.';
      case 'renewal_hrmo_rejected':
        return 'HRMO did not certify your renewal. Please check the renewal status screen for details.';
      case 'renewal_guidance':
        return 'The Guidance Office has certified your renewal. Your application is now awaiting Chancellor approval.';
      case 'renewal_guidance_rejected':
        return 'The Guidance Office did not certify your renewal. Please check the renewal status screen for details.';
      case 'renewal_chancellor':
        return 'The Chancellor has approved your renewal! Please visit GSO to complete the process.';
      case 'renewal_chancellor_rejected':
        return 'The Chancellor did not approve your renewal. Please check the renewal status screen for details.';
      case 'renewal_gso':
        return 'Congratulations! Your bicycle renewal is fully approved. You may continue using your university bicycle.';
      case 'renewal_gso_rejected':
        return 'GSO was unable to process your renewal. Please contact the GSO office for assistance.';
      default:
        return 'Your renewal application status has been updated.';
    }
  }

  Future<void> _createLongtermPenaltyNotification({
    required String userId,
    required int applicationId,
    required String penaltyStatus,
    bool isPersonnel = false,
  }) async {
    final office = isPersonnel ? 'HRMO' : 'Discipline Office';
    String? title;
    String message;

    switch (penaltyStatus) {
      case 'overdue':
        title = '⚠️ Penalty: Bike Overdue';
        message =
            'Your bike is now overdue. Please return it to GSO immediately to avoid escalation to termination.';
        break;
      case 'returned_overdue':
        title = '✅ Penalty: Bike Returned (Late)';
        message =
            'Your bike has been returned but was overdue. A penalty record has been filed. Please coordinate with $office.';
        break;
      case 'for_termination':
        title = '🚨 Penalty: Flagged for Termination';
        message =
            'Your account has been flagged for termination due to failure to return the bike. Report to $office and return the bike to GSO immediately.';
        break;
      case 'returned_terminated':
        title = '✅ Penalty: Bike Returned — Liability Pending';
        message =
            'Your bike has been returned but a termination record has been filed. Please proceed to $office to resolve your liability.';
        break;
      default:
        return;
    }

    try {
      await _supabase.from('notifications').insert({
        'user_id': userId,
        'title': title,
        'message': message,
        'type': 'application_status',
        'related_type': 'longterm_application',
        'related_id': applicationId,
        'is_read': false,
      });

      await _supabase.functions.invoke(
        'send-push',
        body: {'user_id': userId, 'title': title, 'body': message},
      );
    } catch (e) {
      debugPrint('Error inserting longterm penalty notification: $e');
    }
  }

  // Public wrapper for auto-rejection due to double no-show
  Future<void> createLongtermAutoRejectionNotification({
    required String userId,
    required int applicationId,
    required bool isRenewal,
    bool isPersonnel = false,
  }) async {
    final status = isRenewal ? 'renewal_health_rejected' : 'health_rejected';
    await _createLongtermNotification(
      userId: userId,
      applicationId: applicationId,
      newStatus: status,
      isPersonnel: isPersonnel,
    );
  }

  Future<void> _createLongtermNotification({
    required String userId,
    required int applicationId,
    required String newStatus,
    bool isPersonnel = false,
  }) async {
    final title = _longtermNotifTitle(newStatus, isPersonnel);
    final message = _longtermNotifMessage(newStatus, isPersonnel);
    if (title == null) return;

    try {
      // Guard: skip if this exact notification already exists
      final existing = await _supabase
          .from('notifications')
          .select('id')
          .eq('user_id', userId)
          .eq('related_id', applicationId)
          .eq('related_type', 'longterm_application')
          .eq('title', title)
          .limit(1)
          .maybeSingle();
      if (existing != null) return;

      await _supabase.from('notifications').insert({
        'user_id': userId,
        'title': title,
        'message': message,
        'type': 'application_status',
        'related_type': 'longterm_application',
        'related_id': applicationId,
        'is_read': false,
      });

      await _supabase.functions.invoke(
        'send-push',
        body: {'user_id': userId, 'title': title, 'body': message},
      );
    } catch (e) {
      debugPrint('Error inserting longterm notification: $e');
    }
  }

  String? _longtermNotifTitle(String status, bool isPersonnel) {
    switch (status) {
      case 'pending_application':
        return '📋 Long-Term Application Submitted';
      case 'hrmo_approved':
        return '✅ HRMO Approved — Book Medical Appointment';
      case 'osd_approved':
        return '✅ OSD Approved — Book Medical Appointment';
      case 'medical_scheduled':
        return '🏥 Medical Appointment Scheduled';
      case 'for_reassessment':
        return '🔄 Medical Reassessment Approved';
      case 'fit_to_use':
        return '✅ Medical Evaluation Passed';
      case 'waitlisted':
        return '📋 You Are on the Waitlist';
      case 'vice_pending':
        return '⏳ Ranking in Progress';
      case 'for_release':
        return '🎉 Congratulations! One Step Away — Claim Your Bike!';
      case 'active':
        return '🎉 Bike Released — You Are Now Active!';
      case 'hrmo_rejected':
        return '❌ Application Not Approved by HRMO';
      case 'osd_rejected':
        return '❌ Application Not Approved by OSD';
      case 'vice_rejected':
        return '❌ Not Selected by Ranking System';
      case 'health_rejected':
        return '❌ Medical Evaluation Not Passed';
      case 'health_reject_final':
      case 'health_rejected_final':
        return '🚫 Health Evaluation — Final Decision';
      case 'reassessment_requested':
        return '📋 Reassessment Request Submitted';
      case 'medical_no_show':
        return '⚠️ Medical Appointment Missed';
      case 'renewal_medical_no_show':
        return '⚠️ Renewal Medical Appointment Missed';
      case 'renewal_pending_next_sem':
        return '🔄 Bike Reserved for Next Semester';
      case 'overdue':
        return '⚠️ Borrowing Period Overdue';
      case 'terminated':
      case 'for_termination':
        return '🚨 Account Flagged for Termination';
      case 'returned_terminated':
        return '✅ Bike Returned — Liability Pending';
      case 'completed':
        return '✅ Long-Term Borrowing Completed';

      case 'renewal_applied':
        return '🔄 Renewal Application Submitted';
      case 'renewal_hrmo_approved':
        return '✅ Renewal Approved by HRMO';
      case 'renewal_hrmo_rejected':
        return '❌ Renewal Rejected by HRMO';
      case 'renewal_osd_approved':
        return '✅ Renewal Approved by OSD';
      case 'renewal_osd_rejected':
        return '❌ Renewal Rejected by OSD';
      case 'renewal_medical_scheduled':
        return '🏥 Renewal Medical Appointment Scheduled';
      case 'renewal_medical_approved':
        return '✅ Renewal Medical Evaluation Passed';
      case 'renewal_medical_rejected':
        return '❌ Renewal Medical Evaluation Not Passed';
      case 'renewal_medical_reassessment':
        return '🔄 Renewal Medical Reassessment Requested';
      case 'renewal_medical_reassessment_approved':
        return '✅ Renewal Reassessment Approved';
      case 'renewal_bike_checked':
        return '🔧 Bike Inspection Done';
      case 'renewal_bike_returned':
        return '✅ Bike Returned for Renewal';
      case 'renewal_bike_damaged':
        return '⚠️ Bike Damage Reported';
      case 'renewal_bike_damage_reported':
        return '⚠️ Bike Damage Under Review';
      case 'renewal_health_rejected_final':
        return '🚫 Renewal Health Evaluation — Final Decision';
      case 'active_renewal':
        return '🎉 Renewal Approved — Active Next Semester!';
      case 'renewal_cancelled':
        return '❌ Renewal Cancelled — Termination Filed';
      default:
        return null;
    }
  }

  String _longtermNotifMessage(String status, bool isPersonnel) {
    final office = isPersonnel ? 'HRMO' : 'Discipline Office';
    switch (status) {
      case 'pending_application':
        return isPersonnel
            ? 'Your long-term bike borrowing application has been submitted and is awaiting review by HRMO.'
            : 'Your long-term bike borrowing application has been submitted and is awaiting review by OSD.';
      case 'hrmo_approved':
        return 'Your application has been approved by HRMO. Please book a medical appointment to continue.';
      case 'osd_approved':
        return 'Your application has been approved by OSD. Please book a medical appointment to continue.';
      case 'medical_scheduled':
        return 'Your medical appointment has been scheduled. Please attend on time for your health evaluation.';
      case 'for_reassessment':
        return 'Your reassessment request has been approved. You may visit the Health Services Office during clinic hours. No appointment needed.';
      case 'fit_to_use':
        return 'You passed the medical evaluation and are cleared to use a bike. Your application is being processed for bike assignment.';
      case 'waitlisted':
        return 'Unfortunately, your ranking was not ahead of other applicants and all bikes are currently taken. But don\'t worry — you are on the waitlist and are one of the priority borrowers. You will be automatically assigned a bike as soon as one becomes available.';
      case 'vice_pending':
        return 'The automated ranking system is now evaluating all eligible applicants based on financial need, distance from campus, and application date. You will be notified of the result shortly.';
      case 'for_release':
        return 'Congratulations! You have been selected and are just one step away. Please visit the GSO office with a valid ID to claim your bike.';
      case 'active':
        return 'Your bike has been released by GSO. You are now an active long-term borrower. Ride safely!';
      case 'hrmo_rejected':
        return 'Your application was not approved by HRMO. Please visit the HRMO office for more information.';
      case 'osd_rejected':
        return 'Your application was not approved by OSD. Please contact the Office of Student Discipline for more details.';
      case 'vice_rejected':
        return 'Your application was not selected during automated ranking. The system evaluated all eligible applicants and allocated available bikes to top-ranked applicants. You may reapply next cycle.';
      case 'health_rejected':
        return 'You did not pass the medical evaluation. Please contact Health Services for feedback. You may request a reassessment.';
      case 'health_reject_final':
      case 'health_rejected_final':
        return 'Your health evaluation result is final and no further reassessment is allowed. Bike borrowing is not available for you at this time. Please contact Health Services.';
      case 'reassessment_requested':
        return 'Your request for medical reassessment has been submitted. Please wait while Health Services reviews your request.';
      case 'renewal_pending_next_sem':
        return 'Your bike has been returned to GSO temporarily. Once the new semester starts, visit GSO to claim your bike again.';
      case 'overdue':
        return 'Your borrowing period has ended. Please return the bike to GSO immediately to avoid further action.';
      case 'terminated':
      case 'for_termination':
        return 'You have failed to return the bike within the grace period. Please return the bike to GSO and report to the $office immediately.';
      case 'returned_terminated':
        return 'Your bike has been returned. A liability record has been filed. Please proceed to the $office to resolve your liability.';
      case 'completed':
        return 'Your long-term borrowing period has been completed. Thank you for using PedalHub responsibly!';

      case 'renewal_applied':
        return 'Your renewal application has been submitted and is awaiting review.';
      case 'renewal_hrmo_approved':
        return 'HRMO has approved your renewal. The next step is your medical evaluation.';
      case 'renewal_hrmo_rejected':
        return 'Your renewal was not approved by HRMO. Please contact HRMO for more information.';
      case 'renewal_osd_approved':
        return 'OSD has approved your renewal. The next step is your medical evaluation.';
      case 'renewal_osd_rejected':
        return 'Your renewal was not approved by OSD. Please contact OSD for more information.';
      case 'renewal_medical_scheduled':
        return 'Your medical appointment for renewal has been scheduled. Please attend on time.';
      case 'renewal_medical_approved':
        return 'You passed the medical evaluation for renewal. Your bike will be checked next therefore you should go to GSO anytime within the borrowing period. Failure to do so is equal to renewal cancelled.';
      case 'renewal_medical_rejected':
        return 'You did not pass the medical evaluation. You may request a reassessment.';
      case 'renewal_medical_reassessment':
        return 'Your reassessment request has been submitted. Please wait for Health Services to review.';
      case 'renewal_medical_reassessment_approved':
        return 'Your reassessment has been approved. You may visit Health Services during clinic hours.';
      case 'renewal_bike_checked':
        return 'Your bike has been inspected. The renewal process is almost complete.';
      case 'renewal_bike_returned':
        return 'Your bike has been returned to GSO temporarily. It will be reserved for next semester.';
      case 'renewal_bike_damaged':
        return 'A damage has been found on your bike during inspection. Please coordinate with GSO.';
      case 'renewal_bike_damage_reported':
        return 'The bike damage has been reported and is under review by GSO.';
      case 'renewal_health_rejected_final':
        return 'Your health evaluation for renewal is final. Renewal is not available at this time. Please contact Health Services.';
      case 'active_renewal':
        return isPersonnel
            ? 'Your renewal is fully approved! Your 6-month period will continue after your current period ends.'
            : 'Your renewal is fully approved! Your bike will be ready to claim at the start of next semester.';
      case 'renewal_cancelled':
        return isPersonnel
            ? 'Your renewal application has been cancelled because your borrowing period expired before the bike inspection stage. Please report to HRMO and return the bike to GSO immediately.'
            : 'Your renewal application has been cancelled because your borrowing period expired before the bike inspection stage. Please report to the Discipline Office and return the bike to GSO immediately.';
      case 'medical_no_show':
        return 'You missed your medical appointment. You may reschedule once. Failure to attend again will result in rejection.';
      case 'renewal_medical_no_show':
        return 'You missed your renewal medical appointment. You may reschedule once. Failure to attend again will result in rejection.';

      default:
        return 'Your long-term application status has been updated.';
    }
  }

  // ── Semestral application notifications ───────────────────────────────────
  Future<void> createSemestralNotification({
    required String userId,
    required int applicationId,
    required String newStatus,
    String? oldStatus,
  }) async {
    final title = _semestralNotifTitle(newStatus);
    final message = _semestralNotifMessage(newStatus);
    if (title == null) return;

    try {
      await _supabase.from('notifications').insert({
        'user_id': userId,
        'title': title,
        'message': message,
        'type': 'application_status',
        'related_type': 'semestral_application',
        'related_id': applicationId,
        'is_read': false,
      });

      await _supabase.functions.invoke(
        'send-push',
        body: {'user_id': userId, 'title': title, 'body': message},
      );
    } catch (e) {
      debugPrint('Error inserting semestral notification: $e');
    }
  }

  String? _semestralNotifTitle(String status) {
    switch (status) {
      case 'pending_sdo':
        return '📋 Application Submitted';
      case 'for_ranking':
        return '📊 Application Under Ranking Review';
      case 'for_appointment':
        return '📅 Action Required: Book Medical Appointment';
      case 'medical_scheduled':
        return '🏥 Medical Appointment Scheduled';
      case 'fit_to_use':
        return '✅ Medical Evaluation Passed';
      case 'for_release':
        return '🚲 Ready for Bike Collection';
      case 'approved':
        return '🎉 Application Approved!';
      case 'active':
        return '🚲 Bike Collected — Ride Started!';
      case 'rejected_sdo':
        return '❌ Application Not Approved by SDO';
      case 'rejected_vice':
        return '❌ Application Not Approved';
      case 'rejected_health':
        return '❌ Medical Evaluation Not Passed';
      case 'rejected_chancellor':
        return '❌ Application Not Approved by Chancellor';
      case 'completed':
        return '✅ Borrowing Period Completed';

      case 'overdue':
        return '⚠️ Borrowing Period Overdue';
      case 'terminated':
        return '🚨 Account Flagged for Termination';
      case 'returned_terminated':
        return '✅ Bike Returned — Liability Pending';
      case 'ride_completed':
        return '✅ Borrowing Period Completed';

      default:
        return null;
    }
  }

  String _semestralNotifMessage(String status) {
    switch (status) {
      case 'pending_sdo':
        return 'Your semestral bike borrowing application has been submitted and is now awaiting SDO review.';
      case 'for_ranking':
        return 'Your application passed eligibility review and is now being ranked by the Vice Chancellor.';
      case 'for_appointment':
        return 'Your application has been ranked! Please book your medical evaluation appointment to proceed.';
      case 'medical_scheduled':
        return 'Your medical appointment has been scheduled. Please attend on your selected date and time.';
      case 'fit_to_use':
        return 'You passed the medical evaluation. Your application is now awaiting final Chancellor approval.';
      case 'for_release':
        return 'The Chancellor has approved your application! Please visit GSO to collect your semestral bike.';
      case 'approved':
        return 'Congratulations! Your semestral bike borrowing application is fully approved. Collect your bike at GSO.';
      case 'active':
        return 'Your bike has been collected and your semestral ride has officially started. Enjoy!';
      case 'rejected_sdo':
        return 'Your application did not meet SDO eligibility requirements. Please contact the SDO office for details.';
      case 'rejected_vice':
        return 'Your application was not selected during the ranking process. Please contact the Vice Chancellor\'s office.';
      case 'rejected_health':
        return 'You did not pass the medical evaluation. You may request a reassessment from the Health Services office.';
      case 'rejected_chancellor':
        return 'Your application was not approved in the final review. Please contact the Chancellor\'s office.';
      case 'completed':
        return 'Your semestral borrowing period has been completed. Thank you for using PedalHub responsibly!';
      case 'overdue':
        return 'Your borrowing period has ended and you have not returned the bike. Please return it to GSO immediately to avoid further action.';
      case 'terminated':
        return 'You have failed to return the bike within the grace period. Your account is flagged for termination. Please report to the Discipline Office and return the bike to GSO immediately.';
      case 'returned_terminated':
        return 'Your bike has been returned. A liability record has been filed. Please proceed to the Discipline Office to resolve your liability.';

      default:
        return 'Your semestral application status has been updated.';
    }
  }

  // ── Ride alert notifications ───────────────────────────────────────────────
  Future<void> createRideAlertNotification({
    required String userId,
    required int applicationId,
    required String alertType, // 'renewal_window_open', 'ending_soon', 'ended'
    DateTime? endDate,
  }) async {
    String title;
    String message;

    switch (alertType) {
      case 'renewal_window_open':
        title = '🔔 Renewal Window Now Open';
        message = endDate != null
            ? 'Your borrowing period ends on ${_formatDate(endDate)}. You can now apply for renewal!'
            : 'Your renewal window is now open. Apply for renewal in the app.';
        break;
      case 'ending_soon':
        title = '⏰ Borrowing Period Ending Soon';
        message = endDate != null
            ? 'Your borrowing period ends on ${_formatDate(endDate)}. Return or renew before the deadline.'
            : 'Your borrowing period is ending soon. Please take action.';
        break;
      case 'ended':
        title = '⚠️ Borrowing Period Has Ended';
        message =
            'Your borrowing period has ended. Please return your bike to GSO or apply for renewal. Failure to return is subject to disciplinary action.';
        break;
      default:
        return;
    }

    try {
      await _supabase.from('notifications').insert({
        'user_id': userId,
        'title': title,
        'message': message,
        'type': 'ride_alert',
        'related_type': 'semestral_application',
        'related_id': applicationId,
        'is_read': false,
      });

      await _supabase.functions.invoke(
        'send-push',
        body: {'user_id': userId, 'title': title, 'body': message},
      );
    } catch (e) {
      debugPrint('Error inserting ride alert notification: $e');
    }
  }

  // ── Reassessment notifications ─────────────────────────────────────────────
  Future<void> createReassessmentNotification({
    required String userId,
    required int applicationId,
    required String eventType, // 'requested', 'approved', 'denied'
    String? reason,
  }) async {
    String title;
    String message;

    switch (eventType) {
      case 'requested':
        title = '📋 Reassessment Request Submitted';
        message =
            'Your medical reassessment request has been submitted and is awaiting review.';
        break;
      case 'approved':
        title = '✅ Reassessment Approved';
        message =
            'Your reassessment request has been approved. You may visit the Health Services office during clinic hours.';
        break;
      case 'denied':
        title = '❌ Reassessment Request Denied';
        message = reason != null && reason.isNotEmpty
            ? 'Your reassessment request was denied. Reason: $reason'
            : 'Your reassessment request was denied. Please contact the Health Services office.';
        break;
      default:
        return;
    }

    try {
      await _supabase.from('notifications').insert({
        'user_id': userId,
        'title': title,
        'message': message,
        'type': 'reassessment',
        'related_type': 'semestral_application',
        'related_id': applicationId,
        'is_read': false,
      });

      await _supabase.functions.invoke(
        'send-push',
        body: {'user_id': userId, 'title': title, 'body': message},
      );
    } catch (e) {
      debugPrint('Error inserting reassessment notification: $e');
    }
  }

  String _formatDate(DateTime dt) {
    final ph = dt.toUtc().add(const Duration(hours: 8));
    return '${ph.month}/${ph.day}/${ph.year}';
  }

  // ── CRUD ──────────────────────────────────────────────────────────────────
  Future<void> _reloadSilently(String userId) async {
    try {
      final response = await _supabase
          .from('notifications')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(50);

      _notifications = (response as List)
          .map((json) => NotificationModel.fromJson(json))
          .toList();
      _unreadCount = _notifications.where((n) => !n.isRead).length;
      notifyListeners();
    } catch (e) {
      debugPrint('Error reloading notifications: $e');
    }
  }

  Future<void> markAsRead(int notificationId) async {
    try {
      await _supabase
          .from('notifications')
          .update({'is_read': true})
          .eq('id', notificationId);

      final index = _notifications.indexWhere((n) => n.id == notificationId);
      if (index != -1) {
        _notifications[index] = NotificationModel.fromJson({
          ..._notifications[index].toJson(),
          'is_read': true,
        });
        _unreadCount = _notifications.where((n) => !n.isRead).length;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Error marking notification as read: $e');
    }
  }

  Future<void> markAllAsRead(String userId) async {
    try {
      await _supabase
          .from('notifications')
          .update({'is_read': true})
          .eq('user_id', userId)
          .eq('is_read', false);

      for (var i = 0; i < _notifications.length; i++) {
        if (!_notifications[i].isRead) {
          _notifications[i] = NotificationModel.fromJson({
            ..._notifications[i].toJson(),
            'is_read': true,
          });
        }
      }
      _unreadCount = 0;
      notifyListeners();
    } catch (e) {
      debugPrint('Error marking all as read: $e');
    }
  }

  Future<void> deleteNotification(int notificationId) async {
    try {
      await _supabase.from('notifications').delete().eq('id', notificationId);

      _notifications.removeWhere((n) => n.id == notificationId);
      _unreadCount = _notifications.where((n) => !n.isRead).length;
      notifyListeners();
    } catch (e) {
      debugPrint('Error deleting notification: $e');
    }
  }

  Future<void> createTestNotification(String userId) async {
    try {
      await _supabase.from('notifications').insert({
        'user_id': userId,
        'title': 'Test Notification',
        'message': 'This is a test notification created at ${DateTime.now()}',
        'type': 'general',
        'is_read': false,
      });

      // 🔥 Send FCM as well
      await _supabase.functions.invoke(
        'send-push',
        body: {
          'user_id': userId,
          'title': 'Test Notification',
          'body': 'This is a test notification created at ${DateTime.now()}',
        },
      );

      await _reloadSilently(userId);
    } catch (e) {
      debugPrint('Error creating test notification: $e');
    }
  }
}
