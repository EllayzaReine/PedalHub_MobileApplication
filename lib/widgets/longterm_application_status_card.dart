import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../config/app_theme.dart';
import '../screens/semestral/longterm_status.dart';
import '../screens/semestral/medical_appointment_booking_screen.dart';

class LongtermApplicationStatusCard extends StatelessWidget {
  final Map<String, dynamic> application;

  const LongtermApplicationStatusCard({Key? key, required this.application})
    : super(key: key);

  Color _getStatusColor(String status) {
    switch (status) {
      case 'pending_application':
        return Colors.orange.shade300;
      case 'hrmo_approved':
      case 'osd_approved':
        return Colors.blue.shade400;
      case 'medical_scheduled':
        return Colors.blue.shade700;
      case 'medical_no_show':
        return Colors.deepOrange.shade700;
      case 'vice_pending':
        return Colors.purple.shade400;
      case 'for_release':
        return Colors.lightGreen.shade700;
      case 'active':
        return Colors.green.shade700;
      case 'hrmo_rejected':
      case 'osd_rejected':
      case 'vice_rejected':
      case 'health_rejected':
      case 'health_reject_final':
        return AppTheme.redColor;
      case 'overdue':
        return const Color(0xFFDC2626);
      case 'terminated':
        return const Color(0xFF7F1D1D);
      case 'returned_terminated':
        return const Color(0xFF78716C);
      case 'completed':
        return Colors.grey;
      default:
        return Colors.grey;
    }
  }

  String _getStatusDisplay(String status, bool isPersonnel) {
    switch (status) {
      case 'pending_application':
        return isPersonnel
            ? 'Waiting for HRMO Review'
            : 'Waiting for OSD Review';
      case 'hrmo_approved':
        return 'HRMO Approved — Book Appointment';
      case 'osd_approved':
        return 'OSD Approved — Book Appointment';
      case 'medical_scheduled':
        return 'Medical Scheduled';
      case 'medical_no_show':
        return 'Appointment Missed — Reschedule Required';
      case 'vice_pending':
        return 'Vice Chancellor Review';
      case 'for_release':
        return 'Ready for Collection';
      case 'active':
        return 'Active';
      case 'hrmo_rejected':
        return 'Not Approved by HRMO';
      case 'osd_rejected':
        return 'Not Approved by OSD';
      case 'vice_rejected':
        return 'Not Approved by Vice Chancellor';
      case 'health_rejected':
        return 'Not Approved by Health Services';
      case 'health_reject_final':
        return 'Health Evaluation — Final Decision';
      case 'overdue':
        return 'OVERDUE — Return Bike Now';
      case 'terminated':
        return 'TERMINATED';
      case 'returned_terminated':
        return 'Bike Returned — Liability Pending';
      case 'completed':
        return 'Completed';
      default:
        return status;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'pending_application':
        return Icons.hourglass_empty;
      case 'hrmo_approved':
      case 'osd_approved':
        return Icons.event_available;
      case 'medical_scheduled':
        return Icons.medical_services;
      case 'medical_no_show':
        return Icons.event_busy;
      case 'vice_pending':
        return Icons.how_to_vote;
      case 'for_release':
        return Icons.inventory;
      case 'active':
        return Icons.directions_bike;
      case 'hrmo_rejected':
      case 'osd_rejected':
      case 'vice_rejected':
      case 'health_rejected':
      case 'health_reject_final':
        return Icons.cancel;
      case 'overdue':
        return Icons.warning_amber_rounded;
      case 'terminated':
        return Icons.block_rounded;
      case 'returned_terminated':
        return Icons.check_circle_outline_rounded;
      case 'completed':
        return Icons.done_all;
      default:
        return Icons.info;
    }
  }

  bool _needsAction(String status) {
    return status == 'hrmo_approved' ||
        status == 'osd_approved' ||
        status == 'medical_no_show';
  }

  String _getActionText(String status) {
    if (status == 'hrmo_approved' || status == 'osd_approved') {
      return 'Book Appointment';
    }
    if (status == 'medical_no_show') {
      return 'Reschedule';
    }
    return 'View Details';
  }

  void _handleAction(BuildContext context, String status) {
    final applicationId = application['id'] as int;
    final controlNumber = application['control_number'] as String;

    if (status == 'hrmo_approved' || status == 'osd_approved') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MedicalAppointmentBookingScreen(
            applicationId: applicationId,
            controlNumber: controlNumber,
          ),
        ),
      );
    } else if (status == 'medical_no_show') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MedicalAppointmentBookingScreen(
            applicationId: applicationId,
            controlNumber: controlNumber,
            isRescheduling: true,
            currentAppointmentId: application['current_appointment_id'] as int?,
          ),
        ),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => LongTermStatusScreen(applicationId: applicationId),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = application['status'] as String;
    final controlNumber = application['control_number'] as String;
    final createdAt = DateTime.parse(application['created_at'] as String);
    final isPersonnel =
        (application['user_type'] as String? ?? 'student') == 'personnel';
    final statusColor = _getStatusColor(status);
    final needsAction = _needsAction(status);

    return InkWell(
      onTap: () => _handleAction(context, status),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [statusColor, statusColor.withOpacity(0.8)],
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: statusColor.withOpacity(0.3),
              blurRadius: 15,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.whiteColor.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _getStatusIcon(status),
                    color: AppTheme.whiteColor,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Long-Term Application',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.whiteColor.withOpacity(0.9),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        controlNumber,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.whiteColor,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (needsAction)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.redColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'ACTION',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.whiteColor,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),

            // Status badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.whiteColor.withOpacity(0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.circle, size: 8, color: AppTheme.whiteColor),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _getStatusDisplay(status, isPersonnel),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.whiteColor,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Applied date
            Row(
              children: [
                Icon(
                  Icons.calendar_today,
                  size: 16,
                  color: AppTheme.whiteColor.withOpacity(0.8),
                ),
                const SizedBox(width: 8),
                Text(
                  'Applied: ${DateFormat('MMM dd, yyyy').format(createdAt)}',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.whiteColor.withOpacity(0.9),
                  ),
                ),
              ],
            ),

            if ((status == 'medical_scheduled' ||
                    status == 'medical_no_show') &&
                application['appointment_date'] != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.medical_services,
                    size: 16,
                    color: AppTheme.whiteColor.withOpacity(0.8),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Medical: ${DateFormat('MMM dd, yyyy').format(DateTime.parse(application['appointment_date']))} at ${application['appointment_time'] ?? ''}',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.whiteColor.withOpacity(0.9),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 16),
            Divider(color: AppTheme.whiteColor.withOpacity(0.3), height: 1),
            const SizedBox(height: 16),

            // Footer
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Tap to view details',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.whiteColor.withOpacity(0.8),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.whiteColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _getActionText(status),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: statusColor,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.arrow_forward, size: 16, color: statusColor),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
