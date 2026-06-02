// import 'package:flutter/material.dart';
// import 'package:provider/provider.dart';
// import 'dart:async';
// import '../config/app_theme.dart';
// import '../providers/auth_provider.dart';
// import 'login_screen.dart';

// class PasswordResetSentScreen extends StatefulWidget {
//   final String email;

//   const PasswordResetSentScreen({Key? key, required this.email})
//     : super(key: key);

//   @override
//   State<PasswordResetSentScreen> createState() =>
//       _PasswordResetSentScreenState();
// }

// class _PasswordResetSentScreenState extends State<PasswordResetSentScreen> {
//   Timer? _timer;
//   bool _canResend = false;
//   int _resendCountdown = 60;
//   bool _isResending = false;

//   @override
//   void initState() {
//     super.initState();
//     _startResendTimer();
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

//   Future<void> _resendResetEmail() async {
//     if (!_canResend) return;

//     setState(() => _isResending = true);

//     final authProvider = Provider.of<AuthProvider>(context, listen: false);
//     final result = await authProvider.sendPasswordResetEmail(widget.email);

//     setState(() => _isResending = false);

//     if (result['success']) {
//       _startResendTimer();
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text('Reset link sent again!'),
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

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: AppTheme.whiteColor,
//       appBar: AppBar(
//         backgroundColor: Colors.transparent,
//         elevation: 0,
//         leading: IconButton(
//           icon: Icon(Icons.close, color: AppTheme.darkColor),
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

//               // Success Icon
//               Container(
//                 padding: EdgeInsets.all(24),
//                 decoration: BoxDecoration(
//                   color: AppTheme.greenLightColor.withOpacity(0.1),
//                   shape: BoxShape.circle,
//                 ),
//                 child: Icon(
//                   Icons.mark_email_read_outlined,
//                   size: 80,
//                   color: AppTheme.greenLightColor,
//                 ),
//               ),
//               SizedBox(height: 32),

//               // Title
//               Text(
//                 'Check Your Email',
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
//                 'We\'ve sent a password reset link to',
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
//               SizedBox(height: 32),

//               // Instructions Box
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
//                     _buildStep('1', 'Open your email inbox'),
//                     SizedBox(height: 8),
//                     _buildStep('2', 'Click the password reset link'),
//                     SizedBox(height: 8),
//                     _buildStep('3', 'Enter your new password'),
//                     SizedBox(height: 8),
//                     _buildStep('4', 'Login with your new password'),
//                     SizedBox(height: 12),
//                     Text(
//                       'The reset link will expire in 1 hour.',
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

//               // Resend Button
//               SizedBox(
//                 width: double.infinity,
//                 child: OutlinedButton.icon(
//                   onPressed: _canResend && !_isResending
//                       ? _resendResetEmail
//                       : null,
//                   icon: _isResending
//                       ? SizedBox(
//                           height: 20,
//                           width: 20,
//                           child: CircularProgressIndicator(
//                             color: AppTheme.greenLightColor,
//                             strokeWidth: 2,
//                           ),
//                         )
//                       : Icon(Icons.refresh),
//                   label: Text(
//                     _canResend
//                         ? 'Resend Reset Link'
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
//               SizedBox(height: 16),

//               // Back to Login Button
//               SizedBox(
//                 width: double.infinity,
//                 child: ElevatedButton(
//                   onPressed: () {
//                     Navigator.pushAndRemoveUntil(
//                       context,
//                       MaterialPageRoute(builder: (_) => LoginScreen()),
//                       (route) => false,
//                     );
//                   },
//                   child: Text('Back to Login', style: TextStyle(fontSize: 16)),
//                 ),
//               ),
//               SizedBox(height: 24),

//               // Spam Folder Warning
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
