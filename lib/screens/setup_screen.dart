import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter/gestures.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:geocoding/geocoding.dart';
import 'dart:io';
import 'dart:async';
import '../config/app_theme.dart';
import '../config/supabase_config.dart';
import '../providers/auth_provider.dart';
import 'face_registration_screen_advanced.dart';
import '../main.dart';

// =============================================================================
//  Password Strength
// =============================================================================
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

// =============================================================================
//  SetupScreen
// =============================================================================

class SetupScreen extends StatefulWidget {
  final String userId;
  final String schoolId;
  final String fullName;
  final String userType; // 'student' | 'personnel'
  final String department;
  final String email;

  const SetupScreen({
    Key? key,
    required this.userId,
    required this.schoolId,
    required this.fullName,
    required this.userType,
    required this.department,
    required this.email,
  }) : super(key: key);

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _formKey = GlobalKey<FormState>();

  File? _profileImage;

  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  _PasswordStrength _strength = _PasswordStrength.empty;
  Timer? _verificationCheckTimer;

  final _nameController = TextEditingController();
  final _addressController = TextEditingController();
  late final TextEditingController _emailController;
  DateTime? _birthday;
  int? _age;
  String? _sex;
  String? _civilStatus;
  String? _phone;

  DateTime? _startDate;

  double? _lat;
  double? _lng;
  LatLng? _selectedLocation;

  bool _isSaving = false;

  // ── Email verification state (personnel only) ──────────────────────────────
  bool _emailVerified = false;
  bool _verificationSent = false;
  bool _isSendingVerification = false;
  StreamSubscription? _authSub;

  bool get _isPersonnel => widget.userType == 'personnel';
  @override
  void initState() {
    super.initState();
    _nameController.text = widget.fullName;
    _emailController = TextEditingController(text: widget.email);
    _selectedLocation = const LatLng(13.7565, 121.0583);

    // Listen for email change confirmation coming back from the deep link
    if (_isPersonnel) {
      final currentAuthEmail =
          SupabaseConfig.client.auth.currentUser?.email ?? '';
      if (currentAuthEmail.isNotEmpty &&
          !currentAuthEmail.endsWith('@pedalhub.com')) {
        _emailVerified = true;
        _emailController.text = currentAuthEmail;
      }

      emailVerifiedNotifier.addListener(_onEmailVerifiedFromDeepLink);

      if (!_emailVerified && emailVerifiedNotifier.value.isNotEmpty) {
        _emailVerified = true;
        _emailController.text = emailVerifiedNotifier.value;
      }

      // Poll every 2 seconds until verified
      _verificationCheckTimer = Timer.periodic(const Duration(seconds: 2), (
        _,
      ) async {
        if (_emailVerified) {
          _verificationCheckTimer?.cancel();
          return;
        }
        try {
          await SupabaseConfig.client.auth.refreshSession();
          final email = SupabaseConfig.client.auth.currentUser?.email ?? '';
          if (email.isNotEmpty && !email.endsWith('@pedalhub.com') && mounted) {
            setState(() {
              _emailVerified = true;
              _emailController.text = email;
            });
            _verificationCheckTimer?.cancel();
          }
        } catch (_) {}
      });
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _verificationCheckTimer?.cancel();
    emailVerifiedNotifier.removeListener(_onEmailVerifiedFromDeepLink);
    _nameController.dispose();
    _addressController.dispose();
    _emailController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }
  // ---------------------------------------------------------------------------
  //  Helpers
  // ---------------------------------------------------------------------------

  bool _validatePassword(String pw) =>
      pw.length >= 8 &&
      pw.contains(RegExp(r'[A-Z]')) &&
      pw.contains(RegExp(r'[a-z]')) &&
      pw.contains(RegExp(r'[0-9]')) &&
      pw.contains(RegExp(r"[!@#$%^&*()\-_=+\[\]{}|<>,.?/\\;:~'`]"));

  void _snack(String msg, {Color? color}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: color ?? AppTheme.redColor),
    );
  }

  Widget _sectionHeader(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.redColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: AppTheme.redColor, size: 20),
          ),
          const SizedBox(width: 12),
          Text(
            title,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard(List<Widget> children) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: AppTheme.whiteColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.greenLightColor.withOpacity(0.4)),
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
        children: children,
      ),
    );
  }

  Widget _buildPasswordRule(String label, bool met) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(
            met ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 16,
            color: met ? Colors.green : AppTheme.darkColor.withOpacity(0.35),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: met
                  ? AppTheme.darkColor.withOpacity(0.8)
                  : AppTheme.darkColor.withOpacity(0.45),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  //  Profile picture
  // ---------------------------------------------------------------------------

  Future<void> _pickImage() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
    );
    if (file != null) setState(() => _profileImage = File(file.path));
  }

  Future<String?> _uploadProfilePicture() async {
    if (_profileImage == null) return null;
    try {
      final bytes = await _profileImage!.readAsBytes();
      final ext = _profileImage!.path.split('.').last;
      final path =
          'profile-pictures/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await SupabaseConfig.client.storage
          .from('profile-pictures')
          .uploadBinary(path, bytes);
      return SupabaseConfig.client.storage
          .from('profile-pictures')
          .getPublicUrl(path);
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  //  Map picker
  // ---------------------------------------------------------------------------

  void _showMapPicker() {
    final searchController = TextEditingController();
    GoogleMapController? localMapController;
    bool mapLoaded = false;
    bool showMap = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            if (!showMap) {
              Future.delayed(const Duration(milliseconds: 400), () {
                if (context.mounted) {
                  setModalState(() => showMap = true);
                }
              });
            }
            return Container(
              height: MediaQuery.of(context).size.height,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 10, bottom: 4),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Select Location Coordinates',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            searchController.dispose();
                            Navigator.pop(context);
                          },
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: TextFormField(
                      controller: searchController,
                      decoration: InputDecoration(
                        hintText: 'Search location to navigate map',
                        prefixIcon: Icon(
                          Icons.search,
                          color: AppTheme.greenLightColor,
                        ),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () => searchController.clear(),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onFieldSubmitted: (value) async {
                        if (value.isEmpty) return;
                        try {
                          final locations = await locationFromAddress(value);
                          if (locations.isNotEmpty) {
                            final pos = LatLng(
                              locations[0].latitude,
                              locations[0].longitude,
                            );
                            setModalState(() {
                              _selectedLocation = pos;
                              _lat = pos.latitude;
                              _lng = pos.longitude;
                            });
                            await Future.delayed(
                              const Duration(milliseconds: 300),
                            );
                            await localMapController?.animateCamera(
                              CameraUpdate.newLatLngZoom(pos, 18),
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: const Text(
                                  'Location not found. Try another search term.',
                                ),
                                backgroundColor: AppTheme.redColor,
                              ),
                            );
                          }
                        }
                      },
                    ),
                  ),
                  if (_selectedLocation != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.greenLightColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.location_on,
                              color: AppTheme.redColor,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Lat: ${_selectedLocation!.latitude.toStringAsFixed(6)}, '
                                'Lng: ${_selectedLocation!.longitude.toStringAsFixed(6)}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Expanded(
                    child: Stack(
                      children: [
                        if (showMap)
                          GoogleMap(
                            gestureRecognizers: {
                              Factory<OneSequenceGestureRecognizer>(
                                () => EagerGestureRecognizer(),
                              ),
                            },
                            initialCameraPosition: CameraPosition(
                              target:
                                  _selectedLocation ??
                                  const LatLng(13.7565, 121.0583),
                              zoom: 17,
                            ),
                            mapType: MapType.hybrid,
                            myLocationButtonEnabled: false,
                            zoomControlsEnabled: false,
                            onMapCreated: (controller) {
                              localMapController = controller;
                              setModalState(() => mapLoaded = true);
                            },
                            onTap: (position) {
                              setModalState(() {
                                _selectedLocation = position;
                                _lat = position.latitude;
                                _lng = position.longitude;
                              });
                            },
                            markers: _selectedLocation != null
                                ? {
                                    Marker(
                                      markerId: const MarkerId('selected'),
                                      position: _selectedLocation!,
                                      icon:
                                          BitmapDescriptor.defaultMarkerWithHue(
                                            BitmapDescriptor.hueRed,
                                          ),
                                    ),
                                  }
                                : {},
                          ),
                        if (!mapLoaded || !showMap)
                          Container(
                            color: Colors.grey.shade100,
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircularProgressIndicator(
                                    color: AppTheme.redColor,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Loading map...',
                                    style: TextStyle(
                                      color: AppTheme.darkColor.withOpacity(
                                        0.6,
                                      ),
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _selectedLocation != null
                            ? () {
                                setState(() {});
                                searchController.dispose();
                                Navigator.pop(context);
                              }
                            : null,
                        child: const Text('Confirm Coordinates'),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
  // ---------------------------------------------------------------------------
  //  Date pickers
  // ---------------------------------------------------------------------------

  Future<void> _pickBirthday() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _isPersonnel ? DateTime(1980) : DateTime(2000),
      firstDate: DateTime(1950),
      lastDate: DateTime.now(),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: ColorScheme.light(
            primary: AppTheme.redColor,
            onPrimary: AppTheme.whiteColor,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      final today = DateTime.now();
      int age = today.year - picked.year;
      if (today.month < picked.month ||
          (today.month == picked.month && today.day < picked.day)) {
        age--;
      }
      setState(() {
        _birthday = picked;
        _age = age;
      });
    }
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().subtract(const Duration(days: 365)),
      firstDate: DateTime(1980),
      lastDate: DateTime.now(),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: ColorScheme.light(
            primary: AppTheme.redColor,
            onPrimary: AppTheme.whiteColor,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _startDate = picked);
  }

  Future<void> _sendVerificationEmail() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      _snack('Please enter your email first');
      return;
    }
    final emailRegex = RegExp(r'^[\w\.\+\-]+@[\w\-]+\.[a-zA-Z]{2,}$');
    if (!emailRegex.hasMatch(email)) {
      _snack('Please enter a valid email address');
      return;
    }

    setState(() => _isSendingVerification = true);

    final result = await Provider.of<AuthProvider>(
      context,
      listen: false,
    ).updateEmail(email);

    if (!mounted) return;
    setState(() => _isSendingVerification = false);

    if (result['success'] == true) {
      setState(() => _verificationSent = true);
      _snack('Verification email sent! Check your inbox.');
    } else {
      _snack(result['message'] ?? 'Failed to send verification email');
    }
  }

  Widget _buildPersonnelEmailSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          enabled: !_emailVerified,
          decoration: InputDecoration(
            labelText: 'Personal / Work Email',
            hintText: 'e.g. juan.dela.cruz@example.com',
            prefixIcon: Icon(
              Icons.email_outlined,
              color: _emailVerified ? Colors.green : AppTheme.greenLightColor,
            ),
            suffixIcon: _emailVerified
                ? const Icon(Icons.verified, color: Colors.green, size: 22)
                : null,
            enabledBorder: _emailVerified
                ? OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: Colors.green,
                      width: 1.5,
                    ),
                  )
                : null,
          ),
          onChanged: (_) {
            if (_verificationSent && !_emailVerified) {
              setState(() => _verificationSent = false);
            }
          },
          validator: (v) {
            if (v == null || v.trim().isEmpty) return 'Please enter your email';
            final emailRegex = RegExp(r'^[\w\.\+\-]+@[\w\-]+\.[a-zA-Z]{2,}$');
            if (!emailRegex.hasMatch(v.trim()))
              return 'Please enter a valid email address';
            return null;
          },
        ),
        const SizedBox(height: 10),

        if (_emailVerified) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.green.withOpacity(0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.green.withOpacity(0.4)),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.green, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Email verified! You can now continue.',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.green.shade700,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ] else if (_verificationSent) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.greenLightColor.withOpacity(0.07),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppTheme.greenLightColor.withOpacity(0.35),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.mark_email_read_outlined,
                      color: AppTheme.greenLightColor,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Verification email sent to ${_emailController.text.trim()}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.darkColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Click the link in the email, then return here. '
                  'This screen will update automatically once verified.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.darkColor.withOpacity(0.6),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: _isSendingVerification ? null : _sendVerificationEmail,
                  child: Text(
                    _isSendingVerification
                        ? 'Sending…'
                        : 'Didn\'t receive it? Resend',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.redColor,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          Row(
            children: [
              Icon(
                Icons.info_outline,
                size: 14,
                color: AppTheme.greenLightColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'You must verify your email before you can continue.',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppTheme.darkColor.withOpacity(0.55),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isSendingVerification ? null : _sendVerificationEmail,
              icon: _isSendingVerification
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppTheme.greenLightColor,
                      ),
                    )
                  : const Icon(Icons.send_outlined, size: 18),
              label: Text(
                _isSendingVerification ? 'Sending…' : 'Send Verification Email',
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: AppTheme.greenLightColor),
                foregroundColor: AppTheme.greenLightColor,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  void _onEmailVerifiedFromDeepLink() {
    final email = emailVerifiedNotifier.value;
    if (email.isNotEmpty && mounted) {
      setState(() {
        _emailVerified = true;
        _emailController.text = email;
      });
    }
  }
  // ---------------------------------------------------------------------------
  //  Save
  // ---------------------------------------------------------------------------

  Future<void> _save() async {
    // ... all your existing validation stays the same ...

    // Block personnel who haven't verified email
    // Block personnel who haven't verified email
    if (_isPersonnel) {
      // Force refresh session to get latest email from Supabase Auth
      try {
        await SupabaseConfig.client.auth.refreshSession();
      } catch (_) {}

      final authEmail = SupabaseConfig.client.auth.currentUser?.email ?? '';
      final isRealEmail =
          authEmail.isNotEmpty && !authEmail.endsWith('@pedalhub.com');

      if (!isRealEmail) {
        _snack('Please verify your email address before continuing');
        return;
      }

      if (!_emailVerified) {
        setState(() {
          _emailVerified = true;
          _emailController.text = authEmail;
        });
      }
    }

    setState(() => _isSaving = true);

    try {
      // ── 1. Update password
      // ── 1. Update password ──────────────────────────────────────────────
      final pwResult = await Provider.of<AuthProvider>(
        context,
        listen: false,
      ).updatePassword(_newPasswordController.text);
      if (!pwResult['success']) {
        throw Exception(pwResult['message'] ?? 'Failed to update password');
      }

      final imageUrl = await _uploadProfilePicture();
      final finalEmail = _isPersonnel
          ? _emailController.text.trim()
          : widget.email;

      // ── 3. Save to users table ──────────────────────────────────────────
      final updates = {
        'full_name': _nameController.text.trim(),
        'email': finalEmail,
        'profile_pic_url': imageUrl,
        'birthday': _birthday!.toIso8601String().split('T')[0],
        'age': _age,
        'sex': _sex,
        'civil_status': _civilStatus,
        'phone_number': _phone,
        'location_address': _addressController.text.trim(),
        'location_lat': _lat,
        'location_lng': _lng,
        'is_first_login': false,
        'updated_at': DateTime.now().toIso8601String(),
        if (!_isPersonnel) ...{
          'sr_code': widget.schoolId,
          'program': widget.department,
        },
        if (_isPersonnel) ...{
          'employee_no': widget.schoolId,
          'field_of_work': widget.department,
          'start_date': _startDate!.toIso8601String().split('T')[0],
        },
      };

      await SupabaseConfig.client
          .from('users')
          .update(updates)
          .eq('id', widget.userId);

      await Provider.of<AuthProvider>(
        context,
        listen: false,
      ).refreshCurrentUser();

      setState(() => _isSaving = false);

      // ── 4. Show email verification notice for personnel ─────────────────
      // ── 4. Show email verification notice for personnel ─────────────────
      if (_isPersonnel && !_emailVerified && mounted) {
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                Icon(
                  Icons.mark_email_read_outlined,
                  color: AppTheme.greenLightColor,
                  size: 26,
                ),
                const SizedBox(width: 10),
                const Text('Verify Your Email'),
              ],
            ),
            content: Text(
              'A verification link has been sent to:\n\n$finalEmail\n\n'
              'Please check your inbox and verify your email. '
              'You can continue setting up your account now.',
              style: const TextStyle(fontSize: 14, height: 1.5),
            ),
            actions: [
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Got it, Continue'),
              ),
            ],
          ),
        );
      }

      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) =>
                FaceRegistrationScreenAdvanced(userId: widget.userId),
          ),
        );
      }
    } catch (e) {
      setState(() => _isSaving = false);
      _snack('Error: ${e.toString()}');
    }
  }
  // ---------------------------------------------------------------------------
  //  Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.whiteColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Text(
          'Account Setup',
          style: TextStyle(
            color: AppTheme.darkColor,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Welcome banner
                Container(
                  padding: const EdgeInsets.all(16),
                  margin: const EdgeInsets.only(bottom: 24),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        AppTheme.redColor,
                        AppTheme.redColor.withOpacity(0.8),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.waving_hand,
                        color: Colors.white,
                        size: 28,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Hi, ${widget.fullName.split(' ').first}!',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Complete your profile to get started.',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.85),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // School ID info chip
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: AppTheme.greenLightColor.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.greenLightColor.withOpacity(0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.school_outlined,
                        color: AppTheme.greenLightColor,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${_isPersonnel ? 'Personnel' : 'Student'} · ${widget.schoolId}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.darkColor,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '· ${widget.department}',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.darkColor.withOpacity(0.55),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // ── SECTION 1: Profile Picture ─────────────────────────────
                _sectionCard([
                  _sectionHeader('Profile Picture', Icons.face_outlined),
                  Center(
                    child: Stack(
                      children: [
                        CircleAvatar(
                          radius: 56,
                          backgroundColor: AppTheme.greenLightColor,
                          backgroundImage: _profileImage != null
                              ? FileImage(_profileImage!) as ImageProvider
                              : null,
                          child: _profileImage == null
                              ? const Icon(
                                  Icons.person,
                                  size: 56,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: GestureDetector(
                            onTap: _pickImage,
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppTheme.redColor,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                              ),
                              child: const Icon(
                                Icons.camera_alt,
                                size: 18,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ]),

                // ── SECTION 2: Set New Password ────────────────────────────
                _sectionCard([
                  _sectionHeader('Set New Password', Icons.lock_reset_outlined),
                  Text(
                    'Your default password is your School ID. Create a new secure password to continue.',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppTheme.darkColor.withOpacity(0.6),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _newPasswordController,
                    obscureText: _obscureNew,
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
                          _obscureNew ? Icons.visibility_off : Icons.visibility,
                          color: AppTheme.greenLightColor,
                        ),
                        onPressed: () =>
                            setState(() => _obscureNew = !_obscureNew),
                      ),
                    ),
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Required';
                      if (!_validatePassword(v))
                        return 'Must be 8+ chars with upper, lower, number & special char';
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  if (_strength != _PasswordStrength.empty) ...[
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
                    const SizedBox(height: 6),
                  ],
                  _buildPasswordRule(
                    '8+ characters',
                    _newPasswordController.text.length >= 8,
                  ),
                  _buildPasswordRule(
                    'Uppercase letter (A-Z)',
                    _newPasswordController.text.contains(RegExp(r'[A-Z]')),
                  ),
                  _buildPasswordRule(
                    'Lowercase letter (a-z)',
                    _newPasswordController.text.contains(RegExp(r'[a-z]')),
                  ),
                  _buildPasswordRule(
                    'Number (0-9)',
                    _newPasswordController.text.contains(RegExp(r'[0-9]')),
                  ),
                  _buildPasswordRule(
                    'Special character (!@#\$...)',
                    _newPasswordController.text.contains(
                      RegExp(r"[!@#$%^&*()\-_=+\[\]{}|<>,.?/\\;:~'`]"),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _confirmPasswordController,
                    obscureText: _obscureConfirm,
                    decoration: InputDecoration(
                      labelText: 'Confirm New Password',
                      prefixIcon: Icon(
                        Icons.lock_outline,
                        color: AppTheme.greenLightColor,
                      ),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureConfirm
                              ? Icons.visibility_off
                              : Icons.visibility,
                          color: AppTheme.greenLightColor,
                        ),
                        onPressed: () =>
                            setState(() => _obscureConfirm = !_obscureConfirm),
                      ),
                    ),
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Required';
                      if (v != _newPasswordController.text)
                        return 'Passwords do not match';
                      return null;
                    },
                  ),
                ]),

                // ── SECTION 3: Personal Information ───────────────────────
                _sectionCard([
                  _sectionHeader('Personal Information', Icons.person_outline),

                  // Full Name
                  TextFormField(
                    controller: _nameController,
                    decoration: InputDecoration(
                      labelText: 'Full Name',
                      prefixIcon: Icon(
                        Icons.person_outline,
                        color: AppTheme.greenLightColor,
                      ),
                    ),
                    validator: (v) =>
                        (v == null || v.isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: 16),

                  // School ID (read-only)
                  TextFormField(
                    initialValue: widget.schoolId,
                    enabled: false,
                    decoration: InputDecoration(
                      labelText: _isPersonnel ? 'Employee No.' : 'SR-Code',
                      prefixIcon: Icon(
                        Icons.badge_outlined,
                        color: AppTheme.greenLightColor,
                      ),
                      disabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: AppTheme.greenLightColor.withOpacity(0.4),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ── Email ──────────────────────────────────────────────
                  if (!_isPersonnel) ...[
                    TextFormField(
                      controller: _emailController,
                      enabled: false,
                      decoration: InputDecoration(
                        labelText: 'School Email',
                        prefixIcon: Icon(
                          Icons.email_outlined,
                          color: AppTheme.greenLightColor,
                        ),
                        disabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: AppTheme.greenLightColor.withOpacity(0.4),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 14,
                          color: AppTheme.greenLightColor,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'This is your BatState-U school email and cannot be changed.',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppTheme.darkColor.withOpacity(0.55),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    _buildPersonnelEmailSection(),
                  ],
                  const SizedBox(height: 16),

                  // Department (read-only)
                  TextFormField(
                    initialValue: widget.department,
                    enabled: false,
                    decoration: InputDecoration(
                      labelText: _isPersonnel
                          ? 'Department / Field of Work'
                          : 'Program',
                      prefixIcon: Icon(
                        Icons.school_outlined,
                        color: AppTheme.greenLightColor,
                      ),
                      disabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: AppTheme.greenLightColor.withOpacity(0.4),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Sex
                  DropdownButtonFormField<String>(
                    value: _sex,
                    decoration: InputDecoration(
                      labelText: 'Sex',
                      prefixIcon: Icon(
                        Icons.wc_outlined,
                        color: AppTheme.greenLightColor,
                      ),
                    ),
                    items: ['Male', 'Female']
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (v) => setState(() => _sex = v),
                    validator: (v) =>
                        v == null ? 'Please select your sex' : null,
                  ),
                  const SizedBox(height: 16),

                  // Civil Status
                  DropdownButtonFormField<String>(
                    value: _civilStatus,
                    decoration: InputDecoration(
                      labelText: 'Civil Status',
                      prefixIcon: Icon(
                        Icons.family_restroom_outlined,
                        color: AppTheme.greenLightColor,
                      ),
                    ),
                    items:
                        [
                              'Single',
                              'Married',
                              'Widowed',
                              'Divorced',
                              'Separated',
                            ]
                            .map(
                              (s) => DropdownMenuItem(value: s, child: Text(s)),
                            )
                            .toList(),
                    onChanged: (v) => setState(() => _civilStatus = v),
                    validator: (v) =>
                        v == null ? 'Please select your civil status' : null,
                  ),
                  const SizedBox(height: 16),

                  // Phone
                  IntlPhoneField(
                    decoration: InputDecoration(
                      labelText: 'Phone Number',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: AppTheme.greenLightColor),
                      ),
                    ),
                    initialCountryCode: 'PH',
                    onChanged: (p) => _phone = p.completeNumber,
                  ),
                  const SizedBox(height: 16),

                  // Birthday
                  GestureDetector(
                    onTap: _pickBirthday,
                    child: AbsorbPointer(
                      child: TextFormField(
                        controller: TextEditingController(
                          text: _birthday == null
                              ? ''
                              : '${_birthday!.day}/${_birthday!.month}/${_birthday!.year}',
                        ),
                        decoration: InputDecoration(
                          labelText: 'Birthday',
                          hintText: 'Tap to select',
                          prefixIcon: Icon(
                            Icons.cake_outlined,
                            color: AppTheme.greenLightColor,
                          ),
                        ),
                        validator: (_) => _birthday == null
                            ? 'Please select your birthday'
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Age
                  // Age (auto-calculated, read-only)
                  TextFormField(
                    controller: TextEditingController(
                      text: _age?.toString() ?? '',
                    ),
                    enabled: false,
                    decoration: InputDecoration(
                      labelText: 'Age (auto-calculated)',
                      prefixIcon: Icon(
                        Icons.calendar_today_outlined,
                        color: AppTheme.greenLightColor,
                      ),
                      disabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: AppTheme.greenLightColor.withOpacity(0.4),
                        ),
                      ),
                    ),
                    validator: (_) => _age == null
                        ? 'Please select your birthday first'
                        : null,
                  ),

                  // Personnel only: Start date
                  if (_isPersonnel) ...[
                    const SizedBox(height: 16),
                    GestureDetector(
                      onTap: _pickStartDate,
                      child: AbsorbPointer(
                        child: TextFormField(
                          controller: TextEditingController(
                            text: _startDate == null
                                ? ''
                                : '${_startDate!.day}/${_startDate!.month}/${_startDate!.year}',
                          ),
                          decoration: InputDecoration(
                            labelText: 'Start Date (First Day of Work)',
                            hintText: 'Tap to select',
                            prefixIcon: Icon(
                              Icons.work_history_outlined,
                              color: AppTheme.greenLightColor,
                            ),
                          ),
                          validator: (_) => (_isPersonnel && _startDate == null)
                              ? 'Please select your start date'
                              : null,
                        ),
                      ),
                    ),
                  ],
                ]),

                // ── SECTION 4: Address & Location ─────────────────────────
                _sectionCard([
                  _sectionHeader(
                    'Address & Location',
                    Icons.location_on_outlined,
                  ),
                  TextFormField(
                    controller: _addressController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Complete Address',
                      hintText: 'House No., Street, Barangay, City, Province',
                      prefixIcon: Icon(
                        Icons.home_outlined,
                        color: AppTheme.greenLightColor,
                      ),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.greenLightColor.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.greenLightColor.withOpacity(0.3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'GPS Coordinates',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppTheme.darkColor,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (_lat != null)
                          Text(
                            'Lat: ${_lat!.toStringAsFixed(6)}\nLng: ${_lng!.toStringAsFixed(6)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.darkColor.withOpacity(0.7),
                              fontFamily: 'monospace',
                            ),
                          )
                        else
                          Text(
                            'No coordinates selected yet',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppTheme.darkColor.withOpacity(0.45),
                            ),
                          ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _showMapPicker,
                            icon: const Icon(Icons.satellite_alt),
                            label: const Text('Select on Satellite Map'),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: AppTheme.redColor),
                              foregroundColor: AppTheme.redColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ]),

                // ── Save Button ────────────────────────────────────────────
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : _save,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text(
                            'Save & Continue to Face Registration',
                            style: TextStyle(fontSize: 16),
                          ),
                  ),
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
