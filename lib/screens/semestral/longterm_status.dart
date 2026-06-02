// lib/screens/semestral/semestral_status_screen.dart - PART 1 of 3
import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import '../../config/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../config/supabase_config.dart';
import '../main/main_navigation.dart';
import 'medical_appointment_booking_screen.dart';
import '../../providers/auth_provider.dart';
import 'package:provider/provider.dart';
import '../../services/longterm_pdf_generator.dart';
import 'reassessment_request_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/http.dart' as http;
import 'dart:io';
import 'dart:async';
import 'longterm_gso_release_screen.dart';
import 'package:path_provider/path_provider.dart';
import 'active_longterm_ride_screen.dart';

class LongTermStatusScreen extends StatefulWidget {
  final int applicationId;

  const LongTermStatusScreen({Key? key, required this.applicationId})
    : super(key: key);

  @override
  State<LongTermStatusScreen> createState() => LongTermStatusScreenState();
}

class LongTermStatusScreenState extends State<LongTermStatusScreen> {
  Map<String, dynamic>? _application;
  bool _isLoading = true;
  bool _initialLoad = true;
  bool _isPDFGenerating = false;
  DateTime? _lastPdfGeneratedAt;
  RealtimeChannel? _subscription;

  @override
  void initState() {
    super.initState();
    _loadApplicationStatus();
    _subscribeToStatusChanges();
  }

  void _subscribeToStatusChanges() {
    _subscription = SupabaseConfig.client
        .channel('application_${widget.applicationId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'borrowing_applications_version2',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: widget.applicationId,
          ),
          callback: (payload) {
            print('🔄 Realtime status update received');
            if (mounted) _loadApplicationStatus();
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    _subscription?.unsubscribe();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
  }

  String _monthName(DateTime dt) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return months[dt.month - 1];
  }

  Future<String?> _resolveBorrowingEndDate(
    Map<String, dynamic> response,
  ) async {
    // If already stored in DB, use it
    if (response['borrowing_end_date'] != null) {
      return response['borrowing_end_date'].toString();
    }

    final settings = await SupabaseConfig.client
        .from('system_settings')
        .select('is_test_mode, test_cycle_minutes')
        .single();

    final isTestMode = settings['is_test_mode'] == true;
    final startTime = response['gso_date_signed']?.toString();
    if (startTime == null) return null;

    final start = DateTime.parse(startTime);

    if (isTestMode) {
      final minutes = (settings['test_cycle_minutes'] as num).toInt();
      return start.add(Duration(minutes: minutes)).toIso8601String();
    }

    final userType = response['user_type']?.toString() ?? 'student';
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

  Future<Map<String, dynamic>> _getRejectionCountForDialog() async {
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final userId = authProvider.currentUser?.id;
      if (userId == null) return {'count': 1};
      final record = await SupabaseConfig.client
          .from('users')
          .select('rejection_count')
          .eq('id', userId)
          .maybeSingle();
      return {'count': (record?['rejection_count'] as int?) ?? 1};
    } catch (e) {
      return {'count': 1};
    }
  }

  Future<void> _checkReassessmentDenial() async {
    if (_application != null &&
        _application!['status'] == 'health_rejected' &&
        _application!['reassessment_requested'] == true &&
        _application!['reassessment_approved'] == false) {
      final prefs = await SharedPreferences.getInstance();
      final dialogKey = 'reassessment_denial_shown_${widget.applicationId}';
      final hasShown = prefs.getBool(dialogKey) ?? false;

      if (!hasShown) {
        await prefs.setBool(dialogKey, true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _showReassessmentDeniedDialog();
        });
      }
    }
  }

  Future<void> _loadApplicationStatus() async {
    if (_isPDFGenerating) return;

    // Cooldown: skip reload triggered within 10 seconds of a PDF generation
    if (_lastPdfGeneratedAt != null &&
        DateTime.now().difference(_lastPdfGeneratedAt!).inSeconds < 10) {
      return;
    }

    print('🔄 [STATUS SCREEN] Loading application status...');
    if (_initialLoad) {
      setState(() => _isLoading = true);
    }
    try {
      final response = await SupabaseConfig.client
          .from('borrowing_applications_version2')
          .select('*')
          .eq('id', widget.applicationId)
          .maybeSingle();

      if (response != null) {
        final appointments = await SupabaseConfig.client
            .from('medical_appointments_version2')
            .select('*')
            .eq('application_id', widget.applicationId)
            .order('created_at', ascending: false);
        response['medical_appointments_version2'] = appointments;

        final physicalExams = await SupabaseConfig.client
            .from('physical_examinations')
            .select('*')
            .eq('application_id', widget.applicationId)
            .order('created_at', ascending: false)
            .limit(1);
        print(
          '🔍 [STATUS SCREEN] Querying physical_examinations for application_id: ${widget.applicationId}',
        );
        print(
          '🔍 [STATUS SCREEN] physicalExams result count: ${physicalExams.length}',
        );
        response['physical_examination'] = physicalExams.isNotEmpty
            ? physicalExams.first
            : null;
        print(
          '🔍 [STATUS SCREEN] physician_signature_url: ${response['physical_examination']?['physician_signature_url']}',
        );
      }

      if (!mounted) return;
      setState(() {
        _application = response;
        _isLoading = false;
        _initialLoad = false;
      });

      print('✅ [STATUS SCREEN] Application loaded: ${response?['status']}');

      if (response != null) {
        await _clearOldStatusCaches();
      }

      print('✅ [STATUS SCREEN] Application loaded: ${response?['status']}');

      print(
        '🔍 [STATUS SCREEN] Is rejected? ${_isRejectedStatus(response?['status'] ?? '')}',
      );

      // Auto-generate PDF whenever there's approval data
      if (response != null) {
        // NEW
        final hasAnyApproval =
            response['hrmo_osd_date_signed'] != null ||
            response['vice_date_signed'] != null ||
            response['physical_examination'] != null ||
            response['gso_date_signed'] != null;

        if (hasAnyApproval) {
          print('🔄 Approval detected, regenerating PDF...');
          final authProvider = Provider.of<AuthProvider>(
            context,
            listen: false,
          );
          final userId = authProvider.currentUser!.id;
          if (mounted) setState(() => _isPDFGenerating = true);
          try {
            final currentStatus = response['status'] as String;
            final includeGSOData = [
              'active',
              'overdue',
              'terminated',
              'returned_terminated',
              'renewal_pending_next_sem',
              'completed',
            ].contains(currentStatus);
            final fullApprovalData = {
              'hrmo_osd_signature_url': response['hrmo_osd_signature']
                  ?.toString(),
              'hrmo_osd_signatory_name': response['hrmo_osd_name']?.toString(),
              'hrmo_osd_date_signed': response['hrmo_osd_date_signed']
                  ?.toString(),
              'vice_signature_url': response['vice_signature_url']?.toString(),
              'vice_signatory_name': response['vice_officer_name']?.toString(),
              'vice_approval_date': response['vice_date_signed']?.toString(),
              // NEW
              'physician_signature_url':
                  response['physical_examination']?['physician_signature_url']
                      ?.toString(),
              'physician_name':
                  response['physical_examination']?['physician_name']
                      ?.toString(),
              'examination_date':
                  response['physical_examination']?['examination_date']
                      ?.toString(),
              'medical_remarks': response['physical_examination']?['remarks']
                  ?.toString(),
              'is_fit_to_use_bike': response['physical_examination'] != null
                  ? true
                  : null,
              'gso_signature_url': includeGSOData
                  ? response['gso_signature_url']?.toString()
                  : null,
              'gso_officer_name': includeGSOData
                  ? response['gso_officer_name']?.toString()
                  : null,
              'gso_head_name': includeGSOData
                  ? response['gso_officer_name']?.toString()
                  : null,
              'hrmo_osd_remarks': response['hrmo_osd_remarks']?.toString(),
              'campus_name': response['campus']?.toString(),
              'campus_address': 'Alangilan, Batangas City, Batangas',
              'applicant_name':
                  '${response['first_name'] ?? ''} '
                          '${response['middle_name'] != null && response['middle_name'].toString().isNotEmpty ? response['middle_name'] + ' ' : ''}'
                          '${response['last_name'] ?? ''}'
                      .trim(),
              'applicant_full_name':
                  '${response['first_name'] ?? ''} '
                          '${response['middle_name'] != null && response['middle_name'].toString().isNotEmpty ? response['middle_name'] + ' ' : ''}'
                          '${response['last_name'] ?? ''}'
                      .trim()
                      .toUpperCase(),
              'applicant_address':
                  '${response['barangay'] ?? ''}, ${response['municipality'] ?? ''}, ${response['province'] ?? ''}',
              'agreement_month':
                  includeGSOData && response['gso_date_signed'] != null
                  ? _monthName(
                      DateTime.parse(response['gso_date_signed'].toString()),
                    )
                  : null,
              'agreement_day':
                  includeGSOData && response['gso_date_signed'] != null
                  ? DateTime.parse(
                      response['gso_date_signed'].toString(),
                    ).day.toString()
                  : null,
              'agreement_year':
                  includeGSOData && response['gso_date_signed'] != null
                  ? DateTime.parse(
                      response['gso_date_signed'].toString(),
                    ).year.toString()
                  : null,
              'final_applicant_signature_url': includeGSOData
                  ? response['final_applicant_signature_url']?.toString()
                  : null,
              'released_at': includeGSOData
                  ? response['gso_date_signed']?.toString()
                  : null,

              'decision_source': response['decision_source']
                  ?.toString(), // ← ADD THIS
              'current_status': response['status']?.toString(),

              // ADD THESE:
              'assigned_bike_number': includeGSOData
                  ? response['assigned_bike_number']?.toString()
                  : null,
              'borrowing_start_date': includeGSOData
                  ? response['gso_date_signed']?.toString()
                  : null,
              'borrowing_end_date': includeGSOData
                  ? await _resolveBorrowingEndDate(response)
                  : null,
              'items_received_date': includeGSOData
                  ? response['gso_date_signed']?.toString()
                  : null,
              'bike_plate_number': includeGSOData
                  ? response['assigned_bike_number']?.toString()
                  : null,
            };
            // Add this temporarily to debug
            print(
              '🔍 physical_examination: ${response['physical_examination']}',
            );
            print(
              '🔍 physician_signature_url: ${response['physical_examination']?['physician_signature_url']}',
            );
            await _regeneratePDFWithApprovals(fullApprovalData, userId);
            print('✅ PDF regenerated successfully');

            // ✅ Refresh local _application so _viewPDF gets the latest URL
            final refreshed = await SupabaseConfig.client
                .from('borrowing_applications_version2')
                .select('application_pdf_url')
                .eq('id', widget.applicationId)
                .single();
            if (mounted) {
              setState(() {
                _application!['application_pdf_url'] =
                    refreshed['application_pdf_url'];
              });
            }
          } catch (e) {
            print('❌ Failed to regenerate PDF: $e');
          } finally {
            if (mounted) setState(() => _isPDFGenerating = false);
          }
        }
      }

      await _checkReassessmentDenial();

      if (response != null && response['status'] == 'active') {
        final prefs = await SharedPreferences.getInstance();
        final dialogKey = 'lt_active_dialog_shown_${widget.applicationId}';
        final hasShown = prefs.getBool(dialogKey) ?? false;
        if (!hasShown) {
          await prefs.setBool(dialogKey, true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _showActiveCongratulationsDialog();
          });
        }
      }

      if (response != null && _isRejectedStatus(response['status'])) {
        final prefs = await SharedPreferences.getInstance();
        final dialogKey = 'rejection_dialog_shown_${widget.applicationId}';
        final hasShown = prefs.getBool(dialogKey) ?? false;

        print('🔍 [STATUS SCREEN] Has shown dialog before? $hasShown');

        if (!hasShown) {
          print('🚨 [STATUS SCREEN] SHOWING REJECTION DIALOG');
          await prefs.setBool(dialogKey, true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _showRejectionDialog();
          });
        } else {
          print(
            '⏭️ [STATUS SCREEN] Skipping dialog - already shown for this application',
          );
        }
      }
    } catch (e) {
      print('❌ Error loading status: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  bool _isRejectedStatus(String status) {
    // health_rejected excluded — user still has reassessment chance
    // popup only shows on truly final rejections
    return status == 'hrmo_rejected' ||
        status == 'osd_rejected' ||
        status == 'vice_rejected' ||
        status == 'health_reject_final';
  }

  Future<void> _regeneratePDFWithApprovals(
    Map<String, dynamic> approvalData,
    String userId,
  ) async {
    try {
      final isPersonnel =
          _application!['id_no'] != null &&
          _application!['user_type'] == 'personnel';

      final formData = {
        'first_name': _application!['first_name'],
        'middle_name': _application!['middle_name'] ?? '',
        'last_name': _application!['last_name'],
        if (isPersonnel) 'employee_no': _application!['id_no'],
        if (!isPersonnel) 'sr_code': _application!['id_no'],
        'sex': _application!['sex'],
        'date_of_birth': _application!['date_of_birth'],
        'phone_number': _application!['phone_number'],
        'email_address': _application!['email_address'],
        if (isPersonnel) 'office': _application!['college_office'],
        if (!isPersonnel) 'college_program': _application!['college_office'],
        if (!isPersonnel)
          'gwa_last_semester':
              _application!['gwa_last_semester']?.toString() ?? '',
        if (!isPersonnel)
          'extracurricular_activities': _application!['extracurricular'],
        'home_address_house_no': _application!['house_no'] ?? '',
        'home_address_street': _application!['street_name'] ?? '',
        'home_address_barangay': _application!['barangay'] ?? '',
        'home_address_city': _application!['municipality'] ?? '',
        'home_address_province': _application!['province'] ?? '',
        'distance_from_campus': _application!['distance_from_campus'],
        'monthly_family_income':
            _application!['family_income']?.toString() ?? '',
        'intended_duration':
            _application!['intended'] ??
            (isPersonnel ? 'Six (6) Months' : 'One Semester'),
        'signature_data': _application!['e_signature_url'],
      };

      final file =
          await SemestralApplicationPDFGenerator.generateApplicationPDF(
            controlNumber: _application!['control_number'] ?? 'N/A',
            formData: formData,
            approvalData: approvalData,
          );

      final pdfBytes = await file.readAsBytes();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fullName =
          '${_application!['first_name']}_${_application!['last_name']}'
              .replaceAll(' ', '_');
      final status = _application!['status'] as String;
      final fileName =
          '${fullName}_${_application!['control_number']}_${status}_$timestamp.pdf';
      final storagePath = 'borrowing_applications/$userId/$fileName';

      // Keep old URL for cleanup AFTER successful upload
      final oldPdfUrl = _application!['application_pdf_url'] as String?;

      // Upload new PDF FIRST
      await SupabaseConfig.client.storage
          .from('documents')
          .uploadBinary(
            storagePath,
            pdfBytes,
            fileOptions: FileOptions(
              contentType: 'application/pdf',
              upsert: true,
            ),
          );

      final updatedPdfUrl = SupabaseConfig.client.storage
          .from('documents')
          .getPublicUrl(storagePath);

      _lastPdfGeneratedAt = DateTime.now();

      // Update DB with new URL BEFORE deleting old file
      await SupabaseConfig.client
          .from('borrowing_applications_version2') // ✅ updated table
          .update({'application_pdf_url': updatedPdfUrl})
          .eq('id', widget.applicationId);

      print('✅ PDF regenerated and uploaded: $updatedPdfUrl');

      // Only now safe to delete old PDF — new one is already live
      if (oldPdfUrl != null && oldPdfUrl.isNotEmpty) {
        try {
          final uri = Uri.parse(oldPdfUrl);
          final pathSegments = uri.pathSegments;
          final bucketIndex = pathSegments.indexOf('documents');
          if (bucketIndex != -1 && bucketIndex < pathSegments.length - 1) {
            final oldPath = pathSegments.sublist(bucketIndex + 1).join('/');
            await SupabaseConfig.client.storage.from('documents').remove([
              oldPath,
            ]);
            print('✅ Old PDF deleted: $oldPath');
          }
        } catch (e) {
          print('⚠️ Failed to delete old PDF (non-critical): $e');
        }
      }
    } catch (e) {
      print('❌ Error regenerating PDF: $e');
      throw e; // Rethrow to be caught by caller
    }
  }

  // PART 2 of 3 - Dialog Methods
  // Copy this after Part 1

  void _showReassessmentDeniedDialog() {
    String? denialReason;
    if (_application!.containsKey('reassessment_remarks')) {
      denialReason = _application!['reassessment_remarks'] as String?;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.cancel, color: Colors.red, size: 32),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Reassessment Denied',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Unfortunately, your request for medical reassessment has not been approved.',
              style: TextStyle(fontSize: 15, height: 1.5),
            ),
            if (denialReason != null && denialReason.isNotEmpty) ...[
              SizedBox(height: 16),
              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(12),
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
                          size: 18,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Reason for Denial:',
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
                      denialReason,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.darkColor,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.red.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.block, color: Colors.red.shade700, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'All bike borrowing (short-term and long-term) is unavailable while your health evaluation result stands.',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.red.shade800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Please contact Health Services for more information.',
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.darkColor.withOpacity(0.6),
              ),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(
                  builder: (_) => MainNavigation(initialIndex: 0),
                ),
                (route) => false,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.redColor,
              minimumSize: Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'OK',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _showActiveCongratulationsDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Column(
          children: [
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.celebration, color: Colors.green, size: 48),
            ),
            SizedBox(height: 16),
            Text(
              'Bike Collected!',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Congratulations! Your long-term bike has been released by GSO. You are now an active borrower.',
              style: TextStyle(fontSize: 15, height: 1.5),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 16),
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.greenLightColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppTheme.greenLightColor.withOpacity(0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.directions_bike,
                    color: AppTheme.greenLightColor,
                    size: 20,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Ride safely and take care of your bike!',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.darkColor,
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
              Navigator.pop(context);
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(
                  builder: (_) => MainNavigation(initialIndex: 0),
                ),
                (route) => false,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.redColor,
              minimumSize: Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'Got it!',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _clearOldStatusCaches() async {
    final prefs = await SharedPreferences.getInstance();
    final currentStatus = _application!['status'] as String;

    const allStatuses = [
      'pending_application',
      'hrmo_approved',
      'osd_approved',
      'medical_scheduled',
      'vice_pending',
      'for_release',
      'active',
    ];
    for (var status in allStatuses) {
      if (status != currentStatus) {
        final key = 'pdf_generated_${widget.applicationId}_$status';
        await prefs.remove(key);
      }
    }

    print('✅ Cleared old status caches, kept: $currentStatus');
  }

  void _showRejectionDialog() {
    String? rejectionReason;
    if (_application!.containsKey('rejection_reason')) {
      rejectionReason = _application!['rejection_reason'] as String?;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.cancel, color: Colors.red, size: 32),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Application Not Approved',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Unfortunately, your application for semestral bike use has not been approved.',
              style: TextStyle(fontSize: 15, height: 1.5),
            ),
            if (rejectionReason != null && rejectionReason.isNotEmpty) ...[
              SizedBox(height: 16),
              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(12),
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
                          size: 18,
                        ),
                        SizedBox(width: 6),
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
                    SizedBox(height: 8),
                    Text(
                      rejectionReason,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.darkColor,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            SizedBox(height: 16),
            FutureBuilder<Map<String, dynamic>>(
              future: _getRejectionCountForDialog(),
              builder: (context, snapshot) {
                final count = (snapshot.data?['count'] as int?) ?? 1;
                final isPermanentlyBanned = count >= 2;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.red.withOpacity(0.3)),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isPermanentlyBanned
                                ? Icons.block
                                : Icons.warning_amber_rounded,
                            color: Colors.red.shade700,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              isPermanentlyBanned
                                  ? 'You have been permanently banned from all bike borrowing (2/2 rejections).'
                                  : 'Both short-term and long-term borrowing are unavailable while rejected. ($count/2 rejections — 1 more = permanent ban)',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.red.shade800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'This application will be moved to your history.',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.darkColor.withOpacity(0.6),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () async {
              print('👆 [STATUS SCREEN] OK button pressed');
              Navigator.pop(context);
              print('🏠 [STATUS SCREEN] Navigating to Ride History tab');
              await Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(
                  builder: (_) => MainNavigation(initialIndex: 0),
                ),
                (route) => false,
              );
              print('✅ [STATUS SCREEN] Navigation complete');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.redColor,
              minimumSize: Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'OK',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _viewPDF() async {
    if (_application == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Application data not available'),
          backgroundColor: AppTheme.redColor,
        ),
      );
      return;
    }

    // Always fetch latest URL from DB to avoid stale in-memory data
    String? currentPdfUrl = _application!['application_pdf_url'] as String?;
    try {
      final fresh = await SupabaseConfig.client
          .from('borrowing_applications_version2')
          .select('application_pdf_url')
          .eq('id', widget.applicationId)
          .single();
      currentPdfUrl = fresh['application_pdf_url'] as String?;
      // Update local state too
      if (mounted) {
        setState(() => _application!['application_pdf_url'] = currentPdfUrl);
      }
    } catch (e) {
      print('⚠️ Could not refresh PDF URL from DB: $e');
    }

    if (currentPdfUrl == null || currentPdfUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'PDF is being generated. Please try again in a moment.',
          ),
          backgroundColor: AppTheme.redColor,
        ),
      );
      return;
    }

    if (currentPdfUrl.isNotEmpty) {
      print('✅ Loading existing PDF from URL: $currentPdfUrl');
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: AppTheme.whiteColor,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.12),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Icon badge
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
                  'Fetching your application form…',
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
                    valueColor: AlwaysStoppedAnimation<Color>(
                      AppTheme.redColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      try {
        final uri = Uri.parse(currentPdfUrl);
        print('🔍 Fetching PDF from: ${uri.toString()}');
        final response = await http.get(
          uri,
          headers: {'Cache-Control': 'no-cache'},
        );
        print('📥 PDF Response status: ${response.statusCode}');

        if (response.statusCode == 200) {
          final output = await getTemporaryDirectory();
          final file = File(
            '${output.path}/temp_application_${widget.applicationId}.pdf',
          );
          await file.writeAsBytes(response.bodyBytes);

          Navigator.pop(context);

          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PDFViewerScreen(
                pdfPath: file.path,
                title: 'Application Form',
              ),
            ),
          );
        } else {
          throw Exception('Failed to download PDF');
        }
      } catch (e) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'PDF not available yet. Please wait for approval updates.',
            ),
            backgroundColor: AppTheme.redColor,
          ),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'PDF not available yet. Please wait for approval updates.',
          ),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'pending_application':
        return Colors.orange.shade300;
      case 'hrmo_approved':
      case 'osd_approved':
        return Colors.blue.shade400;
      case 'medical_scheduled':
        return Colors.blue.shade700;
      case 'vice_pending':
        return Colors.blue.shade400;
      case 'for_release':
        return Colors.lightGreen.shade700;
      case 'active':
        return Colors.green.shade700;
      case 'hrmo_rejected':
      case 'osd_rejected':
      case 'vice_rejected':
      // New:
      case 'health_rejected':
      case 'health_reject_final':
        return Colors.red;
      case 'reassessment_requested':
        return Colors.blue.shade400;
      case 'medical_no_show':
        return Colors.deepOrange.shade700;
      case 'for_reassessment':
        return Colors.teal.shade400;
      // NEW
      case 'renewal_pending_next_sem':
        return Colors.teal.shade600;
      case 'fit_to_use':
        return Colors.green.shade600;
      case 'waitlisted':
        return Colors.purple.shade400;
      case 'overdue':
        return const Color(0xFFDC2626);
      case 'terminated':
        return const Color(0xFF7F1D1D);
      case 'returned_terminated':
        return const Color(0xFF78716C);
      case 'completed':
        return Colors.grey;
      default:
        return AppTheme.darkColor;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'pending_application':
        return Icons.hourglass_empty;
      case 'hrmo_approved':
      case 'osd_approved':
        return Icons.event_available;
      case 'medical_scheduled':
        return Icons.medical_services;
      case 'vice_pending':
        return Icons.auto_awesome;
      case 'for_release':
        return Icons.inventory;
      case 'active':
        return Icons.directions_bike;
      case 'hrmo_rejected':
      case 'osd_rejected':
      case 'vice_rejected':
      // New:
      case 'health_rejected':
      case 'health_reject_final':
        return Icons.cancel;
      case 'reassessment_requested':
        return Icons.hourglass_empty;
      case 'medical_no_show':
        return Icons.event_busy;
      case 'for_reassessment':
        return Icons.medical_services;
      // NEW
      case 'renewal_pending_next_sem':
        return Icons.event_available_rounded;
      case 'fit_to_use':
        return Icons.check_circle;
      case 'waitlisted':
        return Icons.queue_rounded;

      case 'overdue':
        return Icons.warning_amber_rounded;
      case 'terminated':
        return Icons.block_rounded;
      case 'returned_terminated':
        return Icons.check_circle_outline_rounded;
      case 'completed':
        return Icons.done_all;
      default:
        return Icons.pending;
    }
  }

  String _getStatusMessage(String status) {
    final isPersonnel =
        (_application?['user_type'] as String? ?? 'student') == 'personnel';
    switch (status) {
      case 'pending_application':
        return isPersonnel
            ? 'Your application has been submitted and is awaiting review by the Human Resource Management Office (HRMO).'
            : 'Your application has been submitted and is awaiting review by the Office of Student Discipline (OSD).';
      case 'hrmo_approved':
        return 'Your application has been approved by HRMO. Please book a medical appointment to continue.';
      case 'osd_approved':
        return 'Your application has been approved by OSD. Please book a medical appointment to continue.';
      case 'medical_scheduled':
        return 'Your medical appointment has been scheduled. Please attend on time for your health evaluation.';
      case 'vice_pending':
        return 'There are currently no available bikes. Your application is now being reviewed by the Vice Chancellor for prioritization.';
      case 'for_release' when _application?['decision_source'] == 'SYSTEM':
        return 'Great news! Your application was automatically approved — the number of applicants did not exceed available bikes. Please visit the General Services Office (GSO) to collect your bike. Bring a valid ID.';
      case 'for_release':
        return 'Great news! You are cleared to collect your bike. Please visit the General Services Office (GSO) to get your bike. Bring a valid ID.';
      case 'active':
        return 'You are currently an active long-term borrower. Enjoy your bike and use it responsibly!';
      case 'hrmo_rejected':
        return 'Your application was not approved by HRMO. Please visit the HRMO office for more information.';
      case 'osd_rejected':
        return 'Your application was not approved by the Office of Student Discipline. Please contact OSD for more details.';
      case 'vice_rejected':
        return 'Unfortunately, your application was not selected in this round. The automated ranking system evaluated all eligible applicants and allocated available bikes to the top-ranked applicants. You may reapply in the next cycle.';
      // New:
      case 'renewal_pending_next_sem':
        return 'Your bike has been returned to GSO temporarily. '
            'Once the new semester starts, go to GSO to claim your bike again.';
      case 'health_rejected':
        return 'You did not pass the medical evaluation. You may request a reassessment below.';
      case 'health_reject_final':
        return 'Your health evaluation result is final. Bike borrowing is not available for you at this time. Please contact Health Services for more information.';
      case 'reassessment_requested':
        return 'Your request for reassessment has been submitted. Please wait while Health Services reviews your request.';
      case 'medical_no_show':
        return 'You did not attend your scheduled medical appointment. You may reschedule one time only. Failure to attend again will result in rejection.';
      case 'for_reassessment':
        return 'Your reassessment request has been approved. Please visit Health Services for your reassessment.';
      // NEW
      case 'fit_to_use':
        return 'You have been cleared by Health Services. Your application is being processed for bike assignment.';
      case 'waitlisted':
        final position = _application?['waitlist_position'] as int? ?? 0;
        return 'You are fully qualified but all bikes on your campus are currently allocated. '
            'You are #$position on the waitlist. The system will automatically allocate a bike to you '
            'once one becomes available. No action needed — you will be notified.';
      case 'overdue':
        return 'Your borrowing period has ended. Please return the bike to GSO immediately to avoid further action.';
      case 'terminated':
        return 'Your borrowing privilege has been terminated. Please return the bike to GSO and report to the ${isPersonnel ? 'HRMO' : 'Discipline Office'} immediately.';
      case 'returned_terminated':
        return 'Your bike has been returned. Please proceed to the ${isPersonnel ? 'HRMO' : 'Discipline Office'} to resolve your liability record.';
      case 'completed':
        return 'Your long-term borrowing period has been completed. Thank you for using PedalHub responsibly!';
      default:
        return 'Processing your application...';
    }
  }

  String _getCurrentHandlingOffice(String status) {
    final isPersonnel =
        (_application?['user_type'] as String? ?? 'student') == 'personnel';
    switch (status) {
      case 'pending_application':
        return isPersonnel
            ? 'Human Resource Management Office (HRMO)'
            : 'Office of Student Discipline (OSD)';
      case 'hrmo_approved':
      case 'osd_approved':
        return 'Action Required: Book Medical Appointment';
      case 'medical_scheduled':
        return 'Health Services Office';
      case 'vice_pending':
        return 'Automated Ranking in Progress';
      case 'renewal_pending_next_sem':
        return 'Waiting for New Semester';
      case 'for_release':
        return _application?['decision_source'] == 'SYSTEM'
            ? 'Auto-Approved by System'
            : 'General Services Office (GSO)';
      case 'active':
        return 'Active Borrower';
      case 'hrmo_rejected':
        return 'Rejected by HRMO';
      case 'osd_rejected':
        return 'Rejected by OSD';
      case 'vice_rejected':
        return 'Not Selected by Ranking System';
      // New:
      case 'health_rejected':
        return 'Rejected by Health Services';
      case 'health_reject_final':
        return 'Final Decision by Health Services';
      case 'reassessment_requested':
        return 'Health Services Office';
      case 'medical_no_show':
        return 'Health Services Office — Reschedule Required';
      case 'for_reassessment':
        return 'Health Services Office';
      // NEW
      case 'fit_to_use':
        return 'Awaiting Bike Assignment';
      case 'waitlisted':
        final position = _application?['waitlist_position'] as int? ?? 0;
        return 'Waitlist Position #$position';
      case 'overdue':
        return 'Return Bike Immediately';
      case 'terminated':
        return isPersonnel ? 'HRMO' : 'Discipline Office';
      case 'returned_terminated':
        return 'Pending Liability Resolution';
      default:
        return 'Processing';
    }
  }

  String _getStatusText(String status) {
    final isPersonnel =
        (_application?['user_type'] as String? ?? 'student') == 'personnel';
    switch (status) {
      case 'pending_application':
        return isPersonnel
            ? 'Waiting for HRMO Review'
            : 'Waiting for OSD Review';
      case 'hrmo_approved':
        return 'HRMO Approved — Book Medical Appointment';
      case 'osd_approved':
        return 'OSD Approved — Book Medical Appointment';
      case 'medical_scheduled':
        return 'Medical Appointment Scheduled';
      case 'vice_pending':
        return 'Automated Ranking — Processing';
      case 'for_release':
        return _application?['decision_source'] == 'SYSTEM'
            ? '✔ Auto-Approved — Go to GSO to Collect Your Bike'
            : 'Go to GSO to Collect Your Bike';
      case 'active':
        return 'Active — Currently Using Bike';
      case 'hrmo_rejected':
        return 'Not Approved by HRMO';
      case 'renewal_pending_next_sem':
        return 'Bike Reserved — Awaiting New Semester';
      case 'osd_rejected':
        return 'Not Approved by OSD';
      case 'vice_rejected':
        return 'Not Selected — Ranking System (Didn\'t Meet Ranking / Limited Bikes)';
      // New:
      case 'health_rejected':
        return 'Not Approved by Health Services';
      case 'health_reject_final':
        return 'Health Evaluation — Final Decision';
      case 'reassessment_requested':
        return 'Reassessment Request Submitted';
      case 'medical_no_show':
        return 'Medical Appointment Missed — Reschedule Required';
      case 'for_reassessment':
        return 'Approved for Reassessment';
      // NEW
      case 'fit_to_use':
        return 'Fit to Use — Awaiting Bike Assignment';
      case 'waitlisted':
        return 'On Waitlist — Awaiting Available Bike';
      case 'overdue':
        return 'OVERDUE — Return Bike Now';
      case 'terminated':
        return 'TERMINATED — Report to Office';
      case 'returned_terminated':
        return 'Bike Returned — Liability Pending';
      case 'completed':
        return 'Completed';
      default:
        return 'Processing';
    }
  }

  String _formatDate(String date) {
    final dt = DateTime.parse(date);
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
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  String _formatTime(String time) {
    final parts = time.split(':');
    if (parts.length >= 2) {
      int hour = int.parse(parts[0]);
      int minute = int.parse(parts[1]);
      String period = hour >= 12 ? 'PM' : 'AM';
      if (hour > 12) hour -= 12;
      if (hour == 0) hour = 12;
      return '$hour:${minute.toString().padLeft(2, '0')} $period';
    }
    return time;
  }

  Widget _buildAppointmentRow(String label, String value) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              '$label:',
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.darkColor.withOpacity(0.7),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkColor,
              ),
              softWrap: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _getActionButton(String status) {
    switch (status) {
      case 'hrmo_approved':
      case 'osd_approved':
        final appointments =
            _application!['medical_appointments_version2'] as List?;
        if (appointments != null && appointments.isNotEmpty) {
          final appointment = appointments.first;
          return Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.blue.shade300, width: 2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.event, color: Colors.blue.shade700, size: 24),
                    SizedBox(width: 8),
                    Text(
                      'Your Medical Appointment',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade700,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 16),
                _buildAppointmentRow(
                  'Date',
                  _formatDate(appointment['appointment_date']),
                ),
                _buildAppointmentRow(
                  'Time',
                  _formatTime(appointment['appointment_time']),
                ),
                _buildAppointmentRow(
                  'Location',
                  'Health Services Office, BatStateU',
                ),
                SizedBox(height: 12),
                Container(
                  padding: EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.amber.shade300),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline,
                        color: Colors.amber.shade700,
                        size: 18,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Appointment booked. Waiting for health services to update your status after evaluation.',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.amber.shade900,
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
        // No appointment booked yet
        return Column(
          children: [
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    color: Colors.blue.shade700,
                    size: 20,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Book a medical appointment to continue with your application.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.blue.shade700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => MedicalAppointmentBookingScreen(
                      applicationId: widget.applicationId,
                      controlNumber: _application!['control_number'] ?? 'N/A',
                    ),
                  ),
                ).then((_) => _loadApplicationStatus());
              },
              icon: Icon(Icons.calendar_today),
              label: Text('Book Medical Appointment'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue.shade600,
                minimumSize: Size(double.infinity, 50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        );

      case 'renewal_pending_next_sem':
        return _buildStatusActionCard(
          color: Colors.teal.shade600,
          icon: Icons.event_available_rounded,
          title: 'Bike Reserved at GSO',
          message:
              'Your bike is being held at GSO for the next semester. '
              'Once the new semester starts, tap "Long Term Borrowing" '
              'on the home screen to claim it.',
        );
      case 'medical_scheduled':
        final appointments =
            _application!['medical_appointments_version2'] as List?;
        if (appointments != null && appointments.isNotEmpty) {
          final appointment = appointments.first;
          // Parse date string directly to avoid UTC midnight offset bug
          final dateParts = (appointment['appointment_date'] as String).split(
            '-',
          );
          final apptDay = DateTime(
            int.parse(dateParts[0]),
            int.parse(dateParts[1]),
            int.parse(dateParts[2]),
          );
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final isDatePassed = apptDay.isBefore(today);
          // Parse appointment time e.g. "14:30:00"
          final timeParts = (appointment['appointment_time'] as String).split(
            ':',
          );
          final apptHour = int.tryParse(timeParts[0]) ?? 17;
          final apptMinute = timeParts.length > 1
              ? (int.tryParse(timeParts[1]) ?? 0)
              : 0;
          // Add 30-minute grace period after appointment time
          final apptDateTime = DateTime(
            apptDay.year,
            apptDay.month,
            apptDay.day,
            apptHour,
            apptMinute,
          );
          final gracePeriodEnd = apptDateTime.add(const Duration(minutes: 30));
          final isPastAppointmentTime =
              apptDay == today && now.isAfter(gracePeriodEnd);
          final isMissed =
              (isPastAppointmentTime || isDatePassed) &&
              appointment['status'] != 'completed' &&
              appointment['status'] != 'cancelled';
          if (isMissed) {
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
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.deepOrange.withOpacity(0.2),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.event_busy,
                          color: Colors.deepOrange.shade800,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'You Missed Your Medical Appointment',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Colors.deepOrange.shade900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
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
                            'This is your last chance to reschedule. Failure to attend again will result in rejection of your application.',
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
                            applicationId: widget.applicationId,
                            controlNumber:
                                _application!['control_number'] ?? 'N/A',
                            isRescheduling: true,
                            currentAppointmentId: appointment['id'] as int?,
                          ),
                        ),
                      ).then((_) => _loadApplicationStatus()),
                      icon: const Icon(Icons.calendar_today),
                      label: const Text(
                        'Reschedule Appointment',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.deepOrange.shade700,
                        minimumSize: const Size(double.infinity, 50),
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

          return Column(
            children: [
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.blue.shade300, width: 2),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.event,
                          color: Colors.blue.shade700,
                          size: 24,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Medical Appointment Details',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue.shade700,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 16),
                    _buildAppointmentRow(
                      'Date',
                      _formatDate(appointment['appointment_date']),
                    ),
                    _buildAppointmentRow(
                      'Time',
                      _formatTime(appointment['appointment_time']),
                    ),
                    _buildAppointmentRow(
                      'Location',
                      'Health Services Office, BatStateU',
                    ),
                    SizedBox(height: 12),
                    Container(
                      padding: EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.amber.shade300),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.warning_amber,
                            color: Colors.amber.shade700,
                            size: 18,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Please arrive 10 minutes before your scheduled time.',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.amber.shade900,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        }
        return SizedBox.shrink();

      case 'vice_pending':
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.blue.shade50,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.blue.shade300, width: 2),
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
                      Icons.auto_awesome,
                      color: Colors.blue.shade700,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Automated Ranking in Progress',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'The system is evaluating all eligible applicants based on financial need, distance, and application date. You will be notified of the result shortly.',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.blue.shade700,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.blue.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.leaderboard,
                      size: 14,
                      color: Colors.blue.shade800,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Pending Evaluation — Waiting for ranking result',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.blue.shade800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );

      case 'for_release':
        return Container(
          padding: EdgeInsets.all(20),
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
                    padding: EdgeInsets.all(10),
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
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Visit GSO to Collect Your Bike',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.green.shade800,
                      ),
                    ),
                  ),
                ],
              ),
              if (_application?['decision_source'] == 'SYSTEM') ...[
                SizedBox(height: 10),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.teal.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.teal.shade300),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.verified,
                        size: 16,
                        color: Colors.teal.shade700,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _application!['weighted_score'] != null
                                  ? '✔ Selected by Ranking System'
                                  : '✔ Auto-Approved — No Ranking Required',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Colors.teal.shade800,
                              ),
                            ),
                            Text(
                              _application!['weighted_score'] != null
                                  ? 'Score: ${_application!['weighted_score']} — Ranked within available bikes'
                                  : 'Applicants ≤ Available Bikes — System Processed',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.teal.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              SizedBox(height: 16),
              _buildAppointmentRow('Office', 'General Services Office (GSO)'),
              _buildAppointmentRow('Hours', '8:00 AM - 5:00 PM'),
              _buildAppointmentRow('Days', 'Monday - Friday'),
              SizedBox(height: 12),
              Container(
                padding: EdgeInsets.all(12),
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
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Bring a valid ID and show your application PDF when you arrive at GSO.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.amber.shade900,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => LongtermGsoReleaseScreen(
                        applicationId: widget.applicationId,
                        userId: _application!['user_id'].toString(),
                        controlNumber:
                            _application!['control_number']?.toString() ?? '',
                      ),
                    ),
                  ).then((_) => _loadApplicationStatus()),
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

      case 'medical_no_show':
        final noShowAppointments =
            _application!['medical_appointments_version2'] as List?;
        final noShowApptId = noShowAppointments?.isNotEmpty == true
            ? noShowAppointments!.first['id'] as int?
            : null;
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
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.deepOrange.withOpacity(0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.event_busy,
                      color: Colors.deepOrange.shade700,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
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
                        'This is your last chance to reschedule. Failure to attend again will result in rejection of your application.',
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
                        applicationId: widget.applicationId,
                        controlNumber: _application!['control_number'] ?? 'N/A',
                        isRescheduling: true,
                        currentAppointmentId: noShowApptId,
                      ),
                    ),
                  ).then((_) => _loadApplicationStatus()),
                  icon: const Icon(Icons.calendar_today),
                  label: const Text(
                    'Reschedule Appointment',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.deepOrange.shade700,
                    minimumSize: const Size(double.infinity, 50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );

      case 'health_rejected':
        final reassessmentRequested =
            _application!['reassessment_requested'] as bool? ?? false;
        if (!reassessmentRequested) {
          return Column(
            children: [
              Container(
                padding: EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.orange, width: 2),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.medical_services,
                      color: Colors.orange,
                      size: 48,
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Request Medical Reassessment',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    SizedBox(height: 8),
                    Text(
                      'You may request a reassessment if you believe the initial evaluation needs review.',
                      style: TextStyle(fontSize: 14),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ReassessmentRequestScreen(
                        applicationId: widget.applicationId,
                        controlNumber: _application!['control_number'] ?? 'N/A',
                      ),
                    ),
                  ).then((_) => _loadApplicationStatus());
                },
                icon: Icon(Icons.refresh),
                label: Text('Request Reassessment'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  minimumSize: Size(double.infinity, 50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          );
        }
        return _buildStatusActionCard(
          color: Colors.blue.shade600,
          icon: Icons.hourglass_empty,
          title: 'Reassessment Request Submitted',
          message:
              'Please wait while Health Services reviews your reassessment request.',
        );

      case 'reassessment_requested':
        return _buildStatusActionCard(
          color: Colors.blue.shade600,
          icon: Icons.hourglass_empty,
          title: 'Awaiting Review',
          message:
              'Health Services is reviewing your reassessment request. You will be notified once a decision is made.',
        );

      case 'for_reassessment':
        return Container(
          padding: EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.teal.shade50,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.teal.shade400, width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.teal.withOpacity(0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.medical_services,
                      color: Colors.teal.shade700,
                      size: 28,
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Walk-in Reassessment Approved',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.teal.shade800,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 16),
              _buildAppointmentRow('Clinic Hours', '8:00 AM - 5:00 PM'),
              _buildAppointmentRow('Days', 'Monday - Friday'),
              _buildAppointmentRow(
                'Location',
                'Health Services Office, BatStateU',
              ),
              SizedBox(height: 12),
              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline,
                      color: Colors.blue.shade700,
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'No appointment needed. Just walk in anytime during clinic hours for your reassessment.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.blue.shade900,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );

      case 'health_reject_final':
        return _buildStatusActionCard(
          color: Colors.red,
          icon: Icons.cancel,
          title: 'Final Decision',
          message:
              'Your health evaluation result is final and no further reassessment is allowed. Please contact Health Services for more information.',
        );

      case 'fit_to_use':
        return _buildStatusActionCard(
          color: Colors.green.shade600,
          icon: Icons.check_circle,
          title: 'Cleared by Health Services',
          message:
              'You have been declared fit to use a bike. Your application is now being processed for bike assignment.',
        );
      case 'overdue':
        return _buildStatusActionCard(
          color: const Color(0xFFDC2626),
          icon: Icons.assignment_return_rounded,
          title: 'Return Bike Immediately',
          message:
              'Your borrowing period has ended. Please go to GSO and return your bike now. '
              'Failure to return will result in termination of your borrowing privilege.',
        );

      case 'terminated':
        return _buildStatusActionCard(
          color: const Color(0xFF7F1D1D),
          icon: Icons.account_balance_rounded,
          title: 'Report to Office',
          message:
              'Please return your bike at GSO and report to the '
              '${_application!['employee_no'] != null ? 'HRMO' : 'Discipline Office'} '
              'immediately to address your account status.',
        );

      case 'returned_terminated':
        return _buildStatusActionCard(
          color: const Color(0xFF78716C),
          icon: Icons.account_balance_rounded,
          title: 'Proceed to Office for Liability Resolution',
          message:
              'Your bike has been returned. Please proceed to the '
              '${_application!['employee_no'] != null ? 'HRMO' : 'Discipline Office'} '
              'to process and resolve your liability record.',
        );

      // NEW
      case 'waitlisted':
        final position = _application?['waitlist_position'] as int? ?? 0;
        return _buildStatusActionCard(
          color: Colors.purple.shade400,
          icon: Icons.queue_rounded,
          title: 'You are on the Waitlist',
          message:
              'You are #$position in line. The system runs daily allocation — '
              'you will automatically move to "Ready for Collection" once a bike '
              'becomes available. Check back daily for updates.',
        );

      case 'active':
        return ElevatedButton.icon(
          onPressed: () async {
            final session = await SupabaseConfig.client
                .from('borrowing_sessions')
                .select('id')
                .eq('application_id', widget.applicationId)
                .eq('session_type', 'longterm')
                .maybeSingle();
            if (!mounted || session == null) return;
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ActiveLongTermRideScreen(
                  sessionId: session['id'] as int,
                  bikeNumber:
                      _application!['assigned_bike_number']?.toString() ??
                      'N/A',
                  applicationId: widget.applicationId,
                  userId: _application!['user_id'].toString(),
                ),
              ),
            ).then((_) => _loadApplicationStatus());
          },
          icon: const Icon(Icons.directions_bike),
          label: const Text(
            'View Active Ride Details',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.green.shade700,
            minimumSize: const Size(double.infinity, 50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );

      default:
        return SizedBox.shrink();
    }
  }

  Widget _buildStatusActionCard({
    required Color color,
    required IconData icon,
    required String title,
    required String message,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.4), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            message,
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.darkColor.withOpacity(0.8),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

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

    if (_application == null) {
      return Scaffold(
        backgroundColor: AppTheme.whiteColor,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 64, color: AppTheme.redColor),
              SizedBox(height: 16),
              Text('Application not found'),
              SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => MainNavigation()),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.redColor,
                ),
                child: Text('Go Home'),
              ),
            ],
          ),
        ),
      );
    }

    final status = _application!['status'] as String;
    final controlNumber = _application!['control_number'] ?? 'Processing...';
    final statusColor = _getStatusColor(status);
    final statusIcon = _getStatusIcon(status);
    final statusMessage = _getStatusMessage(status);
    final currentOffice = _getCurrentHandlingOffice(status);
    final hasPDF = _application!['application_pdf_url'] != null;
    final isRejected = _isRejectedStatus(status);

    // NEW
    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (!didPop) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => MainNavigation()),
            (route) => false,
          );
        }
      },
      child: Scaffold(
        backgroundColor: AppTheme.whiteColor,
        appBar: AppBar(
          backgroundColor: AppTheme.whiteColor,
          elevation: 0,
          automaticallyImplyLeading: false,
          title: Text(
            'Application Status',
            style: TextStyle(
              color: AppTheme.darkColor,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: RefreshIndicator(
          color: AppTheme.redColor,
          onRefresh: _loadApplicationStatus,
          child: SingleChildScrollView(
            padding: EdgeInsets.all(20),
            child: Column(
              children: [
                Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    color: isRejected
                        ? Colors.red.withOpacity(0.1)
                        : statusColor.withOpacity(0.1),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isRejected ? Colors.red : statusColor,
                      width: 3,
                    ),
                  ),
                  child: Icon(
                    statusIcon,
                    size: 64,
                    color: isRejected ? Colors.red : statusColor,
                  ),
                ),
                SizedBox(height: 24),
                Text(
                  isRejected
                      ? 'Application Not Approved'
                      : (status == 'overdue' ||
                            status == 'terminated' ||
                            status == 'returned_terminated')
                      ? 'Action Required'
                      : 'Application Submitted!',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 8),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppTheme.redColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Control No: $controlNumber',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.redColor,
                    ),
                  ),
                ),
                SizedBox(height: 32),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: statusColor, width: 2),
                  ),
                  child: Column(
                    children: [
                      Icon(statusIcon, size: 48, color: statusColor),
                      SizedBox(height: 12),
                      Text(
                        _getStatusText(status),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: statusColor,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: 8),
                      Text(
                        statusMessage,
                        style: TextStyle(
                          fontSize: 14,
                          color: AppTheme.darkColor,
                          height: 1.5,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: 12),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Status: $currentOffice',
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
                SizedBox(height: 24),
                _getActionButton(status),
                if (_getActionButton(status) is! SizedBox) SizedBox(height: 16),
                if (hasPDF)
                  OutlinedButton.icon(
                    onPressed: _isPDFGenerating ? null : _viewPDF,
                    icon: _isPDFGenerating
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.picture_as_pdf),
                    label: Text(
                      _isPDFGenerating
                          ? 'Generating PDF...'
                          : 'View Application Form (PDF)',
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.redColor,
                      side: BorderSide(color: AppTheme.redColor, width: 2),
                      minimumSize: Size(double.infinity, 50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                if (hasPDF) SizedBox(height: 16),
                TextButton.icon(
                  onPressed: () {
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(builder: (_) => MainNavigation()),
                      (route) => false,
                    );
                  },
                  icon: Icon(Icons.home),
                  label: Text('Go Back Home'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.darkColor.withOpacity(0.7),
                  ),
                ),
                SizedBox(height: 32),
                _buildApprovalTimeline(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildApprovalTimeline() {
    final status = _application!['status'] as String;
    final isPersonnel =
        (_application!['user_type'] as String? ?? 'student') == 'personnel';

    return Container(
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.whiteColor,
        borderRadius: BorderRadius.circular(12),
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
          SizedBox(height: 16),
          // NEW — add fit_to_use, waitlisted, reassessment statuses, health_reject_final
          _buildTimelineItem(
            isPersonnel ? 'HRMO Review' : 'OSD Review',
            'Eligibility Check',
            [
              'hrmo_approved',
              'osd_approved',
              'medical_scheduled',
              'vice_pending',
              'for_release',
              'active',
              'vice_rejected',
              'health_rejected',
              'fit_to_use',
              'waitlisted',
              'reassessment_requested',
              'for_reassessment',
              'health_reject_final',
            ].contains(status),
            status == 'pending_application',
            isRejected: status == 'hrmo_rejected' || status == 'osd_rejected',
          ),
          _buildTimelineItem(
            'Medical Appointment',
            'Book & Attend Checkup',
            [
              'fit_to_use',
              'reassessment_requested',
              'for_reassessment',
              'health_reject_final',
              'vice_pending',
              'waitlisted',
              'for_release',
              'active',
              'health_rejected',
            ].contains(status),
            status == 'hrmo_approved' ||
                status == 'osd_approved' ||
                status == 'medical_no_show' ||
                status == 'medical_scheduled',
            isRejected:
                status == 'health_rejected' || status == 'health_reject_final',
          ),
          // NEW — fit_to_use means ranking hasn't run yet, so it should be current (orange)
          _buildTimelineItem(
            'Automated Ranking',
            'System evaluates & assigns based on score',
            ['for_release', 'active', 'waitlisted'].contains(status),
            status == 'vice_pending' || status == 'fit_to_use',
            isRejected: status == 'vice_rejected',
          ),
          // NEW
          _buildTimelineItem(
            'Waitlist / Bike Assignment',
            'System allocates bike daily',
            ['for_release', 'active'].contains(status),
            status == 'waitlisted',
            isLast: false,
          ),
          _buildTimelineItem(
            'Ready for Collection',
            'Collect bike at GSO',
            status == 'active',
            status == 'for_release',
            isLast: true,
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineItem(
    String title,
    String subtitle,
    bool isCompleted,
    bool isCurrent, {
    bool isLast = false,
    bool isRejected = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: isRejected
                    ? Colors.red
                    : isCompleted
                    ? Colors.green
                    : isCurrent
                    ? Colors.orange
                    : AppTheme.darkColor.withOpacity(0.2),
                shape: BoxShape.circle,
                border: Border.all(
                  color: isRejected
                      ? Colors.red.shade700
                      : isCompleted || isCurrent
                      ? (isCompleted
                            ? Colors.green.shade700
                            : Colors.orange.shade700)
                      : AppTheme.darkColor.withOpacity(0.3),
                  width: 2,
                ),
              ),
              child: isRejected
                  ? Icon(Icons.close, size: 16, color: AppTheme.whiteColor)
                  : isCompleted
                  ? Icon(Icons.check, size: 18, color: AppTheme.whiteColor)
                  : isCurrent
                  ? Icon(
                      Icons.access_time,
                      size: 16,
                      color: AppTheme.whiteColor,
                    )
                  : null,
            ),
            if (!isLast)
              Container(
                width: 2,
                height: 50,
                color: isCompleted || isRejected
                    ? (isRejected ? Colors.red.withOpacity(0.4) : Colors.green)
                    : AppTheme.darkColor.withOpacity(0.2),
              ),
          ],
        ),
        SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: isLast ? 0 : 16, top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isCompleted || isCurrent || isRejected
                        ? FontWeight.w600
                        : FontWeight.normal,
                    color: isRejected
                        ? Colors.red
                        : isCompleted || isCurrent
                        ? AppTheme.darkColor
                        : AppTheme.darkColor.withOpacity(0.5),
                  ),
                ),
                Text(
                  isRejected ? 'Application stopped here' : subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: isRejected
                        ? Colors.red.withOpacity(0.7)
                        : (isCompleted || isCurrent
                                  ? AppTheme.darkColor
                                  : AppTheme.darkColor.withOpacity(0.5))
                              .withOpacity(0.7),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class PDFViewerScreen extends StatelessWidget {
  final String pdfPath;
  final String title;

  const PDFViewerScreen({Key? key, required this.pdfPath, required this.title})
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
        actions: [
          IconButton(
            icon: Icon(Icons.download, color: AppTheme.darkColor),
            tooltip: 'Save to Downloads',
            onPressed: () async {
              try {
                final downloadsDir = Directory('/storage/emulated/0/Download');
                final fileName =
                    'PedalHub_Application_${DateTime.now().millisecondsSinceEpoch}.pdf';
                final destFile = File('${downloadsDir.path}/$fileName');
                await File(pdfPath).copy(destFile.path);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Saved to Downloads/$fileName'),
                    backgroundColor: Colors.green.shade700,
                  ),
                );
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Failed to save: $e'),
                    backgroundColor: AppTheme.redColor,
                  ),
                );
              }
            },
          ),
        ],
      ),
      body: Container(
        margin: EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.whiteColor,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: AppTheme.darkColor.withOpacity(0.1),
              blurRadius: 10,
              offset: Offset(0, 5),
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
            onError: (error) => print('PDF View Error: $error'),
            onPageError: (page, error) =>
                print('PDF Page Error: $page - $error'),
          ),
        ),
      ),
    );
  }
}
