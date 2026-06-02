// // // lib/screens/semestral/semestral_status_screen.dart
// // import 'package:flutter/material.dart';
// // import 'package:flutter_pdfview/flutter_pdfview.dart';
// // import '../../config/app_theme.dart';
// // import 'package:shared_preferences/shared_preferences.dart';
// import '../../config/supabase_config.dart';
// // import 'medical_appointment_booking_screen.dart';
// // import '../../providers/auth_provider.dart';
// // import 'package:provider/provider.dart';
// // import '../../services/semestral_pdf_generator.dart';
// // import 'reassessment_request_screen.dart';
// // import 'package:supabase_flutter/supabase_flutter.dart';
// // import 'package:http/http.dart' as http;
// // import 'dart:io';
// // import 'package:path_provider/path_provider.dart';
// // import 'active_semestral_ride_screen.dart';

// // class SemestralStatusScreen extends StatefulWidget {
// //   final int applicationId;

// //   const SemestralStatusScreen({Key? key, required this.applicationId})
// //     : super(key: key);

// //   @override
// //   State<SemestralStatusScreen> createState() => _SemestralStatusScreenState();
// // }

// // class _SemestralStatusScreenState extends State<SemestralStatusScreen> {
// //   Map<String, dynamic>? _application;
// //   bool _isLoading = true;

// //   @override
// //   void initState() {
// //     super.initState();
// //     _loadApplicationStatus();
// //   }

// //   @override
// //   void didChangeDependencies() {
// //     super.didChangeDependencies();
// //     // Refresh status when navigating back to this screen
// //     if (mounted) {
// //       _loadApplicationStatus();
// //     }
// //   }

// //   Future<void> _checkReassessmentDenial() async {
// //     if (_application != null &&
// //         _application!['status'] == 'rejected_health' &&
// //         _application!['reassessment_requested'] == true &&
// //         _application!['reassessment_approved'] == false) {
// //       // Check if we've already shown the dialog for this denial
// //       final prefs = await SharedPreferences.getInstance();
// //       final dialogKey = 'reassessment_denial_shown_${widget.applicationId}';
// //       final hasShown = prefs.getBool(dialogKey) ?? false;

// //       if (!hasShown) {
// //         await prefs.setBool(dialogKey, true);
// //         WidgetsBinding.instance.addPostFrameCallback((_) {
// //           _showReassessmentDeniedDialog();
// //         });
// //       }
// //     }
// //   }

// //   Future<void> _loadApplicationStatus() async {
// //     print('🔄 [STATUS SCREEN] Loading application status...');

// //     setState(() => _isLoading = true);

// //     try {
// //       final response = await SupabaseConfig.client
// //           .from('borrowing_applications')
// //           .select('''
// //               *,
// //               medical_appointments(*),
// //               physical_examinations(*)
// //             ''')
// //           .eq('id', widget.applicationId)
// //           .maybeSingle();

// //       // ADD THESE DEBUG PRINTS
// //       print('🔍 Full application data: $response');
// //       print('🔍 Physical exams: ${response?['physical_examinations']}');
// //       print(
// //         '🔍 Physical exams count: ${(response?['physical_examinations'] as List?)?.length ?? 0}',
// //       );
// //       if (response?['physical_examinations'] != null) {
// //         final exams = response!['physical_examinations'] as List;
// //         for (var i = 0; i < exams.length; i++) {
// //           print(
// //             '🔍 Exam $i: is_reassessment=${exams[i]['is_reassessment']}, physician=${exams[i]['physician_name']}',
// //           );
// //         }
// //       }

// //       setState(() {
// //         _application = response;
// //         _isLoading = false;
// //       });

// //       print('✅ [STATUS SCREEN] Application loaded: ${response?['status']}');

// //       // Clear old PDF caches when status changes
// //       if (response != null) {
// //         await _clearOldStatusCaches();
// //       }

// //       print(
// //         '🔍 [STATUS SCREEN] Is rejected? ${_isRejectedStatus(response?['status'] ?? '')}',
// //       );

// //       // Auto-generate PDF if status changed
// //       if (response != null) {
// //         final shouldRegenerate = await _shouldRegeneratePDF();
// //         if (shouldRegenerate) {
// //           print('🔄 Status changed, auto-generating PDF...');
// //           try {
// //             await _generateAndSavePDF(showLoadingDialog: false);
// //             print('✅ PDF auto-generated successfully');
// //           } catch (e) {
// //             print('❌ Failed to auto-generate PDF: $e');
// //             // Don't show error to user, they can manually generate if needed
// //           }
// //         }
// //       }

// //       await _checkReassessmentDenial();

// //       // Check if status changed to 'approved' and show congratulations
// //       // Check if status changed to 'approved' and show congratulations
// //       if (response != null && response['status'] == 'approved') {
// //         // Check if a borrowing session already exists
// //         final existingSession = await SupabaseConfig.client
// //             .from('borrowing_sessions')
// //             .select('id')
// //             .eq('application_id', widget.applicationId)
// //             .eq('session_type', 'semestral')
// //             .maybeSingle();

// //         print('🔍 Checking if session exists: ${existingSession != null}');

// //         // Only show congratulations if NO session exists yet
// //         if (existingSession == null) {
// //           final prefs = await SharedPreferences.getInstance();
// //           final dialogKey = 'approved_dialog_shown_${widget.applicationId}';
// //           final hasShown = prefs.getBool(dialogKey) ?? false;

// //           if (!hasShown) {
// //             await prefs.setBool(dialogKey, true);
// //             WidgetsBinding.instance.addPostFrameCallback((_) {
// //               _showActiveCongratulationsDialog();
// //             });
// //           }
// //         } else {
// //           print('⏭️ Session already exists, skipping congratulations dialog');
// //         }
// //       }

// //       // Check if rejected and show dialog (only once per application)
// //       if (response != null && _isRejectedStatus(response['status'])) {
// //         final prefs = await SharedPreferences.getInstance();
// //         final dialogKey = 'rejection_dialog_shown_${widget.applicationId}';
// //         final hasShown = prefs.getBool(dialogKey) ?? false;

// //         print('🔍 [STATUS SCREEN] Has shown dialog before? $hasShown');

// //         if (!hasShown) {
// //           print('🚨 [STATUS SCREEN] SHOWING REJECTION DIALOG');
// //           await prefs.setBool(dialogKey, true);
// //           WidgetsBinding.instance.addPostFrameCallback((_) {
// //             _showRejectionDialog();
// //           });
// //         } else {
// //           print(
// //             '⏭️ [STATUS SCREEN] Skipping dialog - already shown for this application',
// //           );
// //         }
// //       }
// //     } catch (e) {
// //       print('❌ Error loading status: $e');
// //       setState(() => _isLoading = false);
// //     }
// //   }

// //   bool _isRejectedStatus(String status) {
// //     return status == 'rejected_sdo' ||
// //         status == 'rejected_vice' ||
// //         status == 'rejected_chancellor';
// //   }

// //   // Add this method after _loadApplicationStatus()
// //   String _getPDFCacheKey() {
// //     final status = _application!['status'] as String;

// //     // Return a cache key that includes the status
// //     // This ensures PDF regenerates when status changes to these specific statuses
// //     return 'pdf_generated_${widget.applicationId}_$status';
// //   }

// //   Future<bool> _shouldRegeneratePDF() async {
// //     final prefs = await SharedPreferences.getInstance();
// //     final status = _application!['status'] as String;
// //     final cacheKey = _getPDFCacheKey();
// //     final hasGenerated = prefs.getBool(cacheKey) ?? false;

// //     print('🔍 PDF Regeneration Check:');
// //     print('   - Status: $status');
// //     print('   - Cache Key: $cacheKey');
// //     print('   - Has Generated: $hasGenerated');

// //     // Statuses that should trigger regeneration when first reached
// //     const regenerationStatuses = [
// //       'for_ranking',
// //       'medical_scheduled',
// //       'fit_to_use',
// //       'for_release',
// //       'approved',
// //     ];

// //     // If we're at a regeneration status and haven't generated for this status yet
// //     if (regenerationStatuses.contains(status) && !hasGenerated) {
// //       print('   ✅ Should regenerate: Yes (new status)');
// //       return true;
// //     }

// //     print('   ⏭️ Should regenerate: No (already generated or pending_sdo)');
// //     return false;
// //   }

// //   Future<void> _markPDFAsGenerated() async {
// //     final prefs = await SharedPreferences.getInstance();
// //     final cacheKey = _getPDFCacheKey();
// //     await prefs.setBool(cacheKey, true);
// //   }

// //   void _showReassessmentDeniedDialog() {
// //     // Get reassessment remarks if available
// //     String? denialReason;
// //     if (_application!.containsKey('reassessment_remarks')) {
// //       denialReason = _application!['reassessment_remarks'] as String?;
// //     }

// //     showDialog(
// //       context: context,
// //       barrierDismissible: false,
// //       builder: (context) => AlertDialog(
// //         shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
// //         title: Row(
// //           children: [
// //             Container(
// //               padding: EdgeInsets.all(8),
// //               decoration: BoxDecoration(
// //                 color: Colors.red.withOpacity(0.1),
// //                 shape: BoxShape.circle,
// //               ),
// //               child: Icon(Icons.cancel, color: Colors.red, size: 32),
// //             ),
// //             SizedBox(width: 12),
// //             Expanded(
// //               child: Text(
// //                 'Reassessment Denied',
// //                 style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
// //               ),
// //             ),
// //           ],
// //         ),
// //         content: Column(
// //           mainAxisSize: MainAxisSize.min,
// //           crossAxisAlignment: CrossAxisAlignment.start,
// //           children: [
// //             Text(
// //               'Unfortunately, your request for medical reassessment has not been approved.',
// //               style: TextStyle(fontSize: 15, height: 1.5),
// //             ),

// //             // Denial Reason Section
// //             if (denialReason != null && denialReason.isNotEmpty) ...[
// //               SizedBox(height: 16),
// //               Container(
// //                 padding: EdgeInsets.all(12),
// //                 decoration: BoxDecoration(
// //                   color: Colors.red.withOpacity(0.05),
// //                   borderRadius: BorderRadius.circular(12),
// //                   border: Border.all(color: Colors.red.withOpacity(0.3)),
// //                 ),
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Row(
// //                       children: [
// //                         Icon(
// //                           Icons.info_outline,
// //                           color: Colors.red.shade700,
// //                           size: 18,
// //                         ),
// //                         SizedBox(width: 6),
// //                         Text(
// //                           'Reason for Denial:',
// //                           style: TextStyle(
// //                             fontSize: 13,
// //                             fontWeight: FontWeight.bold,
// //                             color: Colors.red.shade700,
// //                           ),
// //                         ),
// //                       ],
// //                     ),
// //                     SizedBox(height: 8),
// //                     Text(
// //                       denialReason,
// //                       style: TextStyle(
// //                         fontSize: 13,
// //                         color: AppTheme.darkColor,
// //                         height: 1.4,
// //                       ),
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //             ],

// //             SizedBox(height: 16),
// //             Container(
// //               padding: EdgeInsets.all(12),
// //               decoration: BoxDecoration(
// //                 color: AppTheme.greenLightColor.withOpacity(0.1),
// //                 borderRadius: BorderRadius.circular(12),
// //                 border: Border.all(
// //                   color: AppTheme.greenLightColor.withOpacity(0.3),
// //                 ),
// //               ),
// //               child: Row(
// //                 children: [
// //                   Icon(
// //                     Icons.info_outline,
// //                     color: AppTheme.greenLightColor,
// //                     size: 20,
// //                   ),
// //                   SizedBox(width: 8),
// //                   Expanded(
// //                     child: Text(
// //                       'You can still use short-term bike borrowing!',
// //                       style: TextStyle(
// //                         fontSize: 13,
// //                         fontWeight: FontWeight.w600,
// //                         color: AppTheme.greenLightColor,
// //                       ),
// //                     ),
// //                   ),
// //                 ],
// //               ),
// //             ),
// //             SizedBox(height: 12),
// //             Text(
// //               'For your safety, semestral bike borrowing is not available at this time. Please contact Health Services for more information.',
// //               style: TextStyle(
// //                 fontSize: 13,
// //                 color: AppTheme.darkColor.withOpacity(0.6),
// //               ),
// //             ),
// //           ],
// //         ),
// //         actions: [
// //           ElevatedButton(
// //             onPressed: () async {
// //               Navigator.pop(context); // Close dialog

// //               // Navigate to MainNavigation Home tab (index 0)
// //               await Navigator.pushAndRemoveUntil(
// //                 context,
// //                 MaterialPageRoute(
// //                   builder: (_) => MainNavigation(initialIndex: 0),
// //                 ),
// //                 (route) => false,
// //               );
// //             },
// //             style: ElevatedButton.styleFrom(
// //               backgroundColor: AppTheme.redColor,
// //               minimumSize: Size(double.infinity, 48),
// //               shape: RoundedRectangleBorder(
// //                 borderRadius: BorderRadius.circular(12),
// //               ),
// //             ),
// //             child: Text(
// //               'OK',
// //               style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   void _showActiveCongratulationsDialog() {
// //     showDialog(
// //       context: context,
// //       barrierDismissible: false,
// //       builder: (context) => AlertDialog(
// //         shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
// //         title: Column(
// //           children: [
// //             Container(
// //               padding: EdgeInsets.all(16),
// //               decoration: BoxDecoration(
// //                 color: Colors.green.withOpacity(0.1),
// //                 shape: BoxShape.circle,
// //               ),
// //               child: Icon(Icons.celebration, color: Colors.green, size: 48),
// //             ),
// //             SizedBox(height: 16),
// //             Text(
// //               'Congratulations!',
// //               style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
// //               textAlign: TextAlign.center,
// //             ),
// //           ],
// //         ),
// //         content: Column(
// //           mainAxisSize: MainAxisSize.min,
// //           children: [
// //             Text(
// //               'Your semestral bike has been approved by GSO!',
// //               style: TextStyle(fontSize: 16, height: 1.5),
// //               textAlign: TextAlign.center,
// //             ),
// //             SizedBox(height: 16),
// //             Container(
// //               padding: EdgeInsets.all(12),
// //               decoration: BoxDecoration(
// //                 color: AppTheme.greenLightColor.withOpacity(0.1),
// //                 borderRadius: BorderRadius.circular(12),
// //                 border: Border.all(
// //                   color: AppTheme.greenLightColor.withOpacity(0.3),
// //                 ),
// //               ),
// //               child: Row(
// //                 children: [
// //                   Icon(
// //                     Icons.directions_bike,
// //                     color: AppTheme.greenLightColor,
// //                     size: 20,
// //                   ),
// //                   SizedBox(width: 8),
// //                   Expanded(
// //                     child: Text(
// //                       'You can now start using your assigned bike!',
// //                       style: TextStyle(
// //                         fontSize: 13,
// //                         fontWeight: FontWeight.w600,
// //                         color: AppTheme.darkColor,
// //                       ),
// //                     ),
// //                   ),
// //                 ],
// //               ),
// //             ),
// //           ],
// //         ),
// //         actions: [
// //           ElevatedButton(
// //             onPressed: () async {
// //               Navigator.pop(context); // Close congratulations dialog first

// //               // Create a BuildContext that survives the async operations
// //               final navigator = Navigator.of(context);

// //               // Show processing dialog
// //               showDialog(
// //                 context: context,
// //                 barrierDismissible: false,
// //                 builder: (dialogContext) => WillPopScope(
// //                   onWillPop: () async => false,
// //                   child: Center(
// //                     child: Container(
// //                       padding: EdgeInsets.all(24),
// //                       decoration: BoxDecoration(
// //                         color: AppTheme.whiteColor,
// //                         borderRadius: BorderRadius.circular(12),
// //                       ),
// //                       child: Column(
// //                         mainAxisSize: MainAxisSize.min,
// //                         children: [
// //                           CircularProgressIndicator(color: AppTheme.redColor),
// //                           SizedBox(height: 16),
// //                           Text('Setting up your ride...'),
// //                           SizedBox(height: 8),
// //                           Text(
// //                             'Please wait',
// //                             style: TextStyle(
// //                               fontSize: 12,
// //                               color: AppTheme.darkColor.withOpacity(0.6),
// //                             ),
// //                           ),
// //                         ],
// //                       ),
// //                     ),
// //                   ),
// //                 ),
// //               );

// //               try {
// //                 final authProvider = Provider.of<AuthProvider>(
// //                   context,
// //                   listen: false,
// //                 );

// //                 print('📝 Step 1: Starting setup process...');

// //                 // Get current timestamp for session
// //                 final now = DateTime.now();

// //                 // ✅ STEP 1: Create borrowing session
// //                 print('📝 Creating borrowing session...');
// //                 final sessionInsert = await SupabaseConfig.client
// //                     .from('borrowing_sessions')
// //                     .insert({
// //                       'user_id': authProvider.currentUser!.id,
// //                       'application_id': widget.applicationId,
// //                       'bike_id': _application!['assigned_bike_id'],
// //                       'session_type': 'semestral',
// //                       'status': 'active',
// //                       'start_time': now.toIso8601String(),
// //                     })
// //                     .select()
// //                     .single();

// //                 print('✅ Step 2: Session created: ${sessionInsert['id']}');

// //                 // ✅ STEP 2: Update application status to active
// //                 print('📝 Updating application status...');
// //                 await SupabaseConfig.client
// //                     .from('borrowing_applications')
// //                     .update({
// //                       'status': 'active',
// //                       'bike_collected_at': now.toIso8601String(),
// //                     })
// //                     .eq('id', widget.applicationId);

// //                 print('✅ Step 3: Application status updated to active');

// //                 // ✅ STEP 3: Generate complete PDF with bike received data
// //                 print('📝 Generating complete PDF...');
// //                 await _generateCompletePDFWithBikeReceived(now);
// //                 print('✅ Step 4: Complete PDF generated');

// //                 // Get bike number
// //                 final bikeNumber =
// //                     _application!['assigned_bike_number']?.toString() ?? 'N/A';
// //                 print('✅ Step 5: Bike number retrieved: $bikeNumber');

// //                 // Close processing dialog
// //                 navigator.pop();
// //                 print('✅ Step 6: Processing dialog closed');

// //                 // Small delay to ensure dialog is fully closed
// //                 await Future.delayed(Duration(milliseconds: 100));

// //                 print('✅ Step 7: Navigating to Active Ride Screen');

// //                 // Navigate to Active Ride Screen
// //                 await navigator.pushAndRemoveUntil(
// //                   MaterialPageRoute(
// //                     builder: (_) => ActiveSemestralRideScreen(
// //                       sessionId: sessionInsert['id'],
// //                       bikeNumber: bikeNumber,
// //                       applicationId: widget.applicationId,
// //                     ),
// //                   ),
// //                   (route) => false,
// //                 );

// //                 print('✅ Step 8: Navigation complete');
// //               } catch (e, stackTrace) {
// //                 print('❌ Error setting up ride: $e');
// //                 print('❌ Stack trace: $stackTrace');

// //                 // Close processing dialog if still open
// //                 try {
// //                   navigator.pop();
// //                 } catch (_) {
// //                   print('⚠️ Processing dialog already closed');
// //                 }

// //                 // Show error
// //                 if (mounted) {
// //                   ScaffoldMessenger.of(context).showSnackBar(
// //                     SnackBar(
// //                       content: Text(
// //                         'Error setting up your ride: ${e.toString()}',
// //                       ),
// //                       backgroundColor: AppTheme.redColor,
// //                       duration: Duration(seconds: 5),
// //                     ),
// //                   );

// //                   // Navigate to home on error
// //                   await navigator.pushAndRemoveUntil(
// //                     MaterialPageRoute(
// //                       builder: (_) => MainNavigation(initialIndex: 0),
// //                     ),
// //                     (route) => false,
// //                   );
// //                 }
// //               }
// //             },
// //             style: ElevatedButton.styleFrom(
// //               backgroundColor: AppTheme.redColor,
// //               minimumSize: Size(double.infinity, 48),
// //               shape: RoundedRectangleBorder(
// //                 borderRadius: BorderRadius.circular(12),
// //               ),
// //             ),
// //             child: Text(
// //               'Start Using My Bike',
// //               style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   Future<void> _generateCompletePDFWithBikeReceived(
// //     DateTime bikeReceivedTime,
// //   ) async {
// //     try {
// //       print('📄 Starting complete PDF generation with bike received data...');

// //       // Fetch complete application data
// //       final fullApplicationData = await SupabaseConfig.client
// //           .from('borrowing_applications')
// //           .select('*')
// //           .eq('id', widget.applicationId)
// //           .single();

// //       // Fetch physical examination data
// //       final physicalExams = await SupabaseConfig.client
// //           .from('physical_examinations')
// //           .select('*')
// //           .eq('application_id', widget.applicationId)
// //           .order('created_at', ascending: false);

// //       Map<String, dynamic>? physicalExam;
// //       if (physicalExams.isNotEmpty) {
// //         try {
// //           physicalExam = physicalExams.firstWhere(
// //             (exam) => exam['is_reassessment'] == true,
// //           );
// //         } catch (e) {
// //           physicalExam = physicalExams.first;
// //         }
// //       }

// //       // Use assigned bike number directly
// //       final bikeNumber = fullApplicationData['assigned_bike_number']
// //           ?.toString();

// //       // Get full address
// //       final fullAddress =
// //           [
// //                 fullApplicationData['home_address_house_no'],
// //                 fullApplicationData['home_address_street'],
// //                 fullApplicationData['home_address_barangay'],
// //                 fullApplicationData['home_address_city'],
// //                 fullApplicationData['home_address_province'],
// //               ]
// //               .where(
// //                 (part) => part != null && part.toString().trim().isNotEmpty,
// //               )
// //               .join(', ');

// //       // Format dates - use bike received time
// //       final startDate = bikeReceivedTime;
// //       final semesterEnd = fullApplicationData['semester_end'] != null
// //           ? DateTime.parse(fullApplicationData['semester_end'])
// //           : startDate.add(Duration(days: 120));

// //       // Prepare form data
// //       final formData = {
// //         'first_name': fullApplicationData['first_name'],
// //         'middle_name': fullApplicationData['middle_name'] ?? '',
// //         'last_name': fullApplicationData['last_name'],
// //         'sr_code': fullApplicationData['sr_code'],
// //         'sex': fullApplicationData['gender'],
// //         'date_of_birth': fullApplicationData['date_of_birth'],
// //         'phone_number': fullApplicationData['phone_number'],
// //         'email_address': fullApplicationData['email_address'],
// //         'college_program': fullApplicationData['college_program'],
// //         'gwa_last_semester':
// //             fullApplicationData['gwa_last_semester']?.toString() ?? '',
// //         'extracurricular_activities': fullApplicationData['extracurricular'],
// //         'home_address_house_no':
// //             fullApplicationData['home_address_house_no'] ?? '',
// //         'home_address_street': fullApplicationData['home_address_street'] ?? '',
// //         'home_address_barangay':
// //             fullApplicationData['home_address_barangay'] ?? '',
// //         'home_address_city': fullApplicationData['home_address_city'] ?? '',
// //         'home_address_province':
// //             fullApplicationData['home_address_province'] ?? '',
// //         'distance_from_campus':
// //             fullApplicationData['distance_from_campus']?.toString() ?? '',
// //         'monthly_family_income':
// //             fullApplicationData['monthly_family_income']?.toString() ?? '',
// //         'signature_data': fullApplicationData['e_signature_url'],
// //       };

// //       // Prepare complete approval data WITH bike received information
// //       final approvalData = {
// //         'sdo_signature_url': fullApplicationData['sdo_signature_url'],
// //         'sdo_signatory_name': fullApplicationData['sdo_signatory_name'],
// //         'sdo_approval_date': fullApplicationData['sdo_approval_date'],
// //         'sdo_remarks': fullApplicationData['sdo_remarks'],
// //         'vice_signature_url': fullApplicationData['vice_signature_url'],
// //         'vice_signatory_name': fullApplicationData['vice_signatory_name'],
// //         'vice_approval_date': fullApplicationData['vice_approval_date'],
// //         'weighted_score': fullApplicationData['weighted_score'],
// //         'physician_signature_url': physicalExam?['physician_signature_url'],
// //         'physician_name': physicalExam?['physician_name'],
// //         'examination_date': physicalExam?['examination_date'],
// //         'medical_remarks': physicalExam?['remarks'],
// //         'is_fit_to_use_bike': physicalExam != null ? true : null,
// //         'chancellor_signature_url':
// //             fullApplicationData['chancellor_signature_url'],
// //         'chancellor_signatory_name':
// //             fullApplicationData['chancellor_signatory_name'],
// //         'chancellor_approval_date':
// //             fullApplicationData['chancellor_approval_date'],
// //         'gso_signature_url': fullApplicationData['gso_signature_url'],
// //         'gso_officer_name': fullApplicationData['gso_officer_name'],
// //         'released_at': fullApplicationData['released_at'],
// //         'assigned_bike_number': bikeNumber,

// //         // ✅ CRITICAL: Include bike received data for "Received By" section
// //         'applicant_receipt_signature_url':
// //             fullApplicationData['e_signature_url'],
// //         'applicant_full_name':
// //             '${fullApplicationData['first_name']} ${fullApplicationData['last_name']}'
// //                 .toUpperCase(),
// //         'bike_received_at': bikeReceivedTime
// //             .toIso8601String(), // ✅ This fills "Received By" section
// //         // Agreement page data
// //         'agreement_date': startDate.toIso8601String(),
// //         'agreement_month': _getMonthName(startDate.month),
// //         'agreement_day': startDate.day.toString(),
// //         'agreement_year': startDate.year.toString(),
// //         'campus_name': 'Alangilan',
// //         'campus_address':
// //             'Golden Country Homes, Barangay Alangilan, Batangas City, Batangas',
// //         'gso_head_name': fullApplicationData['gso_officer_name'],
// //         'applicant_name':
// //             '${fullApplicationData['first_name']} ${fullApplicationData['last_name']}',
// //         'applicant_address': fullAddress,
// //         'bike_plate_number': bikeNumber,
// //         'items_received_date': startDate.toIso8601String(),
// //         'borrowing_start_date': startDate.toIso8601String(),
// //         'borrowing_end_date': semesterEnd.toIso8601String(),
// //       };

// //       // Generate PDF
// //       final file =
// //           await SemestralApplicationPDFGenerator.generateApplicationPDF(
// //             controlNumber: fullApplicationData['control_number'] ?? 'N/A',
// //             formData: formData,
// //             approvalData: approvalData,
// //           );

// //       // Upload to Supabase
// //       final authProvider = Provider.of<AuthProvider>(context, listen: false);
// //       final userId = authProvider.currentUser!.id;
// //       final pdfBytes = await file.readAsBytes();
// //       final timestamp = DateTime.now().millisecondsSinceEpoch;
// //       final fullName =
// //           '${fullApplicationData['first_name']}_${fullApplicationData['last_name']}'
// //               .replaceAll(' ', '_');
// //       final fileName =
// //           '${fullName}_${fullApplicationData['control_number']}_complete_${timestamp}.pdf';
// //       final storagePath = 'semestral_applications/$userId/$fileName';

// //       await SupabaseConfig.client.storage
// //           .from('documents')
// //           .uploadBinary(
// //             storagePath,
// //             pdfBytes,
// //             fileOptions: FileOptions(
// //               contentType: 'application/pdf',
// //               upsert: true,
// //             ),
// //           );

// //       final completePdfUrl = SupabaseConfig.client.storage
// //           .from('documents')
// //           .getPublicUrl(storagePath);

// //       // Update database with complete PDF URL
// //       await SupabaseConfig.client
// //           .from('borrowing_applications')
// //           .update({'application_pdf_url': completePdfUrl})
// //           .eq('id', widget.applicationId);

// //       print(
// //         '✅ Complete PDF with bike received data generated and saved: $completePdfUrl',
// //       );
// //     } catch (e) {
// //       print('❌ Failed to generate complete PDF: $e');
// //       throw e;
// //     }
// //   }

// //   String _getMonthName(int month) {
// //     const months = [
// //       'January',
// //       'February',
// //       'March',
// //       'April',
// //       'May',
// //       'June',
// //       'July',
// //       'August',
// //       'September',
// //       'October',
// //       'November',
// //       'December',
// //     ];
// //     return months[month - 1];
// //   }

// //   Future<void> _clearOldStatusCaches() async {
// //     final prefs = await SharedPreferences.getInstance();
// //     final currentStatus = _application!['status'] as String;

// //     // All possible statuses
// //     const allStatuses = [
// //       'pending_sdo',
// //       'for_ranking',
// //       'for_appointment',
// //       'medical_scheduled',
// //       'fit_to_use',
// //       'for_release',
// //       'approved',
// //       'active',
// //     ];

// //     // Clear cache for all statuses except current one
// //     for (var status in allStatuses) {
// //       if (status != currentStatus) {
// //         final key = 'pdf_generated_${widget.applicationId}_$status';
// //         await prefs.remove(key);
// //       }
// //     }

// //     print('✅ Cleared old status caches, kept: $currentStatus');
// //   }

// //   void _showRescheduleDialog(Map<String, dynamic> currentAppointment) {
// //     showDialog(
// //       context: context,
// //       builder: (context) => AlertDialog(
// //         shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
// //         title: Row(
// //           children: [
// //             Icon(Icons.edit_calendar, color: Colors.blue.shade700),
// //             SizedBox(width: 8),
// //             Text('Change Appointment?'),
// //           ],
// //         ),
// //         content: Column(
// //           mainAxisSize: MainAxisSize.min,
// //           crossAxisAlignment: CrossAxisAlignment.start,
// //           children: [
// //             Text(
// //               'Current Appointment:',
// //               style: TextStyle(
// //                 fontSize: 12,
// //                 fontWeight: FontWeight.bold,
// //                 color: AppTheme.darkColor.withOpacity(0.7),
// //               ),
// //             ),
// //             SizedBox(height: 8),
// //             Container(
// //               padding: EdgeInsets.all(12),
// //               decoration: BoxDecoration(
// //                 color: Colors.grey.shade100,
// //                 borderRadius: BorderRadius.circular(8),
// //               ),
// //               child: Column(
// //                 children: [
// //                   _buildAppointmentRow(
// //                     'Date',
// //                     _formatDate(currentAppointment['appointment_date']),
// //                   ),
// //                   _buildAppointmentRow(
// //                     'Time',
// //                     _formatTime(currentAppointment['appointment_time']),
// //                   ),
// //                 ],
// //               ),
// //             ),
// //             SizedBox(height: 16),
// //             Text(
// //               'Would you like to reschedule your medical appointment? You can select a new date and time.',
// //               style: TextStyle(fontSize: 14, height: 1.4),
// //             ),
// //           ],
// //         ),
// //         actions: [
// //           TextButton(
// //             onPressed: () => Navigator.pop(context),
// //             child: Text('Cancel'),
// //           ),
// //           ElevatedButton(
// //             onPressed: () {
// //               Navigator.pop(context); // Close dialog
// //               // Navigate to booking screen
// //               Navigator.push(
// //                 context,
// //                 MaterialPageRoute(
// //                   builder: (_) => MedicalAppointmentBookingScreen(
// //                     applicationId: widget.applicationId,
// //                     controlNumber: _application!['control_number'] ?? 'N/A',
// //                     isRescheduling: true, // Add this parameter
// //                     currentAppointmentId: currentAppointment['id'],
// //                   ),
// //                 ),
// //               ).then((_) => _loadApplicationStatus());
// //             },
// //             style: ElevatedButton.styleFrom(
// //               backgroundColor: Colors.blue.shade600,
// //               shape: RoundedRectangleBorder(
// //                 borderRadius: BorderRadius.circular(12),
// //               ),
// //             ),
// //             child: Text('Reschedule'),
// //           ),
// //         ],
// //       ),
// //     );
// //   }
// //   // Update the _showRejectionDialog method in _SemestralStatusScreenState

// //   void _showRejectionDialog() {
// //     // Get rejection reason - handle both Map and Model cases
// //     String? rejectionReason;
// //     if (_application!.containsKey('rejection_reason')) {
// //       rejectionReason = _application!['rejection_reason'] as String?;
// //     }

// //     showDialog(
// //       context: context,
// //       barrierDismissible: false,
// //       builder: (context) => AlertDialog(
// //         shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
// //         title: Row(
// //           children: [
// //             Container(
// //               padding: EdgeInsets.all(8),
// //               decoration: BoxDecoration(
// //                 color: Colors.red.withOpacity(0.1),
// //                 shape: BoxShape.circle,
// //               ),
// //               child: Icon(Icons.cancel, color: Colors.red, size: 32),
// //             ),
// //             SizedBox(width: 12),
// //             Expanded(
// //               child: Text(
// //                 'Application Not Approved',
// //                 style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
// //               ),
// //             ),
// //           ],
// //         ),
// //         content: Column(
// //           mainAxisSize: MainAxisSize.min,
// //           crossAxisAlignment: CrossAxisAlignment.start,
// //           children: [
// //             Text(
// //               'Unfortunately, your application for semestral bike use has not been approved.',
// //               style: TextStyle(fontSize: 15, height: 1.5),
// //             ),

// //             // Rejection Reason Section
// //             if (rejectionReason != null && rejectionReason.isNotEmpty) ...[
// //               SizedBox(height: 16),
// //               Container(
// //                 padding: EdgeInsets.all(12),
// //                 decoration: BoxDecoration(
// //                   color: Colors.red.withOpacity(0.05),
// //                   borderRadius: BorderRadius.circular(12),
// //                   border: Border.all(color: Colors.red.withOpacity(0.3)),
// //                 ),
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Row(
// //                       children: [
// //                         Icon(
// //                           Icons.info_outline,
// //                           color: Colors.red.shade700,
// //                           size: 18,
// //                         ),
// //                         SizedBox(width: 6),
// //                         Text(
// //                           'Reason for Rejection:',
// //                           style: TextStyle(
// //                             fontSize: 13,
// //                             fontWeight: FontWeight.bold,
// //                             color: Colors.red.shade700,
// //                           ),
// //                         ),
// //                       ],
// //                     ),
// //                     SizedBox(height: 8),
// //                     Text(
// //                       rejectionReason,
// //                       style: TextStyle(
// //                         fontSize: 13,
// //                         color: AppTheme.darkColor,
// //                         height: 1.4,
// //                       ),
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //             ],

// //             SizedBox(height: 16),
// //             Container(
// //               padding: EdgeInsets.all(12),
// //               decoration: BoxDecoration(
// //                 color: AppTheme.greenLightColor.withOpacity(0.1),
// //                 borderRadius: BorderRadius.circular(12),
// //                 border: Border.all(
// //                   color: AppTheme.greenLightColor.withOpacity(0.3),
// //                 ),
// //               ),
// //               child: Row(
// //                 children: [
// //                   Icon(
// //                     Icons.info_outline,
// //                     color: AppTheme.greenLightColor,
// //                     size: 20,
// //                   ),
// //                   SizedBox(width: 8),
// //                   Expanded(
// //                     child: Text(
// //                       'You can still use short-term bike borrowing!',
// //                       style: TextStyle(
// //                         fontSize: 13,
// //                         fontWeight: FontWeight.w600,
// //                         color: AppTheme.greenLightColor,
// //                       ),
// //                     ),
// //                   ),
// //                 ],
// //               ),
// //             ),
// //             SizedBox(height: 12),
// //             Text(
// //               'This application will be moved to your ride history.',
// //               style: TextStyle(
// //                 fontSize: 13,
// //                 color: AppTheme.darkColor.withOpacity(0.6),
// //               ),
// //             ),
// //           ],
// //         ),
// //         actions: [
// //           ElevatedButton(
// //             onPressed: () async {
// //               print('👆 [STATUS SCREEN] OK button pressed');

// //               Navigator.pop(context); // Close dialog

// //               // Mark the dialog as shown
// //               print('🏠 [STATUS SCREEN] Navigating to Ride History tab');

// //               // Navigate to MainNavigation with Ride History tab (index 1)
// //               // Navigate to MainNavigation Home tab (index 0)
// //               await Navigator.pushAndRemoveUntil(
// //                 context,
// //                 MaterialPageRoute(
// //                   builder: (_) => MainNavigation(initialIndex: 0),
// //                 ),
// //                 (route) => false,
// //               );

// //               print('✅ [STATUS SCREEN] Navigation complete');
// //             },
// //             style: ElevatedButton.styleFrom(
// //               backgroundColor: AppTheme.redColor,
// //               minimumSize: Size(double.infinity, 48),
// //               shape: RoundedRectangleBorder(
// //                 borderRadius: BorderRadius.circular(12),
// //               ),
// //             ),
// //             child: Text(
// //               'OK',
// //               style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   Future<void> _viewPDF() async {
// //     if (_application == null) {
// //       ScaffoldMessenger.of(context).showSnackBar(
// //         SnackBar(
// //           content: Text('Application data not available'),
// //           backgroundColor: AppTheme.redColor,
// //         ),
// //       );
// //       return;
// //     }

// //     final status = _application!['status'] as String;
// //     final currentPdfUrl = _application!['application_pdf_url'] as String?;

// //     // Check if we should regenerate PDF
// //     final shouldRegenerate = await _shouldRegeneratePDF();

// //     print('🔍 PDF View Check:');
// //     print('   - Status: $status');
// //     print('   - Current PDF URL: $currentPdfUrl');
// //     print('   - Should Regenerate: $shouldRegenerate');

// //     // If PDF exists and we shouldn't regenerate, just fetch and display it
// //     // Check if PDF URL matches current status
// //     bool pdfMatchesStatus = false;
// //     if (currentPdfUrl != null && currentPdfUrl.isNotEmpty) {
// //       // Extract status from PDF filename
// //       // Format: NAME_CONTROLNUMBER_STATUS_TIMESTAMP.pdf
// //       final urlParts = currentPdfUrl.split('/').last;
// //       pdfMatchesStatus = urlParts.contains('_${status}_');
// //       print('🔍 PDF matches current status ($status): $pdfMatchesStatus');
// //     }

// //     // If PDF exists, matches status, and we shouldn't regenerate, just fetch and display it
// //     if (currentPdfUrl != null &&
// //         currentPdfUrl.isNotEmpty &&
// //         pdfMatchesStatus &&
// //         !shouldRegenerate) {
// //       print('✅ Loading existing PDF from URL');

// //       showDialog(
// //         context: context,
// //         barrierDismissible: false,
// //         builder: (context) => Center(
// //           child: Container(
// //             padding: EdgeInsets.all(24),
// //             decoration: BoxDecoration(
// //               color: AppTheme.whiteColor,
// //               borderRadius: BorderRadius.circular(12),
// //             ),
// //             child: Column(
// //               mainAxisSize: MainAxisSize.min,
// //               children: [
// //                 CircularProgressIndicator(color: AppTheme.redColor),
// //                 SizedBox(height: 16),
// //                 Text('Loading PDF...'),
// //               ],
// //             ),
// //           ),
// //         ),
// //       );

// //       try {
// //         // Download PDF from URL
// //         final response = await http.get(Uri.parse(currentPdfUrl));

// //         if (response.statusCode == 200) {
// //           final output = await getTemporaryDirectory();
// //           final file = File(
// //             '${output.path}/temp_application_${widget.applicationId}.pdf',
// //           );
// //           await file.writeAsBytes(response.bodyBytes);

// //           Navigator.pop(context); // Close loading dialog

// //           // Navigate to PDF viewer
// //           Navigator.push(
// //             context,
// //             MaterialPageRoute(
// //               builder: (_) => PDFViewerScreen(
// //                 pdfPath: file.path,
// //                 title: 'Application Form',
// //               ),
// //             ),
// //           );
// //         } else {
// //           throw Exception('Failed to download PDF');
// //         }
// //       } catch (e) {
// //         Navigator.pop(context); // Close loading dialog
// //         print('❌ Error loading PDF: $e');

// //         ScaffoldMessenger.of(context).showSnackBar(
// //           SnackBar(
// //             content: Text('Failed to load PDF. Generating new one...'),
// //             backgroundColor: AppTheme.redColor,
// //           ),
// //         );

// //         // Fall back to regenerating
// //         await _generateAndSavePDF();
// //       }
// //       return;
// //     }

// //     // Generate new PDF
// //     print('🔄 Generating new PDF');
// //     await _generateAndSavePDF();
// //   }

// //   // Extract PDF generation logic into separate method
// //   Future<void> _generateAndSavePDF({bool showLoadingDialog = true}) async {
// //     if (showLoadingDialog) {
// //       showDialog(
// //         context: context,
// //         barrierDismissible: false,
// //         builder: (context) => Center(
// //           child: Container(
// //             padding: EdgeInsets.all(24),
// //             decoration: BoxDecoration(
// //               color: AppTheme.whiteColor,
// //               borderRadius: BorderRadius.circular(12),
// //             ),
// //             child: Column(
// //               mainAxisSize: MainAxisSize.min,
// //               children: [
// //                 CircularProgressIndicator(color: AppTheme.redColor),
// //                 SizedBox(height: 16),
// //                 Text('Generating updated PDF...'),
// //               ],
// //             ),
// //           ),
// //         ),
// //       );

// //       try {
// //         // Prepare form data from application
// //         final formData = {
// //           'first_name': _application!['first_name'],
// //           'middle_name': _application!['middle_name'] ?? '',
// //           'last_name': _application!['last_name'],
// //           'sr_code': _application!['sr_code'],
// //           'sex': _application!['gender'],
// //           'date_of_birth': _application!['date_of_birth'],
// //           'phone_number': _application!['phone_number'],
// //           'email_address': _application!['email_address'],
// //           'college_program': _application!['college_program'],
// //           'gwa_last_semester':
// //               _application!['gwa_last_semester']?.toString() ?? '',
// //           'extracurricular_activities': _application!['extracurricular'],
// //           'home_address_house_no': _application!['home_address_house_no'] ?? '',
// //           'home_address_street': _application!['home_address_street'] ?? '',
// //           'home_address_barangay': _application!['home_address_barangay'] ?? '',
// //           'home_address_city': _application!['home_address_city'] ?? '',
// //           'home_address_province': _application!['home_address_province'] ?? '',
// //           'distance_from_campus': _application!['distance_from_campus'],
// //           'monthly_family_income':
// //               _application!['monthly_family_income']?.toString() ?? '',
// //           'signature_data':
// //               _application!['e_signature_url'], // This should be base64
// //         };

// //         // Get physical examination data
// //         Map<String, dynamic>? physicalExam;
// //         final physicalExams =
// //             _application!['physical_examinations'] as List<dynamic>?;
// //         print('🔍 Physical exams available: ${physicalExams?.length ?? 0}');

// //         if (physicalExams != null && physicalExams.isNotEmpty) {
// //           // First try to get reassessment
// //           try {
// //             physicalExam = physicalExams.firstWhere(
// //               (exam) => exam['is_reassessment'] == true,
// //             );
// //             print('✅ Found reassessment exam');
// //           } catch (e) {
// //             // If no reassessment, get the latest exam
// //             physicalExam = physicalExams.last;
// //             print('✅ Using latest exam (no reassessment)');
// //           }

// //           print(
// //             '🔍 Selected exam physician: ${physicalExam?['physician_name']}',
// //           );
// //           print(
// //             '🔍 Selected exam signature URL: ${physicalExam?['physician_signature_url']}',
// //           );
// //         }

// //         // Prepare approval data with proper null checks
// //         final approvalData = {
// //           'sdo_signature_url': _application!['sdo_signature_url']?.toString(),
// //           'sdo_signatory_name': _application!['sdo_signatory_name']?.toString(),
// //           'sdo_approval_date': _application!['sdo_approval_date']?.toString(),
// //           'sdo_remarks': _application!['sdo_remarks']?.toString(),
// //           'vice_signature_url': _application!['vice_signature_url']?.toString(),
// //           'vice_signatory_name': _application!['vice_signatory_name']
// //               ?.toString(),
// //           'vice_approval_date': _application!['vice_approval_date']?.toString(),
// //           'weighted_score': _application!['weighted_score'] != null
// //               ? (_application!['weighted_score'] as num).toDouble()
// //               : null,
// //           'physician_signature_url': physicalExam != null
// //               ? physicalExam['physician_signature_url']?.toString()
// //               : null,
// //           'physician_name': physicalExam != null
// //               ? physicalExam['physician_name']?.toString()
// //               : null,
// //           'examination_date': physicalExam != null
// //               ? physicalExam['examination_date']?.toString()
// //               : null,
// //           'medical_remarks': physicalExam != null
// //               ? physicalExam['remarks']?.toString()
// //               : null,
// //           'is_fit_to_use_bike': physicalExam != null ? true : null,
// //           'physician_license_number': physicalExam != null
// //               ? physicalExam['physician_license_number']?.toString()
// //               : null,
// //           'chancellor_signature_url': _application!['chancellor_signature_url']
// //               ?.toString(),
// //           'chancellor_signatory_name':
// //               _application!['chancellor_signatory_name']?.toString(),
// //           'chancellor_approval_date': _application!['chancellor_approval_date']
// //               ?.toString(),
// //           'gso_signature_url': _application!['gso_signature_url']?.toString(),
// //           'gso_officer_name': _application!['gso_officer_name']?.toString(),
// //           'released_at': _application!['released_at']?.toString(),
// //           'assigned_bike_number':
// //               _application!['assigned_bike_number']?.toString() ??
// //               _application!['bike_number']?.toString(),
// //           'applicant_receipt_signature_url': _application!['e_signature_url']
// //               ?.toString(),
// //           'applicant_full_name':
// //               '${_application!['first_name']} ${_application!['last_name']}'
// //                   .toUpperCase(),
// //           'bike_received_at': _application!['bike_received_at']?.toString(),
// //         };

// //         // Generate PDF
// //         final file =
// //             await SemestralApplicationPDFGenerator.generateApplicationPDF(
// //               controlNumber: _application!['control_number'] ?? 'N/A',
// //               formData: formData,
// //               approvalData: approvalData,
// //             );

// //         // Upload PDF to Supabase
// //         final authProvider = Provider.of<AuthProvider>(context, listen: false);
// //         final userId = authProvider.currentUser!.id;
// //         final pdfBytes = await file.readAsBytes();
// //         final timestamp = DateTime.now().millisecondsSinceEpoch;
// //         final fullName =
// //             '${_application!['first_name']}_${_application!['last_name']}'
// //                 .replaceAll(' ', '_');
// //         final status = _application!['status'] as String;
// //         final fileName =
// //             '${fullName}_${_application!['control_number']}_${status}_$timestamp.pdf';
// //         final storagePath = 'semestral_applications/$userId/$fileName';

// //         // Delete old PDF if exists
// //         final oldPdfUrl = _application!['application_pdf_url'] as String?;
// //         if (oldPdfUrl != null && oldPdfUrl.isNotEmpty) {
// //           try {
// //             // Extract path from URL
// //             final uri = Uri.parse(oldPdfUrl);
// //             final pathSegments = uri.pathSegments;
// //             final bucketIndex = pathSegments.indexOf('documents');
// //             if (bucketIndex != -1 && bucketIndex < pathSegments.length - 1) {
// //               final oldPath = pathSegments.sublist(bucketIndex + 1).join('/');
// //               await SupabaseConfig.client.storage.from('documents').remove([
// //                 oldPath,
// //               ]);
// //               print('✅ Old PDF deleted: $oldPath');
// //             }
// //           } catch (e) {
// //             print('⚠️ Failed to delete old PDF: $e');
// //           }
// //         }

// //         // Upload new PDF
// //         await SupabaseConfig.client.storage
// //             .from('documents')
// //             .uploadBinary(
// //               storagePath,
// //               pdfBytes,
// //               fileOptions: FileOptions(
// //                 contentType: 'application/pdf',
// //                 upsert: true,
// //               ),
// //             );

// //         final updatedPdfUrl = SupabaseConfig.client.storage
// //             .from('documents')
// //             .getPublicUrl(storagePath);

// //         // Update database with new PDF URL
// //         await SupabaseConfig.client
// //             .from('borrowing_applications')
// //             .update({'application_pdf_url': updatedPdfUrl})
// //             .eq('id', widget.applicationId);

// //         print('✅ PDF updated in database: $updatedPdfUrl');

// //         // Mark PDF as generated for this status
// //         await _markPDFAsGenerated();

// //         if (showLoadingDialog) {
// //           Navigator.pop(context); // Close loading dialog

// //           // Navigate to PDF viewer
// //           Navigator.push(
// //             context,
// //             MaterialPageRoute(
// //               builder: (_) => PDFViewerScreen(
// //                 pdfPath: file.path,
// //                 title: 'Application Form',
// //               ),
// //             ),
// //           );
// //         }
// //       } catch (e) {
// //         if (showLoadingDialog) {
// //           Navigator.pop(context); // Close loading dialog

// //           ScaffoldMessenger.of(context).showSnackBar(
// //             SnackBar(
// //               content: Text('Failed to generate PDF: ${e.toString()}'),
// //               backgroundColor: AppTheme.redColor,
// //             ),
// //           );
// //         }

// //         // Re-throw error if silent generation
// //         if (!showLoadingDialog) {
// //           throw e;
// //         }
// //       }
// //     }
// //   }

// //   Color _getStatusColor(String status) {
// //     switch (status) {
// //       case 'pending_sdo':
// //         return Colors.orange.shade300;
// //       case 'for_ranking':
// //         return Colors.orange.shade500;
// //       case 'for_appointment':
// //         return Colors.blue.shade500;
// //       case 'medical_scheduled':
// //         return Colors.blue.shade700;
// //       case 'fit_to_use':
// //         return Colors.lightGreen;
// //       case 'for_release':
// //         return Colors.lightGreen.shade700;
// //       case 'approved':
// //         return Colors.green;
// //       case 'active':
// //         return Colors.green.shade700;
// //       case 'rejected_sdo':
// //       case 'rejected_vice':
// //       case 'rejected_health':
// //       case 'rejected_chancellor':
// //         return Colors.red;
// //       case 'cancelled':
// //         return AppTheme.redColor;
// //       case 'completed':
// //         return Colors.grey;
// //       default:
// //         return AppTheme.darkColor;
// //     }
// //   }

// //   IconData _getStatusIcon(String status) {
// //     switch (status) {
// //       case 'pending_sdo':
// //         return Icons.schedule;
// //       case 'for_ranking':
// //         return Icons.assessment;
// //       case 'for_appointment':
// //         return Icons.event_available;
// //       case 'medical_scheduled':
// //         return Icons.medical_services;
// //       case 'fit_to_use':
// //         return Icons.verified;
// //       case 'for_release':
// //         return Icons.inventory;
// //       case 'approved':
// //         return Icons.check_circle;
// //       case 'active':
// //         return Icons.directions_bike;
// //       case 'rejected_sdo':
// //       case 'rejected_vice':
// //       case 'rejected_health':
// //       case 'rejected_chancellor':
// //         return Icons.cancel;
// //       case 'completed':
// //         return Icons.done_all;
// //       default:
// //         return Icons.pending;
// //     }
// //   }

// //   String _getStatusMessage(String status) {
// //     switch (status) {
// //       case 'pending_sdo':
// //         return 'Your application has been submitted and is waiting for initial review by the Student Development Office (SDO).';
// //       case 'for_ranking':
// //         return 'Your application passed eligibility review and is now being ranked by the Vice Chancellor based on your qualifications.';
// //       case 'for_appointment':
// //         final appointments = _application!['medical_appointments'] as List?;
// //         if (appointments != null && appointments.isNotEmpty) {
// //           return 'Your medical appointment has been scheduled. Please wait for the health services evaluation to proceed.';
// //         }
// //         return 'Great news! Your application has been ranked. Please book your medical evaluation appointment to continue with the process.';

// //       case 'medical_scheduled':
// //         return 'Your medical appointment has been scheduled. Please attend on time for your health evaluation.';
// //       case 'fit_to_use':
// //         return 'Congratulations! You passed the medical evaluation. Your application is now awaiting final approval from the Chancellor.';
// //       case 'for_release':
// //         return 'The Chancellor has approved your application!. Please go to GSO to collect your semestral bike soon.';
// //       case 'approved':
// //         return 'All approvals completed! Congratsulations on being approved to use a semestral bike. Please collect your bike from GSO at your earliest convenience.';
// //       case 'active':
// //         return 'You are currently using your semestral bike. Enjoy your ride and use it responsibly!';
// //       case 'rejected_sdo':
// //         return 'Your application did not meet the eligibility requirements. Please contact the SDO office for detailed feedback and guidance.';
// //       case 'rejected_vice':
// //         return 'Your application was not selected during the ranking process. Please contact the Vice Chancellor\'s Office for more information.';
// //       case 'rejected_health':
// //         return 'You did not pass the medical evaluation requirements. Please contact Health Services for feedback and possible reapplication.';
// //       case 'rejected_chancellor':
// //         return 'Your application was not approved in the final review. Please contact the Chancellor\'s Office for more information.';
// //       case 'completed':
// //         return 'Your semestral borrowing period has been completed. Thank you for using PedalHub responsibly!';
// //       default:
// //         return 'Processing your application...';
// //     }
// //   }

// //   String _getCurrentHandlingOffice(String status) {
// //     switch (status) {
// //       case 'pending_sdo':
// //         return 'Student Development Office (SDO)';
// //       case 'for_ranking':
// //         return 'Vice Chancellor\'s Office';
// //       case 'for_appointment':
// //         final appointments = _application!['medical_appointments'] as List?;
// //         if (appointments != null && appointments.isNotEmpty) {
// //           return 'Appointment Scheduled - Awaiting Evaluation';
// //         }
// //         return 'Action Required: Book Appointment';
// //       case 'medical_scheduled':
// //         return 'Health Services Office';
// //       case 'fit_to_use':
// //         return 'Chancellor\'s Office';
// //       case 'for_release':
// //         return 'General Services Office (GSO)';
// //       case 'approved':
// //         return 'Ready for Collection';
// //       case 'rejected_sdo':
// //         return 'Rejected by SDO';
// //       case 'rejected_vice':
// //         return 'Rejected by Vice Chancellor';
// //       case 'rejected_health':
// //         return 'Rejected by Health Services';
// //       case 'rejected_chancellor':
// //         return 'Rejected by Chancellor';
// //       default:
// //         return 'Processing';
// //     }
// //   }

// //   String _getStatusText(String status) {
// //     switch (status) {
// //       case 'pending_sdo':
// //         return 'Pending SDO Review';
// //       case 'for_ranking':
// //         return 'Under Ranking Evaluation';
// //       case 'for_appointment':
// //         final appointments = _application!['medical_appointments'] as List?;
// //         if (appointments != null && appointments.isNotEmpty) {
// //           return 'Medical Appointment Booked';
// //         }
// //         return 'Book Medical Appointment';
// //       case 'medical_scheduled':
// //         return 'Medical Appointment Scheduled';
// //       case 'fit_to_use':
// //         return 'Medical Cleared';
// //       case 'for_release':
// //         return 'Preparing for Release';
// //       case 'approved':
// //         return 'APPROVED - Collect Bike';
// //       case 'active':
// //         return 'ACTIVE';
// //       case 'rejected_sdo':
// //         return 'Not Approved by SDO';
// //       case 'rejected_vice':
// //         return 'Not Approved by Vice Chancellor';
// //       case 'rejected_health':
// //         return 'Not Approved by Health Services';
// //       case 'rejected_chancellor':
// //         return 'Not Approved by Chancellor';
// //       case 'completed':
// //         return 'Completed';
// //       default:
// //         return 'Processing';
// //     }
// //   }

// //   String _formatDate(String date) {
// //     final dt = DateTime.parse(date);
// //     final months = [
// //       'Jan',
// //       'Feb',
// //       'Mar',
// //       'Apr',
// //       'May',
// //       'Jun',
// //       'Jul',
// //       'Aug',
// //       'Sep',
// //       'Oct',
// //       'Nov',
// //       'Dec',
// //     ];
// //     return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
// //   }

// //   String _formatTime(String time) {
// //     final parts = time.split(':');
// //     if (parts.length >= 2) {
// //       int hour = int.parse(parts[0]);
// //       int minute = int.parse(parts[1]);
// //       String period = hour >= 12 ? 'PM' : 'AM';
// //       if (hour > 12) hour -= 12;
// //       if (hour == 0) hour = 12;
// //       return '$hour:${minute.toString().padLeft(2, '0')} $period';
// //     }
// //     return time;
// //   }

// //   Widget _buildAppointmentRow(String label, String value) {
// //     return Padding(
// //       padding: EdgeInsets.only(bottom: 8),
// //       child: Row(
// //         children: [
// //           SizedBox(
// //             width: 80,
// //             child: Text(
// //               '$label:',
// //               style: TextStyle(
// //                 fontSize: 13,
// //                 color: AppTheme.darkColor.withOpacity(0.7),
// //               ),
// //             ),
// //           ),
// //           Text(
// //             value,
// //             style: TextStyle(
// //               fontSize: 13,
// //               fontWeight: FontWeight.bold,
// //               color: AppTheme.darkColor,
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   // lib/screens/semestral/semestral_status_screen.dart (continued)
// //   // Add these methods to the _SemestralStatusScreenState class

// //   Widget _getActionButton(String status) {
// //     switch (status) {
// //       case 'for_appointment':
// //         // Check if appointment already exists
// //         final appointments = _application!['medical_appointments'] as List?;
// //         if (appointments != null && appointments.isNotEmpty) {
// //           // Appointment already booked - show appointment details
// //           final appointment = appointments.first;
// //           return Column(
// //             children: [
// //               Container(
// //                 padding: EdgeInsets.all(16),
// //                 decoration: BoxDecoration(
// //                   color: Colors.blue.shade50,
// //                   borderRadius: BorderRadius.circular(12),
// //                   border: Border.all(color: Colors.blue.shade300, width: 2),
// //                 ),
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Row(
// //                       children: [
// //                         Icon(
// //                           Icons.event,
// //                           color: Colors.blue.shade700,
// //                           size: 24,
// //                         ),
// //                         SizedBox(width: 8),
// //                         Text(
// //                           'Your Medical Appointment',
// //                           style: TextStyle(
// //                             fontSize: 16,
// //                             fontWeight: FontWeight.bold,
// //                             color: Colors.blue.shade700,
// //                           ),
// //                         ),
// //                       ],
// //                     ),
// //                     SizedBox(height: 16),
// //                     _buildAppointmentRow(
// //                       'Date',
// //                       _formatDate(appointment['appointment_date']),
// //                     ),
// //                     _buildAppointmentRow(
// //                       'Time',
// //                       _formatTime(appointment['appointment_time']),
// //                     ),
// //                     _buildAppointmentRow(
// //                       'Location',
// //                       'Health Services Office, BatStateU',
// //                     ),
// //                     SizedBox(height: 12),
// //                     Container(
// //                       padding: EdgeInsets.all(8),
// //                       decoration: BoxDecoration(
// //                         color: Colors.amber.shade50,
// //                         borderRadius: BorderRadius.circular(6),
// //                         border: Border.all(color: Colors.amber.shade300),
// //                       ),
// //                       child: Row(
// //                         children: [
// //                           Icon(
// //                             Icons.info_outline,
// //                             color: Colors.amber.shade700,
// //                             size: 18,
// //                           ),
// //                           SizedBox(width: 8),
// //                           Expanded(
// //                             child: Text(
// //                               'Appointment booked. Waiting for admin to update status after evaluation.',
// //                               style: TextStyle(
// //                                 fontSize: 11,
// //                                 color: Colors.amber.shade900,
// //                               ),
// //                             ),
// //                           ),
// //                         ],
// //                       ),
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //               // ADD RESCHEDULE BUTTON
// //               SizedBox(height: 12),
// //               OutlinedButton.icon(
// //                 onPressed: () => _showRescheduleDialog(appointment),
// //                 icon: Icon(Icons.edit_calendar, size: 20),
// //                 label: Text('Change Appointment Schedule'),
// //                 style: OutlinedButton.styleFrom(
// //                   foregroundColor: Colors.blue.shade700,
// //                   side: BorderSide(color: Colors.blue.shade700, width: 2),
// //                   minimumSize: Size(double.infinity, 48),
// //                   shape: RoundedRectangleBorder(
// //                     borderRadius: BorderRadius.circular(12),
// //                   ),
// //                 ),
// //               ),
// //             ],
// //           );
// //         } else {
// //           // No appointment yet - show booking button
// //           return Column(
// //             children: [
// //               Container(
// //                 padding: EdgeInsets.all(12),
// //                 decoration: BoxDecoration(
// //                   color: Colors.blue.shade50,
// //                   borderRadius: BorderRadius.circular(8),
// //                   border: Border.all(color: Colors.blue.shade200),
// //                 ),
// //                 child: Row(
// //                   children: [
// //                     Icon(
// //                       Icons.info_outline,
// //                       color: Colors.blue.shade700,
// //                       size: 20,
// //                     ),
// //                     SizedBox(width: 8),
// //                     Expanded(
// //                       child: Text(
// //                         'You need to book a medical appointment to proceed',
// //                         style: TextStyle(
// //                           fontSize: 12,
// //                           color: Colors.blue.shade700,
// //                         ),
// //                       ),
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //               SizedBox(height: 12),
// //               ElevatedButton.icon(
// //                 onPressed: () {
// //                   final controlNumber =
// //                       _application!['control_number'] ?? 'N/A';
// //                   Navigator.push(
// //                     context,
// //                     MaterialPageRoute(
// //                       builder: (_) => MedicalAppointmentBookingScreen(
// //                         applicationId: widget.applicationId,
// //                         controlNumber: controlNumber,
// //                       ),
// //                     ),
// //                   ).then(
// //                     (_) => _loadApplicationStatus(),
// //                   ); // Refresh after booking
// //                 },
// //                 icon: Icon(Icons.calendar_today),
// //                 label: Text('Book Medical Appointment'),
// //                 style: ElevatedButton.styleFrom(
// //                   backgroundColor: Colors.blue.shade600,
// //                   minimumSize: Size(double.infinity, 50),
// //                   shape: RoundedRectangleBorder(
// //                     borderRadius: BorderRadius.circular(12),
// //                   ),
// //                 ),
// //               ),
// //             ],
// //           );
// //         }

// //       case 'medical_scheduled':
// //         final appointments = _application!['medical_appointments'] as List?;
// //         if (appointments != null && appointments.isNotEmpty) {
// //           final appointment = appointments.first;
// //           return Column(
// //             children: [
// //               Container(
// //                 padding: EdgeInsets.all(16),
// //                 decoration: BoxDecoration(
// //                   color: Colors.blue.shade50,
// //                   borderRadius: BorderRadius.circular(12),
// //                   border: Border.all(color: Colors.blue.shade300, width: 2),
// //                 ),
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Row(
// //                       children: [
// //                         Icon(
// //                           Icons.event,
// //                           color: Colors.blue.shade700,
// //                           size: 24,
// //                         ),
// //                         SizedBox(width: 8),
// //                         Text(
// //                           'Medical Appointment Details',
// //                           style: TextStyle(
// //                             fontSize: 16,
// //                             fontWeight: FontWeight.bold,
// //                             color: Colors.blue.shade700,
// //                           ),
// //                         ),
// //                       ],
// //                     ),
// //                     SizedBox(height: 16),
// //                     _buildAppointmentRow(
// //                       'Date',
// //                       _formatDate(appointment['appointment_date']),
// //                     ),
// //                     _buildAppointmentRow(
// //                       'Time',
// //                       _formatTime(appointment['appointment_time']),
// //                     ),
// //                     _buildAppointmentRow(
// //                       'Location',
// //                       'Health Services Office, BatStateU',
// //                     ),
// //                     SizedBox(height: 12),
// //                     Container(
// //                       padding: EdgeInsets.all(8),
// //                       decoration: BoxDecoration(
// //                         color: Colors.amber.shade50,
// //                         borderRadius: BorderRadius.circular(6),
// //                         border: Border.all(color: Colors.amber.shade300),
// //                       ),
// //                       child: Row(
// //                         children: [
// //                           Icon(
// //                             Icons.warning_amber,
// //                             color: Colors.amber.shade700,
// //                             size: 18,
// //                           ),
// //                           SizedBox(width: 8),
// //                           Expanded(
// //                             child: Text(
// //                               'Please arrive 10 minutes before your scheduled time',
// //                               style: TextStyle(
// //                                 fontSize: 11,
// //                                 color: Colors.amber.shade900,
// //                               ),
// //                             ),
// //                           ),
// //                         ],
// //                       ),
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //               // ADD RESCHEDULE BUTTON
// //               SizedBox(height: 12),
// //               OutlinedButton.icon(
// //                 onPressed: () => _showRescheduleDialog(appointment),
// //                 icon: Icon(Icons.edit_calendar, size: 20),
// //                 label: Text('Change Appointment Schedule'),
// //                 style: OutlinedButton.styleFrom(
// //                   foregroundColor: Colors.blue.shade700,
// //                   side: BorderSide(color: Colors.blue.shade700, width: 2),
// //                   minimumSize: Size(double.infinity, 48),
// //                   shape: RoundedRectangleBorder(
// //                     borderRadius: BorderRadius.circular(12),
// //                   ),
// //                 ),
// //               ),
// //             ],
// //           );
// //         }
// //         return SizedBox.shrink();

// //       case 'rejected_health':
// //         // Check if reassessment has been requested
// //         final reassessmentRequested =
// //             _application!['reassessment_requested'] as bool? ?? false;
// //         final reassessmentApproved =
// //             _application!['reassessment_approved'] as bool?;

// //         if (!reassessmentRequested) {
// //           // Allow requesting reassessment
// //           return Column(
// //             children: [
// //               Container(
// //                 padding: EdgeInsets.all(16),
// //                 decoration: BoxDecoration(
// //                   color: Colors.orange.withOpacity(0.1),
// //                   borderRadius: BorderRadius.circular(12),
// //                   border: Border.all(color: Colors.orange, width: 2),
// //                 ),
// //                 child: Column(
// //                   children: [
// //                     Icon(
// //                       Icons.medical_services,
// //                       color: Colors.orange,
// //                       size: 48,
// //                     ),
// //                     SizedBox(height: 12),
// //                     Text(
// //                       'Request Medical Reassessment',
// //                       style: TextStyle(
// //                         fontSize: 16,
// //                         fontWeight: FontWeight.bold,
// //                         color: AppTheme.darkColor,
// //                       ),
// //                       textAlign: TextAlign.center,
// //                     ),
// //                     SizedBox(height: 8),
// //                     Text(
// //                       'You may request a reassessment if you believe the initial evaluation needs review.',
// //                       style: TextStyle(fontSize: 14),
// //                       textAlign: TextAlign.center,
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //               SizedBox(height: 16),
// //               ElevatedButton.icon(
// //                 onPressed: () {
// //                   Navigator.push(
// //                     context,
// //                     MaterialPageRoute(
// //                       builder: (_) => ReassessmentRequestScreen(
// //                         applicationId: widget.applicationId,
// //                         controlNumber: _application!['control_number'] ?? 'N/A',
// //                       ),
// //                     ),
// //                   ).then((_) => _loadApplicationStatus());
// //                 },
// //                 icon: Icon(Icons.refresh),
// //                 label: Text('Request Reassessment'),
// //                 style: ElevatedButton.styleFrom(
// //                   backgroundColor: Colors.orange,
// //                   minimumSize: Size(double.infinity, 50),
// //                   shape: RoundedRectangleBorder(
// //                     borderRadius: BorderRadius.circular(12),
// //                   ),
// //                 ),
// //               ),
// //             ],
// //           );
// //         } else if (reassessmentApproved == null) {
// //           // Request pending
// //           return Container(
// //             padding: EdgeInsets.all(16),
// //             decoration: BoxDecoration(
// //               color: Colors.blue.withOpacity(0.1),
// //               borderRadius: BorderRadius.circular(12),
// //               border: Border.all(color: Colors.blue, width: 2),
// //             ),
// //             child: Column(
// //               children: [
// //                 Icon(Icons.hourglass_empty, color: Colors.blue, size: 48),
// //                 SizedBox(height: 12),
// //                 Text(
// //                   'Reassessment Request Pending',
// //                   style: TextStyle(
// //                     fontSize: 16,
// //                     fontWeight: FontWeight.bold,
// //                     color: AppTheme.darkColor,
// //                   ),
// //                 ),
// //                 SizedBox(height: 8),
// //                 Text(
// //                   'Your request is being reviewed by the administration.',
// //                   style: TextStyle(fontSize: 14),
// //                   textAlign: TextAlign.center,
// //                 ),
// //               ],
// //             ),
// //           );
// //         } else if (reassessmentApproved == true) {
// //           // Approved - show clinic visit information
// //           return Container(
// //             padding: EdgeInsets.all(16),
// //             decoration: BoxDecoration(
// //               color: Colors.green.withOpacity(0.1),
// //               borderRadius: BorderRadius.circular(12),
// //               border: Border.all(color: Colors.green, width: 2),
// //             ),
// //             child: Column(
// //               children: [
// //                 Icon(Icons.check_circle, color: Colors.green, size: 48),
// //                 SizedBox(height: 12),
// //                 Text(
// //                   'Reassessment Approved!',
// //                   style: TextStyle(
// //                     fontSize: 16,
// //                     fontWeight: FontWeight.bold,
// //                     color: AppTheme.darkColor,
// //                   ),
// //                   textAlign: TextAlign.center,
// //                 ),
// //                 SizedBox(height: 16),
// //                 Container(
// //                   padding: EdgeInsets.all(12),
// //                   decoration: BoxDecoration(
// //                     color: AppTheme.whiteColor,
// //                     borderRadius: BorderRadius.circular(8),
// //                     border: Border.all(color: Colors.green.withOpacity(0.3)),
// //                   ),
// //                   child: Column(
// //                     crossAxisAlignment: CrossAxisAlignment.start,
// //                     children: [
// //                       Row(
// //                         children: [
// //                           Icon(
// //                             Icons.medical_services,
// //                             color: Colors.green,
// //                             size: 20,
// //                           ),
// //                           SizedBox(width: 8),
// //                           Text(
// //                             'Visit Health Services',
// //                             style: TextStyle(
// //                               fontSize: 14,
// //                               fontWeight: FontWeight.bold,
// //                               color: AppTheme.darkColor,
// //                             ),
// //                           ),
// //                         ],
// //                       ),
// //                       SizedBox(height: 12),
// //                       _buildAppointmentRow('Clinic Hours', '8:00 AM - 5:00 PM'),
// //                       _buildAppointmentRow('Days', 'Monday - Friday'),
// //                       _buildAppointmentRow(
// //                         'Location',
// //                         'Health Services Office, BatStateU',
// //                       ),
// //                     ],
// //                   ),
// //                 ),
// //                 SizedBox(height: 12),
// //                 Container(
// //                   padding: EdgeInsets.all(12),
// //                   decoration: BoxDecoration(
// //                     color: Colors.blue.withOpacity(0.1),
// //                     borderRadius: BorderRadius.circular(8),
// //                     border: Border.all(color: Colors.blue.withOpacity(0.3)),
// //                   ),
// //                   child: Row(
// //                     crossAxisAlignment: CrossAxisAlignment.start,
// //                     children: [
// //                       Icon(Icons.info_outline, color: Colors.blue, size: 20),
// //                       SizedBox(width: 8),
// //                       Expanded(
// //                         child: Text(
// //                           'You may visit the clinic anytime during office hours for your medical reassessment. No appointment booking required.',
// //                           style: TextStyle(
// //                             fontSize: 12,
// //                             color: AppTheme.darkColor.withOpacity(0.8),
// //                             height: 1.4,
// //                           ),
// //                         ),
// //                       ),
// //                     ],
// //                   ),
// //                 ),
// //               ],
// //             ),
// //           );
// //         } else {
// //           // Denied
// //           return Container(
// //             padding: EdgeInsets.all(16),
// //             decoration: BoxDecoration(
// //               color: Colors.red.withOpacity(0.1),
// //               borderRadius: BorderRadius.circular(12),
// //               border: Border.all(color: Colors.red, width: 2),
// //             ),
// //             child: Column(
// //               children: [
// //                 Icon(Icons.cancel, color: Colors.red, size: 48),
// //                 SizedBox(height: 12),
// //                 Text(
// //                   'Reassessment Request Denied',
// //                   style: TextStyle(
// //                     fontSize: 16,
// //                     fontWeight: FontWeight.bold,
// //                     color: AppTheme.darkColor,
// //                   ),
// //                 ),
// //                 SizedBox(height: 8),
// //                 if (_application!['reassessment_remarks'] != null)
// //                   Text(
// //                     _application!['reassessment_remarks'],
// //                     style: TextStyle(fontSize: 14),
// //                     textAlign: TextAlign.center,
// //                   ),
// //               ],
// //             ),
// //           );
// //         }

// //       case 'fit_to_use':
// //         return Column(
// //           children: [
// //             Container(
// //               padding: EdgeInsets.all(16),
// //               decoration: BoxDecoration(
// //                 color: Colors.green.shade50,
// //                 borderRadius: BorderRadius.circular(12),
// //                 border: Border.all(color: Colors.green.shade300, width: 2),
// //               ),
// //               child: Column(
// //                 crossAxisAlignment: CrossAxisAlignment.start,
// //                 children: [
// //                   Row(
// //                     children: [
// //                       Icon(
// //                         Icons.check_circle,
// //                         color: Colors.green.shade700,
// //                         size: 28,
// //                       ),
// //                       SizedBox(width: 12),
// //                       Expanded(
// //                         child: Text(
// //                           'Awaiting Chancellor Approval',
// //                           style: TextStyle(
// //                             fontSize: 18,
// //                             fontWeight: FontWeight.bold,
// //                             color: Colors.green.shade700,
// //                           ),
// //                         ),
// //                       ),
// //                     ],
// //                   ),
// //                   SizedBox(height: 16),
// //                   _buildAppointmentRow(
// //                     'Next Step',
// //                     'Pending Chancellor Review',
// //                   ),
// //                   _buildAppointmentRow('Office Hours', '7:00 AM - 5:00 PM'),
// //                   SizedBox(height: 12),
// //                   Container(
// //                     padding: EdgeInsets.all(12),
// //                     decoration: BoxDecoration(
// //                       color: Colors.orange.shade50,
// //                       borderRadius: BorderRadius.circular(8),
// //                       border: Border.all(color: Colors.orange.shade300),
// //                     ),
// //                     child: Row(
// //                       crossAxisAlignment: CrossAxisAlignment.start,
// //                       children: [
// //                         Icon(
// //                           Icons.info_outline,
// //                           color: Colors.orange.shade700,
// //                           size: 20,
// //                         ),
// //                         SizedBox(width: 8),
// //                         Expanded(
// //                           child: Text(
// //                             'Your application has been medically cleared and is now awaiting final approval from the Chancellor\'s Office.',
// //                             style: TextStyle(
// //                               fontSize: 12,
// //                               color: Colors.orange.shade900,
// //                               height: 1.4,
// //                             ),
// //                           ),
// //                         ),
// //                       ],
// //                     ),
// //                   ),
// //                 ],
// //               ),
// //             ),
// //           ],
// //         );

// //       case 'for_release':
// //         return Container(
// //           padding: EdgeInsets.all(16),
// //           decoration: BoxDecoration(
// //             color: Colors.green.shade50,
// //             borderRadius: BorderRadius.circular(12),
// //             border: Border.all(color: Colors.green.shade300, width: 2),
// //           ),
// //           child: Column(
// //             children: [
// //               Icon(Icons.schedule, color: Colors.green.shade700, size: 48),
// //               SizedBox(height: 12),
// //               Text(
// //                 'Awaiting GSO Processing',
// //                 style: TextStyle(
// //                   fontSize: 18,
// //                   fontWeight: FontWeight.bold,
// //                   color: Colors.green.shade700,
// //                 ),
// //                 textAlign: TextAlign.center,
// //               ),
// //               SizedBox(height: 8),
// //               Text(
// //                 'Please visit the General Services Office (GSO) during office hours to collect your bike.',
// //                 style: TextStyle(fontSize: 14),
// //                 textAlign: TextAlign.center,
// //               ),
// //               SizedBox(height: 12),
// //               Container(
// //                 padding: EdgeInsets.all(12),
// //                 decoration: BoxDecoration(
// //                   color: Colors.blue.withOpacity(0.1),
// //                   borderRadius: BorderRadius.circular(8),
// //                   border: Border.all(color: Colors.blue.withOpacity(0.3)),
// //                 ),
// //                 child: Row(
// //                   children: [
// //                     Icon(Icons.info_outline, color: Colors.blue, size: 20),
// //                     SizedBox(width: 8),
// //                     Expanded(
// //                       child: Text(
// //                         'Office Hours: 8:00 AM - 5:00 PM (Monday - Friday)',
// //                         style: TextStyle(
// //                           fontSize: 12,
// //                           color: AppTheme.darkColor.withOpacity(0.8),
// //                         ),
// //                       ),
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //             ],
// //           ),
// //         );

// //       case 'approved':
// //       default:
// //         return SizedBox.shrink();
// //     }
// //   }

// //   @override
// //   Widget build(BuildContext context) {
// //     if (_isLoading) {
// //       return Scaffold(
// //         backgroundColor: AppTheme.whiteColor,
// //         body: Center(
// //           child: CircularProgressIndicator(color: AppTheme.redColor),
// //         ),
// //       );
// //     }

// //     if (_application == null) {
// //       return Scaffold(
// //         backgroundColor: AppTheme.whiteColor,
// //         body: Center(
// //           child: Column(
// //             mainAxisAlignment: MainAxisAlignment.center,
// //             children: [
// //               Icon(Icons.error_outline, size: 64, color: AppTheme.redColor),
// //               SizedBox(height: 16),
// //               Text('Application not found'),
// //               SizedBox(height: 24),
// //               ElevatedButton(
// //                 onPressed: () => Navigator.pushReplacement(
// //                   context,
// //                   MaterialPageRoute(builder: (_) => MainNavigation()),
// //                 ),
// //                 style: ElevatedButton.styleFrom(
// //                   backgroundColor: AppTheme.redColor,
// //                 ),
// //                 child: Text('Go Home'),
// //               ),
// //             ],
// //           ),
// //         ),
// //       );
// //     }

// //     final status = _application!['status'] as String;
// //     final controlNumber = _application!['control_number'] ?? 'Processing...';
// //     final statusColor = _getStatusColor(status);
// //     final statusIcon = _getStatusIcon(status);
// //     final statusMessage = _getStatusMessage(status);
// //     final currentOffice = _getCurrentHandlingOffice(status);
// //     final hasPDF = _application!['application_pdf_url'] != null;
// //     final isRejected = _isRejectedStatus(status);

// //     return Scaffold(
// //       backgroundColor: AppTheme.whiteColor,
// //       appBar: AppBar(
// //         backgroundColor: AppTheme.whiteColor,
// //         elevation: 0,
// //         automaticallyImplyLeading: false,
// //         title: Text(
// //           'Application Status',
// //           style: TextStyle(
// //             color: AppTheme.darkColor,
// //             fontSize: 18,
// //             fontWeight: FontWeight.bold,
// //           ),
// //         ),
// //       ),
// //       body: SingleChildScrollView(
// //         padding: EdgeInsets.all(20),
// //         child: Column(
// //           children: [
// //             // Success/Rejection Icon
// //             Container(
// //               width: 120,
// //               height: 120,
// //               decoration: BoxDecoration(
// //                 color: isRejected
// //                     ? Colors.red.withOpacity(0.1)
// //                     : Colors.green.withOpacity(0.1),
// //                 shape: BoxShape.circle,
// //                 border: Border.all(
// //                   color: isRejected ? Colors.red : Colors.green,
// //                   width: 3,
// //                 ),
// //               ),
// //               child: Icon(
// //                 isRejected ? Icons.close : Icons.check_circle,
// //                 size: 64,
// //                 color: isRejected ? Colors.red : Colors.green,
// //               ),
// //             ),
// //             SizedBox(height: 24),

// //             Text(
// //               isRejected
// //                   ? 'Application Not Approved'
// //                   : 'Application Submitted!',
// //               style: TextStyle(
// //                 fontSize: 24,
// //                 fontWeight: FontWeight.bold,
// //                 color: AppTheme.darkColor,
// //               ),
// //               textAlign: TextAlign.center,
// //             ),
// //             SizedBox(height: 8),

// //             Container(
// //               padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
// //               decoration: BoxDecoration(
// //                 color: AppTheme.redColor.withOpacity(0.1),
// //                 borderRadius: BorderRadius.circular(20),
// //               ),
// //               child: Text(
// //                 'Control No: $controlNumber',
// //                 style: TextStyle(
// //                   fontSize: 14,
// //                   fontWeight: FontWeight.bold,
// //                   color: AppTheme.redColor,
// //                 ),
// //               ),
// //             ),
// //             SizedBox(height: 32),

// //             // Current Status Card
// //             Container(
// //               width: double.infinity,
// //               padding: EdgeInsets.all(20),
// //               decoration: BoxDecoration(
// //                 color: statusColor.withOpacity(0.1),
// //                 borderRadius: BorderRadius.circular(16),
// //                 border: Border.all(color: statusColor, width: 2),
// //               ),
// //               child: Column(
// //                 children: [
// //                   Icon(statusIcon, size: 48, color: statusColor),
// //                   SizedBox(height: 12),
// //                   Text(
// //                     _getStatusText(status),
// //                     style: TextStyle(
// //                       fontSize: 18,
// //                       fontWeight: FontWeight.bold,
// //                       color: statusColor,
// //                     ),
// //                     textAlign: TextAlign.center,
// //                   ),
// //                   SizedBox(height: 8),
// //                   Text(
// //                     statusMessage,
// //                     style: TextStyle(
// //                       fontSize: 14,
// //                       color: AppTheme.darkColor,
// //                       height: 1.5,
// //                     ),
// //                     textAlign: TextAlign.center,
// //                   ),
// //                   SizedBox(height: 12),
// //                   Container(
// //                     padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
// //                     decoration: BoxDecoration(
// //                       color: statusColor.withOpacity(0.2),
// //                       borderRadius: BorderRadius.circular(12),
// //                     ),
// //                     child: Text(
// //                       'Status: $currentOffice',
// //                       style: TextStyle(
// //                         fontSize: 11,
// //                         fontWeight: FontWeight.w600,
// //                         color: statusColor,
// //                       ),
// //                     ),
// //                   ),
// //                 ],
// //               ),
// //             ),
// //             SizedBox(height: 24),

// //             // Action Button
// //             _getActionButton(status),
// //             if (_getActionButton(status) is! SizedBox) SizedBox(height: 16),

// //             // View PDF Button
// //             if (hasPDF)
// //               OutlinedButton.icon(
// //                 onPressed: _viewPDF,
// //                 icon: Icon(Icons.picture_as_pdf),
// //                 label: Text('View Application Form (PDF)'),
// //                 style: OutlinedButton.styleFrom(
// //                   foregroundColor: AppTheme.redColor,
// //                   side: BorderSide(color: AppTheme.redColor, width: 2),
// //                   minimumSize: Size(double.infinity, 50),
// //                   shape: RoundedRectangleBorder(
// //                     borderRadius: BorderRadius.circular(12),
// //                   ),
// //                 ),
// //               ),
// //             if (hasPDF) SizedBox(height: 16),

// //             // Refresh Button
// //             OutlinedButton.icon(
// //               onPressed: _loadApplicationStatus,
// //               icon: Icon(Icons.refresh),
// //               label: Text('Refresh Status'),
// //               style: OutlinedButton.styleFrom(
// //                 foregroundColor: AppTheme.darkColor,
// //                 side: BorderSide(color: AppTheme.darkColor.withOpacity(0.3)),
// //                 minimumSize: Size(double.infinity, 50),
// //                 shape: RoundedRectangleBorder(
// //                   borderRadius: BorderRadius.circular(12),
// //                 ),
// //               ),
// //             ),
// //             SizedBox(height: 16),

// //             // Go Home Button
// //             TextButton.icon(
// //               onPressed: () {
// //                 Navigator.pushAndRemoveUntil(
// //                   context,
// //                   MaterialPageRoute(builder: (_) => MainNavigation()),
// //                   (route) => false,
// //                 );
// //               },
// //               icon: Icon(Icons.home),
// //               label: Text('Go Back Home'),
// //               style: TextButton.styleFrom(
// //                 foregroundColor: AppTheme.darkColor.withOpacity(0.7),
// //               ),
// //             ),
// //             SizedBox(height: 32),

// //             // Approval Timeline (hide for rejected)
// //             if (!isRejected) _buildApprovalTimeline(),
// //           ],
// //         ),
// //       ),
// //     );
// //   }

// //   Widget _buildApprovalTimeline() {
// //     final status = _application!['status'] as String;

// //     return Container(
// //       padding: EdgeInsets.all(16),
// //       decoration: BoxDecoration(
// //         color: AppTheme.whiteColor,
// //         borderRadius: BorderRadius.circular(12),
// //       ),
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           Text(
// //             'Approval Progress',
// //             style: TextStyle(
// //               fontSize: 16,
// //               fontWeight: FontWeight.bold,
// //               color: AppTheme.darkColor,
// //             ),
// //           ),
// //           SizedBox(height: 16),
// //           _buildTimelineItem(
// //             'Application Submitted',
// //             'Submitted to SDO',
// //             true,
// //             status == 'pending_sdo',
// //           ),
// //           _buildTimelineItem(
// //             'Eligibility Review',
// //             'SDO → Vice Chancellor',
// //             [
// //               'for_ranking',
// //               'for_appointment',
// //               'medical_scheduled',
// //               'fit_to_use',
// //               'for_release',
// //               'approved',
// //               'active',
// //             ].contains(status),
// //             status == 'for_ranking',
// //           ),
// //           _buildTimelineItem(
// //             'Medical Appointment',
// //             'Book & Attend Checkup',
// //             [
// //               'for_appointment',
// //               'medical_scheduled',
// //               'fit_to_use',
// //               'for_release',
// //               'approved',
// //               'active',
// //             ].contains(status),
// //             status == 'for_appointment' || status == 'medical_scheduled',
// //           ),
// //           _buildTimelineItem(
// //             'Medical Evaluation',
// //             'Health Services Review',
// //             [
// //               'fit_to_use',
// //               'for_release',
// //               'approved',
// //               'active',
// //             ].contains(status),
// //             false,
// //           ),
// //           _buildTimelineItem(
// //             'Chancellor Approval',
// //             'Final Authorization',
// //             ['for_release', 'approved', 'active'].contains(status),
// //             status == 'fit_to_use',
// //           ),
// //           _buildTimelineItem(
// //             'Ready for Collection',
// //             'Collect bike at GSO Office',
// //             ['approved', 'active'].contains(status),
// //             status == 'approved',
// //             isLast: true,
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   Widget _buildTimelineItem(
// //     String title,
// //     String subtitle,
// //     bool isCompleted,
// //     bool isCurrent, {
// //     bool isLast = false,
// //   }) {
// //     return Row(
// //       crossAxisAlignment: CrossAxisAlignment.start,
// //       children: [
// //         Column(
// //           children: [
// //             Container(
// //               width: 28,
// //               height: 28,
// //               decoration: BoxDecoration(
// //                 color: isCompleted
// //                     ? Colors.green
// //                     : isCurrent
// //                     ? Colors.orange
// //                     : AppTheme.darkColor.withOpacity(0.2),
// //                 shape: BoxShape.circle,
// //                 border: Border.all(
// //                   color: isCompleted || isCurrent
// //                       ? (isCompleted
// //                             ? Colors.green.shade700
// //                             : Colors.orange.shade700)
// //                       : AppTheme.darkColor.withOpacity(0.3),
// //                   width: 2,
// //                 ),
// //               ),
// //               child: isCompleted
// //                   ? Icon(Icons.check, size: 18, color: AppTheme.whiteColor)
// //                   : isCurrent
// //                   ? Icon(
// //                       Icons.access_time,
// //                       size: 16,
// //                       color: AppTheme.whiteColor,
// //                     )
// //                   : null,
// //             ),
// //             if (!isLast)
// //               Container(
// //                 width: 2,
// //                 height: 50,
// //                 color: isCompleted
// //                     ? Colors.green
// //                     : AppTheme.darkColor.withOpacity(0.2),
// //               ),
// //           ],
// //         ),
// //         SizedBox(width: 12),
// //         Expanded(
// //           child: Padding(
// //             padding: EdgeInsets.only(bottom: isLast ? 0 : 16, top: 4),
// //             child: Column(
// //               crossAxisAlignment: CrossAxisAlignment.start,
// //               children: [
// //                 Text(
// //                   title,
// //                   style: TextStyle(
// //                     fontSize: 14,
// //                     fontWeight: isCompleted || isCurrent
// //                         ? FontWeight.w600
// //                         : FontWeight.normal,
// //                     color: isCompleted || isCurrent
// //                         ? AppTheme.darkColor
// //                         : AppTheme.darkColor.withOpacity(0.5),
// //                   ),
// //                 ),
// //                 Text(
// //                   subtitle,
// //                   style: TextStyle(
// //                     fontSize: 11,
// //                     color:
// //                         (isCompleted || isCurrent
// //                                 ? AppTheme.darkColor
// //                                 : AppTheme.darkColor.withOpacity(0.5))
// //                             .withOpacity(0.7),
// //                   ),
// //                 ),
// //               ],
// //             ),
// //           ),
// //         ),
// //       ],
// //     );
// //   }
// // }

// // // PDF Viewer Screen
// // class PDFViewerScreen extends StatelessWidget {
// //   final String pdfPath;
// //   final String title;

// //   const PDFViewerScreen({Key? key, required this.pdfPath, required this.title})
// //     : super(key: key);

// //   @override
// //   Widget build(BuildContext context) {
// //     return Scaffold(
// //       backgroundColor: AppTheme.whiteColor,
// //       appBar: AppBar(
// //         backgroundColor: AppTheme.whiteColor,
// //         elevation: 0,
// //         leading: IconButton(
// //           icon: Icon(Icons.arrow_back, color: AppTheme.darkColor),
// //           onPressed: () => Navigator.pop(context),
// //         ),
// //         title: Text(
// //           title,
// //           style: TextStyle(
// //             color: AppTheme.darkColor,
// //             fontSize: 18,
// //             fontWeight: FontWeight.bold,
// //           ),
// //         ),
// //       ),
// //       body: Container(
// //         margin: EdgeInsets.all(16),
// //         decoration: BoxDecoration(
// //           color: AppTheme.whiteColor,
// //           borderRadius: BorderRadius.circular(12),
// //           boxShadow: [
// //             BoxShadow(
// //               color: AppTheme.darkColor.withOpacity(0.1),
// //               blurRadius: 10,
// //               offset: Offset(0, 5),
// //             ),
// //           ],
// //         ),
// //         child: ClipRRect(
// //           borderRadius: BorderRadius.circular(12),
// //           child: PDFView(
// //             filePath: pdfPath,
// //             enableSwipe: true,
// //             swipeHorizontal: false,
// //             autoSpacing: false,
// //             pageFling: true,
// //             pageSnap: true,
// //             onError: (error) => print('PDF View Error: $error'),
// //             onPageError: (page, error) =>
// //                 print('PDF Page Error: $page - $error'),
// //           ),
// //         ),
// //       ),
// //     );
// //   }
// // }
