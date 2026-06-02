// import 'package:flutter/material.dart';
// import 'package:provider/provider.dart';
// import '../../config/app_theme.dart';
// import '../../config/supabase_config.dart';
// import '../../providers/auth_provider.dart';
// import '../../providers/bike_provider.dart';
// import '../borrowing/short_term_borrowing_screen.dart';
// import '../borrowing/short_term_active_ride_screen.dart';
// import '../semestral/semestral_terms_conditions_screen.dart';
// import '../semestral/semestral_status_screen.dart';
// import '../semestral/active_semestral_ride_screen.dart';
// import '../borrowing/short_term_review_screen.dart';
// import '../semestral/application_history_screen.dart';

// class BorrowingTab extends StatefulWidget {
//   const BorrowingTab({Key? key}) : super(key: key);

//   @override
//   State<BorrowingTab> createState() => _BorrowingTabState();
// }

// class _BorrowingTabState extends State<BorrowingTab> {
//   bool _isCheckingApplication = true;
//   Map<String, dynamic>? _activeApplication;
//   Map<String, dynamic>? _activeSession;
//   Map<String, dynamic>? _activeShortTermRequest;

//   @override
//   void initState() {
//     super.initState();
//     _checkActiveApplicationAndSession();
//   }

//   @override
//   void didChangeDependencies() {
//     super.didChangeDependencies();
//     _checkActiveApplicationAndSession();
//   }

//   bool _isShortTermRestricted() {
//     final now = DateTime.now();
//     final hour = now.hour;
//     return hour >= 17 || hour < 7;
//   }

//   Future<void> _checkActiveApplicationAndSession() async {
//     setState(() => _isCheckingApplication = true);

//     try {
//       final authProvider = Provider.of<AuthProvider>(context, listen: false);
//       final userId = authProvider.currentUser?.id;

//       print('🔍 BorrowingTab - Checking for user: $userId');

//       if (userId != null) {
//         print('📋 BorrowingTab - Checking active sessions...');
//         final activeSession = await _checkActiveSession(userId);

//         if (activeSession != null) {
//           print(
//             '✅ BorrowingTab - Active session found: ${activeSession['sessionType']}',
//           );
//           setState(() {
//             _activeSession = activeSession;
//             _isCheckingApplication = false;
//           });
//           return;
//         }
//         print('❌ BorrowingTab - No active session found');

//         print('📋 BorrowingTab - Checking short-term requests...');
//         final shortTermRequest = await _checkShortTermRequest(userId);

//         if (shortTermRequest != null) {
//           print('✅ BorrowingTab - Short-term request found');
//           setState(() {
//             _activeShortTermRequest = shortTermRequest;
//             _isCheckingApplication = false;
//           });
//           return;
//         }

//         print('📋 BorrowingTab - Checking semestral applications...');
//         try {
//           final result = await SupabaseConfig.client
//               .rpc(
//                 'get_semestral_application_status',
//                 params: {'p_user_id': userId},
//               )
//               .maybeSingle();

//           print('🔍 BorrowingTab - RPC result: $result');

//           if (result != null) {
//             final status = result['status'] as String;

//             print('🔍 BorrowingTab - Found application with status: $status');
//             print('🔍 BorrowingTab - Application ID: ${result['id']}');

//             final isRejectedSdoViceChancellor =
//                 status == 'rejected_sdo' ||
//                 status == 'rejected_vice' ||
//                 status == 'rejected_chancellor';

//             final isHealthRejectedWithDeniedReassessment =
//                 status == 'rejected_health' &&
//                 result['reassessment_approved'] == false;

//             if (isRejectedSdoViceChancellor ||
//                 isHealthRejectedWithDeniedReassessment) {
//               print(
//                 '⚠️ BorrowingTab - Application is rejected, showing options instead',
//               );
//             } else {
//               print(
//                 '✅ BorrowingTab - Active application found: ${result['id']} with status: $status',
//               );
//               setState(() {
//                 _activeApplication = result;
//                 _isCheckingApplication = false;
//               });
//               return;
//             }
//           } else {
//             print('❌ BorrowingTab - RPC returned null');
//           }
//           print('❌ BorrowingTab - No active application found');
//         } catch (e) {
//           print(
//             'ℹ️ BorrowingTab - No pending application (expected if none exists)',
//           );
//         }
//       } else {
//         print('❌ BorrowingTab - No userId found');
//       }
//     } catch (e, stackTrace) {
//       print('❌ BorrowingTab - Error checking application/session: $e');
//       print('Stack trace: $stackTrace');
//     }

//     print('🏠 BorrowingTab - Showing borrowing options');
//     setState(() => _isCheckingApplication = false);
//   }

//   Future<Map<String, dynamic>?> _checkShortTermRequest(String userId) async {
//     try {
//       final response = await SupabaseConfig.client
//           .from('short_term_borrowing_requests')
//           .select('*')
//           .eq('user_id', userId)
//           .inFilter('status', ['pending', 'approved'])
//           .order('created_at', ascending: false)
//           .limit(1)
//           .maybeSingle();

//       if (response != null) {
//         final requestId = response['id'];
//         final status = response['status'];

//         if (status == 'approved') {
//           final recentSession = await SupabaseConfig.client
//               .from('borrowing_sessions')
//               .select('id')
//               .eq('user_id', userId)
//               .eq('session_type', 'short_term')
//               .gte('created_at', response['created_at'])
//               .maybeSingle();

//           if (recentSession != null) return null;
//         }

//         return {'requestId': requestId, 'status': status};
//       }
//       return null;
//     } catch (e) {
//       print('Error checking short-term request: $e');
//       return null;
//     }
//   }

//   Future<Map<String, dynamic>?> _checkActiveSession(String userId) async {
//     try {
//       print('🔍 BorrowingTab - Querying borrowing_sessions for user: $userId');

//       final response = await SupabaseConfig.client
//           .from('borrowing_sessions')
//           .select(
//             'id, session_type, destination_address, bike_id, selected_duration_minutes, application_id, status',
//           )
//           .eq('user_id', userId)
//           .inFilter('status', ['active', 'parked', 'return_initiated'])
//           .order('start_time', ascending: false)
//           .limit(1)
//           .maybeSingle();

//       print('📦 BorrowingTab - Query response: $response');

//       if (response == null) {
//         print('✅ BorrowingTab - No active session found');
//         return null;
//       }

//       print(
//         '📦 BorrowingTab - Active session found: ${response['id']} - Type: ${response['session_type']} - Status: ${response['status']}',
//       );

//       final bikeResponse = await SupabaseConfig.client
//           .from('bikes')
//           .select('bike_number')
//           .eq('id', response['bike_id'])
//           .maybeSingle();

//       if (bikeResponse == null) {
//         print(
//           '❌ BorrowingTab - Bike not found for bike_id: ${response['bike_id']}',
//         );
//         return null;
//       }

//       print('🚲 BorrowingTab - Bike: ${bikeResponse['bike_number']}');

//       final result = {
//         'sessionId': response['id'],
//         'sessionType': response['session_type'],
//         'destination': response['destination_address'],
//         'bikeNumber': bikeResponse['bike_number'],
//         'durationMinutes': response['selected_duration_minutes'],
//         'applicationId': response['application_id'],
//       };

//       print('✅ BorrowingTab - Returning session data: $result');
//       return result;
//     } catch (e, stackTrace) {
//       print('❌ BorrowingTab - Error checking active session: $e');
//       print('Stack trace: $stackTrace');
//       return null;
//     }
//   }

//   Future<bool> _hasRejectedApplication(String userId) async {
//     try {
//       final response = await SupabaseConfig.client
//           .from('borrowing_applications')
//           .select('status')
//           .eq('user_id', userId)
//           .inFilter('status', [
//             'rejected_sdo',
//             'rejected_vice',
//             'rejected_health',
//             'rejected_chancellor',
//           ])
//           .order('created_at', ascending: false)
//           .limit(1)
//           .maybeSingle();

//       return response != null;
//     } catch (e) {
//       print('Error checking rejected applications: $e');
//       return false;
//     }
//   }

//   Future<bool> _hasHealthRejection(String userId) async {
//     try {
//       final response = await SupabaseConfig.client
//           .from('borrowing_applications')
//           .select('status')
//           .eq('user_id', userId)
//           .eq('status', 'rejected_health')
//           .order('created_at', ascending: false)
//           .limit(1)
//           .maybeSingle();

//       return response != null;
//     } catch (e) {
//       print('Error checking health rejection: $e');
//       return false;
//     }
//   }

//   Future<bool> _isPersonnelEligible() async {
//     try {
//       final authProvider = Provider.of<AuthProvider>(context, listen: false);
//       final userId = authProvider.currentUser?.id;
//       if (userId == null) return false;

//       final response = await SupabaseConfig.client
//           .from('users')
//           .select('start_date')
//           .eq('id', userId)
//           .maybeSingle();

//       if (response == null || response['start_date'] == null) return false;

//       final startDate = DateTime.parse(response['start_date'].toString());
//       final monthsEmployed = DateTime.now().difference(startDate).inDays / 30;

//       return monthsEmployed >= 12;
//     } catch (e) {
//       print('Error checking personnel eligibility: $e');
//       return false;
//     }
//   }

//   void _showNotEligibleDialog() {
//     showDialog(
//       context: context,
//       builder: (ctx) => AlertDialog(
//         shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
//         title: Row(
//           children: [
//             Icon(Icons.info_outline, color: AppTheme.redColor),
//             SizedBox(width: 8),
//             Text('Not Eligible', style: TextStyle(fontWeight: FontWeight.bold)),
//           ],
//         ),
//         content: Text(
//           'Personnel must be employed for at least one (1) year to qualify for Long Term Borrowing.',
//           style: TextStyle(fontSize: 14, height: 1.5),
//         ),
//         actions: [
//           ElevatedButton(
//             onPressed: () => Navigator.pop(ctx),
//             style: ElevatedButton.styleFrom(
//               backgroundColor: AppTheme.redColor,
//               shape: RoundedRectangleBorder(
//                 borderRadius: BorderRadius.circular(8),
//               ),
//             ),
//             child: Text('OK'),
//           ),
//         ],
//       ),
//     );
//   }

//   @override
//   Widget build(BuildContext context) {
//     if (_isCheckingApplication) {
//       return Scaffold(
//         backgroundColor: AppTheme.whiteColor,
//         appBar: AppBar(
//           backgroundColor: AppTheme.whiteColor,
//           elevation: 0,
//           automaticallyImplyLeading: false,
//           title: Text(
//             'Borrow a Bike',
//             style: TextStyle(
//               fontSize: 24,
//               fontWeight: FontWeight.bold,
//               color: AppTheme.darkColor,
//             ),
//           ),
//         ),
//         body: Center(
//           child: CircularProgressIndicator(color: AppTheme.redColor),
//         ),
//       );
//     }

//     // Render active session screens inline — no pushing
//     if (_activeSession != null) {
//       if (_activeSession!['sessionType'] == 'semestral') {
//         return ActiveSemestralRideScreen(
//           sessionId: _activeSession!['sessionId'],
//           bikeNumber: _activeSession!['bikeNumber'],
//           applicationId: _activeSession!['applicationId'] ?? 0,
//           userId: SupabaseConfig.client.auth.currentUser!.id,
//         );
//       } else {
//         return ShortTermActiveRideScreen(
//           destination: _activeSession!['destination'] ?? 'Unknown',
//           bikeNumber: _activeSession!['bikeNumber'],
//           sessionId: _activeSession!['sessionId'],
//           selectedDurationMinutes: _activeSession!['durationMinutes'] ?? 240,
//         );
//       }
//     }
//     if (_activeShortTermRequest != null) {
//       return ShortTermReviewScreen(
//         requestId: _activeShortTermRequest!['requestId'],
//       );
//     }

//     if (_activeApplication != null) {
//       return SemestralStatusScreen(
//         applicationId: _activeApplication!['id'] as int,
//       );
//     }

//     return _buildBorrowingOptions();
//   }

//   Widget _buildBorrowingOptions() {
//     final authProvider = Provider.of<AuthProvider>(context);
//     final bikeProvider = Provider.of<BikeProvider>(context);
//     final shortTermBikesAvailable = bikeProvider.bikes
//         .where(
//           (bike) =>
//               bike.status == 'available' && bike.borrowingType == 'short_term',
//         )
//         .length;
//     final user = authProvider.currentUser;
//     final isShortTermRestricted = _isShortTermRestricted();

//     return Scaffold(
//       backgroundColor: AppTheme.whiteColor,
//       appBar: AppBar(
//         backgroundColor: AppTheme.whiteColor,
//         elevation: 0,
//         automaticallyImplyLeading: false,
//         title: Text(
//           'Borrow a Bike',
//           style: TextStyle(
//             fontSize: 24,
//             fontWeight: FontWeight.bold,
//             color: AppTheme.darkColor,
//           ),
//         ),
//         actions: [
//           IconButton(
//             icon: Icon(Icons.refresh, color: AppTheme.darkColor),
//             onPressed: () {
//               setState(() => _isCheckingApplication = true);
//               _checkActiveApplicationAndSession();
//             },
//           ),
//         ],
//       ),
//       body: SingleChildScrollView(
//         padding: EdgeInsets.all(16),
//         child: Column(
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             // Health Rejection Warning
//             FutureBuilder<bool>(
//               future: _hasHealthRejection(user?.id ?? ''),
//               builder: (context, snapshot) {
//                 final hasHealthRejection = snapshot.data ?? false;
//                 if (hasHealthRejection) {
//                   return Container(
//                     margin: EdgeInsets.only(bottom: 16),
//                     padding: EdgeInsets.all(16),
//                     decoration: BoxDecoration(
//                       color: Colors.red.withOpacity(0.1),
//                       borderRadius: BorderRadius.circular(12),
//                       border: Border.all(
//                         color: Colors.red.withOpacity(0.5),
//                         width: 2,
//                       ),
//                     ),
//                     child: Row(
//                       crossAxisAlignment: CrossAxisAlignment.start,
//                       children: [
//                         Icon(
//                           Icons.health_and_safety,
//                           color: Colors.red,
//                           size: 32,
//                         ),
//                         SizedBox(width: 12),
//                         Expanded(
//                           child: Column(
//                             crossAxisAlignment: CrossAxisAlignment.start,
//                             children: [
//                               Text(
//                                 'Health Clearance Required',
//                                 style: TextStyle(
//                                   fontSize: 16,
//                                   fontWeight: FontWeight.bold,
//                                   color: Colors.red,
//                                 ),
//                               ),
//                               SizedBox(height: 6),
//                               Text(
//                                 'Your application was not approved due to health concerns. For your safety, bike borrowing (both short-term and long term) is currently unavailable.',
//                                 style: TextStyle(
//                                   fontSize: 13,
//                                   color: AppTheme.darkColor.withOpacity(0.8),
//                                   height: 1.4,
//                                 ),
//                               ),
//                               SizedBox(height: 8),
//                               Text(
//                                 'Please contact the Health Services Office for more information.',
//                                 style: TextStyle(
//                                   fontSize: 12,
//                                   fontWeight: FontWeight.w600,
//                                   color: AppTheme.darkColor.withOpacity(0.7),
//                                 ),
//                               ),
//                             ],
//                           ),
//                         ),
//                       ],
//                     ),
//                   );
//                 }
//                 return SizedBox.shrink();
//               },
//             ),

//             // Time Restriction Notice
//             FutureBuilder<bool>(
//               future: _hasHealthRejection(user?.id ?? ''),
//               builder: (context, snapshot) {
//                 final hasHealthRejection = snapshot.data ?? false;
//                 if (!hasHealthRejection && isShortTermRestricted) {
//                   return Container(
//                     margin: EdgeInsets.only(bottom: 16),
//                     padding: EdgeInsets.all(16),
//                     decoration: BoxDecoration(
//                       color: Colors.orange.withOpacity(0.1),
//                       borderRadius: BorderRadius.circular(12),
//                       border: Border.all(
//                         color: Colors.orange.withOpacity(0.3),
//                         width: 2,
//                       ),
//                     ),
//                     child: Row(
//                       children: [
//                         Icon(Icons.schedule, color: Colors.orange, size: 28),
//                         SizedBox(width: 12),
//                         Expanded(
//                           child: Column(
//                             crossAxisAlignment: CrossAxisAlignment.start,
//                             children: [
//                               Text(
//                                 'Short-Term Borrowing Closed',
//                                 style: TextStyle(
//                                   fontSize: 15,
//                                   fontWeight: FontWeight.bold,
//                                   color: AppTheme.darkColor,
//                                 ),
//                               ),
//                               SizedBox(height: 4),
//                               Text(
//                                 'Available from 7:00 AM to 4:59 PM only',
//                                 style: TextStyle(
//                                   fontSize: 13,
//                                   color: AppTheme.darkColor.withOpacity(0.7),
//                                 ),
//                               ),
//                             ],
//                           ),
//                         ),
//                       ],
//                     ),
//                   );
//                 }
//                 return SizedBox.shrink();
//               },
//             ),

//             // Welcome Banner
//             Container(
//               padding: EdgeInsets.all(20),
//               decoration: BoxDecoration(
//                 gradient: LinearGradient(
//                   begin: Alignment.topLeft,
//                   end: Alignment.bottomRight,
//                   colors: [
//                     AppTheme.greenLightColor,
//                     AppTheme.greenLightColor.withOpacity(0.8),
//                   ],
//                 ),
//                 borderRadius: BorderRadius.circular(16),
//               ),
//               child: Row(
//                 children: [
//                   Icon(Icons.pedal_bike, size: 48, color: AppTheme.whiteColor),
//                   SizedBox(width: 16),
//                   Expanded(
//                     child: Column(
//                       crossAxisAlignment: CrossAxisAlignment.start,
//                       children: [
//                         Text(
//                           'Ready to ride?',
//                           style: TextStyle(
//                             fontSize: 20,
//                             fontWeight: FontWeight.bold,
//                             color: AppTheme.whiteColor,
//                           ),
//                         ),
//                         SizedBox(height: 4),
//                         Text(
//                           '$shortTermBikesAvailable bikes available for short-term',
//                           style: TextStyle(
//                             fontSize: 14,
//                             color: AppTheme.whiteColor.withOpacity(0.9),
//                           ),
//                         ),
//                       ],
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//             SizedBox(height: 24),

//             Text(
//               'Choose Borrowing Type',
//               style: TextStyle(
//                 fontSize: 18,
//                 fontWeight: FontWeight.bold,
//                 color: AppTheme.darkColor,
//               ),
//             ),
//             SizedBox(height: 16),

//             // Short-Term Borrowing Card
//             _buildBorrowingOptionCard(
//               context: context,
//               title: 'Short-Term Borrowing',
//               subtitle: 'Quick rides for students and personnel',
//               description: 'Perfect for quick trips around campus',
//               icon: Icons.access_time,
//               color: AppTheme.redColor,
//               features: [
//                 'Available for all users',
//                 'Borrow for a few hours',
//                 'No application needed',
//                 'Instant access with QR code',
//               ],
//               enabled: shortTermBikesAvailable > 0 && !isShortTermRestricted,
//               badge: isShortTermRestricted ? 'Closed' : null,
//               onTap: () {
//                 if (isShortTermRestricted) {
//                   ScaffoldMessenger.of(context).showSnackBar(
//                     SnackBar(
//                       content: Text(
//                         'Short-term borrowing is only available from 7:00 AM to 4:59 PM',
//                       ),
//                       backgroundColor: Colors.orange,
//                       duration: Duration(seconds: 3),
//                     ),
//                   );
//                 } else {
//                   Navigator.push(
//                     context,
//                     MaterialPageRoute(
//                       builder: (context) => ShortTermBorrowingScreen(),
//                     ),
//                   ).then((_) => _checkActiveApplicationAndSession());
//                 }
//               },
//             ),
//             SizedBox(height: 16),

//             // Long Term Borrowing Card
//             FutureBuilder<bool>(
//               future: _hasRejectedApplication(user?.id ?? ''),
//               builder: (context, snapshot) {
//                 final hasRejection = snapshot.data ?? false;
//                 final isLongTermEnabled = !hasRejection;

//                 return Column(
//                   children: [
//                     _buildBorrowingOptionCard(
//                       context: context,
//                       title: 'Long Term Borrowing',
//                       subtitle: hasRejection
//                           ? 'Application was rejected'
//                           : 'Long-term access for students and personnel',
//                       description: hasRejection
//                           ? 'Your previous application was not approved. Please try again next semester.'
//                           : 'Use a bike for the entire semester',
//                       icon: Icons.calendar_month,
//                       color: AppTheme.greenLightColor,
//                       features: [
//                         'Available for students and personnel',
//                         'Semester-long access',
//                         'Application & medical required',
//                         'Can park temporarily',
//                       ],
//                       enabled: isLongTermEnabled,
//                       badge: hasRejection ? 'Rejected' : null,
//                       onTap: () async {
//                         if (hasRejection) {
//                           ScaffoldMessenger.of(context).showSnackBar(
//                             SnackBar(
//                               content: Text(
//                                 'Your previous application was not approved. Please try again next semester.',
//                               ),
//                               backgroundColor: AppTheme.redColor,
//                               duration: Duration(seconds: 4),
//                             ),
//                           );
//                           return;
//                         }

//                         // Check 1-year employment rule for personnel
//                         final authProvider = Provider.of<AuthProvider>(
//                           context,
//                           listen: false,
//                         );
//                         final isPersonnel =
//                             authProvider.currentUser?.userType == 'personnel';

//                         if (isPersonnel) {
//                           final eligible = await _isPersonnelEligible();
//                           if (!eligible) {
//                             _showNotEligibleDialog();
//                             return;
//                           }
//                         }

//                         Navigator.push(
//                           context,
//                           MaterialPageRoute(
//                             builder: (_) => SemestralTermsConditionsScreen(),
//                           ),
//                         ).then((_) => _checkActiveApplicationAndSession());
//                       },
//                     ),

//                     // View Rejection Details button
//                     if (hasRejection) ...[
//                       SizedBox(height: 12),
//                       OutlinedButton.icon(
//                         onPressed: () async {
//                           final response = await SupabaseConfig.client
//                               .from('borrowing_applications')
//                               .select('id')
//                               .eq('user_id', user?.id ?? '')
//                               .inFilter('status', [
//                                 'rejected_sdo',
//                                 'rejected_vice',
//                                 'rejected_health',
//                                 'rejected_chancellor',
//                               ])
//                               .order('created_at', ascending: false)
//                               .limit(1)
//                               .maybeSingle();

//                           if (response != null) {
//                             Navigator.push(
//                               context,
//                               MaterialPageRoute(
//                                 builder: (_) => ApplicationHistoryScreen(
//                                   applicationId: response['id'],
//                                 ),
//                               ),
//                             );
//                           }
//                         },
//                         icon: Icon(Icons.info_outline),
//                         label: Text('View Rejection Details'),
//                         style: OutlinedButton.styleFrom(
//                           foregroundColor: Colors.red,
//                           side: BorderSide(color: Colors.red, width: 2),
//                           minimumSize: Size(double.infinity, 48),
//                           shape: RoundedRectangleBorder(
//                             borderRadius: BorderRadius.circular(12),
//                           ),
//                         ),
//                       ),
//                     ],
//                   ],
//                 );
//               },
//             ),
//             SizedBox(height: 24),

//             _buildInfoSection(),
//             SizedBox(height: 24),

//             _buildHelpCard(context),
//           ],
//         ),
//       ),
//     );
//   }

//   Widget _buildBorrowingOptionCard({
//     required BuildContext context,
//     required String title,
//     required String subtitle,
//     required String description,
//     required IconData icon,
//     required Color color,
//     required List<String> features,
//     required bool enabled,
//     String? badge,
//     required VoidCallback onTap,
//   }) {
//     return InkWell(
//       onTap: enabled ? onTap : null,
//       borderRadius: BorderRadius.circular(20),
//       child: Container(
//         padding: EdgeInsets.all(20),
//         decoration: BoxDecoration(
//           color: AppTheme.whiteColor,
//           borderRadius: BorderRadius.circular(20),
//           border: Border.all(
//             color: enabled
//                 ? color.withOpacity(0.3)
//                 : Colors.grey.withOpacity(0.2),
//             width: 2,
//           ),
//           boxShadow: [
//             BoxShadow(
//               color: color.withOpacity(0.1),
//               blurRadius: 15,
//               offset: Offset(0, 8),
//             ),
//           ],
//         ),
//         child: Column(
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             Row(
//               children: [
//                 Container(
//                   padding: EdgeInsets.all(12),
//                   decoration: BoxDecoration(
//                     color: color.withOpacity(0.1),
//                     borderRadius: BorderRadius.circular(12),
//                   ),
//                   child: Icon(icon, color: color, size: 32),
//                 ),
//                 SizedBox(width: 16),
//                 Expanded(
//                   child: Column(
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       Row(
//                         children: [
//                           Expanded(
//                             child: Text(
//                               title,
//                               style: TextStyle(
//                                 fontSize: 18,
//                                 fontWeight: FontWeight.bold,
//                                 color: enabled
//                                     ? AppTheme.darkColor
//                                     : Colors.grey,
//                               ),
//                             ),
//                           ),
//                           if (badge != null)
//                             Container(
//                               padding: EdgeInsets.symmetric(
//                                 horizontal: 8,
//                                 vertical: 4,
//                               ),
//                               decoration: BoxDecoration(
//                                 color: Colors.orange,
//                                 borderRadius: BorderRadius.circular(4),
//                               ),
//                               child: Text(
//                                 badge,
//                                 style: TextStyle(
//                                   fontSize: 10,
//                                   fontWeight: FontWeight.bold,
//                                   color: AppTheme.whiteColor,
//                                 ),
//                               ),
//                             ),
//                         ],
//                       ),
//                       SizedBox(height: 4),
//                       Text(
//                         subtitle,
//                         style: TextStyle(
//                           fontSize: 12,
//                           color: enabled
//                               ? AppTheme.darkColor.withOpacity(0.6)
//                               : Colors.grey,
//                         ),
//                       ),
//                     ],
//                   ),
//                 ),
//               ],
//             ),
//             SizedBox(height: 16),
//             Text(
//               description,
//               style: TextStyle(
//                 fontSize: 14,
//                 color: enabled
//                     ? AppTheme.darkColor.withOpacity(0.7)
//                     : Colors.grey,
//                 height: 1.4,
//               ),
//             ),
//             SizedBox(height: 16),
//             Divider(color: color.withOpacity(0.2)),
//             SizedBox(height: 12),
//             ...features.map(
//               (feature) => Padding(
//                 padding: EdgeInsets.only(bottom: 8),
//                 child: Row(
//                   children: [
//                     Icon(
//                       Icons.check_circle,
//                       color: enabled ? color : Colors.grey,
//                       size: 18,
//                     ),
//                     SizedBox(width: 8),
//                     Expanded(
//                       child: Text(
//                         feature,
//                         style: TextStyle(
//                           fontSize: 13,
//                           color: enabled
//                               ? AppTheme.darkColor.withOpacity(0.7)
//                               : Colors.grey,
//                         ),
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//             ),
//             SizedBox(height: 16),
//             SizedBox(
//               width: double.infinity,
//               child: ElevatedButton(
//                 onPressed: enabled ? onTap : null,
//                 style: ElevatedButton.styleFrom(
//                   backgroundColor: color,
//                   padding: EdgeInsets.symmetric(vertical: 16),
//                   shape: RoundedRectangleBorder(
//                     borderRadius: BorderRadius.circular(12),
//                   ),
//                   disabledBackgroundColor: Colors.grey.withOpacity(0.3),
//                 ),
//                 child: Text(
//                   enabled ? 'Get Started' : 'Not Available',
//                   style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
//                 ),
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }

//   Widget _buildInfoSection() {
//     return Container(
//       padding: EdgeInsets.all(16),
//       decoration: BoxDecoration(
//         color: AppTheme.whiteColor,
//         borderRadius: BorderRadius.circular(16),
//         border: Border.all(color: AppTheme.greenLightColor.withOpacity(0.3)),
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Row(
//             children: [
//               Icon(Icons.info_outline, color: AppTheme.greenLightColor),
//               SizedBox(width: 8),
//               Text(
//                 'Important Information',
//                 style: TextStyle(
//                   fontSize: 16,
//                   fontWeight: FontWeight.bold,
//                   color: AppTheme.darkColor,
//                 ),
//               ),
//             ],
//           ),
//           SizedBox(height: 12),
//           _buildInfoItem('All bikes are equipped with safety features'),
//           _buildInfoItem('Return bikes to the docking station'),
//           _buildInfoItem('Report any issues immediately'),
//           _buildInfoItem('Follow campus traffic rules'),
//         ],
//       ),
//     );
//   }

//   Widget _buildInfoItem(String text) {
//     return Padding(
//       padding: EdgeInsets.only(bottom: 8),
//       child: Row(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Text(
//             '•',
//             style: TextStyle(
//               fontSize: 20,
//               color: AppTheme.greenLightColor,
//               height: 1.2,
//             ),
//           ),
//           SizedBox(width: 8),
//           Expanded(
//             child: Text(
//               text,
//               style: TextStyle(
//                 fontSize: 14,
//                 color: AppTheme.darkColor.withOpacity(0.7),
//                 height: 1.4,
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _buildHelpCard(BuildContext context) {
//     return Container(
//       padding: EdgeInsets.all(16),
//       decoration: BoxDecoration(
//         color: AppTheme.redColor.withOpacity(0.1),
//         borderRadius: BorderRadius.circular(16),
//       ),
//       child: Row(
//         children: [
//           Icon(Icons.help_outline, color: AppTheme.redColor, size: 32),
//           SizedBox(width: 16),
//           Expanded(
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Text(
//                   'Need Help?',
//                   style: TextStyle(
//                     fontSize: 16,
//                     fontWeight: FontWeight.bold,
//                     color: AppTheme.darkColor,
//                   ),
//                 ),
//                 SizedBox(height: 4),
//                 Text(
//                   'Contact support for assistance with borrowing',
//                   style: TextStyle(
//                     fontSize: 12,
//                     color: AppTheme.darkColor.withOpacity(0.6),
//                   ),
//                 ),
//               ],
//             ),
//           ),
//           Icon(Icons.arrow_forward_ios, color: AppTheme.redColor, size: 18),
//         ],
//       ),
//     );
//   }
// }
