// lib/screens/semestral/renewal_status_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../main/main_navigation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/http.dart' as http;
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'medical_appointment_booking_screen.dart';
import '../../services/renewal_pdf_generator.dart'; // ← add this
import '../../services/hrmo_certification_pdf_generator.dart'; // adjust path
import 'renewal_gso_release_screen.dart';
import '../../services/guidance_certification_pdf_generator.dart'; // adjust path

class RenewalStatusScreen extends StatefulWidget {
  final int renewalApplicationId;

  const RenewalStatusScreen({Key? key, required this.renewalApplicationId})
    : super(key: key);

  @override
  State<RenewalStatusScreen> createState() => _RenewalStatusScreenState();
}

class _RenewalStatusScreenState extends State<RenewalStatusScreen> {
  Map<String, dynamic>? _renewal;
  bool _isLoading = true;
  bool _initialLoad = true; // ADD THIS

  RealtimeChannel? _subscription;

  @override
  void initState() {
    super.initState();
    _loadRenewalStatus();
    _subscribeToStatusChanges();
  }

  void _subscribeToStatusChanges() {
    _subscription = SupabaseConfig.client
        .channel('renewal_${widget.renewalApplicationId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'renewal_applications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: widget.renewalApplicationId,
          ),
          callback: (payload) {
            debugPrint('🔄 Renewal status update received');
            if (mounted) _loadRenewalStatus();
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    _subscription?.unsubscribe();
    super.dispose();
  }

  Future<void> _loadRenewalStatus() async {
    if (_initialLoad) {
      setState(() => _isLoading = true);
    }
    try {
      final response = await SupabaseConfig.client
          .from('renewal_applications')
          .select('*')
          .eq('id', widget.renewalApplicationId)
          .maybeSingle();

      setState(() {
        _renewal = response;
        _isLoading = false;
        _initialLoad = false; // ADD THIS
      });
    } catch (e) {
      debugPrint('❌ Error loading renewal status: $e');
      setState(() => _isLoading = false);
    }
  }

  Future<void> _viewRegeneratedRenewalPDF() async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: AppTheme.whiteColor,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppTheme.redColor.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.picture_as_pdf_outlined,
                  color: AppTheme.redColor,
                  size: 32,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Generating PDF',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Building latest renewal form…',
                style: TextStyle(
                  fontSize: 13,
                  color: AppTheme.darkColor.withOpacity(0.5),
                ),
              ),
              const SizedBox(height: 24),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  minHeight: 6,
                  backgroundColor: AppTheme.redColor.withOpacity(0.12),
                  valueColor: AlwaysStoppedAnimation<Color>(AppTheme.redColor),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    try {
      final formData = <String, dynamic>{
        'first_name': _renewal!['first_name'] ?? '',
        'last_name': _renewal!['last_name'] ?? '',
        'middle_name': _renewal!['middle_name'] ?? '',
        'id_number': _renewal!['id_number'] ?? '',
        'program_or_office': _renewal!['program_or_office'] ?? '',
        'sex': _renewal!['gender'] ?? '',
        'date_of_birth': _renewal!['date_of_birth'] ?? '',
        'phone': _renewal!['phone_number'] ?? '',
        'email': _renewal!['email_address'] ?? '',
        'campus': _renewal!['campus'] ?? '',
        'gwa_last_semester': _renewal!['gwa_last_semester']?.toString() ?? '',
        'extracurricular_activities': _renewal!['extracurricular'] ?? '',
        'home_address_house_no': _renewal!['home_address_house_no'] ?? '',
        'home_address_street': _renewal!['home_address_street'] ?? '',
        'home_address_barangay': _renewal!['home_address_barangay'] ?? '',
        'home_address_city': _renewal!['home_address_city'] ?? '',
        'home_address_province': _renewal!['home_address_province'] ?? '',
        'monthly_family_income':
            _renewal!['monthly_family_income']?.toString() ?? '',
        'distance_from_campus':
            _renewal!['distance_from_campus']?.toString() ?? '',
        'e_signature_url': _renewal!['e_signature_url'] ?? '',
        'is_personnel':
            _renewal!['is_personnel'] == true ||
            _renewal!['is_personnel'] == 'true',
      };

      final approvalData = <String, dynamic>{
        'physician_signature_url': _renewal!['health_signature_url'],
        'health_approval_date': _renewal!['health_approval_date'],
        'health_signatory_name': _renewal!['health_signatory_name'],
        'health_remarks': _renewal!['health_remarks'],
        'hrmo_signature_url': _renewal!['hrmo_signature_url'],
        'hrmo_approval_date': _renewal!['hrmo_approval_date'],
        'hrmo_signatory_name': _renewal!['hrmo_signatory_name'],
        'chancellor_signature_url': _renewal!['chancellor_signature_url'],
        'chancellor_approval_date': _renewal!['chancellor_approval_date'],
        'chancellor_signatory_name': _renewal!['chancellor_signatory_name'],
        'gso_signature_url':
            _renewal!['gso_signature_url'], // GSO officer sig (admin-set)
        'gso_officer_name': _renewal!['gso_officer_name'],
        'released_at': _renewal!['released_at'],
        'assigned_bike_number': _renewal!['bike_number'],
        'receive_applicant':
            _renewal!['receive_applicant'], // ← applicant's drawn sig
      };

      final file = await RenewalPDFGenerator.generateApplicationPDF(
        controlNumber: 'RENEWAL-${widget.renewalApplicationId}',
        formData: formData,
        approvalData: approvalData,
      );

      Navigator.pop(context);

      // Upload regenerated PDF to Supabase and update the URL
      try {
        final bytes = await file.readAsBytes();

        // Extract exact path from existing URL to overwrite same file
        final existingUrl = _renewal!['renewal_pdf_url'] as String;
        final uri = Uri.parse(existingUrl);
        final segments = uri.pathSegments;
        final bucketIndex = segments.indexOf('documents');
        final storagePath = segments.sublist(bucketIndex + 1).join('/');

        await SupabaseConfig.client.storage
            .from('documents')
            .uploadBinary(
              storagePath,
              bytes,
              fileOptions: const FileOptions(
                contentType: 'application/pdf',
                upsert: true,
              ),
            );

        final newUrl = SupabaseConfig.client.storage
            .from('documents')
            .getPublicUrl(storagePath);

        await SupabaseConfig.client
            .from('renewal_applications')
            .update({'renewal_pdf_url': newUrl})
            .eq('id', widget.renewalApplicationId);

        debugPrint('✅ Renewal PDF updated in DB');
      } catch (e) {
        debugPrint('⚠️ Could not upload updated PDF: $e');
      }

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => _PDFViewerScreen(
            pdfPath: file.path,
            title: 'Renewal Request Form',
          ),
        ),
      );
    } catch (e) {
      Navigator.pop(context);
      debugPrint('❌ PDF regeneration failed: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not generate PDF.'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  // ── Status helpers ────────────────────────────────────────────────────────

  Color _getStatusColor(String status) {
    if (status.endsWith('_rejected')) return Colors.red;
    switch (status) {
      case 'renewal_pending':
        return Colors.orange.shade400;
      case 'renewal_medical_scheduled':
        return Colors.blue.shade400;
      case 'renewal_health':
        return Colors.blue.shade600;
      case 'renewal_hrmo':
        return Colors.blue.shade800;
      case 'renewal_guidance':
        return Colors.purple.shade600;
      case 'renewal_chancellor':
        return Colors.lightGreen.shade700;
      case 'renewal_gso':
        return Colors.green.shade700;
      case 'renewal_pending_next_sem':
        return Colors.blue.shade600;
      case 'renewal_active':
        return Colors.green.shade800;
      default:
        return AppTheme.darkColor;
    }
  }

  IconData _getStatusIcon(String status) {
    if (status.endsWith('_rejected')) return Icons.cancel;
    switch (status) {
      case 'renewal_pending':
        return Icons.schedule;
      case 'renewal_medical_scheduled':
        return Icons.calendar_month;
      case 'renewal_health':
        return Icons.medical_services;
      case 'renewal_guidance':
        return Icons.school;
      case 'renewal_hrmo':
        return Icons.verified_user;
      case 'renewal_chancellor':
        return Icons.how_to_reg;
      case 'renewal_gso':
        return Icons.check_circle;
      case 'renewal_pending_next_sem':
        return Icons.hourglass_top_rounded;
      case 'renewal_active':
        return Icons.directions_bike_rounded;
      default:
        return Icons.pending;
    }
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'renewal_pending':
        return 'Pending Review';
      case 'renewal_medical_scheduled':
        return 'Schedule in Clinic';

      case 'renewal_health':
        return 'Health Services Certified';
      case 'renewal_health_rejected':
        return 'Health Services Disapproved';

      case 'renewal_hrmo':
        return 'HRMO Certified';
      case 'renewal_hrmo_rejected':
        return 'HRMO Disapproved';

      case 'renewal_guidance':
        return 'Guidance Certified';
      case 'renewal_guidance_rejected':
        return 'Guidance Disapproved';

      case 'renewal_chancellor':
        return 'Chancellor Approved';
      case 'renewal_chancellor_rejected':
        return 'Chancellor Disapproved';

      case 'renewal_gso':
        return 'RENEWAL APPROVED';
      case 'renewal_gso_rejected':
        return 'Renewal Not Approved';

      case 'renewal_pending_next_sem':
        return 'Waiting for Next Semester';
      case 'renewal_active':
        return 'Renewal Active';
      case 'ride_completed':
        return 'Ride Completed';

      default:
        return 'Processing...';
    }
  }

  String _getStatusMessage(String status) {
    switch (status) {
      case 'renewal_pending':
        return 'Your renewal has been submitted. Please schedule your medical appointment at the Health Services Office to proceed.';
      case 'renewal_medical_scheduled':
        return 'Your medical appointment is scheduled. Please attend on your selected date and time at the Medical Services Office.';
      case 'renewal_health':
        return 'Health Services has certified your renewal. Your application is now being reviewed by HRMO.';
      case 'renewal_health_rejected':
        return 'Health Services did not approve your renewal application. Please see the reason below.';
      case 'renewal_hrmo_rejected':
        return 'HRMO did not certify your renewal application. Please see the reason below.';
      case 'renewal_guidance':
        return 'The Guidance Office has certified your renewal. Your application is now awaiting Chancellor approval.';
      case 'renewal_guidance_rejected':
        return 'The Guidance Office did not certify your renewal application. Please see the reason below.';
      case 'renewal_chancellor':
        return 'The Chancellor has approved your renewal! Please visit the General Services Office (GSO) to complete the release process.';
      case 'renewal_chancellor_rejected':
        return 'The Chancellor did not approve your renewal. Please see the reason below.';
      case 'renewal_gso':
        return 'Your renewal is fully approved! Please return your bike to GSO. '
            'Staff: your new period starts immediately after return. '
            'Students: your new ride will be activated at the start of next semester.';
      case 'renewal_pending_next_sem':
        return 'You have returned your bike. Your renewal is approved and will be '
            'activated by the admin at the start of the next semester.';
      case 'renewal_active':
        return 'Your renewal is now active! Your new borrowing period has started.';
      case 'renewal_gso_rejected':
        return 'GSO was unable to process your renewal. Please see the reason below and contact the office for assistance.';
      default:
        return 'Processing your renewal application...';
    }
  }

  String _getCurrentHandlingOffice(String status) {
    switch (status) {
      case 'renewal_pending':
        return 'Waiting for Medical Appointment';
      case 'renewal_medical_scheduled':
        return 'Medical Services Office';
      case 'renewal_health':
      case 'renewal_health_rejected':
        return 'Health Services Office';
      case 'renewal_hrmo':
      case 'renewal_hrmo_rejected':
        return 'HRMO';
      case 'renewal_guidance':
      case 'renewal_guidance_rejected':
        return 'Guidance Office';
      case 'renewal_chancellor':
      case 'renewal_chancellor_rejected':
        return 'Chancellor\'s Office';
      case 'renewal_gso':
        return 'Return bike to GSO to complete';
      case 'renewal_pending_next_sem':
        return 'Waiting for Admin — Next Semester';
      case 'renewal_active':
        return 'New Period Active';
      case 'renewal_gso_rejected':
        return 'General Services Office (GSO)';
      default:
        return 'Processing';
    }
  }

  bool _isRejected(String status) => status.endsWith('_rejected');

  // ── PDF Viewer ────────────────────────────────────────────────────────────

  Future<void> _viewPDF(String pdfUrl, String title) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: AppTheme.whiteColor,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppTheme.redColor.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.picture_as_pdf_outlined,
                  color: AppTheme.redColor,
                  size: 32,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Opening Document',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Fetching your $title…',
                style: TextStyle(
                  fontSize: 13,
                  color: AppTheme.darkColor.withOpacity(0.5),
                ),
              ),
              const SizedBox(height: 24),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  minHeight: 6,
                  backgroundColor: AppTheme.redColor.withOpacity(0.12),
                  valueColor: AlwaysStoppedAnimation<Color>(AppTheme.redColor),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    try {
      final response = await http.get(Uri.parse(pdfUrl));
      if (response.statusCode == 200) {
        final output = await getTemporaryDirectory();
        final file = File(
          '${output.path}/renewal_${widget.renewalApplicationId}_${title.replaceAll(' ', '_')}.pdf',
        );
        await file.writeAsBytes(response.bodyBytes);

        Navigator.pop(context);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => _PDFViewerScreen(pdfPath: file.path, title: title),
          ),
        );
      } else {
        throw Exception('Failed to download PDF');
      }
    } catch (e) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('PDF not available yet.'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  // ── Action widget per status ──────────────────────────────────────────────

  Widget _getActionWidget(String status) {
    // ── Book Medical ──────────────────────────────────────────────────────
    if (status == 'renewal_pending') {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.blue.shade50,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.blue.shade400, width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.blue.withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.calendar_month,
                    color: Colors.blue.shade700,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Schedule Medical Appointment',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue.shade800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'You need to schedule a medical evaluation at the Health Services Office before your renewal can proceed.',
              style: TextStyle(
                fontSize: 13,
                color: Colors.blue.shade900,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => MedicalAppointmentBookingScreen(
                      applicationId:
                          (_renewal!['original_application_id'] as int?) ??
                          widget
                              .renewalApplicationId, // ✅ uses borrowing app ID
                      controlNumber: 'RENEWAL-${widget.renewalApplicationId}',
                      renewalApplicationId: widget.renewalApplicationId,
                      onRenewalBooked: _loadRenewalStatus,
                    ),
                  ),
                ),
                icon: const Icon(Icons.calendar_today),
                label: const Text(
                  'Book Medical Appointment',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue.shade700,
                  padding: const EdgeInsets.symmetric(vertical: 14),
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

    // ── Reschedule option ─────────────────────────────────────────────────
    if (status == 'renewal_medical_scheduled') {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.blue.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.blue.shade300),
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline, color: Colors.blue.shade700),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Visit the Medical Services Office on your scheduled date.',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.blue.shade800,
                  height: 1.4,
                ),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => MedicalAppointmentBookingScreen(
                    applicationId:
                        (_renewal!['original_application_id'] as int?) ??
                        widget.renewalApplicationId, // ✅ uses borrowing app ID
                    controlNumber: 'RENEWAL-${widget.renewalApplicationId}',
                    isRescheduling: true,
                    renewalApplicationId: widget.renewalApplicationId,
                    onRenewalBooked: _loadRenewalStatus,
                  ),
                ),
              ),
              child: const Text('Reschedule'),
            ),
          ],
        ),
      );
    }

    // ── GSO visit card ────────────────────────────────────────────────────
    if (status == 'renewal_chancellor') {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.green.shade50,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.green.shade400, width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.store,
                    color: Colors.green.shade700,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Visit GSO to Complete Renewal',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Colors.green.shade800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _infoRow('Office', 'General Services Office (GSO)'),
            _infoRow('Hours', '8:00 AM - 5:00 PM'),
            _infoRow('Days', 'Monday - Friday'),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amber.shade300),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline,
                    color: Colors.amber.shade700,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Bring a valid ID and present your renewal form when you arrive at GSO.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.amber.shade900,
                        height: 1.4,
                      ),
                    ),
                  ),
                  // NEW
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => RenewalGsoReleaseScreen(
                      renewalApplicationId: widget.renewalApplicationId,
                      userId: _renewal!['user_id'].toString(),
                      sessionId: (_renewal!['session_id'] as int?) ?? 0,
                    ),
                  ),
                ),
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text(
                  'Scan QR Code at GSO',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade700,
                  padding: const EdgeInsets.symmetric(vertical: 14),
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

    // ── Congratulations ───────────────────────────────────────────────────
    if (status == 'renewal_gso') {
      final isPersonnel =
          _renewal?['is_personnel'] == true ||
          _renewal?['is_personnel'] == 'true';
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.green.shade50,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.green.shade500, width: 2),
        ),
        child: Column(
          children: [
            Icon(
              Icons.check_circle_rounded,
              color: Colors.green.shade700,
              size: 48,
            ),
            const SizedBox(height: 12),
            Text(
              'Renewal Fully Approved!',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.green.shade800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isPersonnel
                  ? 'Please return your bike to GSO. Your new 6-month period '
                        'will start immediately after GSO confirms your return.'
                  : 'Please return your bike to GSO on the semester end date. '
                        'Your new semester ride will be activated by the admin '
                        'at the start of next semester.',
              style: TextStyle(
                fontSize: 13,
                color: Colors.green.shade900,
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (_) => MainNavigation()),
                  (route) => false,
                ),
                icon: const Icon(Icons.directions_bike),
                label: const Text(
                  'Go to Active Ride',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade700,
                  padding: const EdgeInsets.symmetric(vertical: 14),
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

    // renewal_pending_next_sem — student waiting for admin activation
    if (status == 'renewal_pending_next_sem') {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.blue.shade50,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.blue.shade400, width: 2),
        ),
        child: Column(
          children: [
            Icon(
              Icons.hourglass_top_rounded,
              color: Colors.blue.shade600,
              size: 48,
            ),
            const SizedBox(height: 12),
            Text(
              'Waiting for Next Semester',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.blue.shade800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Your bike has been returned and your renewal is confirmed. '
              'The admin will activate your new semester ride when the '
              'next semester begins.',
              style: TextStyle(
                fontSize: 13,
                color: Colors.blue.shade900,
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    // renewal_active — staff new period started
    if (status == 'renewal_active') {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.green.shade50,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.green.shade600, width: 2),
        ),
        child: Column(
          children: [
            Icon(
              Icons.directions_bike_rounded,
              color: Colors.green.shade700,
              size: 48,
            ),
            const SizedBox(height: 12),
            Text(
              'New Period Active!',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.green.shade800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Your renewed borrowing period has started. '
              'Enjoy your next 6 months!',
              style: TextStyle(
                fontSize: 13,
                color: Colors.green.shade900,
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (_) => MainNavigation()),
                  (route) => false,
                ),
                icon: const Icon(Icons.directions_bike),
                label: const Text(
                  'View Active Ride',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade700,
                  padding: const EdgeInsets.symmetric(vertical: 14),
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

    // ── Rejection ─────────────────────────────────────────────────────────
    if (_isRejected(status)) {
      final reason = _renewal?['rejection_reason']?.toString() ?? '';
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.red.withOpacity(0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.red.withOpacity(0.4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.info_outline, color: Colors.red.shade700, size: 18),
                const SizedBox(width: 6),
                Text(
                  'Reason for Rejection:',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Colors.red.shade700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              reason.isNotEmpty ? reason : 'No reason provided.',
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.darkColor,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.directions_bike,
                    color: Colors.blue.shade700,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'You can still use short-term bike borrowing.',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.blue.shade800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }
  // ── Timeline ──────────────────────────────────────────────────────────────

  Widget _buildTimeline(String status) {
    bool _done(List<String> doneStatuses) => doneStatuses.contains(status);
    bool _cur(String s) => status == s;
    bool _rej(String s) => status == s;
    final isPersonnel =
        _renewal?['is_personnel'] == true ||
        _renewal?['is_personnel'] == 'true';

    final steps = [
      _TimelineStep(
        title: 'Renewal Submitted',
        subtitle: 'Application received',
        isCompleted: true,
        isCurrent: status == 'renewal_pending',
        isRejected: false,
      ),
      _TimelineStep(
        title: 'Medical Appointment',
        subtitle: 'Health Services Office',
        isCompleted: _done([
          'renewal_medical_scheduled',
          'renewal_health',
          'renewal_hrmo',
          'renewal_guidance',
          'renewal_chancellor',
          'renewal_gso',
          'renewal_health_rejected',
          'renewal_hrmo_rejected',
          'renewal_guidance_rejected',
          'renewal_chancellor_rejected',
          'renewal_gso_rejected',
        ]),
        isCurrent: _cur('renewal_pending'),
        isRejected: false,
      ),
      _TimelineStep(
        title: 'Health Services Certification',
        subtitle: 'Director/Head, Health Services Office',
        isCompleted: _done([
          'renewal_health',
          'renewal_hrmo',
          'renewal_guidance',
          'renewal_chancellor',
          'renewal_gso',
          'renewal_hrmo_rejected',
          'renewal_guidance_rejected',
          'renewal_chancellor_rejected',
          'renewal_gso_rejected',
        ]),
        isCurrent: _cur('renewal_medical_scheduled'),
        isRejected: _rej('renewal_health_rejected'),
      ),
      _TimelineStep(
        title: isPersonnel ? 'HRMO Certification' : 'Guidance Certification',
        subtitle: isPersonnel ? 'Asst. Director/Head, HRMO' : 'Guidance Office',
        isCompleted: _done([
          'renewal_hrmo',
          'renewal_guidance',
          'renewal_chancellor',
          'renewal_gso',
          'renewal_chancellor_rejected',
          'renewal_gso_rejected',
        ]),
        isCurrent: _cur('renewal_health'),
        isRejected: _rej(
          isPersonnel ? 'renewal_hrmo_rejected' : 'renewal_guidance_rejected',
        ),
      ),
      _TimelineStep(
        title: 'Chancellor Approval',
        subtitle: 'Chancellor / VP for Admin & Finance',
        isCompleted: _done([
          'renewal_chancellor',
          'renewal_gso',
          'renewal_gso_rejected',
        ]),
        isCurrent: _cur('renewal_hrmo') || _cur('renewal_guidance'),
        isRejected: _rej('renewal_chancellor_rejected'),
      ),
      _TimelineStep(
        title: 'GSO Release',
        subtitle: 'Return bike to GSO to complete',
        isCompleted: _done([
          'renewal_gso',
          'renewal_pending_next_sem',
          'renewal_active',
          'ride_completed',
        ]),
        isCurrent: _cur('renewal_chancellor'),
        isRejected: _rej('renewal_gso_rejected'),
        isLast: true,
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.whiteColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Approval Progress',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkColor,
            ),
          ),
          const SizedBox(height: 16),
          ...steps.map((step) => _buildTimelineItem(step)).toList(),
        ],
      ),
    );
  }

  Widget _buildTimelineItem(_TimelineStep step) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: step.isRejected
                    ? Colors.red
                    : step.isCompleted
                    ? Colors.green
                    : step.isCurrent
                    ? Colors.orange
                    : AppTheme.darkColor.withOpacity(0.15),
                shape: BoxShape.circle,
                border: Border.all(
                  color: step.isRejected
                      ? Colors.red.shade700
                      : step.isCompleted
                      ? Colors.green.shade700
                      : step.isCurrent
                      ? Colors.orange.shade700
                      : AppTheme.darkColor.withOpacity(0.2),
                  width: 2,
                ),
              ),
              child: step.isRejected
                  ? Icon(Icons.close, size: 16, color: AppTheme.whiteColor)
                  : step.isCompleted
                  ? Icon(Icons.check, size: 18, color: AppTheme.whiteColor)
                  : step.isCurrent
                  ? Icon(
                      Icons.access_time,
                      size: 16,
                      color: AppTheme.whiteColor,
                    )
                  : null,
            ),
            if (!step.isLast)
              Container(
                width: 2,
                height: 48,
                color: step.isCompleted
                    ? Colors.green
                    : step.isRejected
                    ? Colors.red.withOpacity(0.4)
                    : AppTheme.darkColor.withOpacity(0.15),
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: step.isLast ? 0 : 14, top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  step.title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight:
                        (step.isCompleted || step.isCurrent || step.isRejected)
                        ? FontWeight.w600
                        : FontWeight.normal,
                    color: step.isRejected
                        ? Colors.red
                        : (step.isCompleted || step.isCurrent)
                        ? AppTheme.darkColor
                        : AppTheme.darkColor.withOpacity(0.45),
                  ),
                ),
                Text(
                  step.isRejected ? 'Application stopped here' : step.subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: step.isRejected
                        ? Colors.red.withOpacity(0.7)
                        : AppTheme.darkColor.withOpacity(
                            (step.isCompleted || step.isCurrent) ? 0.55 : 0.35,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  Widget _infoRow(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        SizedBox(
          width: 70,
          child: Text(
            '$label:',
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.darkColor.withOpacity(0.6),
            ),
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
    ),
  );

  String _formatDate(String iso) {
    final dt = DateTime.parse(iso);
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
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppTheme.whiteColor,
        body: Center(
          child: CircularProgressIndicator(color: AppTheme.redColor),
        ),
      );
    }

    if (_renewal == null) {
      return Scaffold(
        backgroundColor: AppTheme.whiteColor,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 64, color: AppTheme.redColor),
              const SizedBox(height: 16),
              const Text('Renewal application not found'),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => MainNavigation()),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.redColor,
                ),
                child: const Text('Go Home'),
              ),
            ],
          ),
        ),
      );
    }

    final status = (_renewal!['status'] as String?) ?? 'pending';
    final statusColor = _getStatusColor(status);
    final statusIcon = _getStatusIcon(status);
    final rejected = _isRejected(status);
    final renewalPdfUrl = _renewal!['renewal_pdf_url'] as String?;
    final endorsementPdfUrl = _renewal!['endorsement_pdf_url'] as String?;
    final createdAt = _renewal!['created_at'] != null
        ? _formatDate(_renewal!['created_at'].toString())
        : '—';

    return Scaffold(
      backgroundColor: AppTheme.whiteColor,
      appBar: AppBar(
        backgroundColor: AppTheme.whiteColor,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Text(
          'Renewal Status',
          style: TextStyle(
            color: AppTheme.darkColor,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: AppTheme.darkColor),
            onPressed: _loadRenewalStatus,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppTheme.redColor,
        onRefresh: _loadRenewalStatus,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              // ── Hero icon ───────────────────────────────────────────────
              Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  color: rejected
                      ? Colors.red.withOpacity(0.1)
                      : statusColor.withOpacity(0.12),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: rejected ? Colors.red : statusColor,
                    width: 3,
                  ),
                ),
                child: Icon(statusIcon, size: 56, color: statusColor),
              ),
              const SizedBox(height: 20),

              // ── Title ───────────────────────────────────────────────────
              Text(
                rejected ? 'Renewal Not Approved' : 'Renewal Application',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),

              // ── Submitted date chip ─────────────────────────────────────
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.redColor.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Submitted: $createdAt',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.redColor,
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // ── Status card ─────────────────────────────────────────────
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: statusColor, width: 2),
                ),
                child: Column(
                  children: [
                    Icon(statusIcon, size: 44, color: statusColor),
                    const SizedBox(height: 10),
                    Text(
                      _getStatusText(status),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _getStatusMessage(status),
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.darkColor,
                        height: 1.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _getCurrentHandlingOffice(status),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // ── Action widget ───────────────────────────────────────────
              _getActionWidget(status),
              if (_getActionWidget(status) is! SizedBox)
                const SizedBox(height: 20),

              // ── HRMO Certification PDF (visible from renewal_health onward) ────────
              if ([
                'renewal_hrmo',
                'renewal_guidance',
                'renewal_chancellor',
                'renewal_gso',
              ].contains(status)) ...[
                OutlinedButton.icon(
                  onPressed: () async {
                    final certUrl =
                        _renewal!['hrmo_certification_pdf_url'] as String?;
                    if (certUrl != null && certUrl.isNotEmpty) {
                      _viewPDF(certUrl, 'HRMO Certification');
                    } else {
                      // Generate on-the-fly from renewal data
                      final isPersonnel =
                          _renewal!['is_personnel'] == true ||
                          _renewal!['is_personnel'] == 'true';
                      final file = isPersonnel
                          ? await HrmoCertificationPdfGenerator.generate({
                              'full_name': _renewal!['full_name'] ?? '',
                              'position_title':
                                  _renewal!['program_or_office'] ?? '',
                              'program_or_office':
                                  _renewal!['program_or_office'] ?? '',
                              'hrmo_signatory_name':
                                  _renewal!['hrmo_signatory_name'] ?? '',
                              'hrmo_signature_url':
                                  _renewal!['hrmo_signature_url'] ?? '',
                            })
                          : await GuidanceCertificationPdfGenerator.generate({
                              'full_name': _renewal!['full_name'] ?? '',
                              'program_or_office':
                                  _renewal!['program_or_office'] ?? '',
                              'guidance_signatory_name':
                                  _renewal!['hrmo_signatory_name'] ?? '',
                              'guidance_signature_url':
                                  _renewal!['hrmo_signature_url'] ?? '',
                            });
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => _PDFViewerScreen(
                            pdfPath: file.path,
                            title: 'HRMO Certification',
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.verified_user_outlined),
                  label: const Text('View HRMO Certification'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.blue.shade800,
                    side: BorderSide(color: Colors.blue.shade800, width: 2),
                    minimumSize: const Size(double.infinity, 50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // ── Renewal Request PDF ────────────────────────────────────────────────
              if (renewalPdfUrl != null && renewalPdfUrl.isNotEmpty) ...[
                OutlinedButton.icon(
                  onPressed: _viewRegeneratedRenewalPDF,
                  icon: const Icon(Icons.picture_as_pdf),
                  label: const Text('View Renewal Request Form'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.redColor,
                    side: BorderSide(color: AppTheme.redColor, width: 2),
                    minimumSize: const Size(double.infinity, 50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // ── Endorsement PDF ────────────────────────────────────────────────────
              if (endorsementPdfUrl != null &&
                  endorsementPdfUrl.isNotEmpty) ...[
                OutlinedButton.icon(
                  onPressed: () {
                    final url = endorsementPdfUrl;
                    final isImage =
                        url.toLowerCase().endsWith('.png') ||
                        url.toLowerCase().endsWith('.jpg') ||
                        url.toLowerCase().endsWith('.jpeg');
                    if (isImage) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => _ImageViewerScreen(
                            imageUrl: url,
                            title: 'Endorsement Form',
                          ),
                        ),
                      );
                    } else {
                      _viewPDF(url, 'Endorsement Form');
                    }
                  },
                  icon: const Icon(Icons.description_outlined),
                  label: const Text('View Endorsement Form'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.teal.shade700,
                    side: BorderSide(color: Colors.teal.shade700, width: 2),
                    minimumSize: const Size(double.infinity, 50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
              // ── Go home ─────────────────────────────────────────────────
              TextButton.icon(
                onPressed: () => Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (_) => MainNavigation()),
                  (route) => false,
                ),
                icon: const Icon(Icons.home),
                label: const Text('Go Back Home'),
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.darkColor.withOpacity(0.6),
                ),
              ),
              const SizedBox(height: 24),

              // ── Timeline ─────────────────────────────────────────────────
              _buildTimeline(status),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Timeline step model ───────────────────────────────────────────────────────

class _TimelineStep {
  final String title;
  final String subtitle;
  final bool isCompleted;
  final bool isCurrent;
  final bool isRejected;
  final bool isLast;

  const _TimelineStep({
    required this.title,
    required this.subtitle,
    required this.isCompleted,
    required this.isCurrent,
    required this.isRejected,
    this.isLast = false,
  });
}

class _ImageViewerScreen extends StatelessWidget {
  final String imageUrl;
  final String title;

  const _ImageViewerScreen({
    Key? key,
    required this.imageUrl,
    required this.title,
  }) : super(key: key);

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
          title,
          style: TextStyle(
            color: AppTheme.darkColor,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: InteractiveViewer(
        minScale: 0.5,
        maxScale: 4.0,
        child: Center(
          child: Image.network(
            imageUrl,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return Center(
                child: CircularProgressIndicator(
                  color: AppTheme.redColor,
                  value: loadingProgress.expectedTotalBytes != null
                      ? loadingProgress.cumulativeBytesLoaded /
                            loadingProgress.expectedTotalBytes!
                      : null,
                ),
              );
            },
            errorBuilder: (context, error, stackTrace) => Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.broken_image, size: 64, color: Colors.grey),
                  const SizedBox(height: 12),
                  Text(
                    'Could not load image.',
                    style: TextStyle(color: AppTheme.darkColor),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
// ── PDF Viewer ────────────────────────────────────────────────────────────────

class _PDFViewerScreen extends StatelessWidget {
  final String pdfPath;
  final String title;

  const _PDFViewerScreen({Key? key, required this.pdfPath, required this.title})
    : super(key: key);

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
          title,
          style: TextStyle(
            color: AppTheme.darkColor,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: Container(
        margin: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.whiteColor,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: AppTheme.darkColor.withOpacity(0.08),
              blurRadius: 10,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: PDFView(
            filePath: pdfPath,
            enableSwipe: true,
            swipeHorizontal: false,
            autoSpacing: false,
            pageFling: true,
            pageSnap: true,
            onError: (e) => debugPrint('PDF Error: $e'),
            onPageError: (page, e) => debugPrint('PDF Page Error $page: $e'),
          ),
        ),
      ),
    );
  }
}
