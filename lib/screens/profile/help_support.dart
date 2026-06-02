import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/app_theme.dart';

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({Key? key}) : super(key: key);

  Future<void> _launchEmail(BuildContext context, String email) async {
    final Uri emailUri = Uri(
      scheme: 'mailto',
      path: email,
      query: 'subject=Pedalhub Support Request',
    );

    try {
      if (await canLaunchUrl(emailUri)) {
        await launchUrl(emailUri);
      } else {
        throw 'Could not launch email';
      }
    } catch (e) {
      if (context.mounted) {
        // Copy email to clipboard as fallback
        await Clipboard.setData(ClipboardData(text: email));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Email copied to clipboard: $email'),
            backgroundColor: AppTheme.greenLightColor,
          ),
        );
      }
    }
  }

  void _copyToClipboard(BuildContext context, String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label copied to clipboard'),
        backgroundColor: AppTheme.greenLightColor,
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.whiteColor,
      appBar: AppBar(
        backgroundColor: AppTheme.whiteColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: AppTheme.darkColor),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Help & Support',
          style: TextStyle(
            color: AppTheme.darkColor,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Section
            Container(
              padding: EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppTheme.redColor,
                    AppTheme.redColor.withOpacity(0.8),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.support_agent,
                    size: 64,
                    color: AppTheme.whiteColor,
                  ),
                  SizedBox(height: 16),
                  Text(
                    'We\'re here to help!',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.whiteColor,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Have questions or concerns? Feel free to reach out to our support team.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: AppTheme.whiteColor.withOpacity(0.9),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 32),

            // About Section
            _buildSectionHeader('About Pedalhub'),
            SizedBox(height: 16),
            Container(
              padding: EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.whiteColor,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.darkColor.withOpacity(0.05),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.pedal_bike,
                        color: AppTheme.redColor,
                        size: 32,
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Batangas State University',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.darkColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 16),
                  Text(
                    'Pedalhub is an automated bike borrowing system designed to streamline the process of borrowing and tracking bikes at Batangas State University. Our system ensures safety, convenience, and efficient management of campus bikes for students and staff.',
                    style: TextStyle(
                      fontSize: 14,
                      color: AppTheme.darkColor.withOpacity(0.8),
                      height: 1.5,
                    ),
                  ),
                  SizedBox(height: 16),
                  Divider(),
                  SizedBox(height: 16),
                  _buildInfoRow(
                    icon: Icons.security,
                    label: 'Safety First',
                    value: 'Track bikes in real-time',
                  ),
                  SizedBox(height: 12),
                  _buildInfoRow(
                    icon: Icons.access_time,
                    label: 'Convenient',
                    value: 'Borrow anytime, anywhere',
                  ),
                  SizedBox(height: 12),
                  _buildInfoRow(
                    icon: Icons.verified_user,
                    label: 'Secure',
                    value: 'QR-based authentication',
                  ),
                ],
              ),
            ),
            SizedBox(height: 32),

            // Contact Section
            _buildSectionHeader('Contact Support'),
            SizedBox(height: 16),
            _buildContactCard(
              context: context,
              icon: Icons.email,
              title: 'Email Support Team 1',
              subtitle: '22-02311@g.batstate-u.edu.ph',
              onTap: () =>
                  _launchEmail(context, '22-02311@g.batstate-u.edu.ph'),
              onLongPress: () => _copyToClipboard(
                context,
                '22-02311@g.batstate-u.edu.ph',
                'Email',
              ),
            ),
            SizedBox(height: 12),
            _buildContactCard(
              context: context,
              icon: Icons.email,
              title: 'Email Support Team 2',
              subtitle: '22-00170@g.batstate-u.edu.ph',
              onTap: () =>
                  _launchEmail(context, '22-00170@g.batstate-u.edu.ph'),
              onLongPress: () => _copyToClipboard(
                context,
                '22-00170@g.batstate-u.edu.ph',
                'Email',
              ),
            ),
            SizedBox(height: 12),
            _buildContactCard(
              context: context,
              icon: Icons.email,
              title: 'Email Support Team 3',
              subtitle: '22-01180@g.batstate-u.edu.ph',
              onTap: () =>
                  _launchEmail(context, '22-01180@g.batstate-u.edu.ph'),
              onLongPress: () => _copyToClipboard(
                context,
                '22-01180@g.batstate-u.edu.ph',
                'Email',
              ),
            ),
            SizedBox(height: 32),

            // FAQ Section
            _buildSectionHeader('Frequently Asked Questions'),
            SizedBox(height: 16),
            _buildFAQItem(
              question: 'How do I borrow a bike?',
              answer:
                  'Go to the "Borrow" tab, choose between Short-Term or Semestral borrowing, and follow the instructions. For short-term, scan a QR code. For semestral, submit an application with required documents.',
            ),
            SizedBox(height: 12),
            _buildFAQItem(
              question: 'What should I do if I find a damaged bike?',
              answer:
                  'Report any bike issues immediately through the "Report" tab. Include photos and a detailed description to help us resolve the issue quickly.',
            ),
            SizedBox(height: 12),
            _buildFAQItem(
              question: 'Can I park the bike temporarily during my ride?',
              answer:
                  'Yes! Semestral borrowers can park their bikes temporarily. Just make sure to park in designated areas and follow campus parking rules.',
            ),
            SizedBox(height: 12),
            _buildFAQItem(
              question: 'How long can I borrow a bike?',
              answer:
                  'Short-term borrowing allows rides for a few hours. Semestral borrowing gives you access for the entire semester after approval of your application.',
            ),
            SizedBox(height: 12),
            _buildFAQItem(
              question: 'What happens if I return the bike late?',
              answer:
                  'Please return bikes on time to ensure availability for other users. Repeated late returns may affect your borrowing privileges.',
            ),
            SizedBox(height: 32),

            // Tips Section
            _buildSectionHeader('Safety Tips'),
            SizedBox(height: 16),
            _buildTipCard(
              icon: Icons.check_circle,
              title: 'Always inspect the bike before riding',
              description: 'Check brakes, tires, and lights.',
            ),
            SizedBox(height: 12),
            _buildTipCard(
              icon: Icons.health_and_safety,
              title: 'Wear protective gear',
              description: 'Use a helmet and follow traffic rules.',
            ),
            SizedBox(height: 12),
            _buildTipCard(
              icon: Icons.report_problem,
              title: 'Report issues immediately',
              description: 'Help us maintain safe bikes for everyone.',
            ),
            SizedBox(height: 12),
            _buildTipCard(
              icon: Icons.local_parking,
              title: 'Park in designated areas',
              description: 'Return bikes to docking stations.',
            ),
            SizedBox(height: 32),

            // Footer
            Center(
              child: Column(
                children: [
                  // Use Image.asset instead of Icon
                  Image.asset(
                    'assets/icon/app_icon.png',
                    width: 48,
                    height: 48,
                    // Add error handling
                    errorBuilder: (context, error, stackTrace) {
                      // Fallback to original icon if image fails to load
                      return Icon(
                        Icons.directions_bike,
                        size: 48,
                        color: AppTheme.redColor.withOpacity(0.5),
                      );
                    },
                  ),
                  SizedBox(height: 12),
                  Text(
                    'Pedalhub by BatStateU',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.darkColor.withOpacity(0.7),
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Ride Safe, Ride Smart',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.darkColor.withOpacity(0.5),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.bold,
        color: AppTheme.darkColor,
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Icon(icon, color: AppTheme.greenLightColor, size: 20),
        SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.darkColor.withOpacity(0.6),
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.darkColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildContactCard({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    required VoidCallback onLongPress,
  }) {
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.whiteColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.greenLightColor.withOpacity(0.3)),
          boxShadow: [
            BoxShadow(
              color: AppTheme.darkColor.withOpacity(0.05),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.greenLightColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: AppTheme.greenLightColor, size: 28),
            ),
            SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.darkColor,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppTheme.darkColor.withOpacity(0.7),
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Tap to email • Long press to copy',
                    style: TextStyle(
                      fontSize: 10,
                      color: AppTheme.darkColor.withOpacity(0.5),
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios,
              size: 16,
              color: AppTheme.greenLightColor,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFAQItem({required String question, required String answer}) {
    return Container(
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.whiteColor,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: AppTheme.darkColor.withOpacity(0.05),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.help_outline, color: AppTheme.redColor, size: 20),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  question,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 8),
          Padding(
            padding: EdgeInsets.only(left: 32),
            child: Text(
              answer,
              style: TextStyle(
                fontSize: 14,
                color: AppTheme.darkColor.withOpacity(0.7),
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTipCard({
    required IconData icon,
    required String title,
    required String description,
  }) {
    return Container(
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.whiteColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.greenLightColor.withOpacity(0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppTheme.greenLightColor, size: 24),
          SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkColor,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.darkColor.withOpacity(0.7),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
