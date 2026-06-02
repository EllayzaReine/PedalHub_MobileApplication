import 'package:flutter/material.dart';
import 'package:pedalhub/config/app_theme.dart';

class NotificationModel {
  final int id;
  final String userId;
  final String title;
  final String message;
  final String type;
  final bool isRead;
  final int? relatedId;
  final String? relatedType;
  final DateTime createdAt;

  NotificationModel({
    required this.id,
    required this.userId,
    required this.title,
    required this.message,
    required this.type,
    this.isRead = false,
    this.relatedId,
    this.relatedType,
    required this.createdAt,
  });

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    return NotificationModel(
      id: json['id'],
      userId: json['user_id'],
      title: json['title'],
      message: json['message'],
      type: json['type'],
      isRead: json['is_read'] ?? false,
      relatedId: json['related_id'],
      relatedType: json['related_type'],
      createdAt: DateTime.parse(json['created_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'title': title,
      'message': message,
      'type': type,
      'is_read': isRead,
      'related_id': relatedId,
      'related_type': relatedType,
      'created_at': createdAt.toIso8601String(),
    };
  }

  // ── Icon ──────────────────────────────────────────────────────────────────

  IconData getIcon() {
    // ── Renewal notifications ─────────────────────────────────────────────
    if (type == 'renewal_status' || relatedType == 'renewal_application') {
      if (isRenewalApproved) return Icons.celebration;
      if (isRejection) return Icons.cancel;
      if (title.contains('Chancellor')) return Icons.how_to_reg;
      if (title.contains('Guidance')) return Icons.school;
      if (title.contains('HRMO')) return Icons.verified_user;
      if (title.contains('Health')) return Icons.medical_services;
      if (title.contains('Medical') || title.contains('Appointment'))
        return Icons.calendar_month;
      if (title.contains('GSO')) return Icons.store;
      if (title.contains('Next Semester')) return Icons.hourglass_top_rounded;
      if (title.contains('Period Started')) return Icons.directions_bike;
      if (title.contains('Submitted')) return Icons.send;
      return Icons.autorenew;
    }

    // ── Semestral application notifications ───────────────────────────────
    if (type == 'application_status' ||
        relatedType == 'semestral_application') {
      if (title.contains('Submitted')) return Icons.send;
      if (title.contains('Under Review') || title.contains('Ranking'))
        return Icons.assessment;
      if (title.contains('Book') || title.contains('Action Required'))
        return Icons.calendar_today;
      if (title.contains('Medical') || title.contains('Appointment'))
        return Icons.medical_services;
      if (title.contains('Passed') || title.contains('Cleared'))
        return Icons.verified;
      if (title.contains('Collection') || title.contains('Ready'))
        return Icons.store;
      if (title.contains('Approved')) return Icons.check_circle;
      if (title.contains('Collected') || title.contains('Ride Started'))
        return Icons.directions_bike;
      if (isRejection) return Icons.cancel;
      if (title.contains('Completed')) return Icons.done_all;
      return Icons.assignment;
    }

    // ── Active ride notifications ──────────────────────────────────────────
    if (type == 'ride_alert' || type == 'ride_reminder') {
      if (title.contains('Ended') || title.contains('Ended'))
        return Icons.warning_amber_rounded;
      if (title.contains('Ending Soon')) return Icons.access_time_rounded;
      if (title.contains('Renewal Window')) return Icons.autorenew;
      return Icons.directions_bike;
    }

    // ── Reassessment ──────────────────────────────────────────────────────
    if (type == 'reassessment' ||
        title.toLowerCase().contains('reassessment')) {
      if (isApproval) return Icons.check_circle;
      if (isRejection) return Icons.cancel;
      return Icons.medical_services;
    }

    // ── Short term ────────────────────────────────────────────────────────
    if (type == 'short_term' || relatedType == 'short_term_request') {
      if (title.contains('Approved')) return Icons.check_circle;
      if (title.contains('Rejected') || title.contains('Cancelled'))
        return Icons.cancel;
      if (title.contains('Overdue')) return Icons.warning_amber_rounded;
      if (title.contains('Terminated')) return Icons.block_rounded;
      if (title.contains('Returned')) return Icons.check_circle_outline;
      if (title.contains('Started')) return Icons.directions_bike_rounded;
      if (title.contains('Completed')) return Icons.done_all;
      return Icons.pedal_bike_rounded;
    }

    if (isApproval) return Icons.check_circle;
    if (isRejection) return Icons.cancel;

    switch (type) {
      case 'medical_appointment':
        return Icons.medical_services;
      case 'system_alert':
      case 'maintenance_alert':
        return Icons.warning;
      case 'report_update':
        return Icons.report;
      default:
        return Icons.notifications;
    }
  }

  // ── Color ─────────────────────────────────────────────────────────────────

  Color getColor() {
    // ── Renewal ───────────────────────────────────────────────────────────
    if (type == 'renewal_status' || relatedType == 'renewal_application') {
      if (isRenewalApproved) return Colors.green.shade600;
      if (isRejection) return Colors.red;
      if (title.contains('Chancellor')) return Colors.lightGreen.shade700;
      if (title.contains('Guidance')) return Colors.purple.shade600;
      if (title.contains('HRMO')) return Colors.blue.shade800;
      if (title.contains('Health')) return Colors.blue.shade600;
      if (title.contains('Medical') || title.contains('Appointment'))
        return Colors.blue.shade400;
      if (title.contains('GSO')) return Colors.teal.shade700;
      if (title.contains('Next Semester')) return Colors.blue.shade600;
      if (title.contains('Period Started')) return Colors.green.shade700;
      return Colors.teal;
    }

    // ── Semestral application ─────────────────────────────────────────────
    if (type == 'application_status' ||
        relatedType == 'semestral_application') {
      if (isRejection) return Colors.red;
      if (title.contains('Submitted')) return Colors.blue;
      if (title.contains('Under Review') || title.contains('Ranking'))
        return Colors.orange.shade500;
      if (title.contains('Book') || title.contains('Action Required'))
        return Colors.orange;
      if (title.contains('Medical') || title.contains('Appointment'))
        return Colors.blue.shade700;
      if (title.contains('Passed') || title.contains('Cleared'))
        return Colors.lightGreen;
      if (title.contains('Collection') || title.contains('Ready'))
        return Colors.lightGreen.shade700;
      if (title.contains('Approved')) return Colors.green;
      if (title.contains('Collected') || title.contains('Ride Started'))
        return Colors.green.shade700;
      if (title.contains('Completed')) return Colors.grey;
      return Colors.blue;
    }

    // ── Active ride ───────────────────────────────────────────────────────
    if (type == 'ride_alert' || type == 'ride_reminder') {
      if (title.contains('Ended')) return Colors.red;
      if (title.contains('Ending Soon')) return Colors.orange;
      if (title.contains('Renewal Window')) return Colors.amber.shade700;
      return Colors.orange;
    }

    // ── Reassessment ──────────────────────────────────────────────────────
    if (type == 'reassessment' ||
        title.toLowerCase().contains('reassessment')) {
      if (isApproval) return Colors.green;
      if (isRejection) return Colors.red;
      return Colors.orange;
    }

    // ── Short term ────────────────────────────────────────────────────────
    if (type == 'short_term' || relatedType == 'short_term_request') {
      if (title.contains('Approved') ||
          title.contains('Started') ||
          title.contains('Completed'))
        return Colors.green.shade700;
      if (title.contains('Rejected') || title.contains('Cancelled'))
        return Colors.red;
      if (title.contains('Overdue')) return Colors.orange.shade700;
      if (title.contains('Terminated')) return Colors.red.shade800;
      if (title.contains('Returned')) return Colors.grey.shade600;
      return AppTheme.redColor;
    }

    if (isApproval) return Colors.green;
    if (isRejection) return Colors.red;
    if (title.toLowerCase().contains('book') ||
        title.toLowerCase().contains('action required')) {
      return Colors.orange;
    }

    switch (type) {
      case 'application_status':
        return Colors.blue;
      case 'medical_appointment':
        return Colors.green;
      case 'ride_reminder':
      case 'ride_alert':
        return Colors.orange;
      case 'system_alert':
      case 'maintenance_alert':
        return Colors.red;
      case 'report_update':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }

  // ── Time ──────────────────────────────────────────────────────────────────

  String getTimeAgo() {
    final now = DateTime.now();
    final difference = now.difference(createdAt);

    if (difference.inDays > 7) {
      return '${(difference.inDays / 7).floor()}w ago';
    } else if (difference.inDays > 0) {
      return '${difference.inDays}d ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours}h ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}m ago';
    } else {
      return 'Just now';
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  bool get isApproval =>
      title.toLowerCase().contains('approved') ||
      title.toLowerCase().contains('ready') ||
      title.toLowerCase().contains('passed');

  bool get isRejection =>
      title.toLowerCase().contains('rejected') ||
      title.toLowerCase().contains('not approved') ||
      title.toLowerCase().contains('denied') ||
      title.toLowerCase().contains('disapproved');

  bool get isActionRequired =>
      title.toLowerCase().contains('book') ||
      title.toLowerCase().contains('action required') ||
      title.toLowerCase().contains('please');

  bool get isRenewalApproved =>
      (type == 'renewal_status' || relatedType == 'renewal_application') &&
      title.toLowerCase().contains('fully approved');

  bool get isRenewal =>
      type == 'renewal_status' || relatedType == 'renewal_application';

  bool get isSemestral =>
      type == 'application_status' || relatedType == 'semestral_application';

  bool get isRideAlert => type == 'ride_alert' || type == 'ride_reminder';
  bool get isShortTerm =>
      type == 'short_term' || relatedType == 'short_term_request';

  bool get isReassessment =>
      type == 'reassessment' || title.toLowerCase().contains('reassessment');
}
