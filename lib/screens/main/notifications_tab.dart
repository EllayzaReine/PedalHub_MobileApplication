import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/notification_provider.dart';
import '../../models/notification_model.dart';
import '../borrowing/short_term_review_screen.dart';
import '../semestral/semestral_status_screen.dart';
import '../semestral/renewal_status_screen_version2.dart';
import '../semestral/longterm_status.dart';
import '../../config/supabase_config.dart';

class NotificationsTab extends StatefulWidget {
  const NotificationsTab({Key? key}) : super(key: key);

  @override
  State<NotificationsTab> createState() => _NotificationsTabState();
}

class _NotificationsTabState extends State<NotificationsTab> {
  bool _showUnreadOnly = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadNotifications();
    });
  }

  Future<void> _loadNotifications() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final notificationProvider = Provider.of<NotificationProvider>(
      context,
      listen: false,
    );

    if (authProvider.currentUser != null) {
      await notificationProvider.loadNotifications(
        authProvider.currentUser!.id,
      );
    }
  }

  Future<void> _handleRefresh() async {
    await _loadNotifications();
  }

  // ── Navigation per notification type ─────────────────────────────────────

  void _handleNotificationTap(NotificationModel notification) async {
    if (notification.relatedId == null) return;

    switch (notification.relatedType) {
      case 'short_term_request':
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                ShortTermReviewScreen(requestId: notification.relatedId!),
          ),
        );
        break;

      // short_term type (same destination)

      case 'semestral_application':
        // ride_alert type goes to active ride if status is active,
        // otherwise goes to status screen
        if (notification.type == 'ride_alert' ||
            notification.type == 'ride_reminder') {
          // Let the home screen handle routing to active ride
          // by navigating home (it will auto-detect active session)
          if (mounted) {
            Navigator.of(context).popUntil((route) => route.isFirst);
          }
        } else {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  SemestralStatusScreen(applicationId: notification.relatedId!),
            ),
          );
        }
        break;

      // NEW
      case 'longterm_application':
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                LongTermStatusScreen(applicationId: notification.relatedId!),
          ),
        );
        break;

      case 'renewal_application':
        try {
          final session = await SupabaseConfig.client
              .from('borrowing_sessions')
              .select('id')
              .eq('application_id', notification.relatedId!)
              .maybeSingle();

          final sessionId = session?['id'] as int? ?? 0;

          if (mounted) {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => RenewalStatusScreenVersion2(
                  renewalApplicationId: notification.relatedId!,
                  sessionId: sessionId,
                ),
              ),
            );
          }
        } catch (e) {
          debugPrint('Error fetching session for renewal notif: $e');
        }
        break;
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final notificationProvider = Provider.of<NotificationProvider>(context);
    final authProvider = Provider.of<AuthProvider>(context);

    final notifications = _showUnreadOnly
        ? notificationProvider.unreadNotifications
        : notificationProvider.notifications;

    return Scaffold(
      backgroundColor: AppTheme.whiteColor,
      appBar: AppBar(
        backgroundColor: AppTheme.whiteColor,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Notifications',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkColor,
              ),
            ),
            if (notificationProvider.unreadCount > 0)
              Text(
                '${notificationProvider.unreadCount} unread',
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.redColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
        actions: [
          if (notificationProvider.unreadCount > 0)
            IconButton(
              icon: Icon(Icons.done_all, color: AppTheme.greenLightColor),
              tooltip: 'Mark all as read',
              onPressed: () async {
                if (authProvider.currentUser != null) {
                  await notificationProvider.markAllAsRead(
                    authProvider.currentUser!.id,
                  );
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text('All notifications marked as read'),
                      backgroundColor: AppTheme.greenLightColor,
                    ),
                  );
                }
              },
            ),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: AppTheme.darkColor),
            onSelected: (value) {
              if (value == 'test') {
                if (authProvider.currentUser != null) {
                  notificationProvider.createTestNotification(
                    authProvider.currentUser!.id,
                  );
                }
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'test',
                child: Text('Create Test Notification'),
              ),
            ],
          ),
        ],
      ),
      body: notificationProvider.isLoading
          ? Center(child: CircularProgressIndicator(color: AppTheme.redColor))
          : Column(
              children: [
                // Filter chips
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      FilterChip(
                        label: Text(
                          'All (${notificationProvider.notifications.length})',
                        ),
                        selected: !_showUnreadOnly,
                        onSelected: (_) =>
                            setState(() => _showUnreadOnly = false),
                        selectedColor: AppTheme.redColor,
                        labelStyle: TextStyle(
                          color: _showUnreadOnly
                              ? AppTheme.darkColor
                              : AppTheme.whiteColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: Text(
                          'Unread (${notificationProvider.unreadCount})',
                        ),
                        selected: _showUnreadOnly,
                        onSelected: (_) =>
                            setState(() => _showUnreadOnly = true),
                        selectedColor: AppTheme.redColor,
                        labelStyle: TextStyle(
                          color: !_showUnreadOnly
                              ? AppTheme.darkColor
                              : AppTheme.whiteColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),

                // List
                Expanded(
                  child: notifications.isEmpty
                      ? _buildEmptyState()
                      : RefreshIndicator(
                          color: AppTheme.redColor,
                          onRefresh: _handleRefresh,
                          child: ListView.builder(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            itemCount: notifications.length,
                            itemBuilder: (context, index) =>
                                _buildNotificationCard(notifications[index]),
                          ),
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildBadge(String label, Color textColor, Color bgColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: textColor.withOpacity(0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: textColor,
        ),
      ),
    );
  }
  // ── Empty state ───────────────────────────────────────────────────────────

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            _showUnreadOnly ? Icons.mark_email_read : Icons.notifications_none,
            size: 80,
            color: AppTheme.darkColor.withOpacity(0.3),
          ),
          const SizedBox(height: 16),
          Text(
            _showUnreadOnly
                ? 'No unread notifications'
                : 'No notifications yet',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: AppTheme.darkColor.withOpacity(0.6),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _showUnreadOnly
                ? 'You\'re all caught up!'
                : 'Notifications will appear here',
            style: TextStyle(
              fontSize: 14,
              color: AppTheme.darkColor.withOpacity(0.5),
            ),
          ),
        ],
      ),
    );
  }

  // ── Notification card ─────────────────────────────────────────────────────

  Widget _buildNotificationCard(NotificationModel notification) {
    final notificationProvider = Provider.of<NotificationProvider>(
      context,
      listen: false,
    );

    // Show a subtle renewal badge for renewal notifications

    return Dismissible(
      key: Key(notification.id.toString()),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: AppTheme.redColor,
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: Icon(Icons.delete, color: AppTheme.whiteColor),
      ),
      onDismissed: (_) {
        notificationProvider.deleteNotification(notification.id);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Notification deleted'),
            backgroundColor: AppTheme.redColor,
          ),
        );
      },
      child: InkWell(
        onTap: () async {
          if (!notification.isRead) {
            await notificationProvider.markAsRead(notification.id);
          }
          _handleNotificationTap(notification);
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: notification.isRead
                ? AppTheme.whiteColor
                : AppTheme.redColor.withOpacity(0.05),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: notification.isRead
                  ? Colors.transparent
                  : AppTheme.redColor.withOpacity(0.2),
            ),
            boxShadow: [
              BoxShadow(
                color: AppTheme.darkColor.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Icon
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: notification.getColor().withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  notification.getIcon(),
                  color: notification.getColor(),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),

              // Content
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            notification.title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.darkColor,
                            ),
                          ),
                        ),
                        Text(
                          notification.getTimeAgo(),
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.darkColor.withOpacity(0.5),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      notification.message,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.darkColor.withOpacity(0.7),
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        // Type badge
                        if (notification.isRenewal)
                          _buildBadge(
                            'RENEWAL',
                            Colors.teal.shade700,
                            Colors.teal.withOpacity(0.12),
                          )
                        else if (notification.isSemestral)
                          _buildBadge(
                            'SEMESTRAL',
                            Colors.blue.shade700,
                            Colors.blue.withOpacity(0.1),
                          )
                        else if (notification.isRideAlert)
                          _buildBadge(
                            'RIDE',
                            Colors.orange.shade700,
                            Colors.orange.withOpacity(0.1),
                          )
                        else if (notification.isReassessment)
                          _buildBadge(
                            'REASSESSMENT',
                            Colors.purple.shade700,
                            Colors.purple.withOpacity(0.1),
                          )
                        else if (notification.isShortTerm)
                          _buildBadge(
                            'SHORT TERM',
                            Colors.red.shade700,
                            Colors.red.withOpacity(0.1),
                          )
                        else if (notification.relatedType ==
                            'longterm_application')
                          _buildBadge(
                            'LONG-TERM',
                            Colors.green.shade700,
                            Colors.green.withOpacity(0.1),
                          ),
                        if (!notification.isRead) ...[
                          const SizedBox(width: 6),
                          _buildBadge(
                            'NEW',
                            AppTheme.whiteColor,
                            AppTheme.redColor,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
