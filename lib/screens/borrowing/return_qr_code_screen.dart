import 'dart:async';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../main/main_navigation.dart';

class ReturnQRCodeScreen extends StatefulWidget {
  final int sessionId;
  final String bikeNumber;
  final String destination;
  final int elapsedSeconds;
  final double distanceTraveled;
  final int selectedDurationMinutes;

  const ReturnQRCodeScreen({
    Key? key,
    required this.sessionId,
    required this.bikeNumber,
    required this.destination,
    required this.elapsedSeconds,
    required this.distanceTraveled,
    required this.selectedDurationMinutes,
  }) : super(key: key);

  @override
  State<ReturnQRCodeScreen> createState() => _ReturnQRCodeScreenState();
}

class _ReturnQRCodeScreenState extends State<ReturnQRCodeScreen> {
  Timer? _timer;
  int _remainingSeconds = 300; // 5 minutes
  String? _qrCodeData;
  bool _isReturning = false;

  @override
  void initState() {
    super.initState();
    _generateReturnQRCode();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _generateReturnQRCode() async {
    try {
      final now = DateTime.now();
      final expiresAt = now.add(Duration(minutes: 5));

      // Update session with return QR code
      await SupabaseConfig.client
          .from('borrowing_sessions')
          .update({
            'status': 'return_initiated',
            'return_qr_generated_at': now.toIso8601String(),
            'return_qr_expires_at': expiresAt.toIso8601String(),
            'ready_for_scanning': true, // ✅ ADD THIS LINE
          })
          .eq('id', widget.sessionId);

      // Generate QR code data (session ID for return)
      setState(() {
        _qrCodeData = 'RETURN_${widget.sessionId}';
      });

      print('✅ Return QR code generated for session: ${widget.sessionId}');
    } catch (e) {
      print('❌ Error generating return QR: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to generate return QR code'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  void _startTimer() {
    _timer = Timer.periodic(Duration(seconds: 1), (timer) {
      if (_remainingSeconds > 0) {
        setState(() {
          _remainingSeconds--;
        });
      } else {
        _timer?.cancel();
        _showExpiredDialog();
      }
    });
  }

  void _showExpiredDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.timer_off, color: AppTheme.redColor),
            SizedBox(width: 12),
            Text('QR Code Expired'),
          ],
        ),
        content: Text(
          'Your return QR code has expired. Please generate a new one.',
          style: TextStyle(fontSize: 14),
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context); // Close dialog
              _generateReturnQRCode(); // Regenerate QR
              setState(() {
                _remainingSeconds = 300; // Reset timer
              });
              _startTimer();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.redColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text('Generate New QR'),
          ),
        ],
      ),
    );
  }

  void _simulateReturnScan() async {
    if (_qrCodeData == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('QR code not ready. Please wait...'),
          backgroundColor: AppTheme.redColor,
        ),
      );
      return;
    }

    setState(() {
      _isReturning = true;
    });

    try {
      // Simulate scanning delay
      await Future.delayed(Duration(seconds: 2));

      // Get session data to find bike and station info
      final sessionData = await SupabaseConfig.client
          .from('borrowing_sessions')
          .select('bike_id, start_station_id, user_id')
          .eq('id', widget.sessionId)
          .single();

      final bikeId = sessionData['bike_id'] as int;
      final stationId = sessionData['start_station_id'] as int;
      final userId = sessionData['user_id'] as String;

      // Remove bike from queue if exists (prevents duplicate key error)
      try {
        await SupabaseConfig.client
            .from('bike_queue')
            .delete()
            .eq('bike_id', bikeId)
            .eq('station_id', stationId);
        print('✅ Removed bike from queue');
      } catch (e) {
        print('⚠️ No existing queue entry to remove: $e');
      }

      // Check if bike is overdue
      final maxSeconds = widget.selectedDurationMinutes * 60;
      final isOverdue = widget.elapsedSeconds > maxSeconds;
      final overdueMinutes = isOverdue
          ? (widget.elapsedSeconds - maxSeconds) ~/ 60
          : 0;

      // Update session to completed
      await SupabaseConfig.client
          .from('borrowing_sessions')
          .update({
            'status': 'completed',
            'end_time': DateTime.now().toIso8601String(),
            'actual_return_time': DateTime.now().toIso8601String(),
            'return_qr_scanned': true,
            'total_distance_km': widget.distanceTraveled,
            'is_overdue': isOverdue,
            'overdue_minutes': overdueMinutes,
            'duration_minutes': (widget.elapsedSeconds / 60).round(),
            'ready_for_scanning': false, // ✅ ADD THIS LINE
          })
          .eq('id', widget.sessionId);

      print('✅ Session marked as completed');

      // Update bike status back to available
      await SupabaseConfig.client
          .from('bikes')
          .update({
            'status': 'available',
            'current_user_id': null,
            'current_station_id': stationId,
          })
          .eq('id', bikeId);

      print('✅ Bike status updated to available');

      // ✅ ADD THIS: Update station counts
      await SupabaseConfig.client.rpc(
        'update_station_bike_counts',
        params: {'p_station_id': stationId, 'p_increment_in_use': false},
      );

      print('✅ Station bike counts updated');

      // ✅ Update short-term request to completed
      try {
        // Update the most recent pending/approved request for this user
        await SupabaseConfig.client
            .from('short_term_borrowing_requests')
            .update({
              'status': 'completed',
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('user_id', userId)
            .inFilter('status', ['pending', 'approved'])
            .order('created_at', ascending: false)
            .limit(1);

        print('✅ Short-term request marked as completed');
      } catch (e) {
        print('⚠️ Error updating request status: $e');
        // Don't fail the whole return process if this fails
      }

      // If overdue, create violation record
      if (isOverdue) {
        await SupabaseConfig.client.from('violations').insert({
          'user_id': userId,
          'session_id': widget.sessionId,
          'violation_type': 'late_return',
          'violation_description': 'Bike returned $overdueMinutes minutes late',
          'late_minutes': overdueMinutes,
          'status': 'pending',
        });
        print('⚠️ Violation record created for late return');
      }

      if (mounted) {
        // Show success dialog
        _showReturnSuccessDialog(isOverdue, overdueMinutes);
      }
    } catch (e) {
      print('❌ Error processing return: $e');
      setState(() {
        _isReturning = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to process return: ${e.toString()}'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  void _showReturnSuccessDialog(bool isOverdue, int overdueMinutes) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isOverdue ? Icons.warning : Icons.check_circle,
              color: isOverdue ? Colors.orange : AppTheme.greenLightColor,
              size: 80,
            ),
            SizedBox(height: 16),
            Text(
              isOverdue ? 'Bike Returned (Late)' : 'Bike Returned!',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8),
            if (isOverdue) ...[
              Text(
                'You returned the bike $overdueMinutes minutes late.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.orange.shade900,
                  fontWeight: FontWeight.w600,
                ),
              ),
              SizedBox(height: 8),
              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'A late return violation has been recorded. Please return bikes on time to avoid penalties.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ] else ...[
              Text(
                'Thank you for using BatStateU Bike Borrowing System.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14),
              ),
            ],
            SizedBox(height: 16),
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.darkColor.withOpacity(0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  _buildSummaryRow(
                    'Duration',
                    _formatDuration(widget.elapsedSeconds),
                  ),
                  Divider(height: 16),
                  _buildSummaryRow(
                    'Distance',
                    '${widget.distanceTraveled.toStringAsFixed(2)} km',
                  ),
                  Divider(height: 16),
                  _buildSummaryRow('Bike', widget.bikeNumber),
                ],
              ),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context); // Close dialog
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (context) => MainNavigation()),
                (route) => false,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: isOverdue
                  ? Colors.orange
                  : AppTheme.greenLightColor,
              minimumSize: Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text('Back to Home'),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: AppTheme.darkColor.withOpacity(0.6),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: AppTheme.darkColor,
          ),
        ),
      ],
    );
  }

  String _formatDuration(int seconds) {
    int hours = seconds ~/ 3600;
    int minutes = (seconds % 3600) ~/ 60;
    int secs = seconds % 60;
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  String _formatTime(int seconds) {
    int minutes = seconds ~/ 60;
    int remainingSeconds = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${remainingSeconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final isExpiringSoon = _remainingSeconds <= 60;

    return WillPopScope(
      onWillPop: () async {
        // Warn user before going back
        final shouldPop = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text('Cancel Return?'),
            content: Text(
              'Are you sure you want to cancel the return process? You will need to start over.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text('No', style: TextStyle(color: Colors.grey)),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(
                  'Yes, Cancel',
                  style: TextStyle(
                    color: AppTheme.redColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
        return shouldPop ?? false;
      },
      child: Scaffold(
        backgroundColor: AppTheme.whiteColor,
        appBar: AppBar(
          backgroundColor: AppTheme.whiteColor,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back, color: AppTheme.darkColor),
            onPressed: _isReturning ? null : () => Navigator.pop(context),
          ),
          title: Text(
            'Return Bike',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkColor,
            ),
          ),
        ),
        body: SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: Column(
            children: [
              // Timer
              Container(
                padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                decoration: BoxDecoration(
                  color: isExpiringSoon
                      ? AppTheme.redColor.withOpacity(0.1)
                      : AppTheme.greenLightColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(
                    color: isExpiringSoon
                        ? AppTheme.redColor
                        : AppTheme.greenLightColor,
                    width: 2,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.timer,
                      color: isExpiringSoon
                          ? AppTheme.redColor
                          : AppTheme.greenLightColor,
                    ),
                    SizedBox(width: 8),
                    Text(
                      _formatTime(_remainingSeconds),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: isExpiringSoon
                            ? AppTheme.redColor
                            : AppTheme.greenLightColor,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 8),
              Text(
                isExpiringSoon ? 'Expiring soon!' : 'QR Code expires in',
                style: TextStyle(
                  fontSize: 12,
                  color: isExpiringSoon
                      ? AppTheme.redColor
                      : AppTheme.darkColor.withOpacity(0.6),
                  fontWeight: isExpiringSoon
                      ? FontWeight.bold
                      : FontWeight.normal,
                ),
              ),
              SizedBox(height: 32),

              // QR Code
              Container(
                padding: EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppTheme.whiteColor,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.darkColor.withOpacity(0.1),
                      blurRadius: 20,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    if (_qrCodeData != null)
                      QrImageView(
                        data: _qrCodeData!,
                        version: QrVersions.auto,
                        size: 250,
                        backgroundColor: AppTheme.whiteColor,
                        eyeStyle: QrEyeStyle(
                          eyeShape: QrEyeShape.square,
                          color: AppTheme.darkColor,
                        ),
                        dataModuleStyle: QrDataModuleStyle(
                          dataModuleShape: QrDataModuleShape.square,
                          color: AppTheme.darkColor,
                        ),
                      ),
                    SizedBox(height: 16),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.greenLightColor,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Scan to Return Bike',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.whiteColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 32),

              // Ride Summary
              Container(
                padding: EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppTheme.whiteColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppTheme.darkColor.withOpacity(0.1),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ride Summary',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.darkColor,
                      ),
                    ),
                    SizedBox(height: 16),
                    _buildInfoRow(
                      icon: Icons.pedal_bike,
                      label: 'Bike Number',
                      value: widget.bikeNumber,
                    ),
                    Divider(height: 24),
                    _buildInfoRow(
                      icon: Icons.access_time,
                      label: 'Ride Duration',
                      value: _formatDuration(widget.elapsedSeconds),
                    ),
                    Divider(height: 24),
                    _buildInfoRow(
                      icon: Icons.route,
                      label: 'Distance Traveled',
                      value: '${widget.distanceTraveled.toStringAsFixed(2)} km',
                    ),
                    Divider(height: 24),
                    _buildInfoRow(
                      icon: Icons.location_on,
                      label: 'Destination',
                      value: widget.destination,
                    ),
                  ],
                ),
              ),
              SizedBox(height: 24),

              // Return Instructions
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.greenLightColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          color: AppTheme.greenLightColor,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Return Instructions',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkColor,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 12),
                    _buildInstructionStep('1', 'Go to the docking station'),
                    _buildInstructionStep(
                      '2',
                      'Scan this QR code at the scanner',
                    ),
                    _buildInstructionStep(
                      '3',
                      'Place bike in the unlocked slot (green light)',
                    ),
                    _buildInstructionStep(
                      '4',
                      'Wait for confirmation that bike is locked',
                    ),
                  ],
                ),
              ),
              SizedBox(height: 24),

              // Simulate Return Button (Dev Only)
              if (true) // Set to false in production
                ElevatedButton.icon(
                  onPressed: _isReturning ? null : _simulateReturnScan,
                  icon: _isReturning
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppTheme.whiteColor,
                          ),
                        )
                      : Icon(Icons.qr_code_scanner),
                  label: Text(
                    _isReturning
                        ? 'Processing...'
                        : 'Simulate Return Scan (Dev)',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.greenLightColor,
                    padding: EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Container(
          padding: EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppTheme.greenLightColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: AppTheme.greenLightColor, size: 20),
        ),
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

  Widget _buildInstructionStep(String number, String text) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: AppTheme.greenLightColor,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                number,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.whiteColor,
                ),
              ),
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.darkColor.withOpacity(0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
