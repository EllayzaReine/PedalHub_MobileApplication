// import 'dart:async';
// import 'dart:io';

// import 'package:flutter/material.dart';
// import 'package:path_provider/path_provider.dart';
// import 'package:provider/provider.dart';
// import '../../config/app_theme.dart';
// import '../../config/semestral_config.dart';
// import '../../config/supabase_config.dart';
// import '../../providers/auth_provider.dart';
// import '../verification/quick_face_verification_screen.dart';
// import 'temporary_parking_qr_screen.dart';
// import 'unlock_parked_bike_screen.dart';
// import '../main/main_navigation.dart';
// import 'package:flutter_pdfview/flutter_pdfview.dart';
// import 'package:http/http.dart' as http;

// class PDFViewerScreen extends StatelessWidget {
//   final String pdfPath;
//   final String title;

//   const PDFViewerScreen({Key? key, required this.pdfPath, required this.title})
//     : super(key: key);

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: AppTheme.whiteColor,
//       appBar: AppBar(
//         backgroundColor: AppTheme.whiteColor,
//         elevation: 0,
//         leading: IconButton(
//           icon: Icon(Icons.arrow_back, color: AppTheme.darkColor),
//           onPressed: () => Navigator.pop(context),
//         ),
//         title: Text(
//           title,
//           style: TextStyle(
//             color: AppTheme.darkColor,
//             fontSize: 18,
//             fontWeight: FontWeight.bold,
//           ),
//         ),
//       ),
//       body: Container(
//         margin: EdgeInsets.all(16),
//         decoration: BoxDecoration(
//           color: AppTheme.whiteColor,
//           borderRadius: BorderRadius.circular(12),
//           boxShadow: [
//             BoxShadow(
//               color: AppTheme.darkColor.withOpacity(0.1),
//               blurRadius: 10,
//               offset: Offset(0, 5),
//             ),
//           ],
//         ),
//         child: ClipRRect(
//           borderRadius: BorderRadius.circular(12),
//           child: PDFView(
//             filePath: pdfPath,
//             enableSwipe: true,
//             swipeHorizontal: false,
//             autoSpacing: false,
//             pageFling: true,
//             pageSnap: true,
//             onError: (error) => print('PDF View Error: $error'),
//             onPageError: (page, error) =>
//                 print('PDF Page Error: $page - $error'),
//           ),
//         ),
//       ),
//     );
//   }
// }

// class ActiveSemestralRideScreen extends StatefulWidget {
//   final int sessionId;
//   final String bikeNumber;
//   final int applicationId;

//   const ActiveSemestralRideScreen({
//     Key? key,
//     required this.sessionId,
//     required this.bikeNumber,
//     required this.applicationId,
//   }) : super(key: key);

//   @override
//   State<ActiveSemestralRideScreen> createState() =>
//       _ActiveSemestralRideScreenState();
// }

// class _ActiveSemestralRideScreenState extends State<ActiveSemestralRideScreen> {
//   bool _isLoading = true;
//   bool _isParked = false;
//   int? _parkedAtStationId;
//   DateTime? _startTime;
//   int? _bikeId;

//   // Renewal / duration fields
//   DateTime? _endDate;
//   bool _isPersonnel = false;
//   bool _showRenewalButton = false;
//   Timer? _renewalCheckTimer;

//   @override
//   void initState() {
//     super.initState();
//     _loadSessionDetails();
//     // Re-check renewal eligibility every 24 hours
//     _renewalCheckTimer = Timer.periodic(Duration(hours: 24), (_) {
//       if (mounted) _loadSessionDetails();
//     });
//   }

//   @override
//   void dispose() {
//     _renewalCheckTimer?.cancel();
//     super.dispose();
//   }

//   @override
//   void didChangeDependencies() {
//     super.didChangeDependencies();
//     _loadSessionDetails();
//   }

//   Future<void> _loadSessionDetails() async {
//     setState(() => _isLoading = true);

//     try {
//       final session = await SupabaseConfig.client
//           .from('borrowing_sessions')
//           .select(
//             'is_currently_parked, parked_at_station_id, start_time, bike_id',
//           )
//           .eq('id', widget.sessionId)
//           .single();

//       // Fetch application data for duration/renewal
//       final application = await SupabaseConfig.client
//           .from('borrowing_applications')
//           .select('bike_collected_at, user_type')
//           .eq('id', widget.applicationId)
//           .single();

//       final collectedAt = application['bike_collected_at'] != null
//           ? DateTime.parse(application['bike_collected_at'])
//           : null;
//       final isPersonnel =
//           (application['user_type'] ?? 'student') == 'personnel';

//       DateTime? endDate;
//       bool showRenewal = false;
//       if (collectedAt != null) {
//         endDate = SemestralConfig.calculateEndDate(
//           startDate: collectedAt,
//           isPersonnel: isPersonnel,
//         );
//         showRenewal = SemestralConfig.shouldShowRenewalButton(
//           endDate: endDate,
//           isPersonnel: isPersonnel,
//         );
//       }

//       if (!mounted) return;

//       setState(() {
//         _isParked = session['is_currently_parked'] ?? false;
//         _parkedAtStationId = session['parked_at_station_id'];
//         _startTime = session['start_time'] != null
//             ? DateTime.parse(session['start_time'])
//             : null;
//         _bikeId = session['bike_id'];
//         _endDate = endDate;
//         _isPersonnel = isPersonnel;
//         _showRenewalButton = showRenewal;
//         _isLoading = false;
//       });

//       print(
//         '✅ Session loaded: isParked=$_isParked, stationId=$_parkedAtStationId, endDate=$_endDate, showRenewal=$_showRenewalButton',
//       );
//     } catch (e) {
//       print('❌ Error loading session: $e');
//       if (!mounted) return;
//       setState(() => _isLoading = false);
//     }
//   }

//   Future<void> _viewCompletePDF() async {
//     showDialog(
//       context: context,
//       barrierDismissible: false,
//       builder: (context) => Dialog(
//         backgroundColor: Colors.transparent,
//         elevation: 0,
//         child: Container(
//           padding: const EdgeInsets.all(28),
//           decoration: BoxDecoration(
//             color: AppTheme.whiteColor,
//             borderRadius: BorderRadius.circular(20),
//             boxShadow: [
//               BoxShadow(
//                 color: Colors.black.withOpacity(0.12),
//                 blurRadius: 24,
//                 offset: const Offset(0, 8),
//               ),
//             ],
//           ),
//           child: Column(
//             mainAxisSize: MainAxisSize.min,
//             children: [
//               Container(
//                 width: 64,
//                 height: 64,
//                 decoration: BoxDecoration(
//                   color: AppTheme.redColor.withOpacity(0.1),
//                   shape: BoxShape.circle,
//                 ),
//                 child: Icon(
//                   Icons.picture_as_pdf_outlined,
//                   color: AppTheme.redColor,
//                   size: 32,
//                 ),
//               ),
//               const SizedBox(height: 20),
//               Text(
//                 'Opening Document',
//                 style: TextStyle(
//                   fontSize: 16,
//                   fontWeight: FontWeight.bold,
//                   color: AppTheme.darkColor,
//                 ),
//               ),
//               const SizedBox(height: 6),
//               Text(
//                 'Fetching your application form…',
//                 style: TextStyle(
//                   fontSize: 13,
//                   color: AppTheme.darkColor.withOpacity(0.5),
//                 ),
//               ),
//               const SizedBox(height: 24),
//               ClipRRect(
//                 borderRadius: BorderRadius.circular(8),
//                 child: LinearProgressIndicator(
//                   minHeight: 6,
//                   backgroundColor: AppTheme.redColor.withOpacity(0.12),
//                   valueColor: AlwaysStoppedAnimation<Color>(AppTheme.redColor),
//                 ),
//               ),
//             ],
//           ),
//         ),
//       ),
//     );

//     try {
//       final applicationData = await SupabaseConfig.client
//           .from('borrowing_applications')
//           .select('application_pdf_url')
//           .eq('id', widget.applicationId)
//           .single();

//       final completePdfUrl = applicationData['application_pdf_url'] as String?;

//       if (completePdfUrl == null || completePdfUrl.isEmpty) {
//         throw Exception(
//           'PDF not available yet. Please wait for admin approval.',
//         );
//       }

//       final response = await http.get(Uri.parse(completePdfUrl));

//       if (response.statusCode == 200) {
//         final tempDir = await getTemporaryDirectory();
//         final timestamp = DateTime.now().millisecondsSinceEpoch;
//         final file = File(
//           '${tempDir.path}/application_complete_$timestamp.pdf',
//         );
//         await file.writeAsBytes(response.bodyBytes);

//         Navigator.pop(context);

//         Navigator.push(
//           context,
//           MaterialPageRoute(
//             builder: (_) => PDFViewerScreen(
//               pdfPath: file.path,
//               title: 'Complete Application Form',
//             ),
//           ),
//         );
//       } else {
//         throw Exception('Failed to download PDF: ${response.statusCode}');
//       }
//     } catch (e) {
//       Navigator.pop(context);
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text('Failed to load PDF: ${e.toString()}'),
//           backgroundColor: AppTheme.redColor,
//         ),
//       );
//     }
//   }

//   void _parkBike() {
//     showDialog(
//       context: context,
//       builder: (context) => AlertDialog(
//         shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
//         title: Row(
//           children: [
//             Icon(Icons.local_parking, color: AppTheme.greenLightColor),
//             SizedBox(width: 12),
//             Text('Park the Bike'),
//           ],
//         ),
//         content: Column(
//           mainAxisSize: MainAxisSize.min,
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             Text(
//               'Important Guidelines:',
//               style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
//             ),
//             SizedBox(height: 12),
//             _buildGuideline('Park only at authorized docking stations'),
//             _buildGuideline('Keep the bike-sharing zone clean'),
//             _buildGuideline('PedalHub bikes only (no personal bikes)'),
//             _buildGuideline('Face verification required'),
//             SizedBox(height: 16),
//             Container(
//               padding: EdgeInsets.all(12),
//               decoration: BoxDecoration(
//                 color: AppTheme.redColor.withOpacity(0.1),
//                 borderRadius: BorderRadius.circular(8),
//                 border: Border.all(color: AppTheme.redColor, width: 2),
//               ),
//               child: Row(
//                 children: [
//                   Icon(Icons.warning, color: AppTheme.redColor, size: 20),
//                   SizedBox(width: 8),
//                   Expanded(
//                     child: Text(
//                       'You will need face verification to proceed',
//                       style: TextStyle(
//                         fontSize: 12,
//                         fontWeight: FontWeight.w600,
//                         color: AppTheme.redColor,
//                       ),
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//           ],
//         ),
//         actions: [
//           TextButton(
//             onPressed: () => Navigator.pop(context),
//             child: Text('Cancel'),
//           ),
//           ElevatedButton(
//             onPressed: () {
//               Navigator.pop(context);
//               _startParkingProcess();
//             },
//             style: ElevatedButton.styleFrom(
//               backgroundColor: AppTheme.greenLightColor,
//               shape: RoundedRectangleBorder(
//                 borderRadius: BorderRadius.circular(8),
//               ),
//             ),
//             child: Text('Continue'),
//           ),
//         ],
//       ),
//     );
//   }

//   void _startParkingProcess() {
//     final authProvider = Provider.of<AuthProvider>(context, listen: false);

//     Navigator.push(
//       context,
//       MaterialPageRoute(
//         builder: (context) => QuickFaceVerificationScreen(
//           userId: authProvider.currentUser!.id,
//           sessionId: widget.sessionId,
//           sessionType: 'semestral',
//           onVerified: () {
//             _getBikeIdAndNavigateToParking();
//           },
//         ),
//       ),
//     );
//   }

//   Future<void> _getBikeIdAndNavigateToParking() async {
//     try {
//       final session = await SupabaseConfig.client
//           .from('borrowing_sessions')
//           .select('bike_id')
//           .eq('id', widget.sessionId)
//           .single();

//       final bikeId = session['bike_id'] as int?;

//       if (bikeId == null) throw Exception('Bike ID not found in session');

//       final result = await Navigator.push(
//         context,
//         MaterialPageRoute(
//           builder: (context) => TemporaryParkingQRScreen(
//             sessionId: widget.sessionId,
//             bikeNumber: widget.bikeNumber,
//             bikeId: bikeId,
//             applicationId: widget.applicationId,
//           ),
//         ),
//       );

//       if (result == true) {
//         print('✅ Parking completed, reloading session...');
//         await _loadSessionDetails();
//       }
//     } catch (e) {
//       print('❌ Error getting bike ID: $e');
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text('Failed to start parking: ${e.toString()}'),
//           backgroundColor: AppTheme.redColor,
//         ),
//       );
//     }
//   }

//   void _unlockParkedBike() {
//     if (_bikeId == null) {
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text('Bike information not available'),
//           backgroundColor: AppTheme.redColor,
//         ),
//       );
//       return;
//     }

//     final authProvider = Provider.of<AuthProvider>(context, listen: false);

//     Navigator.push(
//       context,
//       MaterialPageRoute(
//         builder: (context) => QuickFaceVerificationScreen(
//           userId: authProvider.currentUser!.id,
//           sessionId: widget.sessionId,
//           sessionType: 'semestral',
//           onVerified: () async {
//             await Navigator.push(
//               context,
//               MaterialPageRoute(
//                 builder: (context) => UnlockParkedBikeScreen(
//                   sessionId: widget.sessionId,
//                   bikeNumber: widget.bikeNumber,
//                   bikeId: _bikeId!,
//                   applicationId: widget.applicationId,
//                 ),
//               ),
//             );
//             _loadSessionDetails();
//           },
//         ),
//       ),
//     );
//   }

//   Widget _buildGuideline(String text) {
//     return Padding(
//       padding: EdgeInsets.only(bottom: 8),
//       child: Row(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Icon(Icons.check_circle, color: AppTheme.greenLightColor, size: 16),
//           SizedBox(width: 8),
//           Expanded(child: Text(text, style: TextStyle(fontSize: 13))),
//         ],
//       ),
//     );
//   }

//   String _formatDate(DateTime dt) =>
//       '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';

//   @override
//   Widget build(BuildContext context) {
//     if (_isLoading) {
//       return Scaffold(
//         backgroundColor: AppTheme.whiteColor,
//         appBar: AppBar(
//           backgroundColor: AppTheme.whiteColor,
//           elevation: 0,
//           title: Text(
//             'Active Ride',
//             style: TextStyle(color: AppTheme.darkColor),
//           ),
//         ),
//         body: Center(
//           child: CircularProgressIndicator(color: AppTheme.redColor),
//         ),
//       );
//     }

//     return Scaffold(
//       backgroundColor: AppTheme.whiteColor,
//       appBar: AppBar(
//         backgroundColor: AppTheme.whiteColor,
//         elevation: 0,
//         leading: IconButton(
//           icon: Icon(Icons.arrow_back, color: AppTheme.darkColor),
//           onPressed: () {
//             Navigator.pushAndRemoveUntil(
//               context,
//               MaterialPageRoute(builder: (_) => MainNavigation()),
//               (route) => false,
//             );
//           },
//         ),
//         title: Text(
//           'Active Ride',
//           style: TextStyle(
//             fontSize: 20,
//             fontWeight: FontWeight.bold,
//             color: AppTheme.darkColor,
//           ),
//         ),
//       ),
//       body: SingleChildScrollView(
//         padding: EdgeInsets.all(24),
//         child: Column(
//           children: [
//             // ── Renewal Banner (shown when nearing end date) ──────────
//             if (_showRenewalButton)
//               Container(
//                 margin: EdgeInsets.only(bottom: 16),
//                 padding: EdgeInsets.all(16),
//                 decoration: BoxDecoration(
//                   color: Colors.orange.withOpacity(0.1),
//                   borderRadius: BorderRadius.circular(16),
//                   border: Border.all(color: Colors.orange, width: 2),
//                 ),
//                 child: Column(
//                   children: [
//                     Row(
//                       children: [
//                         Icon(
//                           Icons.access_time,
//                           color: Colors.orange.shade800,
//                           size: 24,
//                         ),
//                         SizedBox(width: 8),
//                         Expanded(
//                           child: Text(
//                             'Your borrowing period is ending soon!',
//                             style: TextStyle(
//                               fontSize: 14,
//                               fontWeight: FontWeight.bold,
//                               color: Colors.orange.shade800,
//                             ),
//                           ),
//                         ),
//                       ],
//                     ),
//                     if (_endDate != null) ...[
//                       SizedBox(height: 6),
//                       Text(
//                         'Ends on ${_formatDate(_endDate!)}',
//                         style: TextStyle(
//                           fontSize: 13,
//                           color: Colors.orange.shade700,
//                         ),
//                       ),
//                     ],
//                     SizedBox(height: 12),
//                     SizedBox(
//                       width: double.infinity,
//                       child: ElevatedButton.icon(
//                         onPressed: () {
//                           // TODO: Navigate to renewal application screen
//                           ScaffoldMessenger.of(context).showSnackBar(
//                             SnackBar(
//                               content: Text('Renewal application coming soon!'),
//                               backgroundColor: Colors.orange,
//                             ),
//                           );
//                         },
//                         icon: Icon(Icons.refresh),
//                         label: Text(
//                           'Apply for Renewal',
//                           style: TextStyle(
//                             fontSize: 16,
//                             fontWeight: FontWeight.bold,
//                           ),
//                         ),
//                         style: ElevatedButton.styleFrom(
//                           backgroundColor: Colors.orange,
//                           padding: EdgeInsets.symmetric(vertical: 14),
//                           shape: RoundedRectangleBorder(
//                             borderRadius: BorderRadius.circular(12),
//                           ),
//                         ),
//                       ),
//                     ),
//                   ],
//                 ),
//               ),

//             // ── Bike Info Card ─────────────────────────────────────────
//             Container(
//               padding: EdgeInsets.all(24),
//               decoration: BoxDecoration(
//                 color: AppTheme.whiteColor,
//                 borderRadius: BorderRadius.circular(20),
//                 border: Border.all(color: const Color(0xFFA72608), width: 2),
//                 boxShadow: [
//                   BoxShadow(
//                     color: AppTheme.darkColor.withOpacity(0.08),
//                     blurRadius: 20,
//                     offset: Offset(0, 10),
//                   ),
//                 ],
//               ),
//               child: Column(
//                 children: [
//                   Container(
//                     padding: EdgeInsets.all(20),
//                     decoration: BoxDecoration(
//                       color: _isParked
//                           ? Colors.orange.withOpacity(0.1)
//                           : AppTheme.redColor,
//                       shape: BoxShape.circle,
//                     ),
//                     child: Icon(
//                       Icons.directions_bike,
//                       size: 60,
//                       color: _isParked ? Colors.orange : AppTheme.whiteColor,
//                     ),
//                   ),
//                   SizedBox(height: 16),
//                   Text(
//                     widget.bikeNumber,
//                     style: TextStyle(
//                       fontSize: 32,
//                       fontWeight: FontWeight.bold,
//                       color: AppTheme.darkColor,
//                     ),
//                   ),
//                   SizedBox(height: 12),
//                   Container(
//                     padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
//                     decoration: BoxDecoration(
//                       color: _isParked
//                           ? Colors.orange.withOpacity(0.15)
//                           : AppTheme.greenLightColor.withOpacity(0.15),
//                       borderRadius: BorderRadius.circular(24),
//                       border: Border.all(
//                         color: _isParked ? Colors.orange : AppTheme.redColor,
//                         width: 2,
//                       ),
//                     ),
//                     child: Text(
//                       _isParked ? 'PARKED' : 'ACTIVE',
//                       style: TextStyle(
//                         fontSize: 16,
//                         fontWeight: FontWeight.bold,
//                         color: _isParked ? Colors.orange : AppTheme.redColor,
//                         letterSpacing: 1.5,
//                       ),
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//             SizedBox(height: 24),

//             // ── Session Details Card ───────────────────────────────────
//             Container(
//               padding: EdgeInsets.all(20),
//               decoration: BoxDecoration(
//                 color: AppTheme.whiteColor,
//                 border: Border.all(color: const Color(0xFFA72608), width: 2),
//                 borderRadius: BorderRadius.circular(16),
//                 boxShadow: [
//                   BoxShadow(
//                     color: AppTheme.darkColor.withOpacity(0.05),
//                     blurRadius: 10,
//                     offset: Offset(0, 5),
//                   ),
//                 ],
//               ),
//               child: Column(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 children: [
//                   Row(
//                     children: [
//                       Container(
//                         padding: EdgeInsets.all(10),
//                         decoration: BoxDecoration(
//                           color: AppTheme.redColor.withOpacity(0.1),
//                           borderRadius: BorderRadius.circular(10),
//                         ),
//                         child: Icon(
//                           Icons.school,
//                           color: AppTheme.redColor,
//                           size: 24,
//                         ),
//                       ),
//                       SizedBox(width: 12),
//                       Text(
//                         'Semestral Borrowing',
//                         style: TextStyle(
//                           fontSize: 18,
//                           fontWeight: FontWeight.bold,
//                           color: AppTheme.darkColor,
//                         ),
//                       ),
//                     ],
//                   ),
//                   SizedBox(height: 20),
//                   _buildInfoRow(
//                     'Borrowing Type',
//                     _isPersonnel ? 'Six (6) Months' : 'One Semester (18 weeks)',
//                   ),
//                   Divider(height: 24),
//                   _buildInfoRow(
//                     'Started',
//                     _startTime != null ? _formatDate(_startTime!) : 'Just now',
//                   ),
//                   if (_endDate != null) ...[
//                     Divider(height: 24),
//                     _buildInfoRow('End Date', _formatDate(_endDate!)),
//                   ],
//                   Divider(height: 24),
//                   _buildInfoRow('Daily Return', 'Before 5:00 PM'),
//                   if (_isParked) ...[
//                     Divider(height: 24),
//                     _buildInfoRow('Parked At', 'Station #$_parkedAtStationId'),
//                   ],
//                 ],
//               ),
//             ),
//             SizedBox(height: 24),

//     Container(
//       padding: EdgeInsets.all(20),
//       decoration: BoxDecoration(
//         color: Colors.blue.shade50,
//         borderRadius: BorderRadius.circular(16),
//         border: Border.all(color: Colors.blue.shade300, width: 2),
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Row(
//             children: [
//               Icon(Icons.store, color: Colors.blue.shade700, size: 26),
//               SizedBox(width: 10),
//               Text(
//                 'Returning the Bike',
//                 style: TextStyle(
//                   fontSize: 16,
//                   fontWeight: FontWeight.bold,
//                   color: Colors.blue.shade800,
//                 ),
//               ),
//             ],
//           ),
//           SizedBox(height: 12),
//           Text(
//             'To return your bike, please visit the General Services Office (GSO) physically. Bring your bike and a valid ID.',
//             style: TextStyle(
//               fontSize: 13,
//               color: Colors.blue.shade900,
//               height: 1.5,
//             ),
//           ),
//           SizedBox(height: 10),
//           _buildAppointmentRow('Office', 'General Services Office (GSO)'),
//           _buildAppointmentRow('Hours', '8:00 AM - 5:00 PM'),
//           _buildAppointmentRow('Days', 'Monday - Friday'),
//         ],
//       ),
//     ),
//     SizedBox(height: 24),

//             // ── Important Reminders ────────────────────────────────────
//             Container(
//               padding: EdgeInsets.all(20),
//               decoration: BoxDecoration(
//                 color: AppTheme.redColor.withOpacity(0.1),
//                 borderRadius: BorderRadius.circular(16),
//                 border: Border.all(color: AppTheme.redColor, width: 2),
//               ),
//               child: Column(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 children: [
//                   Row(
//                     children: [
//                       Icon(Icons.info, color: AppTheme.redColor, size: 24),
//                       SizedBox(width: 12),
//                       Text(
//                         'Important Reminders',
//                         style: TextStyle(
//                           fontSize: 16,
//                           fontWeight: FontWeight.bold,
//                           color: AppTheme.redColor,
//                         ),
//                       ),
//                     ],
//                   ),
//                   SizedBox(height: 16),
//                   _buildReminderItem(
//                     'Always park at authorized docking stations',
//                   ),
//                   _buildReminderItem('Keep bike in good condition'),
//                   _buildReminderItem('Report any issues immediately'),
//                   _buildReminderItem('Return by 5:00 PM daily'),
//                   _buildReminderItem('No unauthorized modifications'),
//                 ],
//               ),
//             ),
//             SizedBox(height: 24),

//             // ── View PDF Button ────────────────────────────────────────
//             SizedBox(
//               width: double.infinity,
//               child: OutlinedButton.icon(
//                 onPressed: _viewCompletePDF,
//                 icon: Icon(Icons.picture_as_pdf, size: 24),
//                 label: Text(
//                   'View Complete Application Form',
//                   style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
//                 ),
//                 style: OutlinedButton.styleFrom(
//                   foregroundColor: AppTheme.redColor,
//                   side: BorderSide(color: AppTheme.redColor, width: 2),
//                   padding: EdgeInsets.symmetric(vertical: 18),
//                   shape: RoundedRectangleBorder(
//                     borderRadius: BorderRadius.circular(16),
//                   ),
//                 ),
//               ),
//             ),
//             SizedBox(height: 16),
//           ],
//         ),
//       ),
//     );
//   }

//   Widget _buildInfoRow(String label, String value) {
//     return Row(
//       mainAxisAlignment: MainAxisAlignment.spaceBetween,
//       children: [
//         Text(
//           label,
//           style: TextStyle(
//             fontSize: 14,
//             color: AppTheme.darkColor.withOpacity(0.6),
//           ),
//         ),
//         Text(
//           value,
//           style: TextStyle(
//             fontSize: 15,
//             fontWeight: FontWeight.bold,
//             color: AppTheme.darkColor,
//           ),
//         ),
//       ],
//     );
//   }

//   Widget _buildReminderItem(String text) {
//     return Padding(
//       padding: EdgeInsets.only(bottom: 10),
//       child: Row(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Text(
//             '• ',
//             style: TextStyle(
//               fontSize: 16,
//               fontWeight: FontWeight.bold,
//               color: AppTheme.redColor,
//             ),
//           ),
//           Expanded(
//             child: Text(
//               text,
//               style: TextStyle(
//                 fontSize: 14,
//                 height: 1.5,
//                 color: AppTheme.darkColor.withOpacity(0.8),
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
