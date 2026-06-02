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
import '../../services/renewal_pdf_generator_version2.dart';
import '../../services/hrmo_certification_pdf_generator.dart'; // adjust path
import 'renewal_gso_release_screen_version2.dart';
import '../../services/guidance_certification_pdf_generator.dart'; // adjust path
import 'package:share_plus/share_plus.dart';

class RenewalStatusScreenVersion2 extends StatefulWidget {
  final int renewalApplicationId;
  final int sessionId;

  const RenewalStatusScreenVersion2({
    Key? key,
    required this.renewalApplicationId,
    required this.sessionId,
  }) : super(key: key);
  @override
  State<RenewalStatusScreenVersion2> createState() =>
      _RenewalStatusScreenVersion2State();
}

class _RenewalStatusScreenVersion2State
    extends State<RenewalStatusScreenVersion2> {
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
          table: 'borrowing_applications_version2',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: widget.renewalApplicationId,
          ),
          callback: (payload) {
            debugPrint('🔄 Renewal status update received');
            if (mounted) {
              setState(() {
                _renewal = payload.newRecord;
              });
            }
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    _subscription?.unsubscribe();
    super.dispose();
  }

  Future<void> _showReassessmentDialog() async {
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Request Reassessment',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Please provide a reason for your reassessment request.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'Briefly explain your reason...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.redColor),
            child: const Text('Submit Request'),
          ),
        ],
      ),
    );

    if (confirmed != true || reasonController.text.trim().isEmpty) return;

    try {
      await SupabaseConfig.client
          .from('borrowing_applications_version2')
          .update({
            'status': 'renewal_medical_reassessment',
            'renewal_reassessment_requested_at': DateTime.now()
                .toUtc()
                .toIso8601String(),
            'renewal_reassessment_reason': reasonController.text.trim(),
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', widget.renewalApplicationId);
      if (mounted) _loadRenewalStatus();
    } catch (e) {
      debugPrint('❌ Reassessment request failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Failed to submit reassessment request.'),
            backgroundColor: AppTheme.redColor,
          ),
        );
      }
    }
  }

  Future<void> _loadRenewalStatus() async {
    if (_initialLoad) {
      setState(() => _isLoading = true);
    }
    try {
      final response = await SupabaseConfig.client
          .from('borrowing_applications_version2')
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
        'id_number': _renewal!['id_no'] ?? '', // id_number → id_no
        'program_or_office':
            _renewal!['college_office'] ??
            '', // program_or_office → college_office
        'sex': _renewal!['sex'] ?? '', // gender → sex
        'date_of_birth': _renewal!['date_of_birth'] ?? '',
        'phone': _renewal!['phone_number'] ?? '',
        'email': _renewal!['email_address'] ?? '',
        'campus': _renewal!['campus'] ?? '',
        'gwa_last_semester': '', // not in borrowing_applications_version2
        'extracurricular_activities':
            '', // not in borrowing_applications_version2
        'home_address_house_no':
            _renewal!['house_no'] ?? '', // home_address_house_no → house_no
        'home_address_street':
            _renewal!['street_name'] ?? '', // home_address_street → street_name
        'home_address_barangay': _renewal!['barangay'] ?? '',
        'home_address_city':
            _renewal!['municipality'] ?? '', // home_address_city → municipality
        'home_address_province': _renewal!['province'] ?? '',
        'monthly_family_income':
            _renewal!['family_income']?.toString() ??
            '', // monthly_family_income → family_income
        'distance_from_campus':
            _renewal!['distance_from_campus']?.toString() ?? '',
        'e_signature_url': _renewal!['e_signature_url'] ?? '',
        'is_personnel':
            _renewal!['user_type'] ==
            'personnel', // is_personnel → derived from user_type
      };

      final approvalData = <String, dynamic>{
        'physician_signature_url': _renewal!['renewal_medical_signature_url'],
        'health_approval_date':
            _renewal!['renewal_medical_signature_url'] != null
            ? _renewal!['updated_at']
            : null,
        'health_signatory_name': _renewal!['renewal_medical_signatory_name'],
        'health_remarks': _renewal!['renewal_medical_remarks'],
        'hrmo_signature_url': _renewal!['renewal_hrmo_osd_signature_url'],
        'hrmo_approval_date': _renewal!['hrmo_osd_date_signed'],
        'hrmo_signatory_name': _renewal!['renewal_hrmo_osd_signatory_name'],
        'gso_signature_url':
            _renewal!['renewal_gso_signature_url'], // null until GSO signs renewal
        'gso_officer_name': _renewal!['renewal_gso_checked_by'],
        'released_at': _renewal!['renewal_gso_signature_url'] != null
            ? _renewal!['gso_date_signed']
            : null, // only show if renewal GSO has actually signed
        'assigned_bike_number':
            _renewal!['renewal_gso_bike_number'] ??
            _renewal!['assigned_bike_number'],
        'receive_applicant': _renewal!['renewal_gso_signature_url'] != null
            ? _renewal!['final_applicant_signature_url']
            : null, // only show after renewal GSO release
      };
      final file = await RenewalPdfGeneratorVersion2.generateApplicationPDF(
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
            .from('borrowing_applications_version2')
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
      case 'renewal_applied':
        return Colors.orange.shade400;
      case 'renewal_hrmo_approved':
        return Colors.blue.shade600;
      case 'renewal_osd_approved':
        return Colors.blue.shade800;
      case 'renewal_medical_scheduled':
        return Colors.purple.shade400;
      case 'renewal_medical_approved':
        return Colors.purple.shade700;
      case 'renewal_medical_reassessment':
        return Colors.orange.shade700;
      case 'renewal_medical_no_show':
        return Colors.deepOrange.shade700;
      case 'renewal_bike_checked':
        return Colors.lightGreen.shade700;
      case 'renewal_medical_reassessment_approved':
        return Colors.purple.shade700;
      case 'renewal_bike_damage_reported':
        return Colors.orange.shade800;
      case 'renewal_bike_returned':
      case 'renewal_bike_damaged':
        return Colors.teal.shade700;
      case 'renewal_pending_next_sem':
        return Colors.blue.shade600;
      case 'forwarded_discipline':
      case 'forwarded_hrmo':
        return Colors.red.shade700;
      case 'suspended_1_semester':
        return Colors.orange.shade800;
      case 'terminated':
        return Colors.red.shade900;
      case 'active_renewal':
        return Colors.green.shade800;
      default:
        return AppTheme.darkColor;
    }
  }

  IconData _getStatusIcon(String status) {
    if (status.endsWith('_rejected')) return Icons.cancel;
    switch (status) {
      case 'renewal_applied':
        return Icons.schedule;
      case 'renewal_hrmo_approved':
        return Icons.verified_user;
      case 'renewal_osd_approved':
        return Icons.how_to_reg;
      case 'renewal_medical_scheduled':
        return Icons.calendar_month;
      case 'renewal_medical_approved':
        return Icons.medical_services;
      case 'renewal_medical_reassessment':
        return Icons.refresh_rounded;
      case 'renewal_medical_no_show':
        return Icons.event_busy_rounded;
      case 'renewal_bike_checked':
        return Icons.directions_bike_rounded;
      case 'renewal_medical_reassessment_approved':
        return Icons.medical_services;
      case 'renewal_bike_damage_reported':
        return Icons.report_problem_rounded;
      case 'renewal_bike_returned':
        return Icons.assignment_return_rounded;
      case 'renewal_bike_damaged':
        return Icons.warning_amber_rounded;
      case 'renewal_pending_next_sem':
        return Icons.hourglass_top_rounded;
      case 'forwarded_discipline':
        return Icons.gavel_rounded;
      case 'forwarded_hrmo':
        return Icons.badge_rounded;
      case 'suspended_1_semester':
        return Icons.timer_off_rounded;
      case 'terminated':
        return Icons.block_rounded;
      case 'active_renewal':
        return Icons.check_circle;
      default:
        return Icons.pending;
    }
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'renewal_applied':
        return 'Renewal Submitted';
      case 'renewal_hrmo_approved':
        return 'HRMO Approved';
      case 'renewal_osd_approved':
        return 'OSD Approved';
      case 'renewal_medical_scheduled':
        return 'Medical Appointment Scheduled';
      case 'renewal_medical_approved':
        return 'Medical Approved';
      case 'renewal_medical_reassessment':
        return 'For Medical Reassessment';
      case 'renewal_medical_no_show':
        return 'Medical Appointment Missed';
      case 'renewal_bike_checked':
        return 'Bike Inspected — Ready for Release';
      case 'renewal_osd_rejected':
        return 'OSD Rejected';
      case 'renewal_hrmo_rejected':
        return 'HRMO Rejected';
      case 'renewal_medical_rejected':
        return 'Medical Evaluation Failed';
      case 'renewal_medical_reassessment_approved':
        return 'Reassessment Approved';
      case 'renewal_bike_damage_reported':
        return 'Damage Report Submitted';
      case 'renewal_bike_returned':
        return 'Bike Returned';
      case 'renewal_bike_damaged':
        return 'Bike Reported Damaged';
      case 'renewal_pending_next_sem':
        return 'Waiting for Next Semester';
      case 'forwarded_discipline':
        return 'Forwarded to Discipline Office';
      case 'forwarded_hrmo':
        return 'Forwarded to HRMO';
      case 'suspended_1_semester':
        return 'Suspended for 1 Semester';
      case 'terminated':
        return 'Permanently Terminated';
      case 'active_renewal':
        return 'RENEWAL APPROVED';
      default:
        return 'Processing...';
    }
  }

  String _getStatusMessage(String status) {
    switch (status) {
      case 'renewal_applied':
        return 'Your renewal has been submitted and is awaiting HRMO review.';
      case 'renewal_hrmo_approved':
        return 'HRMO has approved your renewal. It is now awaiting OSD approval.';
      case 'renewal_osd_approved':
        return 'OSD has approved your renewal. Please schedule your medical appointment at the Health Services Office.';
      case 'renewal_medical_scheduled':
        return 'Your medical appointment is scheduled. Please attend on your selected date and time at the Medical Services Office.';
      case 'renewal_medical_approved':
      case 'renewal_medical_reassessment_approved':
        final isPersonnelMsg = _renewal?['user_type'] == 'personnel';
        return isPersonnelMsg
            ? 'Your medical evaluation is approved. Please bring your bike to GSO for inspection.'
            : 'Your medical evaluation is approved. Please go to GSO to return your bike for inspection.';
      case 'renewal_medical_rejected':
        return 'Your medical evaluation was not approved. You may request a reassessment if this is your first rejection.';
      case 'renewal_medical_reassessment':
        return 'Your reassessment request has been submitted. Please wait for the Health Services Office to review it.';
      case 'renewal_medical_no_show':
        return 'You did not attend your scheduled medical appointment. You may reschedule one time only. Missing again will result in rejection.';
      case 'renewal_osd_rejected':
      case 'renewal_hrmo_rejected':
        return 'Your renewal application was not approved. Please see the rejection reason below.';
      case 'renewal_bike_damage_reported':
        return 'Your damage report has been submitted. Please wait for GSO to verify the damage.';
      case 'renewal_pending_next_sem':
        return 'Your bike has been returned and inspected. Your renewal is confirmed. You will be notified at the start of next semester to claim your new bike.';
      case 'suspended_1_semester':
        return 'Your bike borrowing privileges have been suspended for 1 semester due to a violation. You may apply for renewal after your suspension ends.';
      case 'terminated':
        return 'Your bike borrowing privileges have been permanently revoked due to repeated violations. Please contact the university administration.';
      case 'renewal_bike_checked':
        return 'Your bike has been inspected and is ready. Please visit GSO to complete your renewal.';
      case 'renewal_bike_returned':
        return 'Your bike has been returned. Your renewal is being finalized.';
      case 'renewal_bike_damaged':
        return 'Your bike has been reported as damaged. Please proceed to GSO for further instructions.';
      case 'forwarded_discipline':
        return 'Your case has been forwarded to the Discipline Office. Please report there immediately.';
      case 'forwarded_hrmo':
        return 'Your case has been forwarded to HRMO. Please report there immediately.';
      case 'active_renewal':
        return 'Your renewal is fully approved! Your new borrowing period is now active.';
      default:
        return 'Processing your renewal application...';
    }
  }

  String _getCurrentHandlingOffice(String status) {
    switch (status) {
      case 'renewal_applied':
        return 'HRMO — Pending Review';
      case 'renewal_hrmo_approved':
        return 'OSD — Pending Approval';
      case 'renewal_osd_approved':
        return 'Health Services Office';
      case 'renewal_medical_scheduled':
        return 'Medical Services Office';
      case 'renewal_medical_approved':
      case 'renewal_medical_reassessment_approved':
        return 'GSO — Bike Return/Inspection';
      case 'renewal_medical_rejected':
        return 'Health Services Office';
      case 'renewal_medical_reassessment':
        return 'Health Services Office — Reassessment Review';
      case 'renewal_medical_no_show':
        return 'Health Services Office — Reschedule Required';
      case 'renewal_osd_rejected':
        return 'OSD — Application Rejected';
      case 'renewal_hrmo_rejected':
        return 'HRMO — Application Rejected';
      case 'renewal_bike_damage_reported':
        return 'GSO — Verifying Damage Report';
      case 'renewal_pending_next_sem':
        return 'Waiting for Next Semester';
      case 'suspended_1_semester':
        return 'Penalty — Account Suspended';
      case 'terminated':
        return 'Penalty — Permanently Terminated';
      case 'renewal_bike_checked':
        return 'GSO — Ready for Release';
      case 'renewal_bike_returned':
        return 'GSO Office';
      case 'renewal_bike_damaged':
        return 'GSO Office';
      case 'forwarded_discipline':
        return 'Discipline Office';
      case 'forwarded_hrmo':
        return 'HRMO';
      case 'active_renewal':
        return 'Renewal Active';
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
    if (status == 'renewal_osd_approved' || status == 'renewal_hrmo_approved') {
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
                      applicationId: widget.renewalApplicationId,
                      controlNumber: 'RENEWAL-${widget.renewalApplicationId}',
                      renewalApplicationId: widget.renewalApplicationId,
                      onRenewalBooked: _loadRenewalStatus,
                    ),
                  ),
                ).then((_) => _loadRenewalStatus()),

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
              // Reschedule:
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => MedicalAppointmentBookingScreen(
                    applicationId: widget.renewalApplicationId,
                    controlNumber: 'RENEWAL-${widget.renewalApplicationId}',
                    isRescheduling: true,
                    renewalApplicationId: widget.renewalApplicationId,
                    onRenewalBooked: _loadRenewalStatus,
                  ),
                ),
              ).then((_) => _loadRenewalStatus()),
              child: const Text('Reschedule'),
            ),
          ],
        ),
      );
    }

    // ── GSO visit card ────────────────────────────────────────────────────
    // ── Go to GSO after medical approved ─────────────────────────────────────
    if (status == 'renewal_medical_approved' ||
        status == 'renewal_medical_reassessment_approved') {
      final isPersonnel = _renewal?['user_type'] == 'personnel';
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.purple.shade50,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.purple.shade400, width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.store_rounded,
                  color: Colors.purple.shade700,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isPersonnel
                        ? 'Please bring your bike to GSO for inspection. GSO will review your bike and process your renewal.'
                        : 'Please go to GSO to return your bike. GSO will inspect it and finalize your renewal.',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.purple.shade800,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => RenewalGsoReleaseScreenVersion2(
                      renewalApplicationId: widget.renewalApplicationId,
                      userId: _renewal!['user_id'].toString(),
                      sessionId: widget.sessionId,
                      isPersonnel: _renewal!['user_type'] == 'personnel',
                    ),
                  ),
                ).then((_) => _loadRenewalStatus()),
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text(
                  'Scan QR Code at GSO',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.purple.shade700,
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
    // ── Medical rejected — request reassessment ───────────────────────────────
    // ── Medical no-show — reschedule once ─────────────────────────────────────
    if (status == 'renewal_medical_no_show') {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.deepOrange.shade50,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.deepOrange.shade400, width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.event_busy_rounded,
                  color: Colors.deepOrange.shade700,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Reschedule Medical Appointment',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Colors.deepOrange.shade800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.shade300),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: Colors.red.shade700,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'This is your last chance to reschedule. Failure to attend again will result in rejection.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.red.shade800,
                        height: 1.4,
                      ),
                    ),
                  ),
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
                    builder: (_) => MedicalAppointmentBookingScreen(
                      applicationId: widget.renewalApplicationId,
                      controlNumber: 'RENEWAL-${widget.renewalApplicationId}',
                      isRescheduling: true,
                      renewalApplicationId: widget.renewalApplicationId,
                      onRenewalBooked: _loadRenewalStatus,
                    ),
                  ),
                ).then((_) => _loadRenewalStatus()),
                icon: const Icon(Icons.calendar_today),
                label: const Text(
                  'Reschedule Appointment',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepOrange.shade700,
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

    // ── Medical rejected — request reassessment ───────────────────────────────
    if (status == 'renewal_medical_rejected') {
      final alreadyRequested =
          _renewal?['renewal_reassessment_requested_at'] != null;
      if (alreadyRequested) {
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.red.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.red.shade300, width: 1.5),
          ),
          child: Row(
            children: [
              Icon(Icons.block_rounded, color: Colors.red.shade700, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Your reassessment was reviewed and rejected. This decision is final. Please contact the Health Services Office for more information.',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.red.shade800,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        );
      }
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.orange.shade50,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.orange.shade400, width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.refresh_rounded,
                  color: Colors.orange.shade700,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Text(
                  'Request Medical Reassessment',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Colors.orange.shade800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'You may request a one-time reassessment from the Health Services Office.',
              style: TextStyle(
                fontSize: 13,
                color: Colors.orange.shade900,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _showReassessmentDialog(),
                icon: const Icon(Icons.medical_services_outlined),
                label: const Text(
                  'Request Reassessment',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange.shade700,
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

    // ── Reassessment submitted — waiting ──────────────────────────────────────
    if (status == 'renewal_medical_reassessment') {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.orange.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.orange.shade300, width: 1.5),
        ),
        child: Row(
          children: [
            Icon(
              Icons.hourglass_top_rounded,
              color: Colors.orange.shade700,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Your reassessment request has been submitted. The Health Services Office will review and contact you.',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.orange.shade800,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // ── Damage reported — waiting for GSO ────────────────────────────────────
    if (status == 'renewal_bike_damage_reported') {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.orange.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.orange.shade400, width: 1.5),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.report_problem_rounded,
              color: Colors.orange.shade700,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Your damage report has been submitted. Please wait for GSO to verify the damage before further action.',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.orange.shade800,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // ── Suspended ─────────────────────────────────────────────────────────────
    if (status == 'suspended_1_semester') {
      final suspendedUntil = _renewal?['renewal_suspended_until'];
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.orange.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.orange.shade400, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.timer_off_rounded,
                  color: Colors.orange.shade700,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  'Account Suspended',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.orange.shade800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (suspendedUntil != null)
              Text(
                'Suspended until: ${_formatDate(suspendedUntil.toString())}',
                style: TextStyle(fontSize: 13, color: Colors.orange.shade900),
              ),
            const SizedBox(height: 6),
            Text(
              'You may apply for renewal after your suspension ends.',
              style: TextStyle(
                fontSize: 13,
                color: Colors.orange.shade900,
                height: 1.4,
              ),
            ),
          ],
        ),
      );
    }

    // ── GSO visit card (PERSONNEL ONLY) ──────────────────────────────────────
    if (status == 'renewal_bike_checked') {
      final isPersonnel = _renewal?['user_type'] == 'personnel';
      if (!isPersonnel) return const SizedBox.shrink();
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
                    builder: (_) => RenewalGsoReleaseScreenVersion2(
                      renewalApplicationId: widget.renewalApplicationId,
                      userId: _renewal!['user_id'].toString(),
                      sessionId: widget.sessionId,
                      isPersonnel: _renewal!['user_type'] == 'personnel',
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
    if (status == 'active_renewal') {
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

    if (status == 'forwarded_discipline' || status == 'forwarded_hrmo') {
      final office = status == 'forwarded_discipline'
          ? 'Discipline Office'
          : 'HRMO';
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.red.shade400, width: 1.5),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.gavel_rounded, color: Colors.red.shade700, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Please report to the $office immediately to resolve your case.',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.red.shade800,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      );
    }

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
    final isPersonnel = _renewal?['user_type'] == 'personnel';

    final afterMedical = [
      'renewal_medical_approved',
      'renewal_medical_reassessment',
      'renewal_medical_reassessment_approved',
      'renewal_medical_no_show',
      'renewal_bike_checked',
      'renewal_bike_returned',
      'renewal_bike_damage_reported',
      'renewal_bike_damaged',
      'renewal_pending_next_sem',
      'forwarded_discipline',
      'forwarded_hrmo',
      'suspended_1_semester',
      'terminated',
      'active_renewal',
    ];

    final List<_TimelineStep> steps;

    if (isPersonnel) {
      steps = [
        _TimelineStep(
          title: 'Renewal Submitted',
          subtitle: 'Application received',
          isCompleted: true,
          isCurrent: _cur('renewal_applied'),
          isRejected: false,
        ),
        _TimelineStep(
          title: 'HRMO Approval',
          subtitle: 'Human Resource Management Office',
          isCompleted: _done([
            'renewal_hrmo_approved',
            'renewal_medical_scheduled',
            ...afterMedical,
          ]),
          isCurrent: _cur('renewal_applied'),
          isRejected: _cur('renewal_hrmo_rejected'),
        ),
        _TimelineStep(
          title: 'Medical Evaluation',
          subtitle: 'Health Services Office',
          isCompleted: _done(afterMedical),
          isCurrent:
              _cur('renewal_hrmo_approved') ||
              _cur('renewal_medical_scheduled') ||
              _cur('renewal_medical_reassessment') ||
              _cur('renewal_medical_no_show'),
          isRejected: _cur('renewal_medical_rejected'),
        ),
        _TimelineStep(
          title: 'Bike Inspection at GSO',
          subtitle: 'General Services Office',
          isCompleted: _done(['renewal_bike_checked', 'active_renewal']),
          isCurrent:
              _cur('renewal_medical_approved') ||
              _cur('renewal_medical_reassessment_approved'),
          isRejected:
              _cur('renewal_bike_damage_reported') ||
              _cur('renewal_bike_damaged'),
        ),
        _TimelineStep(
          title: 'Renewal Active',
          subtitle: 'New 6-month period started',
          isCompleted: _cur('active_renewal'),
          isCurrent: _cur('renewal_bike_checked') || _cur('active_renewal'),
          isRejected:
              _cur('forwarded_hrmo') ||
              _cur('suspended_1_semester') ||
              _cur('terminated'),
          isLast: true,
        ),
      ];
    } else {
      steps = [
        _TimelineStep(
          title: 'Renewal Submitted',
          subtitle: 'Application received',
          isCompleted: true,
          isCurrent: _cur('renewal_applied'),
          isRejected: false,
        ),
        _TimelineStep(
          title: 'OSD Approval',
          subtitle: 'Office of Student Development',
          isCompleted: _done([
            'renewal_osd_approved',
            'renewal_medical_scheduled',
            ...afterMedical,
          ]),
          isCurrent: _cur('renewal_applied'),
          isRejected: _cur('renewal_osd_rejected'),
        ),
        _TimelineStep(
          title: 'Medical Evaluation',
          subtitle: 'Health Services Office',
          isCompleted: _done(afterMedical),
          isCurrent:
              _cur('renewal_osd_approved') ||
              _cur('renewal_medical_scheduled') ||
              _cur('renewal_medical_reassessment') ||
              _cur('renewal_medical_no_show'),
          isRejected: _cur('renewal_medical_rejected'),
        ),
        _TimelineStep(
          title: 'Return Bike to GSO',
          subtitle: 'General Services Office',
          isCompleted: _done(['renewal_pending_next_sem', 'active_renewal']),
          isCurrent:
              _cur('renewal_medical_approved') ||
              _cur('renewal_medical_reassessment_approved'),
          isRejected:
              _cur('renewal_bike_damage_reported') ||
              _cur('renewal_bike_damaged'),
        ),
        _TimelineStep(
          title: 'Renewal Active',
          subtitle: 'Claim bike at next semester',
          isCompleted: _cur('active_renewal'),
          isCurrent: _cur('renewal_pending_next_sem') || _cur('active_renewal'),
          isRejected:
              _cur('forwarded_discipline') ||
              _cur('suspended_1_semester') ||
              _cur('terminated'),
          isLast: true,
        ),
      ];
    }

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
      // NEW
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
        actions: [
          IconButton(
            icon: Icon(Icons.download_rounded, color: AppTheme.darkColor),
            tooltip: 'Download PDF',
            onPressed: () async {
              try {
                await Share.shareXFiles([XFile(pdfPath)], subject: title);
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Could not download PDF.'),
                    backgroundColor: AppTheme.redColor,
                  ),
                );
              }
            },
          ),
        ],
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
