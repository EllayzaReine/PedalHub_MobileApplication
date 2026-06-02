import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../../providers/auth_provider.dart';
import 'short_term_claim_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ShortTermReviewScreen extends StatefulWidget {
  final int requestId;

  const ShortTermReviewScreen({Key? key, required this.requestId})
    : super(key: key);

  @override
  State<ShortTermReviewScreen> createState() => _ShortTermReviewScreenState();
}

class _ShortTermReviewScreenState extends State<ShortTermReviewScreen> {
  bool _isLoading = true;
  Map<String, dynamic>? _requestData;
  RealtimeChannel? _requestChannel;
  bool _approvalPopupShown = false;
  bool _isClaiming = false;
  @override
  void initState() {
    super.initState();
    _loadRequestData();
    _subscribeToStatusChanges();
  }

  @override
  void dispose() {
    _requestChannel?.unsubscribe();
    super.dispose();
  }

  void _subscribeToStatusChanges() {
    _requestChannel = SupabaseConfig.client
        .channel('shortterm_request_${widget.requestId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'short_term_borrowing_requests',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: widget.requestId,
          ),
          callback: (payload) async {
            final newStatus = payload.newRecord['status'] as String?;
            if (mounted) await _loadRequestData();
            if (newStatus == 'approved' && !_approvalPopupShown && mounted) {
              _approvalPopupShown = true;
              _showApprovedPopup();
            }
          },
        )
        .subscribe();
  }

  void _showApprovedPopup() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                color: Colors.green,
                size: 60,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Request Approved!',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'GSO has approved your request. You can now claim your bike.',
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade700,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(context);
              _continueToFaceVerification();
            },
            icon: const Icon(Icons.directions_bike_rounded),
            label: const Text(
              'Start Ride',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFA72608),
              minimumSize: const Size(double.infinity, 50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _loadRequestData() async {
    setState(() => _isLoading = true);

    try {
      final response = await SupabaseConfig.client
          .from('short_term_borrowing_requests')
          .select('*')
          .eq('id', widget.requestId)
          .single();

      setState(() {
        _requestData = response;
        _isLoading = false;
      });
    } catch (e) {
      print('Error loading request: $e');
      setState(() => _isLoading = false);
    }
  }

  void _continueToFaceVerification() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ShortTermClaimScreen(
          requestId: widget.requestId,
          userId: authProvider.currentUser!.id,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppTheme.whiteColor,
        appBar: AppBar(
          backgroundColor: AppTheme.whiteColor,
          elevation: 0,
          automaticallyImplyLeading: false,
          title: Text(
            'Borrowing Request',
            style: TextStyle(
              fontSize: 20,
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

    if (_requestData == null) {
      return Scaffold(
        backgroundColor: AppTheme.whiteColor,
        appBar: AppBar(
          backgroundColor: AppTheme.whiteColor,
          elevation: 0,
          title: Text('Borrowing Request'),
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 80, color: AppTheme.redColor),
              SizedBox(height: 16),
              Text('Request not found'),
            ],
          ),
        ),
      );
    }

    final status = _requestData!['status'] as String;
    final isApproved = status == 'approved';
    final isPending = status == 'pending';
    final isRejected = status == 'rejected';

    return Scaffold(
      backgroundColor: AppTheme.whiteColor,
      appBar: AppBar(
        backgroundColor: AppTheme.whiteColor,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Text(
          'Borrowing Request',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppTheme.darkColor,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: AppTheme.darkColor),
            onPressed: _isLoading ? null : _loadRequestData,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(20),
        child: Column(
          children: [
            // Status Card
            Container(
              padding: EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    isApproved
                        ? AppTheme.greenLightColor
                        : (isPending ? Colors.orange : AppTheme.redColor),
                    (isApproved
                            ? AppTheme.greenLightColor
                            : (isPending ? Colors.orange : AppTheme.redColor))
                        .withOpacity(0.8),
                  ],
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color:
                        (isApproved
                                ? AppTheme.greenLightColor
                                : (isPending
                                      ? Colors.orange
                                      : AppTheme.redColor))
                            .withOpacity(0.3),
                    blurRadius: 15,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Icon(
                    isApproved
                        ? Icons.check_circle
                        : (isPending ? Icons.pending : Icons.cancel),
                    size: 80,
                    color: AppTheme.whiteColor,
                  ),
                  SizedBox(height: 16),
                  Text(
                    isApproved
                        ? 'Request Approved!'
                        : (isPending ? 'Under Review' : 'Request Rejected'),
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.whiteColor,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    isApproved
                        ? 'You can now proceed with face verification'
                        : (isPending
                              ? 'Your request is being reviewed by GSO'
                              : 'Your request has been rejected'),
                    style: TextStyle(
                      fontSize: 14,
                      color: AppTheme.whiteColor.withOpacity(0.9),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            SizedBox(height: 24),

            // Request Details
            Container(
              padding: EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.whiteColor,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Request Details',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.darkColor,
                    ),
                  ),
                  SizedBox(height: 16),
                  _buildDetailRow(
                    'Destination',
                    _requestData!['destination_name'],
                    Icons.location_on,
                  ),
                  _buildDetailRow(
                    'Address',
                    _requestData!['destination_address'],
                    Icons.place,
                  ),

                  _buildDetailRow(
                    'Purpose',
                    'Health and Fitness Activity',
                    Icons.fitness_center,
                  ),

                  _buildDetailRow(
                    'Duration',
                    'Within the day (until 5PM)',
                    Icons.access_time,
                  ),
                  _buildDetailRow(
                    'Description',
                    _requestData!['borrowing_description'],
                    Icons.description,
                  ),
                  _buildDetailRow(
                    'Submitted',
                    _formatDate(_requestData!['created_at']),
                    Icons.calendar_today,
                  ),
                  if (isRejected && _requestData!['rejection_reason'] != null)
                    Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Container(
                        padding: EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.redColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info,
                              color: AppTheme.redColor,
                              size: 20,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Rejection Reason',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.redColor,
                                      fontSize: 14,
                                    ),
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    _requestData!['rejection_reason'],
                                    style: TextStyle(fontSize: 13),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),

            if (isPending) ...[
              SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.orange.shade300, width: 1.5),
                ),
                child: Column(
                  children: [
                    CircularProgressIndicator(
                      color: Colors.orange.shade700,
                      strokeWidth: 3,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Waiting for GSO to generate your QR',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Colors.orange.shade800,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Once GSO shows your QR code, tap "Scan GSO QR to Claim Bike" below to proceed.',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.orange.shade700,
                        height: 1.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: (isPending || isApproved)
          ? Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.whiteColor,
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.darkColor.withOpacity(0.1),
                    blurRadius: 10,
                    offset: Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Scan QR button — always visible for pending/approved
                    ElevatedButton.icon(
                      onPressed: _isClaiming
                          ? null
                          : _continueToFaceVerification,
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text(
                        'Scan GSO QR to Claim Bike',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFA72608),
                        minimumSize: const Size(double.infinity, 52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildDetailRow(String label, String value, IconData icon) {
    return Padding(
      padding: EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppTheme.redColor),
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
      ),
    );
  }

  String _formatDate(String dateStr) {
    final date = DateTime.parse(dateStr);
    return '${date.day}/${date.month}/${date.year} ${date.hour}:${date.minute.toString().padLeft(2, '0')}';
  }
}
