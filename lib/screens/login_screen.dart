import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pedalhub/screens/verification/quick_face_verification_screen.dart';
import 'package:provider/provider.dart';
import '../config/app_theme.dart';
import '../providers/auth_provider.dart';
import 'setup_screen.dart';
import 'main/main_navigation.dart';
import 'face_registration_screen_advanced.dart';
import 'forgot_password_screen.dart';
import '../main.dart' show navigatorKey;

class LoginScreen extends StatefulWidget {
  const LoginScreen({Key? key}) : super(key: key);

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Student form
  final _studentFormKey = GlobalKey<FormState>();
  final _srCodeController = TextEditingController();
  final _studentPasswordController = TextEditingController();
  bool _obscureStudentPassword = true;

  // Personnel form
  final _personnelFormKey = GlobalKey<FormState>();
  final _employeeNoController = TextEditingController();
  final _personnelPasswordController = TextEditingController();
  bool _obscurePersonnelPassword = true;

  bool _isLoading = false;

  // ── Login lockout ──────────────────────────────────────────────────────────
  int _loginAttempts = 0;
  static const int _maxLoginAttempts = 5;
  DateTime? _lockoutUntil;

  bool get _isLoginLockedOut =>
      _lockoutUntil != null && DateTime.now().isBefore(_lockoutUntil!);
  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _srCodeController.dispose();
    _employeeNoController.dispose();
    _studentPasswordController.dispose();
    _personnelPasswordController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  //  Login handlers
  // ---------------------------------------------------------------------------
  void _showLoginLockoutDialog() {
    final unlockTime = _lockoutUntil!;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future.delayed(const Duration(seconds: 1), () {
              if (context.mounted) setDialogState(() {});
            });

            final remaining = unlockTime.difference(DateTime.now());
            final done = remaining.isNegative;

            if (done) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (context.mounted) Navigator.of(context).pop();
              });
            }

            final minutes = remaining.inMinutes.clamp(0, 5);
            final seconds = remaining.inSeconds.remainder(60).clamp(0, 59);

            return Dialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppTheme.redColor.withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.lock_clock,
                        size: 40,
                        color: AppTheme.redColor,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Account Locked',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Too many failed login attempts.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: Colors.black54),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}',
                      style: TextStyle(
                        fontSize: 48,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.redColor,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      done
                          ? 'You may try again now.'
                          : 'Please wait before trying again',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    if (done) ...[
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.redColor,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Try Again',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _loginAsStudent() async {
    if (!_studentFormKey.currentState!.validate()) return;
    await _doLogin(_srCodeController.text.trim());
  }

  Future<void> _loginAsPersonnel() async {
    if (!_personnelFormKey.currentState!.validate()) return;
    await _doLogin(_employeeNoController.text.trim());
  }

  Future<void> _doLogin(String schoolId) async {
    // ── Lockout check ──────────────────────────────────────────────────────
    if (_isLoginLockedOut) {
      final remaining = _lockoutUntil!.difference(DateTime.now());
      final m = remaining.inMinutes;
      final s = remaining.inSeconds.remainder(60);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Too many failed attempts. Try again in '
            '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}.',
          ),
          backgroundColor: AppTheme.redColor,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    final password = _tabController.index == 0
        ? _studentPasswordController.text
        : _personnelPasswordController.text;

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final result = await authProvider.signIn(schoolId, password);

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (!result['success']) {
      _loginAttempts++;
      final remaining = _maxLoginAttempts - _loginAttempts;

      if (_loginAttempts >= _maxLoginAttempts) {
        setState(() {
          _lockoutUntil = DateTime.now().add(const Duration(minutes: 5));
          _loginAttempts = 0;
        });
        _showLoginLockoutDialog();
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${result['message'] ?? 'Login failed.'} '
            '($remaining attempt${remaining == 1 ? '' : 's'} remaining)',
          ),
          backgroundColor: AppTheme.redColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // Reset on success
    _loginAttempts = 0;
    _lockoutUntil = null;

    // Route based on account state
    if (result['isFirstLogin'] == true) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => SetupScreen(
            userId: result['userId'],
            schoolId: result['schoolId'],
            fullName: result['fullName'],
            userType: result['userType'],
            department: result['department'],
            email: result['email'], // ← add this
          ),
        ),
      );
      return;
    }

    if (result['needsFaceRegistration'] == true) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) =>
              FaceRegistrationScreenAdvanced(userId: result['userId']),
        ),
      );
      return;
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => QuickFaceVerificationScreen(
          userId: result['userId'],
          sessionId: 0,
          sessionType: 'login',
          onVerified: () {
            navigatorKey.currentState?.pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => MainNavigation()),
              (route) => false,
            );
          },
        ),
      ),
    );

    // Navigator.pushReplacement(
    //   context,
    //   MaterialPageRoute(builder: (_) => MainNavigation()),
    // );
  }

  // ---------------------------------------------------------------------------
  //  Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.whiteColor,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 24),

              // ── Logo ───────────────────────────────────────────────────────
              Center(
                child: Image.asset(
                  'assets/icon/app_icon.png',
                  width: 72,
                  height: 72,
                  errorBuilder: (_, __, ___) => Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: AppTheme.redColor,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(
                      Icons.directions_bike,
                      size: 40,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // ── Heading ────────────────────────────────────────────────────
              Center(
                child: Text(
                  'Welcome to PedalHub',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Center(
                child: Text(
                  'Sign in with your school credentials',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.darkColor.withOpacity(0.55),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // ── Student / Personnel Tab Toggle ─────────────────────────────
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppTheme.greenLightColor.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppTheme.greenLightColor.withOpacity(0.4),
                  ),
                ),
                child: TabBar(
                  controller: _tabController,
                  indicator: BoxDecoration(
                    color: AppTheme.redColor,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.redColor.withOpacity(0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  labelColor: Colors.white,
                  unselectedLabelColor: AppTheme.darkColor.withOpacity(0.55),
                  labelStyle: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                  unselectedLabelStyle: const TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 14,
                  ),
                  tabs: const [
                    Tab(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.school_outlined, size: 18),
                          SizedBox(width: 6),
                          Text('Student'),
                        ],
                      ),
                    ),
                    Tab(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.work_outline, size: 18),
                          SizedBox(width: 6),
                          Text('Personnel'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // ── Tab Forms + Buttons (scrollable so keyboard doesn't cover) ─
              Expanded(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: 280,
                        child: TabBarView(
                          controller: _tabController,
                          children: [
                            _buildStudentForm(),
                            _buildPersonnelForm(),
                          ],
                        ),
                      ),

                      // Forgot password
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 0),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const ForgotPasswordScreen(),
                            ),
                          ),
                          child: Text(
                            'Forgot Password?',
                            style: TextStyle(
                              color: AppTheme.redColor,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // ── Login Button ─────────────────────────────────────
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _isLoading || _isLoginLockedOut
                              ? null
                              : () {
                                  if (_tabController.index == 0) {
                                    _loginAsStudent();
                                  } else {
                                    _loginAsPersonnel();
                                  }
                                },
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            backgroundColor: AppTheme.redColor,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: _isLoading
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text(
                                  'Sign In',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // ── Footer ───────────────────────────────────────────
                      Center(
                        child: Text(
                          'Only registered school members can access PedalHub.\nContact your administrator if you cannot log in.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.darkColor.withOpacity(0.4),
                            height: 1.6,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  //  Student form
  // ---------------------------------------------------------------------------

  Widget _buildStudentForm() {
    return Form(
      key: _studentFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // SR-Code
          TextFormField(
            controller: _srCodeController,
            textCapitalization: TextCapitalization.characters,
            maxLength: 8,
            inputFormatters: [
              LengthLimitingTextInputFormatter(8),
              FilteringTextInputFormatter.allow(RegExp(r'[0-9\-]')),
            ],
            decoration: InputDecoration(
              labelText: 'SR-Code',
              hintText: 'e.g. 22-00001',
              counterText: '',
              prefixIcon: Icon(
                Icons.badge_outlined,
                color: AppTheme.greenLightColor,
              ),
            ),
            validator: (v) {
              if (v == null || v.trim().isEmpty)
                return 'Please enter your SR-Code';
              if (v.trim().length != 8) return 'SR-Code must be 8 characters';
              return null;
            },
          ),
          const SizedBox(height: 16),

          // Password
          TextFormField(
            controller: _studentPasswordController,
            obscureText: _obscureStudentPassword,
            decoration: InputDecoration(
              labelText: 'Password',
              hintText: 'Enter your password',
              prefixIcon: Icon(
                Icons.lock_outline,
                color: AppTheme.greenLightColor,
              ),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureStudentPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: AppTheme.greenLightColor,
                ),
                onPressed: () => setState(
                  () => _obscureStudentPassword = !_obscureStudentPassword,
                ),
              ),
            ),
            validator: (v) {
              if (v == null || v.isEmpty) return 'Please enter your password';
              return null;
            },
          ),
          const SizedBox(height: 12),

          // Default password hint
          _defaultPasswordHint('SR-Code'),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  //  Personnel form
  // ---------------------------------------------------------------------------

  Widget _buildPersonnelForm() {
    return Form(
      key: _personnelFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Employee No.
          TextFormField(
            controller: _employeeNoController,
            textCapitalization: TextCapitalization.characters,
            maxLength: 5,
            inputFormatters: [
              LengthLimitingTextInputFormatter(5),
              FilteringTextInputFormatter.allow(RegExp(r'[0-9\-]')),
            ],
            decoration: InputDecoration(
              labelText: 'Employee No.',
              hintText: 'e.g. E-001',
              counterText: '',
              prefixIcon: Icon(
                Icons.badge_outlined,
                color: AppTheme.greenLightColor,
              ),
            ),
            validator: (v) {
              if (v == null || v.trim().isEmpty) {
                return 'Please enter your Employee No.';
              }
              if (v.trim().length != 5) {
                return 'Employee No. must be 5 characters';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),

          // Password
          TextFormField(
            controller: _personnelPasswordController,
            obscureText: _obscurePersonnelPassword,
            decoration: InputDecoration(
              labelText: 'Password',
              hintText: 'Enter your password',
              prefixIcon: Icon(
                Icons.lock_outline,
                color: AppTheme.greenLightColor,
              ),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePersonnelPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: AppTheme.greenLightColor,
                ),
                onPressed: () => setState(
                  () => _obscurePersonnelPassword = !_obscurePersonnelPassword,
                ),
              ),
            ),
            validator: (v) {
              if (v == null || v.isEmpty) return 'Please enter your password';
              return null;
            },
          ),
          const SizedBox(height: 12),

          // Default password hint
          _defaultPasswordHint('Employee No.'),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  //  Shared hint widget
  // ---------------------------------------------------------------------------

  Widget _defaultPasswordHint(String idLabel) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.greenLightColor.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 15, color: AppTheme.greenLightColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'First time? Your default password is your $idLabel.',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.darkColor.withOpacity(0.65),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
