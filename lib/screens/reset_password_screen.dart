import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/app_theme.dart';
import '../providers/auth_provider.dart';
import 'login_screen.dart';

enum _PasswordStrength { empty, weak, fair, strong, veryStrong }

_PasswordStrength _evaluatePassword(String pw) {
  if (pw.isEmpty) return _PasswordStrength.empty;
  int score = 0;
  if (pw.length >= 8) score++;
  if (pw.contains(RegExp(r'[A-Z]'))) score++;
  if (pw.contains(RegExp(r'[a-z]'))) score++;
  if (pw.contains(RegExp(r'[0-9]'))) score++;
  if (pw.contains(RegExp(r"[!@#$%^&*()\-_=+\[\]{}|<>,.?/\\;:~'`]"))) score++;
  switch (score) {
    case 1:
    case 2:
      return _PasswordStrength.weak;
    case 3:
      return _PasswordStrength.fair;
    case 4:
      return _PasswordStrength.strong;
    default:
      return _PasswordStrength.veryStrong;
  }
}

String _strengthLabel(_PasswordStrength s) {
  switch (s) {
    case _PasswordStrength.empty:
      return '';
    case _PasswordStrength.weak:
      return 'Weak';
    case _PasswordStrength.fair:
      return 'Fair';
    case _PasswordStrength.strong:
      return 'Strong';
    case _PasswordStrength.veryStrong:
      return 'Very Strong';
  }
}

Color _strengthColor(_PasswordStrength s) {
  switch (s) {
    case _PasswordStrength.empty:
      return Colors.transparent;
    case _PasswordStrength.weak:
      return Colors.red;
    case _PasswordStrength.fair:
      return Colors.orange;
    case _PasswordStrength.strong:
      return Colors.lightGreen;
    case _PasswordStrength.veryStrong:
      return Colors.green;
  }
}

double _strengthFraction(_PasswordStrength s) {
  switch (s) {
    case _PasswordStrength.empty:
      return 0;
    case _PasswordStrength.weak:
      return 0.25;
    case _PasswordStrength.fair:
      return 0.5;
    case _PasswordStrength.strong:
      return 0.75;
    case _PasswordStrength.veryStrong:
      return 1.0;
  }
}

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({Key? key}) : super(key: key);

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  _PasswordStrength _strength = _PasswordStrength.empty;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _resetPassword() async {
    if (!_formKey.currentState!.validate()) return;

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final result = await authProvider.updatePassword(_passwordController.text);

    if (result['success']) {
      // Show success dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Icon(
                Icons.check_circle,
                color: AppTheme.greenLightColor,
                size: 28,
              ),
              SizedBox(width: 12),
              Text('Success!'),
            ],
          ),
          content: Text(
            'Your password has been reset successfully. You can now login with your new password.',
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (_) => LoginScreen()),
                  (route) => false,
                );
              },
              child: Text('Go to Login'),
            ),
          ],
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result['message'] ?? 'Failed to reset password'),
          backgroundColor: AppTheme.redColor,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);

    return Scaffold(
      backgroundColor: AppTheme.whiteColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Reset Password',
          style: TextStyle(color: AppTheme.darkColor),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(height: 20),

                // Icon
                Center(
                  child: Container(
                    padding: EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppTheme.greenLightColor.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.lock_open,
                      size: 60,
                      color: AppTheme.greenLightColor,
                    ),
                  ),
                ),
                SizedBox(height: 32),

                // Title
                Text(
                  'Create New Password',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Your new password must be different from your previous password.',
                  style: TextStyle(
                    fontSize: 16,
                    color: AppTheme.darkColor.withOpacity(0.6),
                  ),
                ),
                SizedBox(height: 40),

                // New Password Field
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  onChanged: (v) =>
                      setState(() => _strength = _evaluatePassword(v)),
                  decoration: InputDecoration(
                    labelText: 'New Password',
                    prefixIcon: Icon(
                      Icons.lock_outline,
                      color: AppTheme.greenLightColor,
                    ),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                        color: AppTheme.greenLightColor,
                      ),
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.isEmpty)
                      return 'Please enter a password';
                    if (v.length < 8 ||
                        !v.contains(RegExp(r'[A-Z]')) ||
                        !v.contains(RegExp(r'[a-z]')) ||
                        !v.contains(RegExp(r'[0-9]')) ||
                        !v.contains(
                          RegExp(r"[!@#$%^&*()\-_=+\[\]{}|<>,.?/\\;:~'`]"),
                        )) {
                      return 'Must be 8+ chars with upper, lower, number & special char';
                    }
                    return null;
                  },
                ),
                if (_strength != _PasswordStrength.empty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: _strengthFraction(_strength),
                            backgroundColor: Colors.grey.shade200,
                            valueColor: AlwaysStoppedAnimation(
                              _strengthColor(_strength),
                            ),
                            minHeight: 6,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        _strengthLabel(_strength),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _strengthColor(_strength),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 20),

                // Confirm Password Field
                TextFormField(
                  controller: _confirmPasswordController,
                  obscureText: _obscureConfirmPassword,
                  decoration: InputDecoration(
                    labelText: 'Confirm New Password',
                    prefixIcon: Icon(
                      Icons.lock_outline,
                      color: AppTheme.greenLightColor,
                    ),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureConfirmPassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                        color: AppTheme.greenLightColor,
                      ),
                      onPressed: () {
                        setState(
                          () => _obscureConfirmPassword =
                              !_obscureConfirmPassword,
                        );
                      },
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please confirm your password';
                    }
                    if (value != _passwordController.text) {
                      return 'Passwords do not match';
                    }
                    return null;
                  },
                ),
                SizedBox(height: 32),

                // Password Requirements
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.whiteColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.greenLightColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Password Requirements:',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: AppTheme.darkColor,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _buildRequirement(
                        '8+ characters',
                        _passwordController.text.length >= 8,
                      ),
                      _buildRequirement(
                        'Uppercase letter (A-Z)',
                        _passwordController.text.contains(RegExp(r'[A-Z]')),
                      ),
                      _buildRequirement(
                        'Lowercase letter (a-z)',
                        _passwordController.text.contains(RegExp(r'[a-z]')),
                      ),
                      _buildRequirement(
                        'Number (0-9)',
                        _passwordController.text.contains(RegExp(r'[0-9]')),
                      ),
                      _buildRequirement(
                        'Special character (!@#\$...)',
                        _passwordController.text.contains(
                          RegExp(r"[!@#$%^&*()\-_=+\[\]{}|<>,.?/\\;:~'`]"),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 32),

                // Reset Password Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: authProvider.isLoading ? null : _resetPassword,
                    child: authProvider.isLoading
                        ? SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              color: AppTheme.whiteColor,
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            'Reset Password',
                            style: TextStyle(fontSize: 16),
                          ),
                  ),
                ),
                SizedBox(height: 16),

                // Back to Login
                Center(
                  child: TextButton(
                    onPressed: () {
                      Navigator.pushAndRemoveUntil(
                        context,
                        MaterialPageRoute(builder: (_) => LoginScreen()),
                        (route) => false,
                      );
                    },
                    child: Text(
                      'Back to Login',
                      style: TextStyle(color: AppTheme.redColor, fontSize: 16),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRequirement(String text, bool met) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(
            met ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 16,
            color: met ? Colors.green : AppTheme.darkColor.withOpacity(0.35),
          ),
          const SizedBox(width: 8),
          Text(
            text,
            style: TextStyle(
              fontSize: 13,
              color: met
                  ? AppTheme.darkColor.withOpacity(0.8)
                  : AppTheme.darkColor.withOpacity(0.45),
            ),
          ),
        ],
      ),
    );
  }
}
