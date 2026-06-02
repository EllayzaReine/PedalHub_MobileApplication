// import 'package:flutter/material.dart';
// import 'package:provider/provider.dart';
// import '../config/app_theme.dart';
// import '../providers/auth_provider.dart';
// import '../widgets/terms_dialog.dart';
// import 'setup_screen.dart';
// import 'email_verification_screen.dart';

// class SignupScreen extends StatefulWidget {
//   const SignupScreen({Key? key}) : super(key: key);

//   @override
//   State<SignupScreen> createState() => _SignupScreenState();
// }

// class _SignupScreenState extends State<SignupScreen> {
//   final _formKey = GlobalKey<FormState>();
//   final _emailController = TextEditingController();
//   final _passwordController = TextEditingController();
//   final _confirmPasswordController = TextEditingController();
//   bool _obscurePassword = true;
//   bool _obscureConfirmPassword = true;
//   String _selectedUserType = 'student'; // 'student' or 'staff'

//   @override
//   void dispose() {
//     _emailController.dispose();
//     _passwordController.dispose();
//     _confirmPasswordController.dispose();
//     super.dispose();
//   }

//   void _showTermsDialog() {
//     showDialog(
//       context: context,
//       barrierDismissible: false,
//       builder: (context) => TermsDialog(onAccept: _proceedWithSignup),
//     );
//   }

//   Future<void> _proceedWithSignup() async {
//     if (!_formKey.currentState!.validate()) return;

//     final authProvider = Provider.of<AuthProvider>(context, listen: false);

//     final result = await authProvider.signUpWithEmail(
//       _emailController.text.trim(),
//       _passwordController.text,
//       _selectedUserType,
//     );

//     if (result['success']) {
//       // Navigate to email verification screen
//       Navigator.pushReplacement(
//         context,
//         MaterialPageRoute(
//           builder: (_) => EmailVerificationScreen(
//             email: _emailController.text.trim(),
//             userType: _selectedUserType,
//           ),
//         ),
//       );
//     } else {
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text(result['message'] ?? 'Signup failed'),
//           backgroundColor: AppTheme.redColor,
//         ),
//       );
//     }
//   }

//   Future<void> _signupWithGoogle() async {
//     final authProvider = Provider.of<AuthProvider>(context, listen: false);
//     final result = await authProvider.signInWithGoogle();

//     if (result['success']) {
//       if (result['needsSetup']) {
//         // Use the selected user type from the boxes
//         final email = result['email'] as String;
//         final isGsuiteEmail = email.endsWith('@g.batstate-u.edu.ph');

//         // Show terms dialog first
//         showDialog(
//           context: context,
//           barrierDismissible: false,
//           builder: (context) => TermsDialog(
//             onAccept: () {
//               Navigator.pushReplacement(
//                 context,
//                 MaterialPageRoute(
//                   builder: (_) => SetupScreen(
//                     email: result['email'],
//                     name: result['name'],
//                     photoUrl: result['photoUrl'],
//                     isGsuite: isGsuiteEmail,
//                     userType: _selectedUserType, // Use selected type
//                   ),
//                 ),
//               );
//             },
//           ),
//         );
//       }
//     } else {
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text(result['message'] ?? 'Signup failed'),
//           backgroundColor: AppTheme.redColor,
//         ),
//       );
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     final authProvider = Provider.of<AuthProvider>(context);

//     return Scaffold(
//       backgroundColor: AppTheme.whiteColor,
//       appBar: AppBar(
//         backgroundColor: Colors.transparent,
//         elevation: 0,
//         leading: IconButton(
//           icon: Icon(Icons.arrow_back, color: AppTheme.darkColor),
//           onPressed: () => Navigator.pop(context),
//         ),
//       ),
//       body: SafeArea(
//         child: SingleChildScrollView(
//           padding: EdgeInsets.all(24),
//           child: Form(
//             key: _formKey,
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 // Title
//                 Text(
//                   'Create Account',
//                   style: TextStyle(
//                     fontSize: 32,
//                     fontWeight: FontWeight.bold,
//                     color: AppTheme.darkColor,
//                   ),
//                 ),
//                 SizedBox(height: 8),
//                 Text(
//                   'Sign up to get started',
//                   style: TextStyle(
//                     fontSize: 16,
//                     color: AppTheme.darkColor.withOpacity(0.6),
//                   ),
//                 ),
//                 SizedBox(height: 40),

//                 // User Type Selection
//                 Text(
//                   'I am a:',
//                   style: TextStyle(
//                     fontSize: 16,
//                     fontWeight: FontWeight.w600,
//                     color: AppTheme.darkColor,
//                   ),
//                 ),
//                 SizedBox(height: 12),
//                 Row(
//                   children: [
//                     Expanded(
//                       child: GestureDetector(
//                         onTap: () =>
//                             setState(() => _selectedUserType = 'student'),
//                         child: Container(
//                           padding: EdgeInsets.all(16),
//                           decoration: BoxDecoration(
//                             color: _selectedUserType == 'student'
//                                 ? AppTheme.redColor
//                                 : AppTheme.whiteColor,
//                             borderRadius: BorderRadius.circular(12),
//                             border: Border.all(
//                               color: _selectedUserType == 'student'
//                                   ? AppTheme.redColor
//                                   : AppTheme.greenLightColor,
//                               width: 2,
//                             ),
//                           ),
//                           child: Column(
//                             children: [
//                               Icon(
//                                 Icons.school,
//                                 size: 32,
//                                 color: _selectedUserType == 'student'
//                                     ? AppTheme.whiteColor
//                                     : AppTheme.darkColor,
//                               ),
//                               SizedBox(height: 8),
//                               Text(
//                                 'Student',
//                                 style: TextStyle(
//                                   fontWeight: FontWeight.w600,
//                                   color: _selectedUserType == 'student'
//                                       ? AppTheme.whiteColor
//                                       : AppTheme.darkColor,
//                                 ),
//                               ),
//                             ],
//                           ),
//                         ),
//                       ),
//                     ),
//                     SizedBox(width: 16),
//                     Expanded(
//                       child: GestureDetector(
//                         onTap: () =>
//                             setState(() => _selectedUserType = 'staff'),
//                         child: Container(
//                           padding: EdgeInsets.all(16),
//                           decoration: BoxDecoration(
//                             color: _selectedUserType == 'staff'
//                                 ? AppTheme.redColor
//                                 : AppTheme.whiteColor,
//                             borderRadius: BorderRadius.circular(12),
//                             border: Border.all(
//                               color: _selectedUserType == 'staff'
//                                   ? AppTheme.redColor
//                                   : AppTheme.greenLightColor,
//                               width: 2,
//                             ),
//                           ),
//                           child: Column(
//                             children: [
//                               Icon(
//                                 Icons.work,
//                                 size: 32,
//                                 color: _selectedUserType == 'staff'
//                                     ? AppTheme.whiteColor
//                                     : AppTheme.darkColor,
//                               ),
//                               SizedBox(height: 8),
//                               Text(
//                                 'Staff',
//                                 style: TextStyle(
//                                   fontWeight: FontWeight.w600,
//                                   color: _selectedUserType == 'staff'
//                                       ? AppTheme.whiteColor
//                                       : AppTheme.darkColor,
//                                 ),
//                               ),
//                             ],
//                           ),
//                         ),
//                       ),
//                     ),
//                   ],
//                 ),
//                 SizedBox(height: 24),

//                 // Email Domain Note
//                 Container(
//                   padding: EdgeInsets.all(12),
//                   decoration: BoxDecoration(
//                     color: AppTheme.greenLightColor.withOpacity(0.1),
//                     borderRadius: BorderRadius.circular(8),
//                     border: Border.all(
//                       color: AppTheme.greenLightColor.withOpacity(0.3),
//                     ),
//                   ),
//                   child: Row(
//                     children: [
//                       Icon(
//                         Icons.info_outline,
//                         color: AppTheme.greenLightColor,
//                         size: 20,
//                       ),
//                       SizedBox(width: 12),
//                       Expanded(
//                         child: Text(
//                           _selectedUserType == 'student'
//                               ? 'Use your @g.batstate-u.edu.ph email or personal email'
//                               : 'Staff can use any email including @g.batstate-u.edu.ph',
//                           style: TextStyle(
//                             fontSize: 12,
//                             color: AppTheme.greenLightColor,
//                           ),
//                         ),
//                       ),
//                     ],
//                   ),
//                 ),
//                 SizedBox(height: 24),

//                 // Email Field
//                 TextFormField(
//                   controller: _emailController,
//                   keyboardType: TextInputType.emailAddress,
//                   decoration: InputDecoration(
//                     labelText: 'Email',
//                     prefixIcon: Icon(
//                       Icons.email_outlined,
//                       color: AppTheme.greenLightColor,
//                     ),
//                     hintText: 'your-email@example.com',
//                   ),
//                   validator: (value) {
//                     if (value == null || value.isEmpty) {
//                       return 'Please enter your email';
//                     }
//                     if (!value.contains('@')) {
//                       return 'Please enter a valid email';
//                     }
//                     return null;
//                   },
//                 ),
//                 SizedBox(height: 20),

//                 // Password Field
//                 TextFormField(
//                   controller: _passwordController,
//                   obscureText: _obscurePassword,
//                   decoration: InputDecoration(
//                     labelText: 'Password',
//                     prefixIcon: Icon(
//                       Icons.lock_outline,
//                       color: AppTheme.greenLightColor,
//                     ),
//                     suffixIcon: IconButton(
//                       icon: Icon(
//                         _obscurePassword
//                             ? Icons.visibility_off
//                             : Icons.visibility,
//                         color: AppTheme.greenLightColor,
//                       ),
//                       onPressed: () {
//                         setState(() => _obscurePassword = !_obscurePassword);
//                       },
//                     ),
//                   ),
//                   validator: (value) {
//                     if (value == null || value.isEmpty) {
//                       return 'Please enter a password';
//                     }
//                     if (value.length < 6) {
//                       return 'Password must be at least 6 characters';
//                     }
//                     return null;
//                   },
//                 ),
//                 SizedBox(height: 20),

//                 // Confirm Password Field
//                 TextFormField(
//                   controller: _confirmPasswordController,
//                   obscureText: _obscureConfirmPassword,
//                   decoration: InputDecoration(
//                     labelText: 'Confirm Password',
//                     prefixIcon: Icon(
//                       Icons.lock_outline,
//                       color: AppTheme.greenLightColor,
//                     ),
//                     suffixIcon: IconButton(
//                       icon: Icon(
//                         _obscureConfirmPassword
//                             ? Icons.visibility_off
//                             : Icons.visibility,
//                         color: AppTheme.greenLightColor,
//                       ),
//                       onPressed: () {
//                         setState(
//                           () => _obscureConfirmPassword =
//                               !_obscureConfirmPassword,
//                         );
//                       },
//                     ),
//                   ),
//                   validator: (value) {
//                     if (value == null || value.isEmpty) {
//                       return 'Please confirm your password';
//                     }
//                     if (value != _passwordController.text) {
//                       return 'Passwords do not match';
//                     }
//                     return null;
//                   },
//                 ),
//                 SizedBox(height: 32),

//                 // Signup Button
//                 SizedBox(
//                   width: double.infinity,
//                   child: ElevatedButton(
//                     onPressed: authProvider.isLoading ? null : _showTermsDialog,
//                     child: authProvider.isLoading
//                         ? SizedBox(
//                             height: 20,
//                             width: 20,
//                             child: CircularProgressIndicator(
//                               color: AppTheme.whiteColor,
//                               strokeWidth: 2,
//                             ),
//                           )
//                         : Text('Sign Up', style: TextStyle(fontSize: 16)),
//                   ),
//                 ),
//                 SizedBox(height: 24),

//                 // Divider
//                 Row(
//                   children: [
//                     Expanded(child: Divider(color: AppTheme.greenLightColor)),
//                     Padding(
//                       padding: EdgeInsets.symmetric(horizontal: 16),
//                       child: Text(
//                         'OR',
//                         style: TextStyle(
//                           color: AppTheme.darkColor.withOpacity(0.6),
//                           fontWeight: FontWeight.w500,
//                         ),
//                       ),
//                     ),
//                     Expanded(child: Divider(color: AppTheme.greenLightColor)),
//                   ],
//                 ),
//                 SizedBox(height: 24),

//                 // Google Sign In Button
//                 SizedBox(
//                   width: double.infinity,
//                   child: OutlinedButton.icon(
//                     onPressed: authProvider.isLoading
//                         ? null
//                         : _signupWithGoogle,
//                     icon: Image.asset(
//                       'assets/icon/google_icon.png',
//                       height: 24,
//                     ),
//                     label: Text(
//                       'Continue with Google',
//                       style: TextStyle(fontSize: 16, color: AppTheme.darkColor),
//                     ),
//                     style: OutlinedButton.styleFrom(
//                       padding: EdgeInsets.symmetric(vertical: 16),
//                       side: BorderSide(color: AppTheme.greenLightColor),
//                       shape: RoundedRectangleBorder(
//                         borderRadius: BorderRadius.circular(12),
//                       ),
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//           ),
//         ),
//       ),
//     );
//   }
// }
