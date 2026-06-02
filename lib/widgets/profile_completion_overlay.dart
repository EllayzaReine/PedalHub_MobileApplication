import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/app_theme.dart';
import '../providers/auth_provider.dart';
import '../screens/profile/edit_profile_screen.dart';

class ProfileCompletionOverlay extends StatelessWidget {
  final Widget child;

  const ProfileCompletionOverlay({Key? key, required this.child})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final user = authProvider.currentUser;

    // Check if age is missing
    final needsCompletion = user?.age == null || user?.civilStatus == null;

    if (!needsCompletion) {
      return child;
    }

    // Show overlay if profile is incomplete
    return Stack(
      children: [
        // Background content (blurred)
        child,

        // Overlay
        Container(
          color: AppTheme.darkColor.withOpacity(0.85),
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Container(
                padding: EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppTheme.whiteColor,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.darkColor.withOpacity(0.3),
                      blurRadius: 20,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Icon
                    Container(
                      padding: EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppTheme.redColor.withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.person_outline,
                        size: 60,
                        color: AppTheme.redColor,
                      ),
                    ),
                    SizedBox(height: 24),

                    // Title
                    Text(
                      'Complete Your Profile',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.darkColor,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    SizedBox(height: 12),

                    // Message
                    Text(
                      'Before proceeding, please complete your profile first. We need some additional information to continue.',
                      style: TextStyle(
                        fontSize: 15,
                        color: AppTheme.darkColor.withOpacity(0.7),
                        height: 1.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    SizedBox(height: 24),

                    // Button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => EditProfileScreen(),
                            ),
                          ).then((_) {
                            // Refresh user data after returning from edit profile
                            authProvider.refreshCurrentUser();
                          });
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.redColor,
                          padding: EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          'Proceed to Edit Profile',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
