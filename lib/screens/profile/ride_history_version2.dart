import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../../providers/auth_provider.dart';
import '../../screens/semestral/longterm_status.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import 'package:share_plus/share_plus.dart';

class RideHistoryScreen extends StatefulWidget {
  const RideHistoryScreen({Key? key}) : super(key: key);

  @override
  State<RideHistoryScreen> createState() => _RideHistoryScreenState();
}

class _RideHistoryScreenState extends State<RideHistoryScreen>
    with SingleTickerProviderStateMixin {
  List<Map<String, dynamic>> _sessions = [];
  List<Map<String, dynamic>> _applications = [];
  bool _isLoading = true;
  String? _errorMessage;
  String _filterStatus = 'all'; // all, completed, active
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _openPDF(String url, String title) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Center(
        child: Container(
          padding: EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppTheme.whiteColor,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: AppTheme.redColor),
              SizedBox(height: 16),
              Text(
                'Loading $title...',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.darkColor,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    try {
      final response = await http.get(Uri.parse(url));
      final dir = await getTemporaryDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final file = File(
        '${dir.path}/${title.replaceAll(' ', '_')}_$timestamp.pdf',
      );
      await file.writeAsBytes(response.bodyBytes);
      if (mounted && Navigator.canPop(context)) Navigator.pop(context);
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => _PDFViewerScreen(pdfPath: file.path, title: title),
        ),
      );
    } catch (e) {
      if (mounted && Navigator.canPop(context)) Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to load $title'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final userId = authProvider.currentUser?.id;

      if (userId == null) {
        throw Exception('User not logged in');
      }

      // Fetch sessions with bike information
      final sessionsResponse = await SupabaseConfig.client
          .from('borrowing_sessions')
          .select('''
            *,
            bikes(bike_number)
          ''')
          .eq('user_id', userId)
          .order('start_time', ascending: false);

      // Fetch applications
      final applicationsResponse = await SupabaseConfig.client
          .from('borrowing_applications_version2')
          .select('*')
          .eq('user_id', userId)
          .order('created_at', ascending: false);

      setState(() {
        _sessions = List<Map<String, dynamic>>.from(sessionsResponse);
        _applications = List<Map<String, dynamic>>.from(applicationsResponse);
        _isLoading = false;
      });
    } catch (e) {
      print('Error loading data: $e');
      setState(() {
        _errorMessage = 'Failed to load history';
        _isLoading = false;
      });
    }
  }

  List<Map<String, dynamic>> get filteredSessions {
    if (_filterStatus == 'all') {
      return _sessions;
    } else if (_filterStatus == 'completed') {
      return _sessions.where((s) => s['status'] == 'completed').toList();
    } else if (_filterStatus == 'active') {
      return _sessions
          .where((s) => s['status'] == 'active' || s['status'] == 'parked')
          .toList();
    }
    return _sessions;
  }

  List<Map<String, dynamic>> get filteredApplications {
    if (_filterStatus == 'all') {
      return _applications;
    } else if (_filterStatus == 'completed') {
      return _applications.where((a) => a['status'] == 'completed').toList();
    } else if (_filterStatus == 'active') {
      return _applications
          .where(
            (a) =>
                a['status'] != 'completed' &&
                a['status'] != 'cancelled' &&
                !_isRejectedStatus(a['status']),
          )
          .toList();
    }
    return _applications;
  }

  // NEW
  bool _isRejectedStatus(String status) {
    return status == 'hrmo_rejected' ||
        status == 'osd_rejected' ||
        status == 'vice_rejected' ||
        status == 'health_rejected' ||
        status == 'health_reject_final' ||
        status == 'health_rejected_final' ||
        status == 'renewal_medical_rejected' ||
        status == 'renewal_hrmo_rejected' ||
        status == 'renewal_gso_rejected' ||
        status == 'renewal_health_rejected_final';
  }

  Color _getPenaltyColor(String penaltyStatus) {
    switch (penaltyStatus) {
      case 'overdue':
        return const Color(0xFFDC2626);
      case 'for_termination':
        return const Color(0xFF7F1D1D);
      case 'returned_overdue':
        return Colors.orange.shade700;
      case 'returned_terminated':
        return const Color(0xFF78716C);
      default:
        return Colors.grey;
    }
  }

  String _getPenaltyText(String penaltyStatus) {
    switch (penaltyStatus) {
      case 'overdue':
        return 'OVERDUE';
      case 'for_termination':
        return 'FOR TERMINATION';
      case 'returned_overdue':
        return 'RETURNED LATE';
      case 'returned_terminated':
        return 'RETURNED — LIABILITY';
      default:
        return penaltyStatus.toUpperCase().replaceAll('_', ' ');
    }
  }

  String _getSessionTypeLabel(String type) {
    switch (type.toLowerCase()) {
      case 'short_term':
        return 'Short-Term';
      case 'semestral':
        return 'Semestral';
      default:
        return type;
    }
  }

  // NEW
  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'active':
      case 'in_use':
        return Colors.green;
      case 'parked':
        return Colors.orange;
      case 'completed':
      case 'ride_completed':
        return Colors.blue;
      case 'cancelled':
        return AppTheme.redColor;
      case 'approved':
        return Colors.green;
      // Semestral statuses
      case 'pending_sdo':
        return Colors.orange.shade300;
      case 'for_ranking':
        return Colors.orange.shade500;
      case 'for_appointment':
        return Colors.blue.shade500;
      case 'fit_to_use':
        return Colors.lightGreen;
      case 'rejected_sdo':
      case 'rejected_vice':
      case 'rejected_health':
      case 'rejected_chancellor':
        return Colors.red;
      // Longterm statuses
      case 'pending_application':
        return Colors.orange.shade300;
      case 'hrmo_approved':
      case 'osd_approved':
        return Colors.blue.shade400;
      case 'medical_scheduled':
        return Colors.blue.shade700;
      case 'vice_pending':
        return Colors.purple.shade400;
      case 'for_release':
        return Colors.lightGreen.shade700;
      case 'for_reassessment':
        return Colors.orange.shade600;
      case 'hrmo_rejected':
      case 'osd_rejected':
      case 'vice_rejected':
      case 'health_rejected':
        return Colors.red;
      case 'overdue':
      case 'returned_overdue':
        return const Color(0xFFDC2626);
      case 'terminated':
      case 'suspended_1_semester':
        return const Color(0xFF7F1D1D);
      case 'returned_terminated':
      case 'forwarded_discipline':
      case 'forwarded_hmo':
        return const Color(0xFF78716C);
      case 'missing_bike':
      case 'lost_bike':
        return Colors.red.shade900;
      case 'retrieved':
      case 'for_maintenance':
        return Colors.orange.shade700;
      case 'available':
        return Colors.green.shade400;
      // Renewal statuses
      case 'applied_renewal':
        return Colors.purple.shade400;
      case 'renewal_pending':
        return Colors.orange.shade400;
      case 'renewal_medical_scheduled':
        return Colors.blue.shade400;
      case 'renewal_health':
        return Colors.blue.shade600;
      case 'renewal_hrmo':
        return Colors.blue.shade800;
      case 'renewal_chancellor':
        return Colors.lightGreen.shade700;
      case 'renewal_gso':
        return Colors.green.shade700;
      case 'renewal_health_rejected':
      case 'renewal_hrmo_rejected':
      case 'renewal_chancellor_rejected':
      case 'renewal_gso_rejected':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  // NEW
  IconData _getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'active':
      case 'in_use':
        return Icons.pedal_bike;
      case 'parked':
        return Icons.local_parking;
      case 'completed':
      case 'ride_completed':
        return Icons.check_circle;
      case 'cancelled':
        return Icons.cancel;
      case 'approved':
        return Icons.check_circle;
      // Semestral
      case 'pending_sdo':
        return Icons.schedule;
      case 'for_ranking':
        return Icons.assessment;
      case 'for_appointment':
        return Icons.event_available;
      case 'fit_to_use':
        return Icons.verified;
      case 'rejected_sdo':
      case 'rejected_vice':
      case 'rejected_health':
      case 'rejected_chancellor':
        return Icons.cancel;
      // Longterm
      case 'pending_application':
        return Icons.hourglass_empty;
      case 'hrmo_approved':
      case 'osd_approved':
        return Icons.event_available;
      case 'medical_scheduled':
        return Icons.medical_services;
      case 'vice_pending':
        return Icons.how_to_vote;
      case 'for_release':
        return Icons.inventory;
      case 'for_reassessment':
        return Icons.refresh;
      case 'hrmo_rejected':
      case 'osd_rejected':
      case 'vice_rejected':
      case 'health_rejected':
        return Icons.cancel;
      case 'overdue':
      case 'returned_overdue':
        return Icons.warning_amber_rounded;
      case 'terminated':
      case 'suspended_1_semester':
        return Icons.block_rounded;
      case 'returned_terminated':
        return Icons.check_circle_outline_rounded;
      case 'forwarded_discipline':
      case 'forwarded_hmo':
        return Icons.account_balance_rounded;
      case 'missing_bike':
      case 'lost_bike':
        return Icons.search_off_rounded;
      case 'retrieved':
        return Icons.task_alt_rounded;
      case 'for_maintenance':
        return Icons.build_rounded;
      case 'available':
        return Icons.check_circle_outline;
      // Renewal
      case 'applied_renewal':
        return Icons.autorenew;
      case 'renewal_pending':
        return Icons.schedule;
      case 'renewal_medical_scheduled':
        return Icons.calendar_month;
      case 'renewal_health':
        return Icons.medical_services;
      case 'renewal_hrmo':
        return Icons.verified_user;
      case 'renewal_chancellor':
        return Icons.how_to_reg;
      case 'renewal_gso':
        return Icons.check_circle;
      case 'renewal_health_rejected':
      case 'renewal_hrmo_rejected':
      case 'renewal_chancellor_rejected':
      case 'renewal_gso_rejected':
        return Icons.cancel;
      default:
        return Icons.info;
    }
  }

  // NEW
  String _getApplicationStatusText(String status) {
    switch (status) {
      // Semestral
      case 'pending_sdo':
        return 'PENDING SDO';
      case 'for_ranking':
        return 'RANKING';
      case 'for_appointment':
        return 'BOOK APPOINTMENT';
      case 'fit_to_use':
        return 'MEDICAL CLEARED';
      case 'rejected_sdo':
        return 'REJECTED BY SDO';
      case 'rejected_vice':
        return 'REJECTED BY VICE';
      case 'rejected_health':
        return 'REJECTED BY HEALTH';
      case 'rejected_chancellor':
        return 'REJECTED BY CHANCELLOR';
      // Longterm
      case 'pending_application':
        return 'PENDING';
      case 'hrmo_approved':
        return 'HRMO APPROVED';
      case 'osd_approved':
        return 'OSD APPROVED';
      case 'medical_scheduled':
        return 'MEDICAL SCHEDULED';
      case 'for_reassessment':
        return 'FOR REASSESSMENT';
      case 'vice_pending':
        return 'VICE CHANCELLOR';
      case 'hrmo_rejected':
        return 'REJECTED BY HRMO';
      case 'osd_rejected':
        return 'REJECTED BY OSD';
      case 'vice_rejected':
        return 'REJECTED BY VICE';
      case 'health_rejected':
        return 'REJECTED BY HEALTH';
      case 'overdue':
        return 'OVERDUE';
      case 'returned_overdue':
        return 'RETURNED OVERDUE';
      case 'terminated':
        return 'TERMINATED';
      case 'suspended_1_semester':
        return 'SUSPENDED';
      case 'returned_terminated':
        return 'RETURNED — LIABILITY';
      case 'forwarded_discipline':
        return 'FORWARDED TO DISCIPLINE';
      case 'forwarded_hmo':
        return 'FORWARDED TO HRMO';
      case 'missing_bike':
        return 'MISSING BIKE';
      case 'lost_bike':
        return 'LOST BIKE';
      case 'retrieved':
        return 'BIKE RETRIEVED';
      case 'for_maintenance':
        return 'FOR MAINTENANCE';
      case 'in_use':
        return 'IN USE';
      // Shared
      case 'for_release':
        return 'READY FOR RELEASE';
      case 'approved':
        return 'APPROVED';
      case 'active':
        return 'ACTIVE';
      case 'completed':
        return 'COMPLETED';
      case 'ride_completed':
        return 'RIDE COMPLETED';
      case 'cancelled':
        return 'CANCELLED';
      case 'available':
        return 'AVAILABLE';
      // Renewal
      case 'applied_renewal':
        return 'RENEWAL APPLIED';
      case 'renewal_pending':
        return 'RENEWAL PENDING';
      case 'renewal_medical_scheduled':
        return 'RENEWAL MEDICAL';
      case 'renewal_health':
        return 'RENEWAL HEALTH OK';
      case 'renewal_hrmo':
        return 'RENEWAL HRMO OK';
      case 'renewal_chancellor':
        return 'RENEWAL APPROVED';
      case 'renewal_gso':
        return 'RENEWAL COMPLETE';
      case 'renewal_health_rejected':
        return 'RENEWAL HEALTH REJECTED';
      case 'renewal_hrmo_rejected':
        return 'RENEWAL HRMO REJECTED';
      case 'renewal_chancellor_rejected':
        return 'RENEWAL CHANCELLOR REJECTED';
      case 'renewal_gso_rejected':
        return 'RENEWAL GSO REJECTED';
      case 'renewal_medical_rejected':
        return 'RENEWAL MEDICAL REJECTED';
      case 'renewal_pending_next_sem':
        return 'RESERVED — NEXT SEM';
      case 'renewal_applied':
        return 'RENEWAL APPLIED';
      case 'renewal_medical_approved':
        return 'RENEWAL MEDICAL OK';
      case 'renewal_medical_reassessment':
        return 'RENEWAL REASSESSMENT';
      case 'renewal_medical_reassessment_approved':
        return 'RENEWAL REASSESSMENT OK';
      case 'renewal_bike_checked':
        return 'RENEWAL BIKE CHECKED';
      case 'renewal_bike_damage_reported':
        return 'RENEWAL BIKE DAMAGED';
      case 'health_reject_final':
      case 'health_rejected_final':
        return 'HEALTH — FINAL REJECTION';
      case 'renewal_health_rejected_final':
        return 'RENEWAL HEALTH — FINAL';
      case 'waitlisted':
        return 'WAITLISTED';
      case 'allocated':
        return 'ALLOCATED';
      case 'reassessment_requested':
        return 'REASSESSMENT PENDING';
      // case 'for_reassessment':
      //   return 'FOR REASSESSMENT';
      // case 'fit_to_use':
      //   return 'MEDICAL CLEARED';
      // case 'returned_overdue':
      //   return 'RETURNED LATE';
      case 'for_termination':
        return 'FOR TERMINATION';
      default:
        return status.toUpperCase().replaceAll('_', ' ');
    }
  }

  String _formatDateTime(String? dateTimeStr) {
    if (dateTimeStr == null) return 'N/A';

    try {
      final dateTime = DateTime.parse(dateTimeStr);
      final date = '${dateTime.day}/${dateTime.month}/${dateTime.year}';
      final time =
          '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
      return '$date at $time';
    } catch (e) {
      return 'N/A';
    }
  }

  String _formatDate(String? dateTimeStr) {
    if (dateTimeStr == null) return 'N/A';

    try {
      final dateTime = DateTime.parse(dateTimeStr);
      final months = [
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
      return '${months[dateTime.month - 1]} ${dateTime.day}, ${dateTime.year}';
    } catch (e) {
      return 'N/A';
    }
  }

  String _formatDuration(DateTime? start, DateTime? end) {
    if (start == null) return 'N/A';

    final endTime = end ?? DateTime.now();
    final duration = endTime.difference(start);

    if (duration.inDays > 0) {
      return '${duration.inDays}d ${duration.inHours % 24}h';
    } else if (duration.inHours > 0) {
      return '${duration.inHours}h ${duration.inMinutes % 60}m';
    } else {
      return '${duration.inMinutes}m';
    }
  }

  Future<void> _showSessionDetails(Map<String, dynamic> session) async {
    final bikeInfo = session['bikes'] as Map<String, dynamic>?;
    final bikeNumber = bikeInfo?['bike_number'] ?? 'Unknown';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, controller) => Container(
          decoration: BoxDecoration(
            color: AppTheme.whiteColor,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: ListView(
            controller: controller,
            padding: EdgeInsets.all(24),
            children: [
              // Handle bar
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Title
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Ride Details',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.darkColor,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              SizedBox(height: 20),

              // Status and Type
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _getStatusColor(
                        session['status'],
                      ).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _getStatusColor(session['status']),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _getStatusIcon(session['status']),
                          size: 16,
                          color: _getStatusColor(session['status']),
                        ),
                        SizedBox(width: 6),
                        Text(
                          session['status'].toString().toUpperCase(),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: _getStatusColor(session['status']),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 8),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.greenLightColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _getSessionTypeLabel(session['session_type']),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.greenLightColor,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 20),

              // Bike Information
              _buildDetailSection(
                title: 'Bike Information',
                children: [
                  _buildDetailRow(
                    icon: Icons.pedal_bike,
                    label: 'Bike Number',
                    value: bikeNumber,
                  ),
                ],
              ),
              SizedBox(height: 20),

              // Time Information
              _buildDetailSection(
                title: 'Time Information',
                children: [
                  _buildDetailRow(
                    icon: Icons.play_circle,
                    label: 'Start Time',
                    value: _formatDateTime(session['start_time']),
                  ),
                  SizedBox(height: 12),
                  _buildDetailRow(
                    icon: Icons.stop_circle,
                    label: 'End Time',
                    value: session['end_time'] != null
                        ? _formatDateTime(session['end_time'])
                        : 'Ongoing',
                  ),
                  SizedBox(height: 12),
                  _buildDetailRow(
                    icon: Icons.timer,
                    label: 'Duration',
                    value: _formatDuration(
                      session['start_time'] != null
                          ? DateTime.parse(session['start_time'])
                          : null,
                      session['end_time'] != null
                          ? DateTime.parse(session['end_time'])
                          : null,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 20),

              // Distance
              if (session['total_distance_km'] != null &&
                  session['total_distance_km'] > 0)
                _buildDetailSection(
                  title: 'Distance',
                  children: [
                    _buildDetailRow(
                      icon: Icons.route,
                      label: 'Total Distance',
                      value:
                          '${session['total_distance_km'].toStringAsFixed(2)} km',
                    ),
                  ],
                ),

              // Destination (for short-term)
              if (session['destination_address'] != null &&
                  session['destination_address'].toString().isNotEmpty) ...[
                SizedBox(height: 20),
                _buildDetailSection(
                  title: 'Destination',
                  children: [
                    _buildDetailRow(
                      icon: Icons.location_on,
                      label: 'Address',
                      value: session['destination_address'],
                    ),
                  ],
                ),
              ],

              // Parking Information
              if (session['is_currently_parked'] == true) ...[
                SizedBox(height: 20),
                _buildDetailSection(
                  title: 'Parking Information',
                  children: [
                    _buildDetailRow(
                      icon: Icons.local_parking,
                      label: 'Currently Parked',
                      value: 'Yes',
                    ),
                    if (session['park_count'] != null &&
                        session['park_count'] > 0) ...[
                      SizedBox(height: 12),
                      _buildDetailRow(
                        icon: Icons.confirmation_number,
                        label: 'Park Count',
                        value: session['park_count'].toString(),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailSection({
    required String title,
    required List<Widget> children,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: AppTheme.darkColor,
          ),
        ),
        SizedBox(height: 12),
        Container(
          padding: EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.whiteColor,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(children: children),
        ),
      ],
    );
  }

  Widget _buildDetailRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Icon(icon, color: AppTheme.greenLightColor, size: 20),
        SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.darkColor.withOpacity(0.6),
                ),
              ),
              SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.darkColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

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
          'History',
          style: TextStyle(
            color: AppTheme.darkColor,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: AppTheme.darkColor),
            onPressed: _loadData,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppTheme.redColor,
          unselectedLabelColor: AppTheme.darkColor.withOpacity(0.5),
          indicatorColor: AppTheme.redColor,
          tabs: [
            Tab(text: 'Rides'),
            Tab(text: 'Applications'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [_buildRidesTab(), _buildApplicationsTab()],
      ),
    );
  }

  // RIDES TAB - Continue in next artifact
  Widget _buildRidesTab() {
    return Column(
      children: [
        // Filter chips
        Container(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          color: AppTheme.whiteColor,
          child: Row(
            children: [
              _buildFilterChip('All', 'all'),
              SizedBox(width: 8),
              _buildFilterChip('Active', 'active'),
              SizedBox(width: 8),
              _buildFilterChip('Completed', 'completed'),
            ],
          ),
        ),

        // Content
        Expanded(
          child: _isLoading
              ? Center(
                  child: CircularProgressIndicator(color: AppTheme.redColor),
                )
              : _errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 64,
                        color: AppTheme.redColor,
                      ),
                      SizedBox(height: 16),
                      Text(
                        _errorMessage!,
                        style: TextStyle(
                          fontSize: 16,
                          color: AppTheme.darkColor.withOpacity(0.7),
                        ),
                      ),
                      SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: _loadData,
                        child: Text('Retry'),
                      ),
                    ],
                  ),
                )
              : filteredSessions.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.history,
                        size: 80,
                        color: AppTheme.darkColor.withOpacity(0.3),
                      ),
                      SizedBox(height: 16),
                      Text(
                        _filterStatus == 'all'
                            ? 'No rides yet'
                            : 'No ${_filterStatus} rides',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.darkColor.withOpacity(0.6),
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Your ride history will appear here',
                        style: TextStyle(
                          fontSize: 14,
                          color: AppTheme.darkColor.withOpacity(0.5),
                        ),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  color: AppTheme.redColor,
                  onRefresh: _loadData,
                  child: ListView.builder(
                    padding: EdgeInsets.all(16),
                    itemCount: filteredSessions.length,
                    itemBuilder: (context, index) {
                      final session = filteredSessions[index];
                      return _buildSessionCard(session);
                    },
                  ),
                ),
        ),
      ],
    );
  }

  // Add these methods to _RideHistoryScreenState class

  // APPLICATIONS TAB
  Widget _buildApplicationsTab() {
    return Column(
      children: [
        // Filter chips
        Container(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          color: AppTheme.whiteColor,
          child: Row(
            children: [
              _buildFilterChip('All', 'all'),
              SizedBox(width: 8),
              _buildFilterChip('Active', 'active'),
              SizedBox(width: 8),
              _buildFilterChip('Completed', 'completed'),
            ],
          ),
        ),

        // Content
        Expanded(
          child: _isLoading
              ? Center(
                  child: CircularProgressIndicator(color: AppTheme.redColor),
                )
              : _errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 64,
                        color: AppTheme.redColor,
                      ),
                      SizedBox(height: 16),
                      Text(
                        _errorMessage!,
                        style: TextStyle(
                          fontSize: 16,
                          color: AppTheme.darkColor.withOpacity(0.7),
                        ),
                      ),
                      SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: _loadData,
                        child: Text('Retry'),
                      ),
                    ],
                  ),
                )
              : filteredApplications.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.description,
                        size: 80,
                        color: AppTheme.darkColor.withOpacity(0.3),
                      ),
                      SizedBox(height: 16),
                      Text(
                        _filterStatus == 'all'
                            ? 'No applications yet'
                            : 'No ${_filterStatus} applications',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.darkColor.withOpacity(0.6),
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Your application history will appear here',
                        style: TextStyle(
                          fontSize: 14,
                          color: AppTheme.darkColor.withOpacity(0.5),
                        ),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  color: AppTheme.redColor,
                  onRefresh: _loadData,
                  child: ListView.builder(
                    padding: EdgeInsets.all(16),
                    itemCount: filteredApplications.length,
                    itemBuilder: (context, index) {
                      final application = filteredApplications[index];
                      return _buildApplicationCard(application);
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String label, String value) {
    final isSelected = _filterStatus == value;
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        setState(() {
          _filterStatus = value;
        });
      },
      selectedColor: AppTheme.redColor,
      backgroundColor: AppTheme.whiteColor,
      labelStyle: TextStyle(
        color: isSelected ? AppTheme.whiteColor : AppTheme.darkColor,
        fontWeight: FontWeight.w600,
      ),
      side: BorderSide(
        color: isSelected ? AppTheme.redColor : AppTheme.greenLightColor,
      ),
    );
  }

  Widget _buildSessionCard(Map<String, dynamic> session) {
    final bikeInfo = session['bikes'] as Map<String, dynamic>?;
    final bikeNumber = bikeInfo?['bike_number'] ?? 'Unknown';
    final startTime = session['start_time'] != null
        ? DateTime.parse(session['start_time'])
        : null;
    final endTime = session['end_time'] != null
        ? DateTime.parse(session['end_time'])
        : null;

    return Card(
      margin: EdgeInsets.only(bottom: 16),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: () => _showSessionDetails(session),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header with status and type
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _getStatusColor(
                        session['status'],
                      ).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: _getStatusColor(session['status']),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _getStatusIcon(session['status']),
                          size: 14,
                          color: _getStatusColor(session['status']),
                        ),
                        SizedBox(width: 4),
                        Text(
                          session['status'].toString().toUpperCase(),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: _getStatusColor(session['status']),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 8),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.greenLightColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      _getSessionTypeLabel(session['session_type']),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.greenLightColor,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 12),

              // Bike number
              Row(
                children: [
                  Icon(Icons.pedal_bike, size: 20, color: AppTheme.redColor),
                  SizedBox(width: 8),
                  Text(
                    bikeNumber,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.darkColor,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 12),

              // Time and duration
              Row(
                children: [
                  Icon(
                    Icons.access_time,
                    size: 16,
                    color: AppTheme.darkColor.withOpacity(0.6),
                  ),
                  SizedBox(width: 6),
                  Text(
                    _formatDateTime(session['start_time']),
                    style: TextStyle(
                      fontSize: 13,
                      color: AppTheme.darkColor.withOpacity(0.7),
                    ),
                  ),
                  Spacer(),
                  Icon(
                    Icons.timer,
                    size: 16,
                    color: AppTheme.darkColor.withOpacity(0.6),
                  ),
                  SizedBox(width: 6),
                  Text(
                    _formatDuration(startTime, endTime),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.darkColor.withOpacity(0.7),
                    ),
                  ),
                ],
              ),

              // Distance if available
              if (session['total_distance_km'] != null &&
                  session['total_distance_km'] > 0) ...[
                SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.route,
                      size: 16,
                      color: AppTheme.greenLightColor,
                    ),
                    SizedBox(width: 6),
                    Text(
                      '${session['total_distance_km'].toStringAsFixed(2)} km',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.darkColor.withOpacity(0.7),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showApplicationDetails(Map<String, dynamic> application) {
    final status = application['status'] as String;
    final penaltyStatus = (application['penalty_status'] as String?) ?? '';
    final controlNumber = application['control_number'] ?? 'N/A';
    final rejectionReason = application['rejection_reason'] as String?;
    final renewalRejectionReason =
        application['renewal_hrmo_osd_rejection_reason'] as String?;
    final assignedBike = application['assigned_bike_number'] as String?;
    final createdAt = application['created_at'] as String?;
    final updatedAt = application['updated_at'] as String?;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder: (_, controller) => Container(
          decoration: BoxDecoration(
            color: AppTheme.whiteColor,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: ListView(
            controller: controller,
            padding: EdgeInsets.all(24),
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Application Details',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.darkColor,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              SizedBox(height: 16),
              // Status badge
              Container(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: _getStatusColor(status).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _getStatusColor(status)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _getStatusIcon(status),
                      size: 16,
                      color: _getStatusColor(status),
                    ),
                    SizedBox(width: 6),
                    Text(
                      _getApplicationStatusText(status),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: _getStatusColor(status),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 12),
              // Penalty badge
              if (penaltyStatus.isNotEmpty) ...[
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: _getPenaltyColor(penaltyStatus).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _getPenaltyColor(penaltyStatus)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 16,
                        color: _getPenaltyColor(penaltyStatus),
                      ),
                      SizedBox(width: 6),
                      Text(
                        'PENALTY: ${_getPenaltyText(penaltyStatus)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: _getPenaltyColor(penaltyStatus),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 12),
              ],
              _buildDetailRow(
                icon: Icons.confirmation_number,
                label: 'Control Number',
                value: controlNumber,
              ),
              SizedBox(height: 12),
              if (assignedBike != null) ...[
                _buildDetailRow(
                  icon: Icons.directions_bike,
                  label: 'Assigned Bike',
                  value: assignedBike,
                ),
                SizedBox(height: 12),
              ],
              _buildDetailRow(
                icon: Icons.calendar_today,
                label: 'Date Applied',
                value: _formatDate(createdAt),
              ),
              SizedBox(height: 12),
              _buildDetailRow(
                icon: Icons.update,
                label: 'Last Updated',
                value: _formatDate(updatedAt),
              ),
              if (rejectionReason != null && rejectionReason.isNotEmpty) ...[
                SizedBox(height: 16),
                Container(
                  padding: EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.red.withOpacity(0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            color: Colors.red.shade700,
                            size: 16,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Rejection Reason',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: Colors.red.shade700,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 8),
                      Text(
                        rejectionReason,
                        style: TextStyle(
                          fontSize: 13,
                          color: AppTheme.darkColor,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (renewalRejectionReason != null &&
                  renewalRejectionReason.isNotEmpty) ...[
                SizedBox(height: 12),
                Container(
                  padding: EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.orange.withOpacity(0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            color: Colors.orange.shade700,
                            size: 16,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Renewal Rejection Reason',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: Colors.orange.shade700,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 8),
                      Text(
                        renewalRejectionReason,
                        style: TextStyle(
                          fontSize: 13,
                          color: AppTheme.darkColor,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              SizedBox(height: 16),
              // View Application Form button
              if (application['application_pdf_url'] != null) ...[
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(context);
                      await _openPDF(
                        application['application_pdf_url'] as String,
                        'Application Form',
                      );
                    },
                    icon: Icon(Icons.picture_as_pdf_rounded, size: 18),
                    label: Text('View Application Form'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.redColor,
                      side: BorderSide(color: AppTheme.redColor, width: 1.5),
                      padding: EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                SizedBox(height: 10),
              ],
              // View Renewal Form button
              if (application['renewal_pdf_url'] != null) ...[
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(context);
                      await _openPDF(
                        application['renewal_pdf_url'] as String,
                        'Renewal Form',
                      );
                    },
                    icon: Icon(Icons.autorenew_rounded, size: 18),
                    label: Text('View Renewal Form'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.teal.shade700,
                      side: BorderSide(color: Colors.teal.shade700, width: 1.5),
                      padding: EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
              SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildApplicationCard(Map<String, dynamic> application) {
    final status = application['status'] as String;
    final controlNumber = application['control_number'] ?? 'Processing...';
    final isRejected = _isRejectedStatus(status);
    final rejectionReason = application['rejection_reason'] as String?;
    final penaltyStatus = (application['penalty_status'] as String?) ?? '';
    final hasPenalty = penaltyStatus.isNotEmpty;
    return Card(
      margin: EdgeInsets.only(bottom: 16),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: () {
          const terminalStatuses = [
            'completed',
            'suspended_1_semester',
            'permanently_terminated',
            'hrmo_rejected',
            'osd_rejected',
            'vice_rejected',
            'health_rejected',
            'health_reject_final',
            'health_rejected_final',
            'renewal_osd_rejected',
            'renewal_hrmo_rejected',
            'renewal_medical_rejected',
            'renewal_health_rejected_final',
          ];
          const terminalPenalties = [
            'suspended_1_semester',
            'permanently_terminated',
          ];
          final penaltyStatus =
              (application['penalty_status'] as String?) ?? '';
          if (terminalStatuses.contains(status) ||
              terminalPenalties.contains(penaltyStatus)) {
            _showApplicationDetails(application);
          } else {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    LongTermStatusScreen(applicationId: application['id']),
              ),
            );
          }
        },
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header with status
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _getStatusColor(status).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: _getStatusColor(status)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _getStatusIcon(status),
                          size: 14,
                          color: _getStatusColor(status),
                        ),
                        SizedBox(width: 4),
                        Text(
                          _getApplicationStatusText(status),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: _getStatusColor(status),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Spacer(),
                  Icon(
                    Icons.arrow_forward_ios,
                    size: 16,
                    color: AppTheme.darkColor.withOpacity(0.3),
                  ),
                ],
              ),
              SizedBox(height: 12),

              // Control Number
              // Penalty badge
              if (hasPenalty) ...[
                SizedBox(height: 8),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _getPenaltyColor(penaltyStatus).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: _getPenaltyColor(penaltyStatus)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 14,
                        color: _getPenaltyColor(penaltyStatus),
                      ),
                      SizedBox(width: 4),
                      Text(
                        'PENALTY: ${_getPenaltyText(penaltyStatus)}',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: _getPenaltyColor(penaltyStatus),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              SizedBox(height: 12),

              // Control Number
              Row(
                children: [
                  Icon(
                    Icons.confirmation_number,
                    size: 20,
                    color: AppTheme.redColor,
                  ),
                  SizedBox(width: 8),
                  Text(
                    controlNumber,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.darkColor,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 12),

              // Application Details
              Row(
                children: [
                  Icon(
                    Icons.calendar_today,
                    size: 14,
                    color: AppTheme.darkColor.withOpacity(0.6),
                  ),
                  SizedBox(width: 6),
                  Text(
                    'Applied: ${_formatDate(application['created_at'])}',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.darkColor.withOpacity(0.7),
                    ),
                  ),
                ],
              ),

              // Rejection Reason (if rejected)
              if (isRejected &&
                  rejectionReason != null &&
                  rejectionReason.isNotEmpty) ...[
                SizedBox(height: 12),
                Container(
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.withOpacity(0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            color: Colors.red.shade700,
                            size: 16,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Rejection Reason:',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Colors.red.shade700,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 6),
                      Text(
                        rejectionReason,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppTheme.darkColor,
                          height: 1.3,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],

              // Tap for details
              SizedBox(height: 8),
              Text(
                'Tap to view details',
                style: TextStyle(
                  fontSize: 11,
                  color: AppTheme.greenLightColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// NEW
class _PDFViewerScreen extends StatelessWidget {
  final String pdfPath;
  final String title;
  const _PDFViewerScreen({required this.pdfPath, required this.title});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          title,
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.download_rounded, color: Colors.black),
            tooltip: 'Download PDF',
            onPressed: () async {
              try {
                await Share.shareXFiles([XFile(pdfPath)], subject: title);
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Could not download PDF.'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
          ),
        ],
      ),
      body: PDFView(filePath: pdfPath),
    );
  }
}
