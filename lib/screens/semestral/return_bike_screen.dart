// lib/screens/semestral/return_bike_screen.dart

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../verification/quick_face_verification_screen.dart';

class ReturnBikeScreen extends StatefulWidget {
  final int sessionId;
  final int applicationId;
  final String userId;
  final String bikeNumber;
  final bool isPersonnel;

  const ReturnBikeScreen({
    Key? key,
    required this.sessionId,
    required this.applicationId,
    required this.userId,
    required this.bikeNumber,
    required this.isPersonnel,
  }) : super(key: key);

  @override
  State<ReturnBikeScreen> createState() => _ReturnBikeScreenState();
}

class _ReturnBikeScreenState extends State<ReturnBikeScreen> {
  int _step = 0; // 0=QR, 1=Face (push), 2=Return Details
  bool _faceVerified = false;
  bool _isSubmitting = false;

  // QR
  bool _qrScanned = false;
  MobileScannerController? _scannerController;

  // Return details captured after face verification
  DateTime? _returnTime;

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

  // ── QR detection ──────────────────────────────────────────────────────────

  void _onQRDetected(BarcodeCapture capture) {
    if (_qrScanned) return;
    final barcode = capture.barcodes.firstOrNull;
    if (barcode == null) return;
    final raw = barcode.rawValue ?? '';
    // NEW
    final expected = 'RETURN_${widget.sessionId}';
    final expectedTermination = 'TERMINATION_RETURN_${widget.sessionId}';
    final expectedTerminationSpace = 'TERMINATION RETURN_${widget.sessionId}';

    if (raw == expected ||
        raw == expectedTermination ||
        raw == expectedTerminationSpace ||
        raw == widget.sessionId.toString() ||
        raw.contains(widget.sessionId.toString())) {
      setState(() => _qrScanned = true);
      _scannerController?.stop();
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) _proceedToFaceVerification();
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Invalid QR code. Please scan the correct return QR.',
          ),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  // ── Proceed from QR → face verification ──────────────────────────────────

  Future<void> _proceedToFaceVerification() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QuickFaceVerificationScreen(
          userId: widget.userId,
          sessionId: widget.sessionId,
          sessionType: 'semestral',
          onVerified: () {
            if (mounted) {
              setState(() {
                _faceVerified = true;
                _returnTime = DateTime.now();
                _step = 2;
              });
            }
          },
        ),
      ),
    );

    // If user backed out without verifying, reset QR so they can try again
    if (mounted && !_faceVerified) {
      setState(() {
        _qrScanned = false;
        _scannerController = MobileScannerController();
      });
    }
  }

  Future<void> _checkRenewalBeforeReturn() async {
    if (!widget.isPersonnel) {
      _submitReturn();
      return;
    }

    // Check if personnel has active renewal
    const renewalStatuses = [
      'renewal_applied',
      'renewal_hrmo_approved',
      'renewal_osd_approved',
      'renewal_medical_scheduled',
      'renewal_medical_approved',
      'renewal_medical_reassessment',
      'renewal_medical_reassessment_approved',
      'renewal_bike_checked',
      'renewal_bike_returned',
      'renewal_bike_damaged',
      'renewal_bike_damage_reported',
      'renewal_pending_next_sem',
      'forwarded_discipline',
      'forwarded_hrmo',
      'active_renewal',
    ];

    final appData = await SupabaseConfig.client
        .from('borrowing_applications_version2')
        .select('status, penalty_status')
        .eq('id', widget.applicationId)
        .single();

    final currentStatus = appData['status'] as String? ?? '';
    final hasActiveRenewal = renewalStatuses.contains(currentStatus);

    if (!hasActiveRenewal) {
      _submitReturn();
      return;
    }

    // Show warning dialog
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange.shade700),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Renewal In Progress',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ],
        ),
        content: const Text(
          'You currently have a renewal application in progress. '
          'Returning your bike now will cancel your renewal. '
          'Do you still want to proceed?',
          style: TextStyle(fontSize: 14, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Go Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.orange.shade700,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Yes, Return & Cancel Renewal'),
          ),
        ],
      ),
    );

    if (confirmed == true) _submitReturn();
  }

  // ── Final submission ──────────────────────────────────────────────────────

  Future<void> _submitReturn() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);

    try {
      final now = DateTime.now().toIso8601String();

      // Fetch both application and session status to reliably detect
      // whether this is a terminated/overdue return
      final appData = await SupabaseConfig.client
          .from('borrowing_applications_version2')
          .select('status, penalty_status')
          .eq('id', widget.applicationId)
          .single();

      final sessionStatusData = await SupabaseConfig.client
          .from('borrowing_sessions')
          .select('status, is_overdue, bike_id')
          .eq('id', widget.sessionId)
          .single();

      final currentAppStatus = appData['status'] as String? ?? '';
      final penaltyStatus = appData['penalty_status'] as String? ?? '';
      final currentSessionStatus = sessionStatusData['status'] as String? ?? '';
      final sessionIsOverdue = sessionStatusData['is_overdue'] == true;

      final isForTermination = penaltyStatus == 'for_termination';
      final isOverdue =
          !isForTermination &&
          (penaltyStatus == 'overdue' ||
              sessionIsOverdue ||
              currentSessionStatus == 'overdue');
      final newPenaltyStatus = isForTermination
          ? 'returned_terminated'
          : isOverdue
          ? 'returned_overdue'
          : null;
      final newSessionStatus = isForTermination
          ? 'returned_terminated'
          : isOverdue
          ? 'returned_overdue'
          : 'completed';

      debugPrint(
        '🔁 [Return] appStatus=$currentAppStatus  '
        'penaltyStatus=$penaltyStatus  '
        'sessionStatus=$currentSessionStatus  '
        'sessionIsOverdue=$sessionIsOverdue  '
        '→ isForTermination=$isForTermination  isOverdue=$isOverdue  '
        '→ newSessionStatus=$newSessionStatus  '
        '→ newPenaltyStatus=$newPenaltyStatus',
      );

      // Update borrowing_sessions
      await SupabaseConfig.client
          .from('borrowing_sessions')
          .update({
            'status': newSessionStatus,
            'end_time': now,
            'actual_return_time': now,
            'return_qr_verified': true,
          })
          .eq('id', widget.sessionId);

      // Mark bike as available
      final bikeId = sessionStatusData['bike_id'];
      await SupabaseConfig.client
          .from('bikes')
          .update({'status': 'available', 'current_user_id': null})
          .eq('id', bikeId);

      // Update borrowing_applications
      const renewalStatuses = [
        'renewal_applied',
        'renewal_hrmo_approved',
        'renewal_osd_approved',
        'renewal_medical_scheduled',
        'renewal_medical_approved',
        'renewal_medical_reassessment',
        'renewal_medical_reassessment_approved',
        'renewal_bike_checked',
        'renewal_bike_returned',
        'renewal_bike_damaged',
        'renewal_bike_damage_reported',
        'renewal_pending_next_sem',
        'forwarded_discipline',
        'forwarded_hrmo',
        'active_renewal',
      ];
      final hasActiveRenewal = renewalStatuses.contains(currentAppStatus);
      if (isForTermination) {
        await SupabaseConfig.client
            .from('borrowing_applications_version2')
            .update({
              'penalty_status': 'returned_terminated',
              if (!hasActiveRenewal) 'status': 'completed',
            })
            .eq('id', widget.applicationId);
      } else if (isOverdue) {
        await SupabaseConfig.client
            .from('borrowing_applications_version2')
            .update({
              'penalty_status': 'returned_overdue',
              if (!hasActiveRenewal) 'status': 'completed',
            })
            .eq('id', widget.applicationId);
      } else if (!hasActiveRenewal) {
        await SupabaseConfig.client
            .from('borrowing_applications_version2')
            .update({'status': 'completed'})
            .eq('id', widget.applicationId);
      } else if (widget.isPersonnel) {
        await SupabaseConfig.client
            .from('borrowing_applications_version2')
            .update({'status': 'renewal_cancelled'})
            .eq('id', widget.applicationId);
      } else if (hasActiveRenewal) {
        await SupabaseConfig.client
            .from('borrowing_applications_version2')
            .update({'penalty_status': 'bike_returned'})
            .eq('id', widget.applicationId);
      }
      if (isForTermination) {
        await SupabaseConfig.client
            .from('liabilities')
            .update({'status': newPenaltyStatus, 'resolved_at': now})
            .eq('application_id', widget.applicationId)
            .eq('status', 'pending');
        print('✅ [Return] liability updated to $newPenaltyStatus');
      }

      if (mounted)
        _showSuccessDialog(isTerminated: isForTermination || isOverdue);
    } catch (e) {
      debugPrint('❌ Return submission error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to complete return: $e'),
            backgroundColor: AppTheme.redColor,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showSuccessDialog({bool isTerminated = false}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog(
        backgroundColor: const Color(0xFFDDE2C6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: Color(0xFFBBC5AA), width: 2),
        ),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle,
                  size: 60,
                  color: Colors.green,
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Bike Returned!',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF090C02),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                isTerminated
                    ? 'Your bicycle has been returned. A liability record has been filed. '
                          'Please wait for the Discipline Office to process your case.'
                    : 'Your bicycle has been successfully returned. Thank you for using the University Bicycle Program.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: const Color(0xFF090C02).withOpacity(0.7),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pop(); // dismiss dialog
                    Navigator.popUntil(context, (route) => route.isFirst);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFA72608),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Done',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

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

  // ── Step indicator ────────────────────────────────────────────────────────

  Widget _buildStepIndicator() {
    const stepLabels = ['Scan QR', 'Face ID', 'Return Details'];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: AppTheme.whiteColor,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        children: List.generate(stepLabels.length, (i) {
          final isActive = i == _step;
          final isDone =
              (i == 0 && (_qrScanned || _step > 0)) ||
              (i == 1 && _faceVerified) ||
              (i < _step);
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
                        stepLabels[i],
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
                if (i < stepLabels.length - 1)
                  Container(
                    height: 2,
                    width: 14,
                    color: isDone ? Colors.green : Colors.grey.shade300,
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
      case 2:
        return _buildReturnDetailsStep();
      default:
        return const SizedBox.shrink();
    }
  }

  // ── Step 0: QR Scanner ────────────────────────────────────────────────────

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
            'Ask the GSO officer to present the return QR code, then point your camera at it.',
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
                boxShadow: [
                  BoxShadow(
                    color: (_qrScanned ? Colors.green : AppTheme.redColor)
                        .withOpacity(0.15),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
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
                          const SizedBox(height: 8),
                          Text(
                            'Proceeding to face verification...',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.green.shade600,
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

  // ── Step 2: Return Details ─────────────────────────────────────────────────

  Widget _buildReturnDetailsStep() {
    final now = _returnTime ?? DateTime.now();
    final formattedDate =
        '${now.day.toString().padLeft(2, '0')}/'
        '${now.month.toString().padLeft(2, '0')}/'
        '${now.year}';
    final formattedTime =
        '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}';

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Identity verified banner
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.green.shade300),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.verified_user,
                        color: Colors.green.shade700,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Identity verified successfully',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.green.shade800,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                Text(
                  'Return Details',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Please confirm the details below before completing your return.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.darkColor.withOpacity(0.6),
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 20),

                // Details card
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    children: [
                      _buildDetailRow(
                        icon: Icons.directions_bike,
                        label: 'Bike Number',
                        value: widget.bikeNumber,
                      ),
                      const Divider(height: 24),
                      _buildDetailRow(
                        icon: Icons.calendar_today,
                        label: 'Return Date',
                        value: formattedDate,
                      ),
                      const Divider(height: 24),
                      _buildDetailRow(
                        icon: Icons.access_time,
                        label: 'Return Time',
                        value: formattedTime,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // Confirm button
        Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          decoration: BoxDecoration(
            color: AppTheme.whiteColor,
            border: Border(top: BorderSide(color: Colors.grey.shade200)),
          ),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isSubmitting ? null : _checkRenewalBeforeReturn,
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.assignment_return),
              label: Text(
                _isSubmitting ? 'Processing...' : 'Confirm Return',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green.shade700,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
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
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppTheme.redColor.withOpacity(0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: AppTheme.redColor, size: 20),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.darkColor.withOpacity(0.5),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
