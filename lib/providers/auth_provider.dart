import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/user_model.dart';
import '../services/firebase_service.dart';

// =============================================================================
//  AuthProvider — Dummy-phase flow
//
//  EMAIL CONVENTION:
//  Student   → {srcode}@g.batstate-u.edu.ph
//  Personnel → {employeeno}@pedalhub.com  (internal only)
//
//  COLUMN CONVENTION:
//  Student   → sr_code column
//  Personnel → employee_no column
// =============================================================================

class AuthProvider extends ChangeNotifier {
  final SupabaseClient _supabase = SupabaseConfig.client;

  UserModel? _currentUser;
  bool _isLoading = false;
  String? _currentUserId;

  UserModel? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  String? get currentUserId => _currentUserId;

  // ---------------------------------------------------------------------------
  //  Internal helpers
  // ---------------------------------------------------------------------------

  String _emailFromSchoolId(String schoolId, String role) {
    final id = schoolId.toLowerCase();
    return role == 'student' ? '$id@g.batstate-u.edu.ph' : '$id@pedalhub.com';
  }

  /// "pedro123@g.batstate-u.edu.ph" → "pe***@g.batstate-u.edu.ph"
  String _maskEmail(String email) {
    final parts = email.split('@');
    if (parts.length != 2) return email;
    final local = parts[0];
    final domain = parts[1];
    if (local.length <= 2) return '***@$domain';
    return '${local.substring(0, 2)}***@$domain';
  }

  // ---------------------------------------------------------------------------
  //  STEP 2: Look up school identity
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>?> _lookupSchoolUser(String schoolId) async {
    try {
      final data = await _supabase
          .from('mock_school_users')
          .select()
          .eq('school_id', schoolId)
          .eq('is_active', true)
          .maybeSingle();
      return data;
    } catch (e) {
      print('Error looking up school user: $e');
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  //  Sign In / Auto-register
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> signIn(String schoolId, String password) async {
    _isLoading = true;
    notifyListeners();

    try {
      final schoolData = await _lookupSchoolUser(schoolId);

      if (schoolData == null) {
        _isLoading = false;
        notifyListeners();
        return {
          'success': false,
          'message':
              'School ID not found. Please check your ID or contact your administrator.',
        };
      }

      final role = schoolData['role'] as String;
      final userType = role;
      final fullName = schoolData['full_name'] as String;
      final department = schoolData['department'] as String;

      // ── Use real email from users table if exists, else generate ────────
      final existingUser = await _supabase
          .from('users')
          .select('email, is_first_login')
          .eq('school_id', schoolId)
          .maybeSingle();

      // For personnel who have already verified their real email,
      // the Supabase Auth email is the source of truth.
      // The users table might still have the fake @pedalhub.com email
      // if they verified but haven't completed setup yet.
      String email;
      if (existingUser != null) {
        final storedEmail = existingUser['email'] as String;
        if (storedEmail.endsWith('@pedalhub.com')) {
          // Fake email — check if auth already has a real one
          // (means they verified during a previous setup attempt)
          final authUser = _supabase.auth.currentUser;
          if (authUser != null && !authUser.email!.endsWith('@pedalhub.com')) {
            email = authUser.email!;
          } else {
            email = storedEmail;
          }
        } else {
          email = storedEmail; // already has real email
        }
      } else {
        email = _emailFromSchoolId(schoolId, role);
      }
      // ─────────────────────────────────────────────────────────────────────

      AuthResponse? authResponse;
      bool isNewAccount = false;

      try {
        authResponse = await _supabase.auth.signInWithPassword(
          email: email,
          password: password == schoolId ? '${schoolId}_ph' : password,
        );
      } on AuthException catch (e) {
        if (e.message.contains('Invalid login credentials')) {
          if (password == schoolId) {
            try {
              authResponse = await _supabase.auth.signUp(
                email: email,
                password: '${schoolId}_ph',
              );
              isNewAccount = true;
            } on AuthException catch (signUpErr) {
              _isLoading = false;
              notifyListeners();
              return {'success': false, 'message': signUpErr.message};
            }
          } else {
            _isLoading = false;
            notifyListeners();
            return {
              'success': false,
              'message': 'Incorrect password. Please try again.',
            };
          }
        } else {
          _isLoading = false;
          notifyListeners();
          return {'success': false, 'message': e.message};
        }
      }

      if (authResponse.user == null) {
        _isLoading = false;
        notifyListeners();
        return {
          'success': false,
          'message': 'Authentication failed. Please try again.',
        };
      }

      final userId = authResponse.user!.id;

      // ── Insert into users table (new accounts only) ─────────────────────
      if (isNewAccount) {
        try {
          await _supabase.from('users').insert({
            'id': userId,
            'email': email,
            'school_id': schoolId,
            'campus': schoolData['campus'],
            if (userType == 'student') 'sr_code': schoolId,
            if (userType == 'personnel') 'employee_no': schoolId,
            'full_name': fullName,
            'user_type': userType,
            if (userType == 'student') 'program': department,
            if (userType == 'personnel') 'field_of_work': department,
            'is_first_login': true,
          });
          debugPrint('✅ User inserted successfully');
        } catch (e) {
          debugPrint('❌ User insert failed: $e');
          await _supabase.auth.signOut();
          _isLoading = false;
          notifyListeners();
          return {'success': false, 'message': 'Failed to create profile: $e'};
        }
      }

      final userData = await _supabase
          .from('users')
          .select()
          .eq('id', userId)
          .maybeSingle();

      if (userData == null) {
        await _supabase.auth.signOut();
        _isLoading = false;
        notifyListeners();
        return {
          'success': false,
          'message': 'Profile not found. Please try again.',
        };
      }

      _currentUserId = userId;
      _currentUser = UserModel.fromJson(userData);
      notifyListeners();

      final isFirstLogin = userData['is_first_login'] == true;
      // Check face_embeddings table instead of users.face_data
      final faceEmbedding = await _supabase
          .from('face_embeddings')
          .select('id')
          .eq('user_id', userId)
          .maybeSingle();

      final bool hasFaceEmbedding = faceEmbedding != null;
      final bool fullySetUp = !isFirstLogin && hasFaceEmbedding;

      if (fullySetUp) {
        await FirebaseService.instance.initializeTokenOnly(userId: userId);
      }

      return {
        'success': true,
        'isFirstLogin': isFirstLogin,
        'needsFaceRegistration': !isFirstLogin && !hasFaceEmbedding,
        'userId': userId,
        'schoolId': schoolId,
        'fullName': fullName,
        'campus': schoolData['campus'],
        'userType': userType,
        'department': department,
        'email': email,
      };
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      print('SignIn error: $e');
      return {
        'success': false,
        'message': 'An error occurred. Please try again.',
      };
    }
  }

  // ---------------------------------------------------------------------------
  //  Forgot Password — check account state & send reset email if applicable
  //
  //  Returns:
  //    { success: false, message: String }              → ID not found
  //    { success: true,  isFirstLogin: true }            → never logged in yet
  //    { success: true,  isFirstLogin: false,
  //      maskedEmail: String }                           → reset email sent
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> sendPasswordResetEmail(String schoolId) async {
    final normalizedId = schoolId.trim().toLowerCase();
    try {
      final schoolData = await _lookupSchoolUser(normalizedId);
      if (schoolData == null) {
        return {
          'success': false,
          'message':
              'No account found for that ID. '
              'Please check your ID or contact your administrator.',
        };
      }

      // 2 ── Check if the user has ever logged in (row in users table) ────
      final userData = await _supabase
          .from('users')
          .select('email, is_first_login')
          .eq('school_id', normalizedId)
          .maybeSingle();
      // In mock_school_users but never opened the app →
      // no Supabase Auth account yet; default password (schoolId) still works.
      if (userData == null) {
        return {'success': true, 'isFirstLogin': true};
      }

      final bool isFirstLogin = userData['is_first_login'] == true;

      // 3a ── First login not yet completed → use default password ────────
      if (isFirstLogin) {
        return {'success': true, 'isFirstLogin': true};
      }

      // 3b ── Existing user → send Supabase password reset email ──────────
      final role = schoolData['role'] as String;
      final email = _emailFromSchoolId(normalizedId, role);

      await _supabase.auth.resetPasswordForEmail(
        email,
        redirectTo: 'io.supabase.pedalhub://reset-callback/',
      );

      return {
        'success': true,
        'isFirstLogin': false,
        'maskedEmail': _maskEmail(email),
      };
    } catch (e) {
      print('sendPasswordResetEmail error: $e');
      return {
        'success': false,
        'message': 'Something went wrong. Please try again.',
      };
    }
  }

  // ---------------------------------------------------------------------------
  //  Check auth status on app start
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> checkAuthStatus() async {
    try {
      final session = _supabase.auth.currentSession;
      if (session == null) return {'isAuthenticated': false};

      final userId = session.user.id;

      final userData = await _supabase
          .from('users')
          .select()
          .eq('id', userId)
          .maybeSingle();

      if (userData == null) {
        await _supabase.auth.signOut();
        return {'isAuthenticated': false};
      }

      _currentUserId = userId;
      _currentUser = UserModel.fromJson(userData);
      notifyListeners();

      final isFirstLogin = userData['is_first_login'] == true;
      final profileComplete = _isProfileComplete(userData);
      final userType = userData['user_type'] ?? 'student';

      // Check face_embeddings table instead of users.face_data
      final faceEmbedding = await _supabase
          .from('face_embeddings')
          .select('id')
          .eq('user_id', userId)
          .maybeSingle();

      final bool hasFaceEmbedding = faceEmbedding != null;

      return {
        'isAuthenticated': true,
        'isComplete': profileComplete && !isFirstLogin && hasFaceEmbedding,
        'isFirstLogin': isFirstLogin,
        'needsFaceRegistration':
            profileComplete && !isFirstLogin && !hasFaceEmbedding,
        'userId': userId,
        'userType': userType,
        'fullName': userData['full_name'] ?? '',
        'schoolId': userData['school_id'] ?? '',
        'department': userData['program'] ?? userData['field_of_work'] ?? '',
        'email': userData['email'] ?? '',
      };
    } catch (e) {
      print('Error checking auth status: $e');
      return {'isAuthenticated': false};
    }
  }

  // ---------------------------------------------------------------------------
  //  Profile completeness
  // ---------------------------------------------------------------------------

  bool _isProfileComplete(Map<String, dynamic> data) {
    final hasBase =
        data['birthday'] != null &&
        data['sex'] != null &&
        data['civil_status'] != null &&
        data['phone_number'] != null &&
        data['location_lat'] != null &&
        data['location_address'] != null;

    final isPersonnel = data['user_type'] == 'personnel';

    if (isPersonnel) {
      return hasBase && data['start_date'] != null;
    }
    return hasBase;
  }

  // ---------------------------------------------------------------------------
  //  Update password
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> updatePassword(String newPassword) async {
    _isLoading = true;
    notifyListeners();
    try {
      await _supabase.auth.updateUser(UserAttributes(password: newPassword));
      _isLoading = false;
      notifyListeners();
      return {'success': true};
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      return {'success': false, 'message': e.toString()};
    }
  }

  // ---------------------------------------------------------------------------
  //  Update auth email (used during personnel setup)
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> updateEmail(String newEmail) async {
    try {
      await _supabase.auth.updateUser(
        UserAttributes(email: newEmail),
        emailRedirectTo: 'io.supabase.pedalhub://setup-callback/',
      );
      return {'success': true};
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }
  // ---------------------------------------------------------------------------
  //  Refresh & update helpers
  // ---------------------------------------------------------------------------

  // after updateEmail()

  Future<Map<String, dynamic>> resendEmailConfirmation(String email) async {
    try {
      await _supabase.auth.resend(type: OtpType.signup, email: email);
      return {'success': true};
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  Future<void> refreshCurrentUser() async {
    if (_currentUserId == null) return;
    try {
      final data = await _supabase
          .from('users')
          .select()
          .eq('id', _currentUserId!)
          .maybeSingle();
      if (data != null) {
        _currentUser = UserModel.fromJson(data);
        notifyListeners();
      }
    } catch (e) {
      print('Error refreshing user: $e');
    }
  }

  Future<bool> updateUserProfile(Map<String, dynamic> updates) async {
    if (_currentUserId == null) return false;
    try {
      await _supabase.from('users').update(updates).eq('id', _currentUserId!);
      await refreshCurrentUser();
      return true;
    } catch (e) {
      print('Error updating profile: $e');
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  //  Sign out — delete FCM token first, then sign out
  // ---------------------------------------------------------------------------

  Future<void> signOut() async {
    await FirebaseService.instance.deleteTokenOnLogout();
    await _supabase.auth.signOut();
    _currentUser = null;
    _currentUserId = null;
    notifyListeners();
  }
}
