import 'package:flutter/material.dart';
import '../config/app_theme.dart';

class TermsDialog extends StatelessWidget {
  final VoidCallback onAccept;

  const TermsDialog({Key? key, required this.onAccept}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.7,
        padding: EdgeInsets.all(24),
        child: Column(
          children: [
            // Title
            Text(
              'Terms and Conditions',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppTheme.darkColor,
              ),
            ),
            SizedBox(height: 16),

            // Terms Content (Scrollable)
            Expanded(
              child: SingleChildScrollView(
                child: Text(
                  '''
Welcome to Pedalhup!

By using this application, you agree to the following terms and conditions:

1. ACCOUNT REGISTRATION
- Students must register using their Batangas State University GSuite email (@g.batstate-u.edu.ph)
- Staff members may use either GSuite or personal email
- All information provided must be accurate and current
- Face registration is required for security purposes

2. DATA COLLECTION AND PRIVACY
- We collect your name, email, profile picture, location, and biometric face data
- Your data is stored securely and used only for app functionality
- We will not share your personal information with third parties
- You have the right to request data deletion

3. BICYCLE BORROWING
- Users are responsible for borrowed bicycles
- Report any damage or issues immediately
- Late returns may result in penalties
- Follow all traffic rules and safety guidelines

4. USER CONDUCT
- Use the app respectfully and lawfully
- Do not share your account credentials
- Report any bugs or security issues
- False reporting will result in account suspension

5. LIABILITY
- Pedalhup is not liable for accidents during bicycle use
- Users assume all risks when borrowing bicycles
- Insurance coverage is user's responsibility

6. CHANGES TO TERMS
- We may update these terms at any time
- Continued use means acceptance of new terms

By clicking "Accept", you acknowledge that you have read and agree to these terms and conditions.

Last updated: December 2025
                  ''',
                  style: TextStyle(
                    fontSize: 14,
                    color: AppTheme.darkColor,
                    height: 1.5,
                  ),
                ),
              ),
            ),
            SizedBox(height: 16),

            // Buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: AppTheme.greenLightColor),
                      padding: EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'Decline',
                      style: TextStyle(color: AppTheme.darkColor),
                    ),
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      onAccept();
                    },
                    child: Text('Accept'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
