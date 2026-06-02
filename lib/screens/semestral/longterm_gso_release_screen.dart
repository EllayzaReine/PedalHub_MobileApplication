// lib/screens/semestral/semestral_gso_release_screen.dart

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:signature/signature.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../verification/quick_face_verification_screen.dart'; // adjust path if needed
import 'active_longterm_ride_screen.dart';

class LongtermGsoReleaseScreen extends StatefulWidget {
  final int applicationId;
  final String userId;
  final String controlNumber;

  const LongtermGsoReleaseScreen({
    Key? key,
    required this.applicationId,
    required this.userId,
    required this.controlNumber,
  }) : super(key: key);

  @override
  State<LongtermGsoReleaseScreen> createState() =>
      _LongTermGsoReleaseScreenState();
}

class _LongTermGsoReleaseScreenState extends State<LongtermGsoReleaseScreen> {
  int _step = 0; // 0=QR, 1=Signature, 2=Face (push), 3=Agreement
  bool _faceVerified = false;
  bool _agreementChecked = false;
  bool _isSubmitting = false;

  // QR
  bool _qrScanned = false;
  MobileScannerController? _scannerController;

  // Signature
  late SignatureController _signatureController;
  Uint8List? _signatureBytes;

  @override
  void initState() {
    super.initState();
    _scannerController = MobileScannerController();
    _signatureController = SignatureController(
      penStrokeWidth: 2.5,
      penColor: const Color(0xFF090C02),
      exportBackgroundColor: Colors.white,
    );
  }

  @override
  void dispose() {
    _scannerController?.dispose();
    _signatureController.dispose();
    super.dispose();
  }

  // ── QR detection ──────────────────────────────────────────────────────────

  void _onQRDetected(BarcodeCapture capture) {
    if (_qrScanned) return;
    final barcode = capture.barcodes.firstOrNull;
    if (barcode == null) return;
    final raw = barcode.rawValue ?? '';

    // Strip "NEW-" or "RENEWAL-" prefix before comparing
    final stripped = raw.replaceFirst('NEW-', '').replaceFirst('RENEWAL-', '');

    if (stripped == widget.controlNumber ||
        stripped == widget.applicationId.toString()) {
      setState(() => _qrScanned = true);
      _scannerController?.stop();
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) setState(() => _step = 1);
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Invalid QR code. Please scan the correct application QR.',
          ),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  // ── Proceed from signature → face verification ────────────────────────────

  Future<void> _proceedFromSignature() async {
    if (_signatureController.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please draw your signature before proceeding.'),
          backgroundColor: AppTheme.redColor,
        ),
      );
      return;
    }

    final bytes = await _signatureController.toPngBytes();
    setState(() => _signatureBytes = bytes);

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QuickFaceVerificationScreen(
          userId: widget.userId,
          sessionId: widget.applicationId, // use applicationId as session ref
          sessionType: 'semestral',
          // NEW
          onVerified: () {
            _faceVerified = true;
          },
        ),
      ),
    );

    // If user backed out without verifying, clear stale bytes
    // NEW
    if (mounted) {
      // NEW
      if (_faceVerified) {
        setState(() => _step = 4); // blank/loading state, hides signature bg
        await _submitGsoRelease();
      } else {
        setState(() => _signatureBytes = null);
      }
    }
  }

  Future<String?> _resolveBorrowingEndDate(String startTimeIso) async {
    final settings = await SupabaseConfig.client
        .from('system_settings')
        .select('is_test_mode, test_cycle_minutes')
        .single();

    final isTestMode = settings['is_test_mode'] == true;
    final start = DateTime.parse(startTimeIso);

    if (isTestMode) {
      final minutes = (settings['test_cycle_minutes'] as num).toInt();
      return start.add(Duration(minutes: minutes)).toIso8601String();
    }

    // Fetch user_type from application
    final app = await SupabaseConfig.client
        .from('borrowing_applications_version2')
        .select('user_type')
        .eq('id', widget.applicationId)
        .single();

    final userType = app['user_type']?.toString() ?? 'student';
    if (userType == 'personnel') {
      return start.add(const Duration(days: 180)).toIso8601String();
    }

    // Student: use active semester end_date
    final semester = await SupabaseConfig.client
        .from('semester')
        .select('end_date')
        .order('start_date', ascending: false)
        .limit(1)
        .maybeSingle();

    return semester?['end_date']?.toString();
  }

  // ── Final submission ──────────────────────────────────────────────────────

  Future<void> _submitGsoRelease() async {
    if (!_agreementChecked || _isSubmitting) return;
    setState(() => _isSubmitting = true);

    try {
      String? signatureUrl;
      print('🔍 _signatureBytes is null: ${_signatureBytes == null}');
      print('🔍 _signatureBytes length: ${_signatureBytes?.length}');

      if (_signatureBytes != null) {
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final path =
            'semestral_applications/${widget.userId}/$timestamp/gso_received_signature.png';

        await SupabaseConfig.client.storage
            .from('documents')
            .uploadBinary(
              path,
              _signatureBytes!,
              fileOptions: const FileOptions(
                contentType: 'image/png',
                upsert: true,
              ),
            );

        signatureUrl = SupabaseConfig.client.storage
            .from('documents')
            .getPublicUrl(path);
      }

      final now = DateTime.now().toIso8601String();

      print('🔍 signatureUrl to save: $signatureUrl');
      print('🔍 gso_date_signed to save: $now');

      final endDate = await _resolveBorrowingEndDate(now);

      await SupabaseConfig.client
          .from('borrowing_applications_version2')
          .update({
            'status': 'active',
            'final_applicant_signature_url': signatureUrl,
            'gso_date_signed': now,
            'borrowing_start_date': now,
            'borrowing_end_date': endDate,
          })
          .eq('id', widget.applicationId);

      // Verify it actually saved
      final verify = await SupabaseConfig.client
          .from('borrowing_applications_version2')
          .select('status, final_applicant_signature_url, gso_date_signed')
          .eq('id', widget.applicationId)
          .single();
      print('✅ DB after update: $verify');

      // Fetch bike id for session
      final app = await SupabaseConfig.client
          .from('borrowing_applications_version2')
          .select(
            'assigned_bike_id, assigned_bike_number',
          ) // ADD assigned_bike_number
          .eq('id', widget.applicationId)
          .single();

      // Create borrowing session so ActiveLongTermRideScreen can load
      final session = await SupabaseConfig.client
          .from('borrowing_sessions')
          .insert({
            'user_id': widget.userId,
            'application_id': widget.applicationId,
            'bike_id': app['assigned_bike_id'],
            'session_type': 'long_term',
            'status': 'active',
            'start_time': now,
          })
          .select('id')
          .single();

      if (mounted)
        _showSuccessDialog(
          sessionId: int.parse(session['id'].toString()),
          bikeNumber: app['assigned_bike_number']?.toString() ?? 'N/A',
        );
    } catch (e) {
      debugPrint('❌ GSO release submission error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to complete release: $e'),
            backgroundColor: AppTheme.redColor,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showSuccessDialog({
    required int sessionId,
    required String bikeNumber,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      // NEW
      builder: (_) => PopScope(
        canPop: false,
        child: Dialog(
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
                  'Bike Released!',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF090C02),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  'The bicycle has been released to the borrower. '
                  'The application status has been updated to Approved.',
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
                      Navigator.of(context).pop(); // back to status screen
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ActiveLongTermRideScreen(
                            sessionId: sessionId,
                            bikeNumber: bikeNumber,
                            applicationId: widget.applicationId,
                            userId: widget.userId,
                          ),
                        ),
                      );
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
          'GSO Release',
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
    const stepLabels = ['Scan QR', 'Agreement', 'Signature', 'Face ID'];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: AppTheme.whiteColor,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        children: List.generate(stepLabels.length, (i) {
          final isActive = i == _step;
          final isDone = (i < _step) || (i == 2 && _faceVerified);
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
      // NEW
      case 0:
        return _buildQRStep();
      case 1:
        return _buildAgreementStep();
      case 2:
        return _buildSignatureStep();
      // NEW
      default:
        return const Center(child: CircularProgressIndicator());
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
            'Scan QR Code',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkColor,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Ask the GSO officer to present the QR code for your application, then point your camera at it.',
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
                            'Proceeding to agreement...',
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

  // ── Step 1: Signature ─────────────────────────────────────────────────────

  Widget _buildSignatureStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Draw Your Signature',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkColor,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'This will serve as your "Received by" confirmation on the application form and agreement page.',
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.darkColor.withOpacity(0.6),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 24),
          Container(
            height: 220,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade300, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Signature(
                controller: _signatureController,
                backgroundColor: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => _signatureController.clear(),
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Clear'),
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.darkColor.withOpacity(0.5),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.blue.shade200),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: Colors.blue.shade700, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'You will be asked to verify your identity via face recognition in the next step.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.blue.shade800,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _proceedFromSignature,
              icon: const Icon(Icons.face),
              label: const Text(
                'Continue to Face Verification',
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

  // ── Step 3: Agreement + Confirm ───────────────────────────────────────────

  Widget _buildAgreementStep() {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                const SizedBox(height: 20),
                Text(
                  'Bicycle Borrowing Agreement',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Read the following terms carefully before completing your borrowing.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.darkColor.withOpacity(0.6),
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Text(
                    _agreementText,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.darkColor,
                      height: 1.75,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                GestureDetector(
                  onTap: () =>
                      setState(() => _agreementChecked = !_agreementChecked),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Checkbox(
                        value: _agreementChecked,
                        onChanged: (v) =>
                            setState(() => _agreementChecked = v ?? false),
                        activeColor: AppTheme.redColor,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            'I have read, understood, and agree to all the terms and conditions in this University Bicycle Borrowing Agreement.',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppTheme.darkColor,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          decoration: BoxDecoration(
            color: AppTheme.whiteColor,
            border: Border(top: BorderSide(color: Colors.grey.shade200)),
          ),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              // NEW
              onPressed: _agreementChecked
                  ? () => setState(() => _step = 2)
                  : null,
              icon: const Icon(Icons.draw),
              label: const Text(
                'Proceed to Signature',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _agreementChecked
                    ? AppTheme.redColor
                    : Colors.grey.shade400,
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

  static const String _agreementText =
      '''BATANGAS STATE UNIVERSITY — THE NATIONAL ENGINEERING UNIVERSITY
BICYCLE BORROWING AGREEMENT

By completing this release, I hereby agree to the following terms and conditions:

1. CARE AND RESPONSIBILITY
I shall use the university bicycle with utmost care and responsibility. I am fully accountable for any damage, loss, or theft of the bicycle during the entire borrowing period.

2. PROPER USE
I shall use the bicycle solely for commuting to and from the university campus. The bicycle shall not be used for any illegal activity or purpose inconsistent with university policies.

3. MAINTENANCE
I shall promptly report any mechanical issues or damage to the General Services Office (GSO) upon discovery. I shall not attempt unauthorized repairs, modifications, or alterations to the bicycle.

4. RETURN OBLIGATION
I shall return the bicycle on or before the agreed end date of the borrowing period. Failure to return on time may result in penalties and suspension or revocation of borrowing privileges.

5. COMPLIANCE WITH POLICIES
I shall comply with all university rules, regulations, and policies governing the bicycle borrowing program, including any amendments made during the borrowing period.

6. LIABILITY
I shall be personally liable for any loss, damage, or injury caused by or arising from my use of the bicycle. The university shall not be held responsible for any accidents, injuries, or losses incurred during use.

7. REVOCATION
The university reserves the right to revoke this borrowing agreement at any time upon violation of the above conditions or any other applicable university policy.

By confirming below, I acknowledge that I have received the bicycle in good condition and that I fully understand and voluntarily agree to all the terms stated above.''';
}
