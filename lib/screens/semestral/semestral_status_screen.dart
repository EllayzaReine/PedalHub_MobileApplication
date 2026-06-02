// lib/screens/semestral/semestral_status_screen.dart - PART 1 of 3
import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import '../../config/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../config/supabase_config.dart';
import '../../config/semestral_config.dart';
import '../main/main_navigation.dart';
import 'medical_appointment_booking_screen.dart';
import '../../providers/auth_provider.dart';
import 'package:provider/provider.dart';
import '../../services/semestral_pdf_generator.dart';
import 'reassessment_request_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/http.dart' as http;
import 'dart:io';
import 'dart:async';
import 'semestral_gso_release_screen.dart';
import 'package:path_provider/path_provider.dart';
import 'active_semestral_ride_screen.dart';

class SemestralStatusScreen extends StatefulWidget {
  final int applicationId;

  const SemestralStatusScreen({Key? key, required this.applicationId})
    : super(key: key);

  @override
  State<SemestralStatusScreen> createState() => _SemestralStatusScreenState();
}

class _SemestralStatusScreenState extends State<SemestralStatusScreen> {
  Map<String, dynamic>? _application;
  bool _isLoading = true;
  bool _initialLoad = true;
  bool _isPDFGenerating = false;
  DateTime? _lastPdfGeneratedAt;
  RealtimeChannel? _subscription;
  int _clinicClosingHour = 17; // fallback to 5PM if no clinic setting found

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
          table: 'borrowing_applications',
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

  Future<void> _checkReassessmentDenial() async {
    if (_application != null &&
        _application!['status'] == 'rejected_health' &&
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
          .from('borrowing_applications')
          .select('''
              *, 
              medical_appointments(*),
              physical_examinations(*)
            ''')
          .eq('id', widget.applicationId)
          .maybeSingle();

      print('🔍 Full application data: $response');
      print('🔍 Physical exams: ${response?['physical_examinations']}');
      print(
        '🔍 Physical exams count: ${(response?['physical_examinations'] as List?)?.length ?? 0}',
      );
      if (response?['physical_examinations'] != null) {
        final exams = response!['physical_examinations'] as List;
        for (var i = 0; i < exams.length; i++) {
          print(
            '🔍 Exam $i: is_reassessment=${exams[i]['is_reassessment']}, physician=${exams[i]['physician_name']}',
          );
        }
      }

      if (!mounted) return;
      setState(() {
        _application = response;
        _isLoading = false;
        _initialLoad = false;
      });

      // Fetch today's clinic closing hour
      final todayStr = DateTime.now().toIso8601String().split('T')[0];
      final closingResult = await SupabaseConfig.client.rpc(
        'get_clinic_closing_time',
        params: {'p_date': todayStr},
      );
      if (closingResult != null && mounted) {
        setState(() {
          _clinicClosingHour = int.parse(
            (closingResult as String).split(':')[0],
          );
        });
      }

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
        Map<String, dynamic>? physicalExam;
        final physicalExams =
            response['physical_examinations'] as List<dynamic>?;

        if (physicalExams != null && physicalExams.isNotEmpty) {
          try {
            physicalExam = physicalExams.firstWhere(
              (exam) => exam['is_reassessment'] == true,
            );
          } catch (e) {
            physicalExam = physicalExams.last;
          }
        }

        final hasAnyApproval =
            response['sdo_approval_date'] != null ||
            response['vice_approval_date'] != null ||
            physicalExam?['examination_date'] != null ||
            response['chancellor_approval_date'] != null ||
            response['released_at'] != null;

        if (hasAnyApproval) {
          print('🔄 Approval detected, regenerating PDF...');
          if (mounted) setState(() => _isPDFGenerating = true);
          try {
            // Only include GSO data if status is 'approved' or 'active'
            final currentStatus = response['status'] as String;
            final includeGSOData =
                currentStatus == 'approved' || currentStatus == 'active';

            final fullApprovalData = {
              'sdo_signature_url': response['sdo_signature_url']?.toString(),
              'sdo_signatory_name': response['sdo_signatory_name']?.toString(),
              'sdo_approval_date': response['sdo_approval_date']?.toString(),
              'sdo_remarks': response['sdo_remarks']?.toString(),
              'vice_signature_url': response['vice_signature_url']?.toString(),
              'vice_signatory_name': response['vice_signatory_name']
                  ?.toString(),
              'vice_approval_date': response['vice_approval_date']?.toString(),
              'weighted_score': response['weighted_score'],
              'physician_signature_url':
                  physicalExam?['physician_signature_url']?.toString(),
              'physician_name': physicalExam?['physician_name']?.toString(),
              'examination_date': physicalExam?['examination_date']?.toString(),
              'medical_remarks': physicalExam?['remarks']?.toString(),
              'is_fit_to_use_bike': physicalExam != null ? true : null,
              'chancellor_signature_url': response['chancellor_signature_url']
                  ?.toString(),
              'chancellor_signatory_name': response['chancellor_signatory_name']
                  ?.toString(),
              'chancellor_approval_date': response['chancellor_approval_date']
                  ?.toString(),
              // Only include GSO data after final approval
              'gso_signature_url': includeGSOData
                  ? response['gso_signature_url']?.toString()
                  : null,
              'receive_applicant': includeGSOData
                  ? response['receive_applicant']?.toString()
                  : null,
              'applicant_receipt_signature_url': includeGSOData
                  ? response['receive_applicant']?.toString()
                  : null,
              'gso_officer_name': includeGSOData
                  ? response['gso_officer_name']?.toString()
                  : null,
              'released_at': includeGSOData
                  ? response['released_at']?.toString()
                  : null,
              'assigned_bike_number': includeGSOData
                  ? response['assigned_bike_number']?.toString()
                  : null,
            };

            await _regeneratePDFWithApprovals(fullApprovalData);
            print('✅ PDF regenerated successfully');

            // ✅ Refresh local _application so _viewPDF gets the latest URL
            final refreshed = await SupabaseConfig.client
                .from('borrowing_applications')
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

      if (response != null && response['status'] == 'approved') {
        final existingSession = await SupabaseConfig.client
            .from('borrowing_sessions')
            .select('id')
            .eq('application_id', widget.applicationId)
            .eq('session_type', 'semestral')
            .maybeSingle();

        print('🔍 Checking if session exists: ${existingSession != null}');

        if (existingSession == null) {
          final prefs = await SharedPreferences.getInstance();
          final dialogKey = 'approved_dialog_shown_${widget.applicationId}';
          final hasShown = prefs.getBool(dialogKey) ?? false;

          if (!hasShown) {
            // Don't set flag here — set it only after successful session creation
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _showActiveCongratulationsDialog();
            });
          }
        } else {
          print('⏭️ Session already exists, skipping congratulations dialog');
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
    return status == 'rejected_sdo' ||
        status == 'rejected_vice' ||
        status == 'rejected_chancellor';
  }

  Future<void> _regeneratePDFWithApprovals(
    Map<String, dynamic> approvalData,
  ) async {
    try {
      final isPersonnel = _application!['employee_no'] != null;

      final formData = {
        'first_name': _application!['first_name'],
        'middle_name': _application!['middle_name'] ?? '',
        'last_name': _application!['last_name'],
        if (isPersonnel) 'employee_no': _application!['employee_no'],
        if (!isPersonnel) 'sr_code': _application!['sr_code'],
        'sex': _application!['gender'],
        'date_of_birth': _application!['date_of_birth'],
        'phone_number': _application!['phone_number'],
        'email_address': _application!['email_address'],
        if (isPersonnel) 'office': _application!['office'],
        if (!isPersonnel) 'college_program': _application!['college_program'],
        if (!isPersonnel)
          'gwa_last_semester':
              _application!['gwa_last_semester']?.toString() ?? '',
        if (!isPersonnel)
          'extracurricular_activities': _application!['extracurricular'],
        'home_address_house_no': _application!['home_address_house_no'] ?? '',
        'home_address_street': _application!['home_address_street'] ?? '',
        'home_address_barangay': _application!['home_address_barangay'] ?? '',
        'home_address_city': _application!['home_address_city'] ?? '',
        'home_address_province': _application!['home_address_province'] ?? '',
        'distance_from_campus': _application!['distance_from_campus'],
        'monthly_family_income':
            _application!['monthly_family_income']?.toString() ?? '',
        'intended_duration':
            _application!['intended_duration'] ??
            (isPersonnel ? 'Six (6) Months' : 'One Semester'),
        'signature_data': _application!['e_signature_url'],
      };

      final file =
          await SemestralApplicationPDFGenerator.generateApplicationPDF(
            controlNumber: _application!['control_number'] ?? 'N/A',
            formData: formData,
            approvalData: approvalData,
          );

      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final userId = authProvider.currentUser!.id;
      final pdfBytes = await file.readAsBytes();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fullName =
          '${_application!['first_name']}_${_application!['last_name']}'
              .replaceAll(' ', '_');
      final status = _application!['status'] as String;
      final fileName =
          '${fullName}_${_application!['control_number']}_${status}_$timestamp.pdf';
      final storagePath = 'semestral_applications/$userId/$fileName';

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
          .from('borrowing_applications')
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
                    Icons.info_outline,
                    color: AppTheme.greenLightColor,
                    size: 20,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'You can still use short-term bike borrowing!',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.greenLightColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 12),
            Text(
              'For your safety, semestral bike borrowing is not available at this time. Please contact Health Services for more information.',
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
              'Congratulations!',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'GSO has released your bike. You are now ready to start using it!',
              style: TextStyle(fontSize: 16, height: 1.5),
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
                      'You can now start using your assigned bike!',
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
            onPressed: () async {
              Navigator.pop(context);
              final navigator = Navigator.of(context);

              showDialog(
                context: context,
                barrierDismissible: false,
                builder: (dialogContext) => WillPopScope(
                  onWillPop: () async => false,
                  child: Dialog(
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
                          CircularProgressIndicator(color: AppTheme.redColor),
                          const SizedBox(height: 20),
                          Text(
                            'Setting up your ride...',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.darkColor,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Please wait while we prepare everything.',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppTheme.darkColor.withOpacity(0.5),
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );

              try {
                final authProvider = Provider.of<AuthProvider>(
                  context,
                  listen: false,
                );
                print('📝 Step 1: Starting setup process...');
                // Always use UTC to avoid timezone shift issues
                final now = DateTime.now().toUtc();

                print('📝 Creating borrowing session...');
                // Init config so test mode is fresh
                await SemestralConfig.initFromDB();

                // Always fetch fresh application data before creating session
                final freshApp = await SupabaseConfig.client
                    .from('borrowing_applications')
                    .select('*')
                    .eq('id', widget.applicationId)
                    .single();

                if (mounted) setState(() => _application = freshApp);

                final isPersonnel =
                    freshApp['employee_no'] != null ||
                    (freshApp['user_type'] as String? ?? 'student') ==
                        'personnel';
                // Compute correct end date based on mode
                final computedEndDate = SemestralConfig.calculateEndDate(
                  startDate: now,
                  isPersonnel: isPersonnel,
                );

                print('🕐 now (UTC): $now');
                print('🕐 computedEndDate (UTC): $computedEndDate');

                final sessionInsert = await SupabaseConfig.client
                    .from('borrowing_sessions')
                    .insert({
                      'user_id': authProvider.currentUser!.id,
                      'application_id': widget.applicationId,
                      'bike_id': freshApp['assigned_bike_id'],
                      'session_type': 'semestral',
                      'status': 'active',
                      'start_time': now.toIso8601String(),
                      'expected_return_time': computedEndDate.toIso8601String(),
                    })
                    .select()
                    .single();

                print('✅ Step 2: Session created: ${sessionInsert['id']}');
                // Mark dialog as shown only after successful session creation
                final prefs = await SharedPreferences.getInstance();
                await prefs.setBool(
                  'approved_dialog_shown_${widget.applicationId}',
                  true,
                );
                print('📝 Updating application status...');
                await SupabaseConfig.client
                    .from('borrowing_applications')
                    .update({
                      'status': 'active',
                      'bike_collected_at': now.toIso8601String(), // already UTC
                    })
                    .eq('id', widget.applicationId);

                print('✅ Step 3: Application status updated to active');

                print('📝 Generating complete PDF...');
                await _generateCompletePDFWithBikeReceived(now);
                print('✅ Step 4: Complete PDF generated');

                final bikeNumber =
                    _application!['assigned_bike_number']?.toString() ?? 'N/A';
                print('✅ Step 5: Bike number retrieved: $bikeNumber');

                navigator.pop();
                print('✅ Step 6: Processing dialog closed');

                await Future.delayed(Duration(milliseconds: 100));
                print('✅ Step 7: Navigating to Active Ride Screen');

                await navigator.pushAndRemoveUntil(
                  MaterialPageRoute(
                    builder: (_) => ActiveSemestralRideScreen(
                      sessionId: sessionInsert['id'],
                      bikeNumber: bikeNumber,
                      applicationId: widget.applicationId,
                      userId: SupabaseConfig.client.auth.currentUser!.id,
                    ),
                  ),
                  (route) => false,
                );

                print('✅ Step 8: Navigation complete');
              } catch (e, stackTrace) {
                print('❌ Error setting up ride: $e');
                print('❌ Stack trace: $stackTrace');
                print('❌ application data: ${_application}'); // ← add this

                try {
                  navigator.pop();
                } catch (_) {
                  print('⚠️ Processing dialog already closed');
                }

                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Error: ${e.toString()}'),
                      backgroundColor: AppTheme.redColor,
                      duration: Duration(seconds: 10),
                    ),
                  );

                  await navigator.pushAndRemoveUntil(
                    MaterialPageRoute(
                      builder: (_) => MainNavigation(initialIndex: 0),
                    ),
                    (route) => false,
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.redColor,
              minimumSize: Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'Start Using My Bike',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _generateCompletePDFWithBikeReceived(
    DateTime bikeReceivedTime,
  ) async {
    try {
      print('📄 Starting complete PDF generation with bike received data...');

      final fullApplicationData = await SupabaseConfig.client
          .from('borrowing_applications')
          .select('*')
          .eq('id', widget.applicationId)
          .single();

      final physicalExams = await SupabaseConfig.client
          .from('physical_examinations')
          .select('*')
          .eq('application_id', widget.applicationId)
          .order('created_at', ascending: false);

      Map<String, dynamic>? physicalExam;
      if (physicalExams.isNotEmpty) {
        try {
          physicalExam = physicalExams.firstWhere(
            (exam) => exam['is_reassessment'] == true,
          );
        } catch (e) {
          physicalExam = physicalExams.first;
        }
      }

      final bikeNumber = fullApplicationData['assigned_bike_number']
          ?.toString();

      final fullAddress =
          [
                fullApplicationData['home_address_house_no'],
                fullApplicationData['home_address_street'],
                fullApplicationData['home_address_barangay'],
                fullApplicationData['home_address_city'],
                fullApplicationData['home_address_province'],
              ]
              .where(
                (part) => part != null && part.toString().trim().isNotEmpty,
              )
              .join(', ');

      final startDate = bikeReceivedTime;
      final semesterEnd = fullApplicationData['semester_end'] != null
          ? DateTime.parse(fullApplicationData['semester_end'])
          : startDate.add(Duration(days: 120));

      final isPersonnel = fullApplicationData['employee_no'] != null;

      final formData = {
        'first_name': fullApplicationData['first_name'],
        'middle_name': fullApplicationData['middle_name'] ?? '',
        'last_name': fullApplicationData['last_name'],
        if (isPersonnel) 'employee_no': fullApplicationData['employee_no'],
        if (!isPersonnel) 'sr_code': fullApplicationData['sr_code'],
        'sex': fullApplicationData['gender'],
        'date_of_birth': fullApplicationData['date_of_birth'],
        'phone_number': fullApplicationData['phone_number'],
        'email_address': fullApplicationData['email_address'],
        if (isPersonnel) 'office': fullApplicationData['office'],
        if (!isPersonnel)
          'college_program': fullApplicationData['college_program'],
        if (!isPersonnel)
          'gwa_last_semester':
              fullApplicationData['gwa_last_semester']?.toString() ?? '',
        if (!isPersonnel)
          'extracurricular_activities': fullApplicationData['extracurricular'],
        'home_address_house_no':
            fullApplicationData['home_address_house_no'] ?? '',
        'home_address_street': fullApplicationData['home_address_street'] ?? '',
        'home_address_barangay':
            fullApplicationData['home_address_barangay'] ?? '',
        'home_address_city': fullApplicationData['home_address_city'] ?? '',
        'home_address_province':
            fullApplicationData['home_address_province'] ?? '',
        'distance_from_campus':
            fullApplicationData['distance_from_campus']?.toString() ?? '',
        'monthly_family_income':
            fullApplicationData['monthly_family_income']?.toString() ?? '',
        'intended_duration':
            fullApplicationData['intended_duration'] ??
            (isPersonnel ? 'Six (6) Months' : 'One Semester'),
        'signature_data': fullApplicationData['e_signature_url'],
      };

      final approvalData = {
        'sdo_signature_url': fullApplicationData['sdo_signature_url'],
        'sdo_signatory_name': fullApplicationData['sdo_signatory_name'],
        'sdo_approval_date': fullApplicationData['sdo_approval_date'],
        'sdo_remarks': fullApplicationData['sdo_remarks'],
        'vice_signature_url': fullApplicationData['vice_signature_url'],
        'vice_signatory_name': fullApplicationData['vice_signatory_name'],
        'vice_approval_date': fullApplicationData['vice_approval_date'],
        'weighted_score': fullApplicationData['weighted_score'],
        'physician_signature_url': physicalExam?['physician_signature_url'],
        'physician_name': physicalExam?['physician_name'],
        'examination_date': physicalExam?['examination_date'],
        'medical_remarks': physicalExam?['remarks'],
        'is_fit_to_use_bike': physicalExam != null ? true : null,
        'chancellor_signature_url':
            fullApplicationData['chancellor_signature_url'],
        'chancellor_signatory_name':
            fullApplicationData['chancellor_signatory_name'],
        'chancellor_approval_date':
            fullApplicationData['chancellor_approval_date'],
        'gso_signature_url': fullApplicationData['gso_signature_url'],
        'gso_officer_name': fullApplicationData['gso_officer_name'],
        'released_at': fullApplicationData['released_at'],
        'assigned_bike_number': bikeNumber,
        'applicant_receipt_signature_url':
            fullApplicationData['receive_applicant'] ??
            fullApplicationData['e_signature_url'],
        'applicant_full_name':
            '${fullApplicationData['first_name']} ${fullApplicationData['last_name']}'
                .toUpperCase(),
        'bike_received_at': bikeReceivedTime.toIso8601String(),
        'agreement_date': startDate.toIso8601String(),
        'agreement_month': _getMonthName(startDate.month),
        'agreement_day': startDate.day.toString(),
        'agreement_year': startDate.year.toString(),
        'campus_name': 'Alangilan',
        'campus_address':
            'Golden Country Homes, Barangay Alangilan, Batangas City, Batangas',
        'gso_head_name': fullApplicationData['gso_officer_name'],
        'applicant_name':
            '${fullApplicationData['first_name']} ${fullApplicationData['last_name']}',
        'applicant_address': fullAddress,
        'bike_plate_number': bikeNumber,
        'items_received_date': startDate.toIso8601String(),
        'borrowing_start_date': startDate.toIso8601String(),
        'borrowing_end_date': semesterEnd.toIso8601String(),
      };

      final file =
          await SemestralApplicationPDFGenerator.generateApplicationPDF(
            controlNumber: fullApplicationData['control_number'] ?? 'N/A',
            formData: formData,
            approvalData: approvalData,
          );

      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final userId = authProvider.currentUser!.id;
      final pdfBytes = await file.readAsBytes();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fullName =
          '${fullApplicationData['first_name']}_${fullApplicationData['last_name']}'
              .replaceAll(' ', '_');
      final fileName =
          '${fullName}_${fullApplicationData['control_number']}_complete_${timestamp}.pdf';
      final storagePath = 'semestral_applications/$userId/$fileName';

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

      final completePdfUrl = SupabaseConfig.client.storage
          .from('documents')
          .getPublicUrl(storagePath);

      _lastPdfGeneratedAt = DateTime.now();

      await SupabaseConfig.client
          .from('borrowing_applications')
          .update({'application_pdf_url': completePdfUrl})
          .eq('id', widget.applicationId);

      print(
        '✅ Complete PDF with bike received data generated and saved: $completePdfUrl',
      );
    } catch (e) {
      print('❌ Failed to generate complete PDF: $e');
      throw e;
    }
  }

  String _getMonthName(int month) {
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
    return months[month - 1];
  }

  // PART 3 of 3 - Remaining Methods & UI
  // Copy this after Part 2

  Future<void> _clearOldStatusCaches() async {
    final prefs = await SharedPreferences.getInstance();
    final currentStatus = _application!['status'] as String;

    const allStatuses = [
      'pending_sdo',
      'for_ranking',
      'for_appointment',
      'medical_scheduled',
      'fit_to_use',
      'for_release',
      'approved',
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

  void _showRescheduleDialog(Map<String, dynamic> currentAppointment) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.edit_calendar, color: Colors.blue.shade700),
            SizedBox(width: 8),
            Text('Change Appointment?'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Current Appointment:',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkColor.withOpacity(0.7),
              ),
            ),
            SizedBox(height: 8),
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  _buildAppointmentRow(
                    'Date',
                    _formatDate(currentAppointment['appointment_date']),
                  ),
                  _buildAppointmentRow(
                    'Time',
                    _formatTime(currentAppointment['appointment_time']),
                  ),
                ],
              ),
            ),
            SizedBox(height: 16),
            Text(
              'Would you like to reschedule your medical appointment? You can select a new date and time.',
              style: TextStyle(fontSize: 14, height: 1.4),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => MedicalAppointmentBookingScreen(
                    applicationId: widget.applicationId,
                    controlNumber: _application!['control_number'] ?? 'N/A',
                    isRescheduling: true,
                    currentAppointmentId: currentAppointment['id'],
                  ),
                ),
              ).then((_) => _loadApplicationStatus());
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue.shade600,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text('Reschedule'),
          ),
        ],
      ),
    );
  }

  // Future<bool> _checkIfAppointmentMissed() async {
  //   final appointments = _application!['medical_appointments'] as List?;
  //   if (appointments == null || appointments.isEmpty) return false;

  //   final appointment = appointments.first;
  //   final status = appointment['status'] as String;
  //   if (status == 'completed' || status == 'cancelled') return false;

  //   final apptDate = DateTime.parse(appointment['appointment_date']);
  //   final timeParts = (appointment['appointment_time'] as String).split(':');
  //   final now = DateTime.now();
  //   final today = DateTime(now.year, now.month, now.day);
  //   final apptDay = DateTime(apptDate.year, apptDate.month, apptDate.day);

  //   final isPastClinicHours = apptDay == today && now.hour >= 17;
  //   final isDatePassed = apptDay.isBefore(today);

  //   return isPastClinicHours || isDatePassed;
  // }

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
                    Icons.info_outline,
                    color: AppTheme.greenLightColor,
                    size: 20,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'You can still use short-term bike borrowing!',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.greenLightColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 12),
            Text(
              'This application will be moved to your ride history.',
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
          .from('borrowing_applications')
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
      case 'pending_sdo':
        return Colors.orange.shade300;
      case 'for_ranking':
        return Colors.orange.shade500;
      case 'for_appointment':
        return Colors.blue.shade500;
      case 'medical_scheduled':
        return Colors.blue.shade700;
      case 'fit_to_use':
        return Colors.lightGreen;
      case 'for_release':
        return Colors.lightGreen.shade700;
      case 'approved':
        return Colors.green;
      case 'active':
        return Colors.green.shade700;
      case 'rejected_sdo':
      case 'rejected_vice':
      case 'rejected_health':
      case 'rejected_chancellor':
        return Colors.red;
      case 'overdue':
        return const Color(0xFFDC2626);
      case 'terminated':
        return const Color(0xFF7F1D1D);
      case 'returned_terminated':
        return const Color(0xFF78716C);
      case 'cancelled':
        return AppTheme.redColor;
      case 'completed':
      case 'ride_completed':
        return Colors.grey;
      default:
        return AppTheme.darkColor;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'pending_sdo':
        return Icons.schedule;
      case 'for_ranking':
        return Icons.assessment;
      case 'for_appointment':
        return Icons.event_available;
      case 'medical_scheduled':
        return Icons.medical_services;
      case 'fit_to_use':
        return Icons.verified;
      case 'for_release':
        return Icons.inventory;
      case 'approved':
        return Icons.check_circle;
      case 'active':
        return Icons.directions_bike;
      case 'rejected_sdo':
      case 'rejected_vice':
      case 'rejected_health':
      case 'rejected_chancellor':
        return Icons.cancel;
      // New
      case 'overdue':
        return Icons.warning_amber_rounded;
      case 'terminated':
        return Icons.block_rounded;
      case 'returned_terminated':
        return Icons.check_circle_outline_rounded;
      case 'completed':
      case 'ride_completed':
        return Icons.done_all;
      default:
        return Icons.pending;
    }
  }

  String _getStatusMessage(String status) {
    switch (status) {
      case 'pending_sdo':
        return 'Your application has been submitted and is waiting for initial review by the Student Development Office (SDO).';
      case 'for_ranking':
        return 'Your application passed eligibility review and is now being ranked by the Vice Chancellor based on your qualifications.';
      case 'for_appointment':
        final appointments = _application!['medical_appointments'] as List?;
        if (appointments != null && appointments.isNotEmpty) {
          return 'Your medical appointment has been scheduled. Please wait for the health services evaluation to proceed.';
        }
        return 'Great news! Your application has been ranked. Please book your medical evaluation appointment to continue with the process.';
      case 'medical_scheduled':
        return 'Your medical appointment has been scheduled. Please attend on time for your health evaluation.';
      case 'fit_to_use':
        return 'Congratulations! You passed the medical evaluation. Your application is now awaiting final approval from the Chancellor.';
      case 'for_release':
        return 'The Chancellor has approved your application! Please visit the General Services Office (GSO) to collect your semestral bike. Bring a valid ID and this application form.';
      case 'approved':
        return 'All approvals completed! Congratsulations on being approved to use a semestral bike. Please collect your bike from GSO at your earliest convenience.';
      case 'active':
        return 'You are currently using your semestral bike. Enjoy your ride and use it responsibly!';
      case 'rejected_sdo':
        return 'Your application did not meet the eligibility requirements. Please contact the SDO office for detailed feedback and guidance.';
      case 'rejected_vice':
        return 'Your application was not selected during the ranking process. Please contact the Vice Chancellor\'s Office for more information.';
      case 'rejected_health':
        return 'You did not pass the medical evaluation requirements. Please contact Health Services for feedback and possible reapplication.';
      case 'rejected_chancellor':
        return 'Your application was not approved in the final review. Please contact the Chancellor\'s Office for more information.';
      case 'overdue':
        return 'Your borrowing period has ended and you have not returned the bike. '
            'Please return it to GSO immediately to avoid further action.';
      case 'terminated':
        return 'Your borrowing privilege has been flagged for termination due to failure '
            'to return the bike within the grace period. Return the bike and report to '
            'the Discipline Office (student) or HRMO (personnel) immediately.';
      case 'returned_terminated':
        return 'Your bike has been returned. However, a liability record has been filed. '
            'Please proceed to the Discipline Office (student) or HRMO (personnel) '
            'to process and resolve your liability.';
      case 'completed':
      case 'ride_completed':
        return 'Your semestral borrowing period has been completed. Thank you for using PedalHub responsibly!';
      default:
        return 'Processing your application...';
    }
  }

  String _getCurrentHandlingOffice(String status) {
    switch (status) {
      case 'pending_sdo':
        return 'Student Development Office (SDO)';
      case 'for_ranking':
        return 'Vice Chancellor\'s Office';
      case 'for_appointment':
        final appointments = _application!['medical_appointments'] as List?;
        if (appointments != null && appointments.isNotEmpty) {
          return 'Appointment Scheduled - Awaiting Evaluation';
        }
        return 'Action Required: Book Appointment';
      case 'medical_scheduled':
        return 'Health Services Office';
      case 'fit_to_use':
        return 'Chancellor\'s Office';
      case 'for_release':
        return 'General Services Office (GSO)';
      case 'approved':
        return 'Ready for Collection';
      case 'overdue':
        return 'Return Bike Immediately';
      case 'terminated':
        return 'Discipline Office / HRMO';
      case 'returned_terminated':
        return 'Pending Liability Resolution';
      case 'rejected_sdo':
        return 'Rejected by SDO';
      case 'rejected_vice':
        return 'Rejected by Vice Chancellor';
      case 'rejected_health':
        return 'Rejected by Health Services';
      case 'rejected_chancellor':
        return 'Rejected by Chancellor';
      default:
        return 'Processing';
    }
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'pending_sdo':
        return 'Pending SDO Review';
      case 'for_ranking':
        return 'Under Ranking Evaluation';
      case 'for_appointment':
        final appointments = _application!['medical_appointments'] as List?;
        if (appointments != null && appointments.isNotEmpty) {
          return 'Medical Appointment Booked';
        }
        return 'Book Medical Appointment';
      case 'medical_scheduled':
        return 'Medical Appointment Scheduled';
      case 'fit_to_use':
        return 'Medical Cleared';
      case 'for_release':
        return 'Go to GSO to Get Your Bike';
      case 'approved':
        return 'APPROVED - Collect Bike';
      case 'active':
        return 'ACTIVE';
      case 'rejected_sdo':
        return 'Not Approved by SDO';
      case 'rejected_vice':
        return 'Not Approved by Vice Chancellor';
      case 'rejected_health':
        return 'Not Approved by Health Services';
      case 'rejected_chancellor':
        return 'Not Approved by Chancellor';
      case 'overdue':
        return 'OVERDUE — Return Bike Now';
      case 'terminated':
        return 'TERMINATED — Report to Office';
      case 'returned_terminated':
        return 'Bike Returned — Liability Pending';
      case 'completed':
        return 'Completed';
      case 'ride_completed':
        return 'Ride Completed';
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

  // NEW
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
      case 'for_appointment':
        final appointments = _application!['medical_appointments'] as List?;
        if (appointments != null && appointments.isNotEmpty) {
          final appointment = appointments.first;
          final rescheduleCount = appointment['reschedule_count'] as int? ?? 0;
          final apptDate = DateTime.parse(appointment['appointment_date']);
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final apptDay = DateTime(apptDate.year, apptDate.month, apptDate.day);
          // Fetch clinic closing time dynamically
          final isPastClinicHours =
              apptDay == today && now.hour >= _clinicClosingHour;
          final isDatePassed = apptDay.isBefore(today);
          final isMissed =
              (isPastClinicHours || isDatePassed) &&
              appointment['status'] != 'completed' &&
              appointment['status'] != 'cancelled';

          if (isMissed && rescheduleCount >= 1) {
            return Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.redColor.withOpacity(0.07),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.redColor, width: 2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppTheme.redColor.withOpacity(0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.cancel,
                          color: AppTheme.redColor,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      // NEW
                      Expanded(
                        child: Text(
                          'Application Will Be Cancelled',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.redColor,
                          ),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 2,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'You missed your rescheduled medical appointment and have no remaining reschedule attempts. '
                    'Your application is being processed for cancellation. '
                    'Please visit the Medical Services Office for assistance.',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppTheme.redColor.withOpacity(0.85),
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            );
          }

          if (isMissed && rescheduleCount == 0) {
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
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.orange.withOpacity(0.2),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.event_busy,
                          color: Colors.orange.shade800,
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
                            color: Colors.orange.shade900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'It looks like you were unable to attend your scheduled medical evaluation. '
                    'You may reschedule one (1) more time. If you miss again, '
                    'your application will be automatically cancelled.',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.orange.shade800,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => MedicalAppointmentBookingScreen(
                              applicationId: widget.applicationId,
                              controlNumber:
                                  _application!['control_number'] ?? 'N/A',
                              isRescheduling: true,
                              currentAppointmentId: appointment['id'] as int,
                            ),
                          ),
                        ).then((_) => _loadApplicationStatus());
                      },
                      icon: const Icon(Icons.calendar_month, size: 20),
                      label: const Text(
                        'Reschedule Appointment',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange.shade700,
                        foregroundColor: Colors.white,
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

          // Not missed — show normal appointment card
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
                              'Appointment booked. Waiting for admin to update status after evaluation.',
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
              SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _showRescheduleDialog(appointment),
                icon: Icon(Icons.edit_calendar, size: 20),
                label: Text('Change Appointment Schedule'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.blue.shade700,
                  side: BorderSide(color: Colors.blue.shade700, width: 2),
                  minimumSize: Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          );
        } else {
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
                        'You need to book a medical appointment to proceed',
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
                  final controlNumber =
                      _application!['control_number'] ?? 'N/A';
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MedicalAppointmentBookingScreen(
                        applicationId: widget.applicationId,
                        controlNumber: controlNumber,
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
        }

      case 'medical_scheduled':
        final appointments = _application!['medical_appointments'] as List?;
        if (appointments != null && appointments.isNotEmpty) {
          final appointment = appointments.first;
          final rescheduleCount = appointment['reschedule_count'] as int? ?? 0;
          final apptDate = DateTime.parse(appointment['appointment_date']);
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final apptDay = DateTime(apptDate.year, apptDate.month, apptDate.day);
          final isPastClinicHours =
              apptDay == today && now.hour >= _clinicClosingHour;
          final isDatePassed = apptDay.isBefore(today);
          final isMissed =
              (isPastClinicHours || isDatePassed) &&
              appointment['status'] != 'completed' &&
              appointment['status'] != 'cancelled';

          if (isMissed && rescheduleCount >= 1) {
            return Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.redColor.withOpacity(0.07),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.redColor, width: 2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppTheme.redColor.withOpacity(0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.cancel,
                          color: AppTheme.redColor,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Application Will Be Cancelled',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.redColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'You missed your rescheduled medical appointment and have no remaining reschedule attempts. '
                    'Your application is being processed for cancellation. '
                    'Please visit the Medical Services Office for assistance.',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppTheme.redColor.withOpacity(0.85),
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            );
          }

          if (isMissed && rescheduleCount == 0) {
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
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.orange.withOpacity(0.2),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.event_busy,
                          color: Colors.orange.shade800,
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
                            color: Colors.orange.shade900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'It looks like you were unable to attend your scheduled medical evaluation. '
                    'You may reschedule one (1) more time. If you miss again, '
                    'your application will be automatically cancelled.',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.orange.shade800,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => MedicalAppointmentBookingScreen(
                              applicationId: widget.applicationId,
                              controlNumber:
                                  _application!['control_number'] ?? 'N/A',
                              isRescheduling: true,
                              currentAppointmentId: appointment['id'] as int,
                            ),
                          ),
                        ).then((_) => _loadApplicationStatus());
                      },
                      icon: const Icon(Icons.calendar_month, size: 20),
                      label: const Text(
                        'Reschedule Appointment',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange.shade700,
                        foregroundColor: Colors.white,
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

          // Not missed — show normal appointment card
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
                    _buildAppointmentRow('Location', 'Health Services Office'),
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
                              'Please arrive 10 minutes before your scheduled time',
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
              SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _showRescheduleDialog(appointment),
                icon: Icon(Icons.edit_calendar, size: 20),
                label: Text('Change Appointment Schedule'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.blue.shade700,
                  side: BorderSide(color: Colors.blue.shade700, width: 2),
                  minimumSize: Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          );
        }
        return SizedBox.shrink();

      case 'rejected_health':
        final reassessmentRequested =
            _application!['reassessment_requested'] as bool? ?? false;
        final reassessmentApproved =
            _application!['reassessment_approved'] as bool?;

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
                        color: AppTheme.darkColor,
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
        } else if (reassessmentApproved == null) {
          return Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.blue.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.blue, width: 2),
            ),
            child: Column(
              children: [
                Icon(Icons.hourglass_empty, color: Colors.blue, size: 48),
                SizedBox(height: 12),
                Text(
                  'Reassessment Request Pending',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Your request is being reviewed by the administration.',
                  style: TextStyle(fontSize: 14),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          );
        } else if (reassessmentApproved == true) {
          return Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.green.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.green, width: 2),
            ),
            child: Column(
              children: [
                Icon(Icons.check_circle, color: Colors.green, size: 48),
                SizedBox(height: 12),
                Text(
                  'Reassessment Approved!',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 16),
                Container(
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.whiteColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.green.withOpacity(0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.medical_services,
                            color: Colors.green,
                            size: 20,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Visit Health Services',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.darkColor,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 12),
                      _buildAppointmentRow('Clinic Hours', '8:00 AM - 5:00 PM'),
                      _buildAppointmentRow('Days', 'Monday - Friday'),
                      _buildAppointmentRow(
                        'Location',
                        'Health Services Office, BatStateU',
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 12),
                Container(
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.blue.withOpacity(0.3)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, color: Colors.blue, size: 20),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'You may visit the clinic anytime during office hours for your medical reassessment. No appointment booking required.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.darkColor.withOpacity(0.8),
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
        } else {
          return Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.red.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.red, width: 2),
            ),
            child: Column(
              children: [
                Icon(Icons.cancel, color: Colors.red, size: 48),
                SizedBox(height: 12),
                Text(
                  'Reassessment Request Denied',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                  ),
                ),
                SizedBox(height: 8),
                if (_application!['reassessment_remarks'] != null)
                  Text(
                    _application!['reassessment_remarks'],
                    style: TextStyle(fontSize: 14),
                    textAlign: TextAlign.center,
                  ),
              ],
            ),
          );
        }

      case 'fit_to_use':
        return Column(
          children: [
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.green.shade300, width: 2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.check_circle,
                        color: Colors.green.shade700,
                        size: 28,
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Awaiting Chancellor Approval',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.green.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 16),
                  _buildAppointmentRow(
                    'Next Step',
                    'Pending Chancellor Review',
                  ),
                  _buildAppointmentRow('Office Hours', '7:00 AM - 5:00 PM'),
                  SizedBox(height: 12),
                  Container(
                    padding: EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.orange.shade300),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline,
                          color: Colors.orange.shade700,
                          size: 20,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Your application has been medically cleared and is now awaiting final approval from the Chancellor\'s Office.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.orange.shade900,
                              height: 1.4,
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
                        'Please bring a valid ID and present your application form (PDF) when you arrive at GSO.',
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
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SemestralGsoReleaseScreen(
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

      case 'approved':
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

    return Scaffold(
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
                child:
                    // NEW
                    Text(
                      'Control No: $controlNumber',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.redColor,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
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
    );
  }

  Widget _buildApprovalTimeline() {
    final status = _application!['status'] as String;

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
          _buildTimelineItem(
            'Application Submitted',
            'Submitted to SDO',
            true,
            status == 'pending_sdo',
          ),
          _buildTimelineItem(
            'Eligibility Review',
            'SDO → Vice Chancellor',
            [
              'for_ranking',
              'for_appointment',
              'medical_scheduled',
              'fit_to_use',
              'for_release',
              'approved',
              'active',
              'rejected_vice',
              'rejected_health',
              'rejected_chancellor',
            ].contains(status),
            status == 'for_ranking',
            isRejected: status == 'rejected_sdo',
          ),
          _buildTimelineItem(
            'Medical Appointment',
            'Book & Attend Checkup',
            [
              'for_appointment',
              'medical_scheduled',
              'fit_to_use',
              'for_release',
              'approved',
              'active',
              'rejected_health',
              'rejected_chancellor',
            ].contains(status),
            status == 'for_appointment' || status == 'medical_scheduled',
            isRejected: status == 'rejected_vice',
          ),
          _buildTimelineItem(
            'Medical Evaluation',
            'Health Services Review',
            [
              'fit_to_use',
              'for_release',
              'approved',
              'active',
              'rejected_chancellor',
            ].contains(status),
            false,
            isRejected: status == 'rejected_health',
          ),
          _buildTimelineItem(
            'Chancellor Approval',
            'Final Authorization',
            ['for_release', 'approved', 'active'].contains(status),
            status == 'fit_to_use',
            isRejected: status == 'rejected_chancellor',
          ),
          _buildTimelineItem(
            'Ready for Collection',
            'Collect bike at GSO Office',
            ['approved', 'active'].contains(status),
            status == 'approved',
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
                // NEW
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
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2,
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
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2,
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
