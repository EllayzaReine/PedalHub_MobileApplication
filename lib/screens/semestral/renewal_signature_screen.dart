// lib/screens/semestral/renewal_signature_screen.dart
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:signature/signature.dart';
import '../../config/app_theme.dart';
import '../../services/renewal_submission_service.dart';
import 'renewal_status_screen.dart';

class RenewalSignatureScreen extends StatefulWidget {
  final Map<String, dynamic> renewalData;

  const RenewalSignatureScreen({Key? key, required this.renewalData})
    : super(key: key);

  @override
  State<RenewalSignatureScreen> createState() => _RenewalSignatureScreenState();
}

class _RenewalSignatureScreenState extends State<RenewalSignatureScreen> {
  late final SignatureController _signatureController;
  bool _isSigned = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _signatureController = SignatureController(
      penStrokeWidth: 2.5,
      penColor: Colors.black,
      exportBackgroundColor: Colors.white,
    );
    _signatureController.addListener(() {
      if (_signatureController.isNotEmpty && !_isSigned) {
        setState(() => _isSigned = true);
      }
    });
  }

  @override
  void dispose() {
    _signatureController.dispose();
    super.dispose();
  }

  // ── Submit ────────────────────────────────────────────────────────────────

  Future<void> _submit() async {
    if (!_isSigned) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Please provide your signature before submitting.',
          ),
          backgroundColor: AppTheme.redColor,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      // Export signature as PNG bytes → base64
      final Uint8List? pngBytes = await _signatureController.toPngBytes(
        height: 200,
        width: 600,
      );
      if (pngBytes == null) throw Exception('Failed to export signature.');

      final String signatureBase64 =
          'data:image/png;base64,${base64Encode(pngBytes)}';

      // Build final data map with signature
      final Map<String, dynamic> submissionData = {
        ...widget.renewalData,
        'e_signature_url': signatureBase64,
      };

      // Submit — service uploads PDFs and inserts DB row
      final int renewalId = await RenewalSubmissionService.submit(
        submissionData,
      );

      if (!mounted) return;

      // Show success dialog then navigate to renewal status
      _showSuccessDialog(renewalId);
    } catch (e) {
      debugPrint('❌ Renewal submission error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Submission failed: ${e.toString()}'),
            backgroundColor: AppTheme.redColor,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showSuccessDialog(int renewalId) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle,
                color: Colors.green,
                size: 52,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Renewal Submitted!',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Your renewal application has been submitted successfully. '
              'You can track its progress in the Renewal Status screen.',
              style: TextStyle(fontSize: 14, height: 1.5),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.orange.shade200),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.print_outlined,
                    color: Colors.orange.shade700,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Don\'t forget to submit the signed physical endorsement form to the GSO/SDO office.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.orange.shade800,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context); // close dialog
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      RenewalStatusScreen(renewalApplicationId: renewalId),
                ),
                (route) => false,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.redColor,
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'View Renewal Status',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final fullName = widget.renewalData['full_name'] as String? ?? '';
    final bikeNumber = widget.renewalData['bike_number'] as String? ?? '';

    return Scaffold(
      backgroundColor: AppTheme.whiteColor,
      appBar: AppBar(
        backgroundColor: AppTheme.whiteColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: AppTheme.darkColor),
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
        ),
        title: Text(
          'Sign & Submit',
          style: TextStyle(
            color: AppTheme.darkColor,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Info card ──────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.redColor.withOpacity(0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.redColor, width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.directions_bike,
                        color: AppTheme.redColor,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Renewal Summary',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppTheme.redColor,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _summaryRow('Applicant', fullName),
                  const Divider(height: 16),
                  _summaryRow('Bike Number', bikeNumber),
                  const Divider(height: 16),
                  _summaryRow(
                    'Renewal Duration',
                    (widget.renewalData['is_personnel'] as bool? ?? false)
                        ? 'Six (6) Months'
                        : 'One Semester (18 weeks)',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // ── Signature instructions ─────────────────────────────────
            Text(
              'Your Signature',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkColor,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Sign inside the box below using your finger or stylus.',
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.darkColor.withOpacity(0.55),
              ),
            ),
            const SizedBox(height: 12),

            // ── Signature pad ──────────────────────────────────────────
            Container(
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _isSigned
                      ? Colors.green.shade400
                      : Colors.grey.shade400,
                  width: 2,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Signature(
                  controller: _signatureController,
                  height: 200,
                  backgroundColor: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 8),

            // ── Signed / clear row ─────────────────────────────────────
            Row(
              children: [
                if (_isSigned) ...[
                  Icon(Icons.check_circle, color: Colors.green, size: 16),
                  const SizedBox(width: 4),
                  Text(
                    'Signature captured',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.green.shade700,
                    ),
                  ),
                ] else
                  Text(
                    'No signature yet',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.darkColor.withOpacity(0.45),
                    ),
                  ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () {
                    _signatureController.clear();
                    setState(() => _isSigned = false);
                  },
                  icon: Icon(
                    Icons.refresh,
                    size: 16,
                    color: AppTheme.darkColor.withOpacity(0.6),
                  ),
                  label: Text(
                    'Clear',
                    style: TextStyle(
                      color: AppTheme.darkColor.withOpacity(0.6),
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // ── Declaration ────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Text(
                'By signing above, I certify that all information provided in this renewal application is true and accurate. '
                'I agree to comply with the University Bicycle Use policies and regulations for the renewed period.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.darkColor.withOpacity(0.7),
                  height: 1.5,
                ),
                textAlign: TextAlign.justify,
              ),
            ),
            const SizedBox(height: 32),

            // ── Submit button ──────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton.icon(
                onPressed: (_isSubmitting || !_isSigned) ? null : _submit,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded),
                label: Text(
                  _isSubmitting
                      ? 'Submitting Renewal…'
                      : 'Submit Renewal Application',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _isSigned
                      ? AppTheme.redColor
                      : Colors.grey.shade400,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: _isSigned ? 3 : 0,
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _summaryRow(String label, String value) => Row(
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
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: AppTheme.darkColor,
        ),
      ),
    ],
  );
}
