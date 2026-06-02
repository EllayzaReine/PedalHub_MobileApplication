import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/app_theme.dart';
import '../providers/auth_provider.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Forgot Password Screen
//
//  Flow:
//   1. User enters their SR-Code / Employee No. and taps "Continue"
//   2. We hit the backend to check if the user exists
//      a. Not found            → show "ID not found" snackbar
//      b. Found + first login  → show FirstLoginNotice (contact admin)
//      c. Found + not first    → send reset email → show EmailSentView
// ─────────────────────────────────────────────────────────────────────────────

enum _ForgotState { form, loading, firstLogin, emailSent }

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({Key? key}) : super(key: key);

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  String _selectedRole = 'student'; // 'student' | 'personnel'

  final _studentIdController = TextEditingController();
  final _personnelIdController = TextEditingController();

  _ForgotState _state = _ForgotState.form;

  // Filled in after successful lookup
  String _maskedEmail = '';
  String _resolvedId = '';

  @override
  void dispose() {
    _studentIdController.dispose();
    _personnelIdController.dispose();
    super.dispose();
  }

  // ── Submit handler ────────────────────────────────────────────────────────

  Future<void> _handleSubmit() async {
    final id = _selectedRole == 'student'
        ? _studentIdController.text.trim()
        : _personnelIdController.text.trim();

    if (id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _selectedRole == 'student'
                ? 'Please enter your SR-Code'
                : 'Please enter your Employee No.',
          ),
          backgroundColor: AppTheme.redColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _state = _ForgotState.loading);

    final auth = Provider.of<AuthProvider>(context, listen: false);

    // ── Call auth provider ────────────────────────────────────────────────
    // Expected return map keys:
    //   success        : bool
    //   message        : String   (error text when success == false)
    //   isFirstLogin   : bool
    //   maskedEmail    : String   (e.g. "pe***@batstate-u.edu.ph")
    final result = await auth.sendPasswordResetEmail(id);
    // ---------------------------------------------------------------------

    if (!mounted) return;

    if (result['success'] != true) {
      setState(() => _state = _ForgotState.form);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result['message'] ?? 'User not found.'),
          backgroundColor: AppTheme.redColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    _resolvedId = id;
    _maskedEmail = result['maskedEmail'] ?? '';

    if (result['isFirstLogin'] == true) {
      setState(() => _state = _ForgotState.firstLogin);
    } else {
      setState(() => _state = _ForgotState.emailSent);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.whiteColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: AppTheme.darkColor),
          onPressed: () {
            if (_state != _ForgotState.form && _state != _ForgotState.loading) {
              setState(() => _state = _ForgotState.form);
            } else {
              Navigator.pop(context);
            }
          },
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: _buildBody(),
        ),
      ),
    );
  }

  Widget _buildBody() {
    switch (_state) {
      case _ForgotState.loading:
        return _buildLoadingView();
      case _ForgotState.firstLogin:
        return _buildFirstLoginNotice();
      case _ForgotState.emailSent:
        return _buildEmailSentView();
      case _ForgotState.form:
        return _buildFormView();
    }
  }

  // ── 1. Form view ──────────────────────────────────────────────────────────

  Widget _buildFormView() {
    final idLabel = _selectedRole == 'student' ? 'SR-Code' : 'Employee No.';
    final idHint = _selectedRole == 'student' ? 'e.g. 22-12345' : 'e.g. E1234';
    final controller = _selectedRole == 'student'
        ? _studentIdController
        : _personnelIdController;
    final maxLen = _selectedRole == 'student' ? 8 : 5;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),

        Center(
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.redColor.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.lock_reset, size: 60, color: AppTheme.redColor),
          ),
        ),
        const SizedBox(height: 28),

        Text(
          'Forgot Password?',
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.bold,
            color: AppTheme.darkColor,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Enter your ID below and we\'ll check your account.',
          style: TextStyle(
            fontSize: 15,
            color: AppTheme.darkColor.withOpacity(0.6),
          ),
        ),
        const SizedBox(height: 32),

        // Role toggle
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppTheme.greenLightColor.withOpacity(0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppTheme.greenLightColor.withOpacity(0.4),
            ),
          ),
          child: Row(
            children: [
              _roleTab('student', Icons.school_outlined, 'Student'),
              _roleTab('personnel', Icons.work_outline, 'Personnel'),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // ID input
        TextFormField(
          key: ValueKey(_selectedRole),
          controller: controller,
          textCapitalization: _selectedRole == 'student'
              ? TextCapitalization.none
              : TextCapitalization.characters,
          maxLength: maxLen,
          decoration: InputDecoration(
            labelText: idLabel,
            hintText: idHint,
            prefixIcon: Icon(
              Icons.badge_outlined,
              color: AppTheme.greenLightColor,
            ),
            counterText: '',
          ),
        ),
        const SizedBox(height: 32),

        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _handleSubmit,
            child: const Text('Continue', style: TextStyle(fontSize: 16)),
          ),
        ),
        const SizedBox(height: 20),

        Center(
          child: TextButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: Icon(Icons.arrow_back, color: AppTheme.redColor, size: 18),
            label: Text(
              'Back to Login',
              style: TextStyle(color: AppTheme.redColor, fontSize: 15),
            ),
          ),
        ),
      ],
    );
  }

  // ── 2. Loading view ───────────────────────────────────────────────────────

  Widget _buildLoadingView() {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.6,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: AppTheme.redColor),
            const SizedBox(height: 20),
            Text(
              'Checking your account…',
              style: TextStyle(
                fontSize: 15,
                color: AppTheme.darkColor.withOpacity(0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── 3. First-login notice ─────────────────────────────────────────────────

  Widget _buildFirstLoginNotice() {
    final idLabel = _selectedRole == 'student' ? 'SR-Code' : 'Employee No.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),

        Center(
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.redColor.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.info_outline, size: 64, color: AppTheme.redColor),
          ),
        ),
        const SizedBox(height: 28),

        Text(
          'Account Not Yet Activated',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: AppTheme.darkColor,
          ),
        ),
        const SizedBox(height: 10),

        Text(
          'Your account exists but has never been logged into. A password reset isn\'t needed yet — your default password is already your $idLabel.',
          style: TextStyle(
            fontSize: 14,
            color: AppTheme.darkColor.withOpacity(0.65),
            height: 1.5,
          ),
        ),
        const SizedBox(height: 24),

        // Tip card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.greenLightColor.withOpacity(0.07),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppTheme.greenLightColor.withOpacity(0.3),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.tips_and_updates_outlined,
                    size: 18,
                    color: AppTheme.greenLightColor,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'What to do',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: AppTheme.darkColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _stepRow('1', 'Go back to login'),
              const SizedBox(height: 8),
              _stepRow('2', 'Enter your $idLabel as both your ID and password'),
              const SizedBox(height: 8),
              _stepRow(
                '3',
                'You will be asked to set a new password on first login',
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // If they genuinely forgot even the SR-code
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.redColor.withOpacity(0.06),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.redColor.withOpacity(0.2)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.support_agent, color: AppTheme.redColor, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'If you still can\'t log in, contact your administrator and provide your $idLabel ($_resolvedId) so they can assist you.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.darkColor.withOpacity(0.75),
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),

        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Back to Login', style: TextStyle(fontSize: 16)),
          ),
        ),
        const SizedBox(height: 32),
      ],
    );
  }

  // ── 4. Email sent confirmation ────────────────────────────────────────────

  Widget _buildEmailSentView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),

        Center(
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.greenLightColor.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.mark_email_read_outlined,
              size: 64,
              color: AppTheme.greenLightColor,
            ),
          ),
        ),
        const SizedBox(height: 28),

        Text(
          'Check Your Email',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.bold,
            color: AppTheme.darkColor,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'We\'ve sent a password reset link to:',
          style: TextStyle(
            fontSize: 14,
            color: AppTheme.darkColor.withOpacity(0.65),
          ),
        ),
        const SizedBox(height: 8),

        // Masked email display
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: AppTheme.greenLightColor.withOpacity(0.07),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppTheme.greenLightColor.withOpacity(0.35),
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.email_outlined,
                color: AppTheme.greenLightColor,
                size: 20,
              ),
              const SizedBox(width: 12),
              Text(
                _maskedEmail,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.darkColor,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Steps card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.whiteColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.greenLightColor),
            boxShadow: [
              BoxShadow(
                color: AppTheme.darkColor.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Next Steps',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: AppTheme.darkColor,
                ),
              ),
              const SizedBox(height: 12),
              _stepRow('1', 'Open the email from PedalHub'),
              const SizedBox(height: 8),
              _stepRow('2', 'Click the password reset link'),
              const SizedBox(height: 8),
              _stepRow('3', 'Create a new password and log in'),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Resend / expiry note
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.redColor.withOpacity(0.06),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.redColor.withOpacity(0.2)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.timer_outlined, color: AppTheme.redColor, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'The link expires in 15 minutes. If you don\'t see the email, check your spam folder or tap "Try Again" below.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.darkColor.withOpacity(0.75),
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),

        // Try again
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: () => setState(() => _state = _ForgotState.form),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              side: BorderSide(color: AppTheme.redColor),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Text(
              'Try Again',
              style: TextStyle(
                color: AppTheme.redColor,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),

        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Back to Login', style: TextStyle(fontSize: 16)),
          ),
        ),
        const SizedBox(height: 32),
      ],
    );
  }

  // ── Small widgets ─────────────────────────────────────────────────────────

  Widget _roleTab(String role, IconData icon, String label) {
    final active = _selectedRole == role;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (_state == _ForgotState.form) {
            setState(() => _selectedRole = role);
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: active ? AppTheme.redColor : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: AppTheme.redColor.withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: active
                    ? Colors.white
                    : AppTheme.darkColor.withOpacity(0.6),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: active
                      ? Colors.white
                      : AppTheme.darkColor.withOpacity(0.6),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stepRow(String number, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: AppTheme.greenLightColor,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              number,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.darkColor.withOpacity(0.75),
                height: 1.4,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
