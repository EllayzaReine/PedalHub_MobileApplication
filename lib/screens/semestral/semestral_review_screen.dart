import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/app_theme.dart';
import '../../config/supabase_config.dart';
import '../../providers/auth_provider.dart';
import '../../services/semestral_pdf_generator.dart';
import 'semestral_status_screen.dart';

class SemestralReviewScreen extends StatefulWidget {
  final Map<String, dynamic> formData;

  const SemestralReviewScreen({Key? key, required this.formData})
    : super(key: key);

  @override
  State<SemestralReviewScreen> createState() => _SemestralReviewScreenState();
}

class _SemestralReviewScreenState extends State<SemestralReviewScreen> {
  bool _isGeneratingPDF = true;
  bool _isSubmitting = false;
  File? _pdfFile;
  String? _pdfPath;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _generatePDF();
  }

  Future<void> _generatePDF() async {
    setState(() {
      _isGeneratingPDF = true;
      _errorMessage = null;
    });

    try {
      // Generate control number (temporary, will be replaced by RPC function)
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final controlNumber = 'TEMP-$timestamp';

      // Generate PDF - FIXED: removed signatureBase64 parameter
      final pdfFile =
          await SemestralApplicationPDFGenerator.generateApplicationPDF(
            controlNumber: controlNumber,
            formData: widget.formData,
          );

      setState(() {
        _pdfFile = pdfFile;
        _pdfPath = pdfFile.path;
        _isGeneratingPDF = false;
      });

      print('✅ PDF generated: ${pdfFile.path}');
    } catch (e) {
      print('❌ Error generating PDF: $e');
      setState(() {
        _errorMessage = 'Failed to generate PDF: ${e.toString()}';
        _isGeneratingPDF = false;
      });
    }
  }

  Future<void> _submitApplication() async {
    if (_pdfFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('PDF not generated yet'),
          backgroundColor: AppTheme.redColor,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final userId = authProvider.currentUser!.id;
      final campus = authProvider.currentUser?.campus; // ← ADD

      // ---------------------------
      // VALIDATE date_of_birth
      // ---------------------------
      if (widget.formData['date_of_birth'] == null ||
          widget.formData['date_of_birth'].toString().isEmpty) {
        throw Exception('Date of birth is required');
      }

      DateTime dob;
      try {
        if (widget.formData['date_of_birth'] is DateTime) {
          dob = widget.formData['date_of_birth'] as DateTime;
        } else {
          dob = DateTime.parse(widget.formData['date_of_birth'].toString());
        }
      } catch (_) {
        throw Exception('Invalid date format for Date of Birth');
      }

      // ---------------------------
      // UPLOAD PDF FIRST
      // ---------------------------
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fullName =
          '${widget.formData['first_name']}_${widget.formData['last_name']}'
              .replaceAll(' ', '_');
      final fileName = '${fullName}_$timestamp.pdf';
      final storagePath = 'semestral_applications/$userId/$fileName';

      final pdfBytes = await _pdfFile!.readAsBytes();

      await SupabaseConfig.client.storage
          .from('documents')
          .uploadBinary(
            storagePath,
            pdfBytes,
            fileOptions: FileOptions(
              contentType: 'application/pdf',
              upsert: true,
            ),
          );

      final pdfUrl = SupabaseConfig.client.storage
          .from('documents')
          .getPublicUrl(storagePath);

      final isPersonnel = widget.formData.containsKey('employee_no');

      // ---------------------------
      // CALL RPC
      // ---------------------------
      final response = await SupabaseConfig.client.rpc(
        'submit_semestral_application',
        params: {
          'p_user_id': userId,
          'p_last_name': widget.formData['last_name'].toString(),
          'p_first_name': widget.formData['first_name'].toString(),
          'p_middle_name': (widget.formData['middle_name'] ?? '').toString(),
          // AFTER
          if (!isPersonnel)
            'p_sr_code': widget.formData['sr_code']?.toString() ?? '',
          if (isPersonnel)
            'p_employee_no': widget.formData['employee_no']?.toString() ?? '',
          'p_sex': widget.formData['sex'].toString(),
          'p_date_of_birth': dob.toIso8601String().split('T')[0],
          'p_phone_number': widget.formData['phone_number'].toString(),
          'p_email_address': widget.formData['email_address'].toString(),
          // AFTER
          if (!isPersonnel)
            'p_college_program':
                widget.formData['college_program']?.toString() ?? '',
          if (isPersonnel)
            'p_office': widget.formData['office']?.toString() ?? '',

          // AFTER
          if (!isPersonnel)
            'p_gwa_last_semester': double.parse(
              widget.formData['gwa_last_semester'].toString(),
            ),
          if (!isPersonnel)
            'p_extracurricular_activities':
                (widget.formData['extracurricular_activities'] ?? '')
                    .toString(),

          'p_home_address_house_no':
              (widget.formData['home_address_house_no'] ?? '').toString(),
          'p_home_address_street':
              (widget.formData['home_address_street'] ?? '').toString(),
          'p_home_address_barangay':
              (widget.formData['home_address_barangay'] ?? '').toString(),
          'p_home_address_city': (widget.formData['home_address_city'] ?? '')
              .toString(),
          'p_home_address_province':
              (widget.formData['home_address_province'] ?? '').toString(),
          'p_distance_from_campus': double.parse(
            widget.formData['distance_from_campus'].toString(),
          ),
          'p_monthly_family_income': double.parse(
            widget.formData['monthly_family_income'].toString().replaceAll(
              RegExp(r'[₱,]'),
              '',
            ),
          ),
          'p_signature_url':
              widget.formData['signature_data'] ??
              '', // ✅ ACTUAL SIGNATURE BASE64
          'p_signature_type': (widget.formData['signature_type'] ?? 'base64')
              .toString(),
          'p_application_pdf_url': pdfUrl,

          'p_campus': campus,
        },
      );

      // ---------------------------
      // HANDLE RESPONSE
      // ---------------------------
      final responseData = response is List ? response.first : response;

      if (responseData['application_id'] == null) {
        throw Exception('Failed to create application');
      }

      final applicationId = responseData['application_id'] as int;
      final controlNumber = responseData['control_number'] as String;

      print('✅ Application created: ID=$applicationId, Control=$controlNumber');

      setState(() => _isSubmitting = false);

      // Show success dialog
      _showSuccessDialog(applicationId);
    } catch (e, stackTrace) {
      setState(() => _isSubmitting = false);
      print('❌ Error submitting application: $e');
      print('❌ Stack trace: $stackTrace');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to submit: ${e.toString()}'),
          backgroundColor: AppTheme.redColor,
          duration: Duration(seconds: 5),
        ),
      );
    }
  }

  void _showSuccessDialog(int applicationId) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle, color: AppTheme.greenLightColor, size: 80),
            SizedBox(height: 16),
            Text(
              'Application Submitted!',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8),
            Text(
              'Your semestral borrowing application has been submitted successfully.',
              style: TextStyle(fontSize: 14),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 16),
            Text(
              'You will be notified once your application has been reviewed.',
              style: TextStyle(
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: AppTheme.darkColor.withOpacity(0.6),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context); // Close dialog
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      SemestralStatusScreen(applicationId: applicationId),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.redColor,
              minimumSize: Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text('View Status'),
          ),
        ],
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
          'Review Application',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppTheme.darkColor,
          ),
        ),
      ),
      body: _isGeneratingPDF
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: AppTheme.redColor),
                  SizedBox(height: 16),
                  Text(
                    'Generating PDF preview...',
                    style: TextStyle(fontSize: 16),
                  ),
                ],
              ),
            )
          : _errorMessage != null
          ? Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 80,
                      color: AppTheme.redColor,
                    ),
                    SizedBox(height: 16),
                    Text(
                      'Error',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14),
                    ),
                    SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: _generatePDF,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.redColor,
                      ),
                      child: Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                // Info Banner
                Container(
                  padding: EdgeInsets.all(16),
                  color: AppTheme.greenLightColor.withOpacity(0.1),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, color: AppTheme.greenLightColor),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Please review your application form carefully before submitting.',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppTheme.darkColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // PDF Preview
                Expanded(
                  child: Container(
                    margin: EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.whiteColor,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.darkColor.withOpacity(0.1),
                          blurRadius: 10,
                          offset: Offset(0, 5),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: _pdfPath != null
                          ? PDFView(
                              filePath: _pdfPath!,
                              enableSwipe: true,
                              swipeHorizontal: false,
                              autoSpacing: false,
                              pageFling: false,
                              pageSnap: true,
                              onError: (error) {
                                print('PDF View Error: $error');
                              },
                              onPageError: (page, error) {
                                print('PDF Page Error: $page - $error');
                              },
                            )
                          : Center(child: Text('PDF preview not available')),
                    ),
                  ),
                ),

                // Buttons
                Padding(
                  padding: EdgeInsets.all(16),
                  child: Column(
                    children: [
                      // Edit Button
                      OutlinedButton.icon(
                        onPressed: _isSubmitting
                            ? null
                            : () => Navigator.pop(context),
                        icon: Icon(Icons.edit),
                        label: Text('Edit Application'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.darkColor,
                          side: BorderSide(
                            color: AppTheme.darkColor.withOpacity(0.3),
                          ),
                          minimumSize: Size(double.infinity, 50),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      SizedBox(height: 12),

                      // Submit Button
                      ElevatedButton.icon(
                        onPressed: _isSubmitting ? null : _submitApplication,
                        icon: _isSubmitting
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  color: AppTheme.whiteColor,
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(Icons.send),
                        label: Text(
                          _isSubmitting
                              ? 'Submitting...'
                              : 'Submit Application',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.redColor,
                          minimumSize: Size(double.infinity, 50),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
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
}
