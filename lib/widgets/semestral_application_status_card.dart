import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../config/app_theme.dart';
import '../screens/semestral/semestral_status_screen.dart';
import '../screens/semestral/medical_appointment_booking_screen.dart';

class SemestralApplicationStatusCard extends StatelessWidget {
  final Map<String, dynamic> application;

  const SemestralApplicationStatusCard({Key? key, required this.application})
    : super(key: key);

  Color _getStatusColor(String status) {
    switch (status) {
      case 'pending_sdo':
        return Colors.orange.shade300;
      case 'for_ranking':
        return Colors.orange.shade500;
      case 'for_appointment':
      case 'medical_scheduled':
        return Colors.blue.shade600;
      case 'fit_to_use':
        return Colors.lightGreen;
      case 'for_release':
        return Colors.lightGreen.shade700;
      case 'approved':
        return Colors.green;
      case 'active':
        return Colors.green.shade700;
      case 'rejected_sdo':
      case 'rejected_vice':
      case 'rejected_health':
      case 'rejected_chancellor':
      case 'cancelled':
        return AppTheme.redColor;
      case 'completed':
        return Colors.grey;
      default:
        return Colors.grey;
    }
  }

  String _getStatusDisplay(String status) {
    switch (status) {
      case 'pending_sdo':
        return 'Pending SDO Review';
      case 'for_ranking':
        return 'Under Ranking';
      case 'for_appointment':
        return 'Book Medical Appointment';
      case 'medical_scheduled':
        return 'Medical Scheduled';
      case 'fit_to_use':
        return 'Medical Cleared';
      case 'for_release':
        return 'Preparing for Release';
      case 'approved':
        return 'GSO Approved';
      case 'active':
        return 'Active';
      case 'rejected_sdo':
        return 'Not Approved by SDO';
      case 'rejected_vice':
        return 'Not Approved by Vice Chancellor';
      case 'rejected_health':
        return 'Not Approved by Health Services';
      case 'rejected_chancellor':
        return 'Not Approved by Chancellor';
      case 'completed':
        return 'Completed';
      case 'cancelled':
        return 'Cancelled';
      default:
        return status;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'pending_sdo':
        return Icons.schedule;
      case 'for_ranking':
        return Icons.assessment;
      case 'for_appointment':
        return Icons.event_available;
      case 'medical_scheduled':
        return Icons.medical_services;
      case 'fit_to_use':
        return Icons.verified;
      case 'for_release':
        return Icons.inventory;
      case 'approved':
        return Icons.check_circle;
      case 'active':
        return Icons.directions_bike;
      case 'rejected_sdo':
      case 'rejected_vice':
      case 'rejected_health':
      case 'rejected_chancellor':
        return Icons.cancel;
      case 'completed':
        return Icons.done_all;
      default:
        return Icons.info;
    }
  }

  bool _needsAction(String status) {
    return status == 'for_appointment';
  }

  String _getActionText(String status) {
    if (status == 'for_appointment') {
      return 'Book Appointment';
    }
    return 'View Details';
  }

  void _handleAction(BuildContext context, String status) {
    final applicationId = application['id'] as int;
    final controlNumber = application['control_number'] as String;

    if (status == 'for_appointment') {
      // Navigate to appointment booking
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MedicalAppointmentBookingScreen(
            applicationId: applicationId,
            controlNumber: controlNumber,
          ),
        ),
      );
    } else {
      // Navigate to status screen for all other statuses
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SemestralStatusScreen(applicationId: applicationId),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = application['status'] as String;
    final controlNumber = application['control_number'] as String;
    final createdAt = DateTime.parse(application['created_at'] as String);
    final statusColor = _getStatusColor(status);
    final needsAction = _needsAction(status);

    return InkWell(
      onTap: () => _handleAction(context, status),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: EdgeInsets.all(20),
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
              offset: Offset(0, 8),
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
                  padding: EdgeInsets.all(10),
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
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Semestral Application',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.whiteColor.withOpacity(0.9),
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        controlNumber,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.whiteColor,
                        ),
                      ),
                    ],
                  ),
                ),
                if (needsAction)
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.redColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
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
            SizedBox(height: 16),

            // Status
            Container(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.whiteColor.withOpacity(0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, size: 8, color: AppTheme.whiteColor),
                  SizedBox(width: 8),
                  Text(
                    _getStatusDisplay(status),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.whiteColor,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 16),

            // Details
            Row(
              children: [
                Icon(
                  Icons.calendar_today,
                  size: 16,
                  color: AppTheme.whiteColor.withOpacity(0.8),
                ),
                SizedBox(width: 8),
                Text(
                  'Applied: ${DateFormat('MMM dd, yyyy').format(createdAt)}',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.whiteColor.withOpacity(0.9),
                  ),
                ),
              ],
            ),

            // Medical appointment if scheduled
            if (application['has_medical_appointment'] == true &&
                application['appointment_date'] != null) ...[
              SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.medical_services,
                    size: 16,
                    color: AppTheme.whiteColor.withOpacity(0.8),
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Medical: ${DateFormat('MMM dd, yyyy').format(DateTime.parse(application['appointment_date']))} at ${application['appointment_time']}',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppTheme.whiteColor.withOpacity(0.9),
                    ),
                  ),
                ],
              ),
            ],

            SizedBox(height: 16),
            Divider(color: AppTheme.whiteColor.withOpacity(0.3), height: 1),
            SizedBox(height: 16),

            // Action Button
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
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
                      SizedBox(width: 4),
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
