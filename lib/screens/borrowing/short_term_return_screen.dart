import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../verification/quick_face_verification_screen.dart';
import '../main/main_navigation.dart';

class ShortTermReturnScreen extends StatefulWidget {
  final int sessionId;
  final String bikeNumber;
  final String userId;

  const ShortTermReturnScreen({
    Key? key,
    required this.sessionId,
    required this.bikeNumber,
    required this.userId,
  }) : super(key: key);

  @override
  State<ShortTermReturnScreen> createState() => _ShortTermReturnScreenState();
}

class _ShortTermReturnScreenState extends State<ShortTermReturnScreen> {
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
    final expected = 'RETURN_${widget.sessionId}';

    if (raw == expected || raw == widget.sessionId.toString()) {
      setState(() => _qrScanned = true);
      _scannerController?.stop();
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) setState(() => _step = 1);
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Invalid QR code.'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  Future<void> _submitReturn() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);

    try {
      final now = DateTime.now().toUtc();

      // Fetch session
      final session = await SupabaseConfig.client
          .from('borrowing_sessions')
          .select('bike_id, expected_return_time, status')
          .eq('id', widget.sessionId)
          .single();

      final bikeId = session['bike_id'] as int;
      final expectedReturn = session['expected_return_time'] != null
          ? DateTime.parse(session['expected_return_time']).toUtc()
          : null;
      final isOverdue = expectedReturn != null && now.isAfter(expectedReturn);
      final currentStatus = session['status'] as String? ?? '';
      final isTerminated = currentStatus == 'terminated' || isOverdue;

      // Update session
      await SupabaseConfig.client
          .from('borrowing_sessions')
          .update({
            'status': isTerminated ? 'returned_terminated' : 'completed',
            'end_time': now.toIso8601String(),
          })
          .eq('id', widget.sessionId);

      // Update request
      await SupabaseConfig.client
          .from('short_term_borrowing_requests')
          .update({
            'status': isTerminated ? 'returned_terminated' : 'completed',
          })
          .eq('session_id', widget.sessionId);

      // Free bike
      await SupabaseConfig.client
          .from('bikes')
          .update({'status': 'available', 'current_user_id': null})
          .eq('id', bikeId);

      if (!mounted) return;

      if (isTerminated) {
        _showReturnedTerminatedDialog();
      } else {
        _showSuccessDialog();
      }
    } catch (e) {
      debugPrint('❌ ShortTermReturn: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Return failed: $e'),
            backgroundColor: AppTheme.redColor,
          ),
        );
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_circle_rounded,
              color: Colors.green.shade600,
              size: 72,
            ),
            const SizedBox(height: 16),
            const Text(
              'Bike Returned!',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Thank you for using PedalHub responsibly.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () =>
                Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => MainNavigation()),
                  (route) => false,
                ),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.green.shade700,
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Back to Home'),
          ),
        ],
      ),
    );
  }

  void _showReturnedTerminatedDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: Colors.orange.shade700,
              size: 72,
            ),
            const SizedBox(height: 16),
            const Text(
              'Bike Returned — Late',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Your bike has been returned but a liability record has been filed '
              'due to late return. Please proceed to the Discipline Office to resolve your liability.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, height: 1.5),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () =>
                Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => MainNavigation()),
                  (route) => false,
                ),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.orange.shade700,
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('OK, I understand'),
          ),
        ],
      ),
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
          'Return Bike',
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
        return const Center(child: CircularProgressIndicator());
    }
  }

  Widget _buildQRStep() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Scan Return QR Code',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkColor,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Ask the GSO officer to present the return QR code for your session.',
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
              color: AppTheme.redColor.withOpacity(0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.face_rounded, color: AppTheme.redColor, size: 72),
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
            'Verify your identity to complete the return.',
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
              onPressed: _isSubmitting
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => QuickFaceVerificationScreen(
                          userId: widget.userId,
                          sessionId: widget.sessionId,
                          sessionType: 'short_term',
                          onVerified: () {
                            if (mounted) {
                              setState(() {
                                _step = 2;
                              });
                              _submitReturn();
                            }
                          },
                        ),
                      ),
                    ),
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.face),
              label: Text(
                _isSubmitting ? 'Processing...' : 'Start Face Verification',
                style: const TextStyle(fontWeight: FontWeight.bold),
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
