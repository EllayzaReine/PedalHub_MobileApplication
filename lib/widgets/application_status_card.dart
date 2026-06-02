import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../models/borrowing_application_model.dart';
import '../screens/semestral/semestral_status_screen.dart';
import '../screens/semestral/application_history_screen.dart';

class ApplicationStatusCard extends StatelessWidget {
  final BorrowingApplicationModel application;

  const ApplicationStatusCard({Key? key, required this.application})
    : super(key: key);

  IconData _getStatusIcon() {
    switch (application.status) {
      case 'approved':
        return Icons.check_circle_rounded;
      case 'active':
        return Icons.directions_bike_rounded;
      case 'overdue':
        return Icons.warning_amber_rounded;
      case 'terminated':
        return Icons.block_rounded;
      case 'returned_terminated':
        return Icons.check_circle_outline_rounded;
      case 'pending_sdo':
        return Icons.hourglass_top_rounded;
      case 'for_ranking':
        return Icons.leaderboard_rounded;
      case 'for_appointment':
        return Icons.event_available_rounded;
      case 'medical_scheduled':
        return Icons.medical_services_rounded;
      case 'fit_to_use':
        return Icons.verified_rounded;
      case 'for_release':
        return Icons.inventory_2_rounded;
      case 'rejected_sdo':
      case 'rejected_vice':
      case 'rejected_health':
      case 'rejected_chancellor':
        return Icons.cancel_rounded;
      case 'cancelled':
        return Icons.block_rounded;
      case 'completed':
      case 'ride_completed':
        return Icons.done_all_rounded;
      default:
        return Icons.info_rounded;
    }
  }

  String _getNextAction() {
    switch (application.status) {
      case 'pending_sdo':
        return 'Waiting for SDO review';
      case 'for_ranking':
        return 'Being ranked by Vice Chancellor';
      case 'for_appointment':
        return 'Book your medical appointment';
      case 'medical_scheduled':
        return 'Attend your scheduled checkup';
      case 'fit_to_use':
        return 'Awaiting Chancellor approval';
      case 'for_release':
        return 'Visit GSO to collect your bike';
      case 'approved':
        return 'Go to GSO — your bike is ready!';
      case 'active':
        return 'Currently in use';
      case 'overdue':
        return 'Return bike to GSO immediately';
      case 'terminated':
        return 'Return bike — report to Discipline/HRMO';
      case 'returned_terminated':
        return 'Proceed to Discipline/HRMO to resolve liability';
      case 'rejected_health':
        final reassessmentRequested =
            application.reassessmentRequested ?? false;
        final reassessmentApproved = application.reassessmentApproved;
        if (!reassessmentRequested) return 'Request medical reassessment';
        if (reassessmentApproved == null) return 'Reassessment under review';
        if (reassessmentApproved == true)
          return 'Visit clinic for reassessment';
        return 'Reassessment denied — view details';
      case 'rejected_sdo':
      case 'rejected_vice':
      case 'rejected_chancellor':
        return 'View rejection details';
      case 'cancelled':
        return 'Application cancelled';
      case 'completed':
      case 'ride_completed':
        return 'Borrowing period ended';
      default:
        return 'Check status for updates';
    }
  }

  String _getStageBadge() {
    switch (application.status) {
      case 'pending_sdo':
        return 'SDO';
      case 'for_ranking':
        return 'RANKING';
      case 'for_appointment':
      case 'medical_scheduled':
        return 'MEDICAL';
      case 'fit_to_use':
        return 'CHANCELLOR';
      case 'for_release':
      case 'approved':
        return 'GSO';
      case 'active':
        return 'ACTIVE';
      case 'overdue':
        return 'OVERDUE';
      case 'terminated':
        return 'TERMINATED';
      case 'returned_terminated':
        return 'RETURNED';
      case 'completed':
      case 'ride_completed':
        return 'DONE';
      default:
        return 'IN REVIEW';
    }
  }

  double _getProgressValue() {
    const order = [
      'pending_sdo',
      'for_ranking',
      'for_appointment',
      'medical_scheduled',
      'fit_to_use',
      'for_release',
      'approved',
      'active',
      'overdue',
      'terminated',
      'returned_terminated',
      'completed',
      'ride_completed',
    ];
    final idx = order.indexOf(application.status);
    if (idx == -1) return 0.0;
    // Cap progress at 'active' (index 7) visually for overdue/terminated
    final displayIdx = idx > 7 ? 7 : idx;
    return (displayIdx + 1) / 8;
  }

  Color _getStatusAccentColor() {
    switch (application.status) {
      case 'overdue':
        return const Color(0xFFDC2626);
      case 'terminated':
        return const Color(0xFF7F1D1D);
      case 'returned_terminated':
        return const Color(0xFF78716C);
      default:
        return application.getStatusColor();
    }
  }

  bool get _isTerminatedFamily =>
      application.status == 'terminated' ||
      application.status == 'returned_terminated' ||
      application.status == 'overdue';

  @override
  Widget build(BuildContext context) {
    final isRejected = application.isRejected;
    final statusColor = _getStatusAccentColor();
    final cardAccent = isRejected ? Colors.red : statusColor;

    return InkWell(
      onTap: () {
        if (isRejected) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  ApplicationHistoryScreen(applicationId: application.id),
            ),
          );
        } else {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  SemestralStatusScreen(applicationId: application.id),
            ),
          );
        }
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.whiteColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: cardAccent.withOpacity(0.3), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: cardAccent.withOpacity(0.08),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header strip ─────────────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: cardAccent.withOpacity(0.07),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(18),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: cardAccent.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(_getStatusIcon(), color: cardAccent, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SEMESTRAL APPLICATION',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.darkColor.withOpacity(0.4),
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          application.getStatusText(),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isRejected
                                ? Colors.red
                                : _isTerminatedFamily
                                ? cardAccent
                                : AppTheme.darkColor,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: cardAccent.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      isRejected ? 'REJECTED' : _getStageBadge(),
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: cardAccent,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Body ────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Progress bar (non-rejected, non-terminated-family)
                  if (!isRejected) ...[
                    Row(
                      children: [
                        Text(
                          'Approval progress',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppTheme.darkColor.withOpacity(0.45),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          _isTerminatedFamily
                              ? application.status
                                    .replaceAll('_', ' ')
                                    .toUpperCase()
                              : '${(_getProgressValue() * 100).round()}%',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: cardAccent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: _getProgressValue(),
                        minHeight: 5,
                        backgroundColor: statusColor.withOpacity(0.12),
                        valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Rejection reason box
                  if (isRejected &&
                      application.rejectionReason != null &&
                      application.rejectionReason!.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.red.withOpacity(0.2)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            color: Colors.red.shade600,
                            size: 15,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              application.rejectionReason!,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.darkColor.withOpacity(0.75),
                                height: 1.4,
                              ),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ]
                  // Terminated/overdue alert box
                  else if (_isTerminatedFamily) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cardAccent.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: cardAccent.withOpacity(0.25)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            application.status == 'returned_terminated'
                                ? Icons.account_balance_rounded
                                : Icons.warning_amber_rounded,
                            color: cardAccent,
                            size: 15,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _getNextAction(),
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.darkColor.withOpacity(0.75),
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ] else if (!isRejected) ...[
                    // Normal next action
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: statusColor.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            color: statusColor,
                            size: 14,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _getNextAction(),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.darkColor.withOpacity(0.85),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Footer
                  Row(
                    children: [
                      Icon(
                        Icons.calendar_today_rounded,
                        size: 11,
                        color: AppTheme.darkColor.withOpacity(0.35),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _formatDate(application.createdAt),
                        style: TextStyle(
                          fontSize: 11,
                          color: AppTheme.darkColor.withOpacity(0.45),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'View details',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: cardAccent.withOpacity(0.8),
                        ),
                      ),
                      const SizedBox(width: 3),
                      Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 10,
                        color: cardAccent.withOpacity(0.6),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }
}
