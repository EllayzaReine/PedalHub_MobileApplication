import 'package:flutter/material.dart';
import '../../config/app_theme.dart';
import 'long_term_application_screen.dart';

class SemestralTermsConditionsScreen extends StatefulWidget {
  const SemestralTermsConditionsScreen({Key? key}) : super(key: key);

  @override
  State<SemestralTermsConditionsScreen> createState() =>
      _SemestralTermsConditionsScreenState();
}

class _SemestralTermsConditionsScreenState
    extends State<SemestralTermsConditionsScreen> {
  bool _agreedToTerms = false;
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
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
          'Terms and Conditions',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppTheme.darkColor,
          ),
        ),
      ),
      body: Column(
        children: [
          // Terms Content
          Expanded(
            child: SingleChildScrollView(
              controller: _scrollController,
              padding: EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppTheme.redColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.directions_bike,
                          size: 60,
                          color: AppTheme.whiteColor,
                        ),
                        SizedBox(height: 12),
                        Text(
                          'Semestral Bicycle Borrowing',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.whiteColor,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Please read and agree to the following terms',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppTheme.whiteColor.withOpacity(0.9),
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 24),

                  // Terms Content
                  _buildSection(
                    '1. Purpose of Agreement',
                    'The purpose of this Agreement is to grant you temporary, free use of a bicycle owned by Batangas State University, to facilitate transportation for university-related activities, including commuting on campus and nearby areas. The use of the bicycle shall be considered as a form of loan, specifically commodatum.',
                  ),

                  _buildSection(
                    '2. Borrowing Period',
                    'You may use the bicycle for one semester or until the University directs its return, whichever comes first. The renewal of the borrowing period may be granted upon your application, subject to the University\'s approval, priority rules, and bicycle availability.',
                  ),

                  _buildSection(
                    '3. Your Responsibilities',
                    'You shall:\n'
                        '• Exercise the diligence of a good father of the family in the care and preservation of the bicycle\n'
                        '• Shoulder ordinary expenses (routine maintenance, minor repairs, cleaning)\n'
                        '• Promptly notify the University in case of loss or damage\n'
                        '• Return the bicycle in good condition',
                  ),

                  _buildSection(
                    '4. Prohibited Actions',
                    'You shall NOT:\n'
                        '• Delegate or transfer your right to use the bicycle to any third party\n'
                        '• Use the bicycle for commercial purposes\n'
                        '• Modify or alter the bicycle without permission\n'
                        '• Park personal bikes at university docking stations',
                  ),

                  _buildSection(
                    '5. Temporary Parking',
                    'You may temporarily park the bike at authorized docking stations within the university. Face verification and QR code scanning are required for both parking and unlocking. This feature is only for PedalHub bikes.',
                  ),

                  _buildSection(
                    '6. Liability',
                    'Failure to exercise required care, or to notify the University in case of loss or damage, may result in:\n'
                        '• Termination of this Agreement\n'
                        '• Immediate return of the bicycle\n'
                        '• Additional disciplinary action by the University',
                  ),

                  _buildSection(
                    '7. Data Privacy',
                    'You understand and consent that the University is authorized to process your personal and sensitive personal information pursuant to the Data Privacy Act of 2012, for the purpose of:\n'
                        '• Verifying your identity\n'
                        '• Preventing fraud\n'
                        '• Processing your application\n'
                        '• Evaluating your eligibility',
                  ),

                  _buildSection(
                    '8. Application Process',
                    'Your application will be reviewed by:\n'
                        '1. Campus Head for Sustainable Development\n'
                        '2. Vice Chancellor for Academic Affairs\n'
                        '3. Medical Services Office (requires face-to-face evaluation)\n'
                        '4. Chancellor\n'
                        '5. General Services Office (for release)',
                  ),

                  _buildSection(
                    '9. Medical Evaluation',
                    'You must undergo a face-to-face medical evaluation and be certified fit to use a bicycle. You will be required to book a medical appointment if your application is approved for ranking.',
                  ),

                  _buildSection(
                    '10. Acceptance',
                    'By checking the box below and proceeding with the application, you acknowledge that you have read, understood, and agree to be bound by all the terms and conditions stated herein.',
                  ),

                  SizedBox(height: 24),
                ],
              ),
            ),
          ),

          // Agreement Checkbox and Continue Button
          Container(
            padding: EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.whiteColor,
              boxShadow: [
                BoxShadow(
                  color: AppTheme.darkColor.withOpacity(0.1),
                  blurRadius: 10,
                  offset: Offset(0, -5),
                ),
              ],
            ),
            child: Column(
              children: [
                InkWell(
                  onTap: () {
                    setState(() {
                      _agreedToTerms = !_agreedToTerms;
                    });
                  },
                  child: Container(
                    padding: EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.whiteColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _agreedToTerms
                            ? AppTheme.greenLightColor
                            : AppTheme.darkColor.withOpacity(0.2),
                        width: 2,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: _agreedToTerms
                                ? AppTheme.greenLightColor
                                : AppTheme.whiteColor,
                            border: Border.all(
                              color: _agreedToTerms
                                  ? AppTheme.greenLightColor
                                  : AppTheme.darkColor.withOpacity(0.3),
                              width: 2,
                            ),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: _agreedToTerms
                              ? Icon(
                                  Icons.check,
                                  size: 18,
                                  color: AppTheme.whiteColor,
                                )
                              : null,
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'I have read and agree to the Terms and Conditions',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.darkColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _agreedToTerms
                        ? () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => LongTermApplicationScreen(),
                              ),
                            );
                          }
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.redColor,
                      padding: EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'Continue to Application',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection(String title, String content) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: AppTheme.darkColor,
          ),
        ),
        SizedBox(height: 8),
        Text(
          content,
          style: TextStyle(
            fontSize: 14,
            height: 1.6,
            color: AppTheme.darkColor.withOpacity(0.8),
          ),
        ),
        SizedBox(height: 20),
      ],
    );
  }
}
