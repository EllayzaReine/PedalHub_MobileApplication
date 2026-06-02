import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../../config/semestral_config.dart';
import '../verification/quick_face_verification_screen.dart';
import 'short_term_active_ride_screen.dart';

class ShortTermClaimScreen extends StatefulWidget {
  final int requestId;
  final String userId;

  const ShortTermClaimScreen({
    Key? key,
    required this.requestId,
    required this.userId,
  }) : super(key: key);

  @override
  State<ShortTermClaimScreen> createState() => _ShortTermClaimScreenState();
}

class _ShortTermClaimScreenState extends State<ShortTermClaimScreen> {
  int _step = 0; // 0=QR, 1=Face, 2=Done
  bool _qrScanned = false;
  bool _isSubmitting = false;
  MobileScannerController? _scannerController;

  @override
  void initState() {
    super.initState();
    _scannerController = MobileScannerController();
  }

  @override
  void dispose() {
    _scannerController?.dispose();
    super.dispose();
  }

  void _onQRDetected(BarcodeCapture capture) {
    if (_qrScanned) return;
    final barcode = capture.barcodes.firstOrNull;
    if (barcode == null) return;
    final raw = barcode.rawValue ?? '';
    final expected = 'SHORT-${widget.requestId}';

    if (raw == expected ||
        raw == 'SHORTTERM-${widget.requestId}' ||
        raw == widget.requestId.toString()) {
      setState(() => _qrScanned = true);
      _scannerController?.stop();
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) setState(() => _step = 1);
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Invalid QR code. Please scan the correct QR.'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  Future<void> _activateRide() async {
    debugPrint('🚀 _activateRide() called for request ${widget.requestId}');
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);

    try {
      final now = DateTime.now().toUtc();

      debugPrint('📦 Fetching request data...');
      // Fetch request data
      final request = await SupabaseConfig.client
          .from('short_term_borrowing_requests')
          .select('*, station_id')
          .eq('id', widget.requestId)
          .single();

      // Use the bike already assigned by GSO
      final assignedBikeId = request['assigned_bike_id'] as int?;
      final assignedBikeNumber = request['assigned_bike_number'] as String?;

      if (assignedBikeId == null || assignedBikeNumber == null) {
        throw Exception('No bike assigned yet. Please wait for GSO.');
      }

      final Map<String, dynamic> bike = {
        'id': assignedBikeId,
        'bike_number': assignedBikeNumber,
      }; // Compute end time
      // End time: real mode = 5PM today, test mode = now + testCycleMinutes
      final DateTime endTime;
      if (SemestralConfig.isTestMode) {
        endTime = now.add(Duration(minutes: SemestralConfig.testCycleMinutes));
      } else {
        final today = DateTime.now().toLocal();
        endTime = DateTime(
          today.year,
          today.month,
          today.day,
          17,
          0,
          0,
        ).toUtc();
      }

      // Create session
      final session = await SupabaseConfig.client
          .from('borrowing_sessions')
          .insert({
            'user_id': widget.userId,
            'bike_id': bike['id'],
            'session_type': 'short_term',
            'status': 'active',
            'start_time': now.toIso8601String(),
            'expected_return_time': endTime.toIso8601String(),
            'destination_address':
                request['destination_name'] ?? 'Health/Fitness',
            'selected_duration_minutes':
                request['selected_duration_minutes'] ?? 60,
          })
          .select()
          .single();

      // Update request — single update with session_id and active status
      debugPrint(
        '📝 Updating request ${widget.requestId} to active with session ${session['id']}',
      );
      await SupabaseConfig.client
          .from('short_term_borrowing_requests')
          .update({'status': 'active', 'session_id': session['id']})
          .eq('id', widget.requestId);
      debugPrint('✅ Request updated to active');
      // Mark bike as in use
      await SupabaseConfig.client
          .from('bikes')
          .update({'status': 'in_use', 'current_user_id': widget.userId})
          .eq('id', bike['id']);

      if (!mounted) return;

      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => ShortTermActiveRideScreen(
            destination: request['destination_name'] ?? 'Health/Fitness',
            bikeNumber: bike['bike_number'] as String,
            sessionId: session['id'] as int,
            selectedDurationMinutes:
                (request['selected_duration_minutes'] as int?) ?? 60,
          ),
        ),
        (route) => false,
      );
    } catch (e) {
      debugPrint('❌ ShortTermClaim: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to activate ride: $e'),
            backgroundColor: AppTheme.redColor,
          ),
        );
        setState(() => _isSubmitting = false);
      }
    }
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
          'Claim Bike',
          style: TextStyle(
            color: AppTheme.darkColor,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: Column(
        children: [
          _buildStepIndicator(),
          Expanded(child: _buildStepContent()),
        ],
      ),
    );
  }

  Widget _buildStepIndicator() {
    const labels = ['Scan QR', 'Face ID', 'Done'];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: AppTheme.whiteColor,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        children: List.generate(labels.length, (i) {
          final isActive = i == _step;
          final isDone = i < _step;
          return Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: isDone
                              ? Colors.green
                              : isActive
                              ? AppTheme.redColor
                              : Colors.grey.shade200,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: isDone
                              ? const Icon(
                                  Icons.check,
                                  color: Colors.white,
                                  size: 16,
                                )
                              : Text(
                                  '${i + 1}',
                                  style: TextStyle(
                                    color: isActive
                                        ? Colors.white
                                        : Colors.grey.shade500,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        labels[i],
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: isActive
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: isActive
                              ? AppTheme.redColor
                              : Colors.grey.shade500,
                        ),
                      ),
                    ],
                  ),
                ),
                if (i < labels.length - 1)
                  Container(
                    height: 2,
                    width: 14,
                    color: i < _step ? Colors.green : Colors.grey.shade300,
                  ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _buildStepContent() {
    switch (_step) {
      case 0:
        return _buildQRStep();
      case 1:
        return _buildFaceStep();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildQRStep() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Scan QR Code',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkColor,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Ask the GSO officer to present the QR code, then scan it to claim your bike.',
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.darkColor.withOpacity(0.6),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 24),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _qrScanned ? Colors.green : AppTheme.redColor,
                  width: 3,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: _qrScanned
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.check_circle,
                            color: Colors.green.shade600,
                            size: 72,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'QR Code Verified!',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.green.shade700,
                            ),
                          ),
                        ],
                      ),
                    )
                  : MobileScanner(
                      controller: _scannerController!,
                      onDetect: _onQRDetected,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFaceStep() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.face_rounded,
              color: Colors.green.shade700,
              size: 72,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Face Verification',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkColor,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Please verify your identity to activate your ride.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.darkColor.withOpacity(0.6),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => QuickFaceVerificationScreen(
                    userId: widget.userId,
                    sessionId: widget.requestId,
                    sessionType: 'short_term',
                    onVerified: () {
                      if (mounted) {
                        setState(() {
                          _step = 2;
                        });
                        _activateRide();
                      }
                    },
                  ),
                ),
              ),
              icon: const Icon(Icons.face),
              label: const Text(
                'Start Face Verification',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.redColor,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
