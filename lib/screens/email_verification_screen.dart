// import 'package:flutter/material.dart';
// import 'package:provider/provider.dart';
// import 'dart:async';
// import '../config/app_theme.dart';
// import '../providers/auth_provider.dart';
// import 'setup_screen.dart';
// import 'login_screen.dart';

// class EmailVerificationScreen extends StatefulWidget {
//   final String email;
//   final String userType;

//   const EmailVerificationScreen({
//     Key? key,
//     required this.email,
//     required this.userType,
//   }) : super(key: key);

//   @override
//   State<EmailVerificationScreen> createState() =>
//       _EmailVerificationScreenState();
// }

// class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
//   Timer? _timer;
//   bool _isChecking = false;
//   bool _canResend = false;
//   int _resendCountdown = 60;

//   @override
//   void initState() {
//     super.initState();
//     _startResendTimer();
//     _startVerificationCheck();
//   }

//   @override
//   void dispose() {
//     _timer?.cancel();
//     super.dispose();
//   }

//   void _startResendTimer() {
//     _resendCountdown = 60;
//     _canResend = false;
//     _timer = Timer.periodic(Duration(seconds: 1), (timer) {
//       if (mounted) {
//         setState(() {
//           if (_resendCountdown > 0) {
//             _resendCountdown--;
//           } else {
//             _canResend = true;
//             timer.cancel();
//           }
//         });
//       }
//     });
//   }

//   void _startVerificationCheck() {
//     // Check verification status every 3 seconds
//     Timer.periodic(Duration(seconds: 3), (timer) async {
//       if (!mounted) {
//         timer.cancel();
//         return;
//       }

//       final authProvider = Provider.of<AuthProvider>(context, listen: false);
//       final isVerified = await authProvider.checkEmailVerification();

//       if (isVerified) {
//         timer.cancel();
//         if (mounted) {
//           _navigateToSetup();
//         }
//       }
//     });
//   }

//   void _navigateToSetup() {
//     final authProvider = Provider.of<AuthProvider>(context, listen: false);
//     Navigator.pushReplacement(
//       context,
//       MaterialPageRoute(
//         builder: (_) => SetupScreen(
//           email: widget.email,
//           userType: widget.userType,
//           isGsuite: widget.email.endsWith('@g.batstate-u.edu.ph'),
//           userId: authProvider.currentUserId,
//         ),
//       ),
//     );
//   }

//   Future<void> _resendVerificationEmail() async {
//     if (!_canResend) return;

//     setState(() => _isChecking = true);

//     final authProvider = Provider.of<AuthProvider>(context, listen: false);
//     final result = await authProvider.resendVerificationEmail(widget.email);

//     setState(() => _isChecking = false);

//     if (result['success']) {
//       _startResendTimer();
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text('Verification email sent!'),
//           backgroundColor: AppTheme.greenLightColor,
//         ),
//       );
//     } else {
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text(result['message'] ?? 'Failed to resend email'),
//           backgroundColor: AppTheme.redColor,
//         ),
//       );
//     }
//   }

//   Future<void> _manualCheck() async {
//     setState(() => _isChecking = true);

//     final authProvider = Provider.of<AuthProvider>(context, listen: false);
//     final isVerified = await authProvider.checkEmailVerification();

//     setState(() => _isChecking = false);

//     if (isVerified) {
//       _navigateToSetup();
//     } else {
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text('Email not verified yet. Please check your inbox.'),
//           backgroundColor: AppTheme.redColor,
//         ),
//       );
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: AppTheme.whiteColor,
//       appBar: AppBar(
//         backgroundColor: Colors.transparent,
//         elevation: 0,
//         leading: IconButton(
//           icon: Icon(Icons.arrow_back, color: AppTheme.darkColor),
//           onPressed: () {
//             Navigator.pushAndRemoveUntil(
//               context,
//               MaterialPageRoute(builder: (_) => LoginScreen()),
//               (route) => false,
//             );
//           },
//         ),
//       ),
//       body: SafeArea(
//         child: SingleChildScrollView(
//           padding: EdgeInsets.all(24),
//           child: Column(
//             crossAxisAlignment: CrossAxisAlignment.center,
//             children: [
//               SizedBox(height: 40),

//               // Email Icon
//               Container(
//                 padding: EdgeInsets.all(24),
//                 decoration: BoxDecoration(
//                   color: AppTheme.redColor.withOpacity(0.1),
//                   shape: BoxShape.circle,
//                 ),
//                 child: Icon(
//                   Icons.mark_email_unread_outlined,
//                   size: 80,
//                   color: AppTheme.redColor,
//                 ),
//               ),
//               SizedBox(height: 32),

//               // Title
//               Text(
//                 'Verify Your Email',
//                 style: TextStyle(
//                   fontSize: 28,
//                   fontWeight: FontWeight.bold,
//                   color: AppTheme.darkColor,
//                 ),
//                 textAlign: TextAlign.center,
//               ),
//               SizedBox(height: 16),

//               // Description
//               Text(
//                 'We\'ve sent a verification link to',
//                 style: TextStyle(
//                   fontSize: 16,
//                   color: AppTheme.darkColor.withOpacity(0.6),
//                 ),
//                 textAlign: TextAlign.center,
//               ),
//               SizedBox(height: 8),
//               Text(
//                 widget.email,
//                 style: TextStyle(
//                   fontSize: 16,
//                   fontWeight: FontWeight.w600,
//                   color: AppTheme.darkColor,
//                 ),
//                 textAlign: TextAlign.center,
//               ),
//               SizedBox(height: 24),

//               // Instructions
//               Container(
//                 padding: EdgeInsets.all(16),
//                 decoration: BoxDecoration(
//                   color: AppTheme.whiteColor,
//                   borderRadius: BorderRadius.circular(12),
//                   border: Border.all(color: AppTheme.greenLightColor),
//                 ),
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Row(
//                       children: [
//                         Icon(
//                           Icons.info_outline,
//                           color: AppTheme.greenLightColor,
//                           size: 20,
//                         ),
//                         SizedBox(width: 8),
//                         Text(
//                           'Next Steps:',
//                           style: TextStyle(
//                             fontWeight: FontWeight.w600,
//                             fontSize: 16,
//                             color: AppTheme.darkColor,
//                           ),
//                         ),
//                       ],
//                     ),
//                     SizedBox(height: 12),
//                     _buildStep('1', 'Check your email inbox'),
//                     SizedBox(height: 8),
//                     _buildStep('2', 'Click the verification link'),
//                     SizedBox(height: 8),
//                     _buildStep('3', 'Return to this app'),
//                     SizedBox(height: 12),
//                     Text(
//                       'The app will automatically detect when you\'ve verified your email.',
//                       style: TextStyle(
//                         fontSize: 12,
//                         color: AppTheme.darkColor.withOpacity(0.6),
//                         fontStyle: FontStyle.italic,
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//               SizedBox(height: 32),

//               // Check Now Button
//               SizedBox(
//                 width: double.infinity,
//                 child: ElevatedButton.icon(
//                   onPressed: _isChecking ? null : _manualCheck,
//                   icon: _isChecking
//                       ? SizedBox(
//                           height: 20,
//                           width: 20,
//                           child: CircularProgressIndicator(
//                             color: AppTheme.whiteColor,
//                             strokeWidth: 2,
//                           ),
//                         )
//                       : Icon(Icons.refresh),
//                   label: Text(
//                     _isChecking ? 'Checking...' : 'I\'ve Verified My Email',
//                     style: TextStyle(fontSize: 16),
//                   ),
//                 ),
//               ),
//               SizedBox(height: 16),

//               // Resend Email Button
//               SizedBox(
//                 width: double.infinity,
//                 child: OutlinedButton.icon(
//                   onPressed: _canResend && !_isChecking
//                       ? _resendVerificationEmail
//                       : null,
//                   icon: Icon(Icons.email_outlined),
//                   label: Text(
//                     _canResend
//                         ? 'Resend Verification Email'
//                         : 'Resend in $_resendCountdown seconds',
//                     style: TextStyle(fontSize: 16),
//                   ),
//                   style: OutlinedButton.styleFrom(
//                     padding: EdgeInsets.symmetric(vertical: 16),
//                     side: BorderSide(
//                       color: _canResend
//                           ? AppTheme.greenLightColor
//                           : AppTheme.greenLightColor.withOpacity(0.3),
//                     ),
//                     shape: RoundedRectangleBorder(
//                       borderRadius: BorderRadius.circular(12),
//                     ),
//                   ),
//                 ),
//               ),
//               SizedBox(height: 24),

//               // Check spam folder note
//               Container(
//                 padding: EdgeInsets.all(12),
//                 decoration: BoxDecoration(
//                   color: AppTheme.redColor.withOpacity(0.1),
//                   borderRadius: BorderRadius.circular(8),
//                 ),
//                 child: Row(
//                   children: [
//                     Icon(
//                       Icons.warning_amber_rounded,
//                       color: AppTheme.redColor,
//                       size: 20,
//                     ),
//                     SizedBox(width: 12),
//                     Expanded(
//                       child: Text(
//                         'Don\'t see the email? Check your spam/junk folder',
//                         style: TextStyle(
//                           fontSize: 12,
//                           color: AppTheme.darkColor.withOpacity(0.8),
//                         ),
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//               SizedBox(height: 24), // Extra padding at bottom
//             ],
//           ),
//         ),
//       ),
//     );
//   }

//   Widget _buildStep(String number, String text) {
//     return Row(
//       children: [
//         Container(
//           width: 24,
//           height: 24,
//           decoration: BoxDecoration(
//             color: AppTheme.greenLightColor,
//             shape: BoxShape.circle,
//           ),
//           child: Center(
//             child: Text(
//               number,
//               style: TextStyle(
//                 color: AppTheme.whiteColor,
//                 fontWeight: FontWeight.bold,
//                 fontSize: 12,
//               ),
//             ),
//           ),
//         ),
//         SizedBox(width: 12),
//         Expanded(
//           child: Text(
//             text,
//             style: TextStyle(fontSize: 14, color: AppTheme.darkColor),
//           ),
//         ),
//       ],
//     );
//   }
// }
