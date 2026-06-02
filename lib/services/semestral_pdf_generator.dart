import 'dart:io';
import 'dart:convert';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;

class SemestralApplicationPDFGenerator {
  static Future<File> generateApplicationPDF({
    required String controlNumber,
    required Map<String, dynamic> formData,
    Map<String, dynamic>? approvalData, // Add this parameter
  }) async {
    final pdf = pw.Document();

    // Load fonts
    pw.Font regular = pw.Font.helvetica();
    pw.Font bold = pw.Font.helveticaBold();
    pw.Font italic = pw.Font.helveticaOblique();

    try {
      final fontRegular = await rootBundle.load(
        'assets/fonts/times_new_roman.ttf',
      );
      final fontBold = await rootBundle.load(
        'assets/fonts/times_new_roman_bold.ttf',
      );
      final fontItalic = await rootBundle.load(
        'assets/fonts/times_new_roman_italic.ttf',
      );

      regular = pw.Font.ttf(fontRegular);
      bold = pw.Font.ttf(fontBold);
      italic = pw.Font.ttf(fontItalic);
      print('✅ Times New Roman fonts loaded');
    } catch (e) {
      print('⚠️ Using fallback fonts');
    }

    // Load logo
    pw.MemoryImage? logo;
    try {
      final logoData = await rootBundle.load(
        'assets/images/batstateu_logo.png',
      );
      logo = pw.MemoryImage(logoData.buffer.asUint8List());
      print('✅ Logo loaded');
    } catch (e) {
      print('⚠️ Logo not found');
    }

    // Decode signature (ALWAYS base64 from e_signature_url)
    pw.MemoryImage? signatureImage;
    if (formData['signature_data'] != null &&
        formData['signature_data'].toString().isNotEmpty) {
      try {
        final signatureData = formData['signature_data'].toString();
        print('🔍 Applicant signature data length: ${signatureData.length}');

        // The e_signature_url is ALWAYS base64 data, never a URL
        print('🔍 Loading applicant signature from base64');
        final bytes = base64Decode(signatureData);
        signatureImage = pw.MemoryImage(bytes);
        print('✅ Applicant signature loaded from base64');
      } catch (e) {
        print('❌ Signature decode failed: $e');
      }
    }

    // Decode SDO signature (from URL)
    pw.MemoryImage? sdoSignatureImage;
    if (approvalData != null &&
        approvalData['sdo_signature_url'] != null &&
        approvalData['sdo_signature_url'].toString().trim().isNotEmpty) {
      try {
        final urlString = approvalData['sdo_signature_url'].toString();
        // Check if it's a URL or base64
        if (urlString.startsWith('http://') ||
            urlString.startsWith('https://')) {
          final sdoResponse = await http.get(Uri.parse(urlString));
          if (sdoResponse.statusCode == 200) {
            sdoSignatureImage = pw.MemoryImage(sdoResponse.bodyBytes);
            print('✅ SDO Signature loaded from URL');
          }
        } else {
          // It's base64 data
          final bytes = base64Decode(urlString);
          sdoSignatureImage = pw.MemoryImage(bytes);
          print('✅ SDO Signature loaded from base64');
        }
      } catch (e) {
        print('⚠️ SDO Signature load failed: $e');
      }
    }

    // Decode Vice Chancellor signature (from URL)
    pw.MemoryImage? viceSignatureImage;
    if (approvalData != null &&
        approvalData['vice_signature_url'] != null &&
        approvalData['vice_signature_url'].toString().trim().isNotEmpty) {
      try {
        final urlString = approvalData['vice_signature_url'].toString();
        if (urlString.startsWith('http://') ||
            urlString.startsWith('https://')) {
          final viceResponse = await http.get(Uri.parse(urlString));
          if (viceResponse.statusCode == 200) {
            viceSignatureImage = pw.MemoryImage(viceResponse.bodyBytes);
            print('✅ Vice Chancellor Signature loaded from URL');
          }
        } else {
          final bytes = base64Decode(urlString);
          viceSignatureImage = pw.MemoryImage(bytes);
          print('✅ Vice Chancellor Signature loaded from base64');
        }
      } catch (e) {
        print('⚠️ Vice Chancellor Signature load failed: $e');
      }
    }

    // Decode Medical Services signature (from URL)
    pw.MemoryImage? medicalSignatureImage;
    if (approvalData != null &&
        approvalData['physician_signature_url'] != null &&
        approvalData['physician_signature_url'].toString().trim().isNotEmpty) {
      try {
        final urlString = approvalData['physician_signature_url'].toString();
        print('🔍 Processing physician signature: $urlString');

        if (urlString.startsWith('http://') ||
            urlString.startsWith('https://')) {
          final medicalResponse = await http.get(Uri.parse(urlString));
          if (medicalResponse.statusCode == 200) {
            medicalSignatureImage = pw.MemoryImage(medicalResponse.bodyBytes);
            print('✅ Medical Signature loaded from URL');
          } else {
            print(
              '⚠️ Failed to load signature from URL: ${medicalResponse.statusCode}',
            );
          }
        } else {
          final bytes = base64Decode(urlString);
          medicalSignatureImage = pw.MemoryImage(bytes);
          print('✅ Medical Signature loaded from base64');
        }
      } catch (e) {
        print('❌ Medical Signature load failed: $e');
        print('❌ Signature data: ${approvalData['physician_signature_url']}');
      }
    } else {
      print('⚠️ No physician signature URL provided');
      print('⚠️ ApprovalData keys: ${approvalData?.keys}');
    }

    // Decode Chancellor signature (from URL)
    pw.MemoryImage? chancellorSignatureImage;
    if (approvalData != null &&
        approvalData['chancellor_signature_url'] != null &&
        approvalData['chancellor_signature_url'].toString().trim().isNotEmpty) {
      try {
        final urlString = approvalData['chancellor_signature_url'].toString();
        if (urlString.startsWith('http://') ||
            urlString.startsWith('https://')) {
          final chancellorResponse = await http.get(Uri.parse(urlString));
          if (chancellorResponse.statusCode == 200) {
            chancellorSignatureImage = pw.MemoryImage(
              chancellorResponse.bodyBytes,
            );
            print('✅ Chancellor Signature loaded from URL');
          }
        } else {
          final bytes = base64Decode(urlString);
          chancellorSignatureImage = pw.MemoryImage(bytes);
          print('✅ Chancellor Signature loaded from base64');
        }
      } catch (e) {
        print('⚠️ Chancellor Signature load failed: $e');
      }
    }

    // Decode GSO signature (from URL)
    pw.MemoryImage? gsoSignatureImage;
    if (approvalData != null &&
        approvalData['gso_signature_url'] != null &&
        approvalData['gso_signature_url'].toString().trim().isNotEmpty) {
      try {
        final urlString = approvalData['gso_signature_url'].toString();
        if (urlString.startsWith('http://') ||
            urlString.startsWith('https://')) {
          final gsoResponse = await http.get(Uri.parse(urlString));
          if (gsoResponse.statusCode == 200) {
            gsoSignatureImage = pw.MemoryImage(gsoResponse.bodyBytes);
            print('✅ GSO Signature loaded from URL');
          }
        } else {
          final bytes = base64Decode(urlString);
          gsoSignatureImage = pw.MemoryImage(bytes);
          print('✅ GSO Signature loaded from base64');
        }
      } catch (e) {
        print('⚠️ GSO Signature load failed: $e');
      }
    }

    // Decode Applicant Receipt signature (ALWAYS base64 - reuse original signature)
    pw.MemoryImage? applicantReceiptSignatureImage;
    if (approvalData != null &&
        approvalData['receive_applicant'] != null &&
        approvalData['receive_applicant'].toString().trim().isNotEmpty) {
      try {
        final signatureData = approvalData['receive_applicant'].toString();
        // This is the same as e_signature_url which is base64
        if (signatureData.startsWith('http://') ||
            signatureData.startsWith('https://')) {
          final receiptResponse = await http.get(Uri.parse(signatureData));
          if (receiptResponse.statusCode == 200) {
            applicantReceiptSignatureImage = pw.MemoryImage(
              receiptResponse.bodyBytes,
            );
            print('✅ Applicant Receipt Signature loaded from URL');
          }
        } else {
          // It's base64 data (most common for e_signature_url)
          final bytes = base64Decode(signatureData);
          applicantReceiptSignatureImage = pw.MemoryImage(bytes);
          print('✅ Applicant Receipt Signature loaded from base64');
        }
      } catch (e) {
        print('⚠️ Applicant Receipt Signature load failed: $e');
      }
    }

    // Full name in CAPS
    final fullName =
        '${formData['first_name'] ?? ''} ${formData['middle_name'] ?? ''} ${formData['last_name'] ?? ''}'
            .toUpperCase()
            .trim()
            .replaceAll(RegExp(r'\s+'), ' ');

    // LEGAL SIZE PAPER (8.5 x 13 inches)
    final legalPage = PdfPageFormat(
      8.5 * PdfPageFormat.inch,
      13 * PdfPageFormat.inch,
    );

    // PAGE 1: ONE TABLE WITH 14 ROWS
    pdf.addPage(
      pw.Page(
        pageFormat: legalPage,
        margin: pw.EdgeInsets.all(30),
        build: (context) => pw.Table(
          border: pw.TableBorder.all(width: 0.5),
          children: [
            // ROW 1: Logo + Header
            pw.TableRow(
              children: [
                pw.Container(
                  padding: pw.EdgeInsets.all(8),
                  child: pw.Row(
                    children: [
                      if (logo != null) ...[
                        pw.Container(
                          width: 50,
                          height: 50,
                          child: pw.Image(logo),
                        ),
                        pw.SizedBox(width: 12),
                      ],
                      pw.Container(
                        width: 450, // Fixed width instead of Expanded
                        child: pw.Column(
                          mainAxisAlignment: pw.MainAxisAlignment.center,
                          children: [
                            pw.Text(
                              'BATANGAS STATE UNIVERSITY',
                              style: pw.TextStyle(font: bold, fontSize: 11),
                            ),
                            pw.Text(
                              '${formData['campus']} Campus',
                              style: pw.TextStyle(font: bold, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // ROW 2: Title
            pw.TableRow(
              children: [
                pw.Container(
                  padding: pw.EdgeInsets.all(6),
                  child: pw.Center(
                    child: pw.Text(
                      'APPLICATION FOR THE USE OF UNIVERSITY BICYCLE',
                      style: pw.TextStyle(font: bold, fontSize: 10),
                    ),
                  ),
                ),
              ],
            ),

            // ROW 3: Control Number
            pw.TableRow(
              children: [
                pw.Container(
                  padding: pw.EdgeInsets.all(6),
                  child: pw.Align(
                    alignment: pw.Alignment.centerRight,
                    child: pw.Text(
                      'Control No.: $controlNumber',
                      style: pw.TextStyle(font: regular, fontSize: 10),
                    ),
                  ),
                ),
              ],
            ),

            // ROW 4: Divider - Applicant
            pw.TableRow(
              children: [
                pw.Container(
                  padding: pw.EdgeInsets.symmetric(vertical: 4),
                  child: pw.Center(
                    child: pw.Text(
                      '-------------------------------------To be filled out by the applicant-------------------------------------',
                      style: pw.TextStyle(font: italic, fontSize: 10),
                    ),
                  ),
                ),
              ],
            ),

            // ROW 5: Full Name, SR Code, Sex (WITH COLUMN SEPARATORS)
            pw.TableRow(
              children: [
                pw.Container(
                  padding: pw.EdgeInsets.all(6),
                  child: pw.Table(
                    columnWidths: {
                      0: pw.FlexColumnWidth(2),
                      1: pw.FlexColumnWidth(1),
                      2: pw.FlexColumnWidth(1),
                    },
                    border: pw.TableBorder(
                      verticalInside: pw.BorderSide(width: 0.5),
                    ),
                    children: [
                      pw.TableRow(
                        children: [
                          // Column 1: Full Name
                          pw.Padding(
                            padding: pw.EdgeInsets.only(right: 12),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  'Full Name:',
                                  style: pw.TextStyle(font: bold, fontSize: 10),
                                ),
                                pw.SizedBox(height: 2),
                                pw.Row(
                                  children: [
                                    pw.Container(
                                      width: 80,
                                      child: _buildAnswerOverLabel(
                                        formData['last_name'] ?? '',
                                        'Last Name',
                                        regular,
                                      ),
                                    ),
                                    pw.SizedBox(width: 6),
                                    pw.Container(
                                      width: 80,
                                      child: _buildAnswerOverLabel(
                                        formData['first_name'] ?? '',
                                        'First Name',
                                        regular,
                                      ),
                                    ),
                                    pw.SizedBox(width: 6),
                                    pw.Container(
                                      width: 80,
                                      child: _buildAnswerOverLabel(
                                        formData['middle_name'] ?? '',
                                        'Middle Name',
                                        regular,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          // Column 2: SR Code
                          pw.Padding(
                            padding: pw.EdgeInsets.symmetric(horizontal: 12),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  formData.containsKey('employee_no')
                                      ? 'Employee No.:'
                                      : 'SR-Code/ID No.:',
                                  style: pw.TextStyle(font: bold, fontSize: 10),
                                ),
                                pw.Text(
                                  (formData['employee_no'] ??
                                          formData['sr_code'] ??
                                          '')
                                      .toString(),
                                  style: pw.TextStyle(
                                    font: regular,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Column 3: Sex
                          pw.Padding(
                            padding: pw.EdgeInsets.only(left: 12),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  'Sex:',
                                  style: pw.TextStyle(font: bold, fontSize: 10),
                                ),
                                pw.SizedBox(height: 1),
                                pw.Row(
                                  children: [
                                    _buildCheckbox(formData['sex'] == 'Male'),
                                    pw.Text(
                                      'Male',
                                      style: pw.TextStyle(
                                        font: regular,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                                pw.Row(
                                  children: [
                                    _buildCheckbox(formData['sex'] == 'Female'),
                                    pw.Text(
                                      'Female',
                                      style: pw.TextStyle(
                                        font: regular,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // ROW 6: Date of Birth, Phone, Email (WITH COLUMN SEPARATORS)
            pw.TableRow(
              children: [
                pw.Container(
                  padding: pw.EdgeInsets.all(6),
                  child: pw.Table(
                    columnWidths: {
                      0: pw.FlexColumnWidth(1),
                      1: pw.FlexColumnWidth(1),
                      2: pw.FlexColumnWidth(1),
                    },
                    border: pw.TableBorder(
                      verticalInside: pw.BorderSide(width: 0.5),
                    ),
                    children: [
                      pw.TableRow(
                        children: [
                          pw.Padding(
                            padding: pw.EdgeInsets.only(right: 12),
                            child: _buildLabelValue(
                              'Date of Birth:',
                              _formatDate(formData['date_of_birth']),
                              regular,
                              bold,
                            ),
                          ),
                          pw.Padding(
                            padding: pw.EdgeInsets.symmetric(horizontal: 12),
                            child: _buildLabelValue(
                              'Phone Number:',
                              formData['phone_number'] ?? '',
                              regular,
                              bold,
                            ),
                          ),
                          pw.Padding(
                            padding: pw.EdgeInsets.only(left: 12),
                            child: _buildLabelValue(
                              'Email Address:',
                              formData['email_address'] ?? '',
                              regular,
                              bold,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // ROW 7: College, GWA, Extracurricular (WITH COLUMN SEPARATORS)
            pw.TableRow(
              children: [
                pw.Container(
                  padding: pw.EdgeInsets.all(6),
                  child: pw.Table(
                    columnWidths: {
                      0: pw.FlexColumnWidth(1),
                      1: pw.FlexColumnWidth(1),
                      2: pw.FlexColumnWidth(1),
                    },
                    border: pw.TableBorder(
                      verticalInside: pw.BorderSide(width: 0.5),
                    ),
                    children: [
                      pw.TableRow(
                        children: [
                          pw.Padding(
                            padding: pw.EdgeInsets.only(right: 12),
                            child: _buildLabelValue(
                              formData.containsKey('employee_no')
                                  ? 'Office:'
                                  : 'College/Program:',
                              (formData['office'] ??
                                      formData['college_program'] ??
                                      '')
                                  .toString(),
                              regular,
                              bold,
                            ),
                          ),
                          pw.Padding(
                            padding: pw.EdgeInsets.symmetric(horizontal: 12),
                            child: _buildLabelValue(
                              'GWA Last Semester:',
                              formData.containsKey('employee_no')
                                  ? 'N/A'
                                  : (formData['gwa_last_semester']
                                            ?.toString() ??
                                        ''),
                              regular,
                              bold,
                            ),
                          ),
                          pw.Padding(
                            padding: pw.EdgeInsets.only(left: 12),
                            child: _buildLabelValue(
                              'Extracurricular Activities, if any:',
                              formData.containsKey('employee_no')
                                  ? 'N/A'
                                  : (formData['extracurricular_activities'] ??
                                        ''),
                              regular,
                              bold,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // ROW 8: Present Home Address
            pw.TableRow(
              children: [
                pw.Container(
                  padding: pw.EdgeInsets.all(6),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Present Home Address:',
                        style: pw.TextStyle(font: bold, fontSize: 9),
                      ),
                      pw.SizedBox(height: 5),
                      pw.Row(
                        children: [
                          pw.Container(
                            width: 90,
                            child: _buildAnswerOverLabel(
                              formData['home_address_house_no'] ?? '',
                              'House No.',
                              regular,
                            ),
                          ),
                          pw.SizedBox(width: 6),
                          pw.Container(
                            width: 90,
                            child: _buildAnswerOverLabel(
                              formData['home_address_street'] ?? '',
                              'Street Name',
                              regular,
                            ),
                          ),
                          pw.SizedBox(width: 6),
                          pw.Container(
                            width: 90,
                            child: _buildAnswerOverLabel(
                              formData['home_address_barangay'] ?? '',
                              'Barangay',
                              regular,
                            ),
                          ),
                          pw.SizedBox(width: 6),
                          pw.Container(
                            width: 90,
                            child: _buildAnswerOverLabel(
                              formData['home_address_city'] ?? '',
                              'Municipality/City',
                              regular,
                            ),
                          ),
                          pw.SizedBox(width: 6),
                          pw.Container(
                            width: 90,
                            child: _buildAnswerOverLabel(
                              formData['home_address_province'] ?? '',
                              'Province',
                              regular,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // ROW 9: Distance, Monthly Income, Duration (WITH COLUMN SEPARATORS)
            pw.TableRow(
              children: [
                pw.Container(
                  padding: pw.EdgeInsets.all(6),
                  child: pw.Table(
                    columnWidths: {
                      0: pw.FixedColumnWidth(180),
                      1: pw.FixedColumnWidth(150),
                      2: pw.FixedColumnWidth(150),
                    },
                    border: pw.TableBorder(
                      verticalInside: pw.BorderSide(width: 0.5),
                    ),
                    children: [
                      pw.TableRow(
                        children: [
                          // Distance
                          pw.Padding(
                            padding: pw.EdgeInsets.only(right: 12),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  'Distance of Home Address from Campus:',
                                  style: pw.TextStyle(font: bold, fontSize: 9),
                                ),
                                pw.SizedBox(height: 3),
                                _buildCheckboxRow(
                                  'Less than 1 km',
                                  _isDistanceLessThan1(
                                    formData['distance_from_campus'],
                                  ),
                                  regular,
                                ),
                                _buildCheckboxRow(
                                  '1 km but less than 5 km',
                                  _isDistanceBetween1And5(
                                    formData['distance_from_campus'],
                                  ),
                                  regular,
                                ),
                                _buildCheckboxRow(
                                  '5 km and above',
                                  _isDistance5OrAbove(
                                    formData['distance_from_campus'],
                                  ),
                                  regular,
                                ),
                              ],
                            ),
                          ),
                          // Monthly Income
                          pw.Padding(
                            padding: pw.EdgeInsets.symmetric(horizontal: 12),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  'Monthly Family Income:',
                                  style: pw.TextStyle(font: bold, fontSize: 9),
                                ),
                                pw.SizedBox(height: 2),
                                pw.Text(
                                  formData['monthly_family_income'] ?? '',
                                  style: pw.TextStyle(
                                    font: regular,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Duration
                          pw.Padding(
                            padding: pw.EdgeInsets.only(left: 12),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  'Intended Duration of Use:',
                                  style: pw.TextStyle(font: bold, fontSize: 9),
                                ),
                                pw.SizedBox(height: 3),
                                _buildCheckboxRow(
                                  'One Semester',
                                  formData['intended_duration'] ==
                                      'One Semester',
                                  regular,
                                ),
                                _buildCheckboxRow(
                                  'Six (6) Months',
                                  formData['intended_duration'] ==
                                      'Six (6) Months',
                                  regular,
                                ),
                                if (formData['intended_duration'] !=
                                        'One Semester' &&
                                    formData['intended_duration'] !=
                                        'Six (6) Months')
                                  _buildCheckboxRow(
                                    'Other: ${formData['intended_duration'] ?? ''}',
                                    true,
                                    regular,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // ROW 10: Certification + Signature
            pw.TableRow(
              children: [
                pw.Container(
                  padding: pw.EdgeInsets.all(8),
                  child: pw.Column(
                    children: [
                      pw.Text(
                        'CERTIFICATION',
                        style: pw.TextStyle(font: bold, fontSize: 10),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '          I hereby certify that the information provided in this application is true, accurate, and complete to the best of my knowledge. I understand that any misrepresentation of facts shall result in the denial of my application and could lead to further disciplinary action by the University.',
                        style: pw.TextStyle(font: regular, fontSize: 8),
                        textAlign: pw.TextAlign.justify,
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '          I understand that the University is authorized to process my personal and sensitive personal information pursuant to the relevant provisions on lawful processing as provided in Sections 4 paragraphs 12 and 13 of the Data Privacy Act of 2012. I consent to the processing of my personal information contained in this form and other related documents submitted for my application for the use of the University bicycle with the purpose of enabling the University and all relevant Offices to verify my identity, prevent fraud, process my application, and evaluate whether or not I am eligible to avail the use of University bicycle.',
                        style: pw.TextStyle(font: regular, fontSize: 8),
                        textAlign: pw.TextAlign.justify,
                      ),
                      pw.SizedBox(height: 2),

                      // Signature
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.center,
                        children: [
                          pw.Column(
                            children: [
                              pw.Container(
                                width: 50,
                                height: 40,
                                child: signatureImage != null
                                    ? pw.Image(
                                        signatureImage,
                                        fit: pw.BoxFit.contain,
                                      )
                                    : pw.Center(
                                        child: pw.Text(
                                          '[E-Signature]',
                                          style: pw.TextStyle(
                                            font: regular,
                                            fontSize: 7,
                                          ),
                                        ),
                                      ),
                              ),
                              pw.Text(
                                fullName,
                                style: pw.TextStyle(font: bold, fontSize: 9),
                              ),
                              pw.SizedBox(height: 1),
                              pw.Container(
                                width: 250,
                                height: 0.5,
                                color: PdfColors.black,
                              ),
                              pw.SizedBox(height: 1),
                              pw.Text(
                                'Signature Over Printed Name of Applicant',
                                style: pw.TextStyle(font: regular, fontSize: 8),
                              ),
                              pw.SizedBox(height: 2),
                              pw.Text(
                                'Date Signed: ${_formatDate(DateTime.now())}',
                                style: pw.TextStyle(font: regular, fontSize: 9),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // ROW 11: Divider - Offices
            pw.TableRow(
              children: [
                pw.Container(
                  padding: pw.EdgeInsets.symmetric(vertical: 4),
                  child: pw.Center(
                    child: pw.Text(
                      '-------------------------------------To be filled out by the concerned Offices-------------------------------------',
                      style: pw.TextStyle(font: italic, fontSize: 10),
                    ),
                  ),
                ),
              ],
            ),

            // ROW 12: Evaluated & Ranking (WITH COLUMN SEPARATOR)
            pw.TableRow(
              children: [
                pw.Container(
                  padding: pw.EdgeInsets.all(6),
                  child: pw.Table(
                    columnWidths: {
                      0: pw.FlexColumnWidth(1),
                      1: pw.FlexColumnWidth(1),
                    },
                    border: pw.TableBorder(
                      verticalInside: pw.BorderSide(width: 0.5),
                    ),
                    children: [
                      pw.TableRow(
                        children: [
                          // Evaluated by SDO
                          pw.Padding(
                            padding: pw.EdgeInsets.only(right: 12),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  'Evaluated and Recommended by:',
                                  style: pw.TextStyle(font: bold, fontSize: 9),
                                ),
                                pw.SizedBox(height: 4),
                                pw.Text(
                                  'As to Eligibility',
                                  style: pw.TextStyle(font: bold, fontSize: 8),
                                ),
                                _buildCheckboxRow(
                                  'Eligible',
                                  approvalData?['sdo_approval_date'] != null,
                                  regular,
                                ),
                                _buildCheckboxRow(
                                  'Not Eligible',
                                  false,
                                  regular,
                                ),
                                pw.SizedBox(height: 4),
                                pw.Text(
                                  'Remarks: ${approvalData?['sdo_remarks'] ?? '________________________________________'}',
                                  style: pw.TextStyle(
                                    font: regular,
                                    fontSize: 7,
                                  ),
                                ),
                                pw.SizedBox(height: 4),
                                // SDO Signature
                                if (sdoSignatureImage != null) ...[
                                  pw.Center(
                                    child: pw.Container(
                                      width: 40,
                                      height: 12,
                                      child: pw.Image(
                                        sdoSignatureImage,
                                        fit: pw.BoxFit.contain,
                                      ),
                                    ),
                                  ),
                                  pw.SizedBox(height: 1),
                                ] else ...[
                                  pw.SizedBox(height: 1),
                                ],
                                pw.Center(
                                  child: pw.Container(
                                    width: 180,
                                    height: 0.1,
                                    color: PdfColors.black,
                                  ),
                                ),
                                pw.Center(
                                  child: pw.Text(
                                    approvalData?['sdo_signatory_name'] ?? '',
                                    style: pw.TextStyle(
                                      font: bold,
                                      fontSize: 8,
                                    ),
                                  ),
                                ),
                                pw.Center(
                                  child: pw.Text(
                                    'Campus Head for Sustainable Development',
                                    style: pw.TextStyle(
                                      font: regular,
                                      fontSize: 7,
                                    ),
                                  ),
                                ),
                                pw.Center(
                                  child: pw.Text(
                                    'Date: ${approvalData?['sdo_approval_date'] != null ? _formatDate(DateTime.parse(approvalData!['sdo_approval_date'])) : '_________________'}',
                                    style: pw.TextStyle(
                                      font: regular,
                                      fontSize: 7,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Ranking by Vice Chancellor
                          pw.Padding(
                            padding: pw.EdgeInsets.only(left: 12),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  'As to Ranking',
                                  style: pw.TextStyle(font: bold, fontSize: 9),
                                ),
                                pw.Text(
                                  'Score: ${_getScoreDisplay(approvalData)}',
                                  style: pw.TextStyle(
                                    font: regular,
                                    fontSize: 9,
                                  ),
                                ),
                                pw.SizedBox(height: 4),
                                pw.Row(
                                  crossAxisAlignment:
                                      pw.CrossAxisAlignment.start,
                                  children: [
                                    _buildCheckbox(
                                      approvalData?['vice_approval_date'] !=
                                          null,
                                    ),
                                    pw.Container(
                                      width: 200,
                                      child: pw.Text(
                                        'Recommended for the grant of the free use of 1 bicycle with all accessories to the applicant, subject to favorable certification from the Medical Services Office and Approval of the Office of the Vice President for Administration and Finance/Chancellor',
                                        style: pw.TextStyle(
                                          font: regular,
                                          fontSize: 7,
                                        ),
                                        textAlign: pw.TextAlign.justify,
                                      ),
                                    ),
                                  ],
                                ),
                                pw.SizedBox(height: 4),
                                // Vice Chancellor Signature
                                if (viceSignatureImage != null) ...[
                                  pw.Center(
                                    child: pw.Container(
                                      width: 40,
                                      height: 15,
                                      child: pw.Image(
                                        viceSignatureImage,
                                        fit: pw.BoxFit.contain,
                                      ),
                                    ),
                                  ),
                                  pw.SizedBox(height: 1),
                                ] else ...[
                                  pw.SizedBox(height: 20),
                                ],
                                pw.Center(
                                  child: pw.Container(
                                    width: 180,
                                    height: 0.5,
                                    color: PdfColors.black,
                                  ),
                                ),
                                pw.Center(
                                  child: pw.Text(
                                    approvalData?['vice_signatory_name'] ?? '',
                                    style: pw.TextStyle(
                                      font: bold,
                                      fontSize: 8,
                                    ),
                                  ),
                                ),
                                pw.Center(
                                  child: pw.Text(
                                    'Vice Chancellor for Academic Affairs',
                                    style: pw.TextStyle(
                                      font: regular,
                                      fontSize: 7,
                                    ),
                                  ),
                                ),
                                pw.Center(
                                  child: pw.Text(
                                    'Date: ${approvalData?['vice_approval_date'] != null ? _formatDate(DateTime.parse(approvalData!['vice_approval_date'])) : '_________________'}',
                                    style: pw.TextStyle(
                                      font: regular,
                                      fontSize: 7,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // ROW 13: Certified & Approved (WITH COLUMN SEPARATOR)
            pw.TableRow(
              children: [
                pw.Container(
                  padding: pw.EdgeInsets.all(6),
                  child: pw.Table(
                    columnWidths: {
                      0: pw.FlexColumnWidth(1),
                      1: pw.FlexColumnWidth(1),
                    },
                    border: pw.TableBorder(
                      verticalInside: pw.BorderSide(width: 0.5),
                    ),
                    children: [
                      pw.TableRow(
                        children: [
                          // Certified by Medical Services
                          pw.Padding(
                            padding: pw.EdgeInsets.only(right: 12),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  'Certified:',
                                  style: pw.TextStyle(font: bold, fontSize: 9),
                                ),
                                pw.SizedBox(height: 1),
                                pw.Row(
                                  children: [
                                    _buildCheckbox(
                                      approvalData?['is_fit_to_use_bike'] ==
                                          true,
                                    ),
                                    pw.Container(
                                      width: 200,
                                      child: pw.Text(
                                        'Fit to use a bicycle                Remarks: ${approvalData?['medical_remarks'] ?? '______________'}',
                                        style: pw.TextStyle(
                                          font: regular,
                                          fontSize: 8,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                pw.SizedBox(height: 1),
                                pw.Row(
                                  children: [
                                    _buildCheckbox(
                                      approvalData?['is_fit_to_use_bike'] ==
                                          false,
                                    ),
                                    pw.Container(
                                      width: 200,
                                      child: pw.Text(
                                        'Not fit to use a bicycle          ______________________',
                                        style: pw.TextStyle(
                                          font: regular,
                                          fontSize: 8,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                pw.SizedBox(height: 1),
                                // Medical Services Signature
                                if (medicalSignatureImage != null) ...[
                                  pw.Center(
                                    child: pw.Container(
                                      width: 40,
                                      height: 15,
                                      child: pw.Image(
                                        medicalSignatureImage,
                                        fit: pw.BoxFit.contain,
                                      ),
                                    ),
                                  ),
                                  pw.SizedBox(height: 1),
                                ] else ...[
                                  pw.SizedBox(height: 42),
                                ],
                                pw.Center(
                                  child: pw.Container(
                                    width: 180,
                                    height: 0.5,
                                    color: PdfColors.black,
                                  ),
                                ),
                                pw.Center(
                                  child: pw.Text(
                                    approvalData?['physician_name'] ?? '',
                                    style: pw.TextStyle(
                                      font: bold,
                                      fontSize: 8,
                                    ),
                                  ),
                                ),
                                pw.Center(
                                  child: pw.Text(
                                    'Head, Medical Services Office',
                                    style: pw.TextStyle(
                                      font: regular,
                                      fontSize: 7,
                                    ),
                                  ),
                                ),
                                pw.Center(
                                  child: pw.Text(
                                    'Date: ${approvalData?['examination_date'] != null ? _formatDate(DateTime.parse(approvalData!['examination_date'])) : '_________________'}',
                                    style: pw.TextStyle(
                                      font: regular,
                                      fontSize: 7,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Approved by Chancellor
                          pw.Padding(
                            padding: pw.EdgeInsets.only(left: 12),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  'Approved by:',
                                  style: pw.TextStyle(font: bold, fontSize: 9),
                                ),
                                pw.SizedBox(height: 1),
                                // Chancellor Signature
                                if (chancellorSignatureImage != null) ...[
                                  pw.Center(
                                    child: pw.Container(
                                      width: 40,
                                      height: 15,
                                      child: pw.Image(
                                        chancellorSignatureImage,
                                        fit: pw.BoxFit.contain,
                                      ),
                                    ),
                                  ),
                                  pw.SizedBox(height: 1),
                                ] else ...[
                                  pw.SizedBox(height: 30),
                                ],
                                pw.Center(
                                  child: pw.Container(
                                    width: 200,
                                    height: 0.5,
                                    color: PdfColors.black,
                                  ),
                                ),
                                pw.Center(
                                  child: pw.Text(
                                    approvalData?['chancellor_signatory_name'] ??
                                        '',
                                    style: pw.TextStyle(
                                      font: bold,
                                      fontSize: 8,
                                    ),
                                  ),
                                ),
                                pw.Center(
                                  child: pw.Text(
                                    'Chancellor',
                                    style: pw.TextStyle(
                                      font: regular,
                                      fontSize: 7,
                                    ),
                                  ),
                                ),
                                pw.Center(
                                  child: pw.Text(
                                    'Date: ${approvalData?['chancellor_approval_date'] != null ? _formatDate(DateTime.parse(approvalData!['chancellor_approval_date'])) : '_________________'}',
                                    style: pw.TextStyle(
                                      font: regular,
                                      fontSize: 7,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // ROW 14: Released & Received (WITH COLUMN SEPARATOR)
            pw.TableRow(
              children: [
                pw.Container(
                  padding: pw.EdgeInsets.all(6),
                  child: pw.Table(
                    columnWidths: {
                      0: pw.FlexColumnWidth(1),
                      1: pw.FlexColumnWidth(1),
                    },
                    border: pw.TableBorder(
                      verticalInside: pw.BorderSide(width: 0.5),
                    ),
                    children: [
                      pw.TableRow(
                        children: [
                          // Released by GSO
                          pw.Padding(
                            padding: pw.EdgeInsets.only(right: 12),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  'Released by:',
                                  style: pw.TextStyle(font: bold, fontSize: 9),
                                ),
                                pw.SizedBox(height: 1),
                                pw.Row(
                                  crossAxisAlignment:
                                      pw.CrossAxisAlignment.start,
                                  children: [
                                    _buildCheckbox(
                                      approvalData?['assigned_bike_number'] !=
                                          null,
                                    ),
                                    pw.Container(
                                      width: 200,
                                      child: pw.Text(
                                        '1 bicycle with plate number ${approvalData?['assigned_bike_number'] ?? '______'}, helmet, tumbler, and air pump',
                                        style: pw.TextStyle(
                                          font: regular,
                                          fontSize: 8,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                pw.SizedBox(height: 1),
                                // GSO Signature
                                if (gsoSignatureImage != null) ...[
                                  pw.Center(
                                    child: pw.Container(
                                      width: 40,
                                      height: 15,
                                      child: pw.Image(
                                        gsoSignatureImage,
                                        fit: pw.BoxFit.contain,
                                      ),
                                    ),
                                  ),
                                  pw.SizedBox(height: 1),
                                ] else ...[
                                  pw.SizedBox(height: 1),
                                ],
                                pw.Center(
                                  child: pw.Container(
                                    width: 180,
                                    height: 0.5,
                                    color: PdfColors.black,
                                  ),
                                ),
                                pw.Center(
                                  child: pw.Text(
                                    approvalData?['gso_officer_name'] ?? '',
                                    style: pw.TextStyle(
                                      font: bold,
                                      fontSize: 8,
                                    ),
                                  ),
                                ),
                                pw.Center(
                                  child: pw.Text(
                                    'Head, General Services Office',
                                    style: pw.TextStyle(
                                      font: regular,
                                      fontSize: 7,
                                    ),
                                  ),
                                ),
                                pw.Center(
                                  child: pw.Text(
                                    'Date: ${approvalData?['released_at'] != null ? _formatDate(DateTime.parse(approvalData!['released_at'])) : '_________________'}',
                                    style: pw.TextStyle(
                                      font: regular,
                                      fontSize: 7,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Received by Applicant
                          pw.Padding(
                            padding: pw.EdgeInsets.only(left: 12),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  'Received By:',
                                  style: pw.TextStyle(font: bold, fontSize: 9),
                                ),
                                pw.SizedBox(height: 1),
                                _buildCheckboxRow(
                                  'Complete and in good condition',
                                  applicantReceiptSignatureImage != null,
                                  regular,
                                ),
                                pw.SizedBox(height: 1),
                                // Applicant Receipt Signature - show if signature exists
                                if (applicantReceiptSignatureImage != null) ...[
                                  pw.Center(
                                    child: pw.Container(
                                      width: 30,
                                      height: 15,
                                      child: pw.Image(
                                        applicantReceiptSignatureImage,
                                        fit: pw.BoxFit.contain,
                                      ),
                                    ),
                                  ),
                                  pw.SizedBox(height: 1),
                                ] else ...[
                                  pw.SizedBox(
                                    height: 15,
                                  ), // Empty space for signature
                                ],
                                pw.Center(
                                  child: pw.Container(
                                    width: 180,
                                    height: 0.5,
                                    color: PdfColors.black,
                                  ),
                                ),
                                pw.Center(
                                  child: pw.Text(
                                    applicantReceiptSignatureImage != null
                                        ? (approvalData?['applicant_full_name'] ??
                                              '')
                                        : '',
                                    style: pw.TextStyle(
                                      font: bold,
                                      fontSize: 8,
                                    ),
                                  ),
                                ),
                                pw.Center(
                                  child: pw.Text(
                                    'Applicant',
                                    style: pw.TextStyle(
                                      font: regular,
                                      fontSize: 7,
                                    ),
                                  ),
                                ),
                                pw.Center(
                                  child: pw.Text(
                                    'Date: ${approvalData?['released_at'] != null ? _formatDate(DateTime.parse(approvalData!['released_at'])) : '_________________'}',
                                    style: pw.TextStyle(
                                      font: regular,
                                      fontSize: 7,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    // PAGE 2: Agreement (bordered) - BOLD for ALL CAPS
    // PAGE 2: Agreement (bordered) - BOLD for ALL CAPS
    pdf.addPage(
      pw.Page(
        pageFormat: legalPage,
        margin: pw.EdgeInsets.all(30),
        build: (context) => pw.Table(
          border: pw.TableBorder.all(width: 0.5),
          children: [
            pw.TableRow(
              children: [
                pw.Container(
                  padding: pw.EdgeInsets.all(10),
                  child: _buildAgreementContent(
                    regular,
                    bold,
                    approvalData,
                    gsoSignatureImage,
                    signatureImage,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    // PAGE 3: Acknowledgement (bordered) - BOLD for ALL CAPS
    pdf.addPage(
      pw.Page(
        pageFormat: legalPage,
        margin: pw.EdgeInsets.all(30),
        build: (context) => pw.Table(
          border: pw.TableBorder.all(width: 0.5),
          children: [
            pw.TableRow(
              children: [
                pw.Container(
                  padding: pw.EdgeInsets.all(10),
                  child: _buildAcknowledgement(regular, bold),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    // Save PDF
    final output = await getTemporaryDirectory();
    final fileName = '${formData['first_name']}_${formData['last_name']}'
        .replaceAll(' ', '_');
    final file = File('${output.path}/${fileName}_applicationform.pdf');
    await file.writeAsBytes(await pdf.save());

    return file;
  }

  static pw.Widget _buildAnswerOverLabel(
    String answer,
    String label,
    pw.Font regular,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Text(answer, style: pw.TextStyle(font: regular, fontSize: 10)),
        pw.Container(
          height: 0.5,
          width: double.infinity,
          color: PdfColors.black,
        ),
        pw.Text(label, style: pw.TextStyle(font: regular, fontSize: 7)),
      ],
    );
  }

  static pw.Widget _buildLabelValue(
    String label,
    String value,
    pw.Font regular,
    pw.Font bold,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(label, style: pw.TextStyle(font: bold, fontSize: 9)),
        pw.SizedBox(height: 2),
        pw.Text(value, style: pw.TextStyle(font: regular, fontSize: 10)),
      ],
    );
  }

  static pw.Widget _buildCheckbox(bool checked) {
    return pw.Container(
      width: 10,
      height: 10,
      margin: pw.EdgeInsets.only(right: 4),
      decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.5)),
      child: checked
          ? pw.Center(child: pw.Text('X', style: pw.TextStyle(fontSize: 8)))
          : null,
    );
  }

  static pw.Widget _buildCheckboxRow(
    String label,
    bool checked,
    pw.Font regular,
  ) {
    return pw.Padding(
      padding: pw.EdgeInsets.only(bottom: 2),
      child: pw.Row(
        children: [
          _buildCheckbox(checked),
          pw.Text(label, style: pw.TextStyle(font: regular, fontSize: 9)),
        ],
      ),
    );
  }

  // Replace the _buildAgreementContent method with this complete version:

  static pw.Widget _buildAgreementContent(
    pw.Font regular,
    pw.Font bold,
    Map<String, dynamic>? approvalData,
    pw.MemoryImage? gsoSignatureImage,
    pw.MemoryImage? applicantSignatureImage,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Center(
          child: pw.Text(
            'AGREEMENT FOR THE USE OF UNIVERSITY BICYCLE',
            style: pw.TextStyle(font: bold, fontSize: 12),
          ),
        ),
        pw.SizedBox(height: 10),
        pw.Text(
          'KNOW ALL MEN BY THESE PRESENTS:',
          style: pw.TextStyle(font: bold, fontSize: 10),
        ),
        pw.SizedBox(height: 6),
        pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: 'This Agreement is made and entered into in the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: approvalData?['agreement_month'] ?? '_______________',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' this ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: approvalData?['agreement_day'] ?? '____',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' day of ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: approvalData?['agreement_year'] ?? '___________________',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' by and between:',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
            ],
          ),
          textAlign: pw.TextAlign.justify,
        ),
        pw.SizedBox(height: 4),
        pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: 'BATANGAS STATE UNIVERSITY',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' – ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: approvalData?['campus_name'] ?? '_________________',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ', a constituent campus of Batangas State University, The National Engineering University, by virtue of Republic Act No. 11694, with principal office address at ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    approvalData?['campus_address'] ??
                    '________________________________',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ', herein represented by its Head of General Services Office, ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    approvalData?['gso_head_name'] ??
                    '____________________________',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ', hereinafter referred to as the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: '"UNIVERSITY";',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
            ],
          ),
          textAlign: pw.TextAlign.justify,
        ),
        pw.SizedBox(height: 6),
        pw.Center(
          child: pw.Text(
            '-and-',
            style: pw.TextStyle(font: regular, fontSize: 10),
          ),
        ),
        pw.SizedBox(height: 6),
        pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text:
                    approvalData?['applicant_name'] ??
                    '___________________________',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ', of legal age, student of Batangas State University, and a resident of ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    approvalData?['applicant_address'] ??
                    '_________________________________',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ', hereinafter referred to as the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: '"BORROWER".',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
            ],
          ),
          textAlign: pw.TextAlign.justify,
        ),
        pw.SizedBox(height: 8),
        // Section 1
        pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: '1. Purpose of Agreement.',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' The purpose of this Agreement is to grant the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' temporary, free use of a bicycle owned by the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'UNIVERSITY',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ', to facilitate transportation for university-related activities, including commuting on campus and nearby areas. The use of the bicycle shall be considered as a form of loan, specifically commodatum. It is understood that the bicycle and its accessories remain the property of the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'UNIVERSITY',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ', and that there is no intention, in any manner, to transmit ownership to the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: '.',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
            ],
          ),
          textAlign: pw.TextAlign.justify,
        ),
        pw.SizedBox(height: 6),
        // Section 2
        pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: '2. Description of the Bicycle and Accessories.',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ' The items provided under this Agreement include the following: (1) bicycle with plate number ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: approvalData?['bike_plate_number'] ?? '__________',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: '; (2) helmet; (3) tumbler; and (4) air pump. The ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' received the items on ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: approvalData?['items_received_date'] != null
                    ? _formatDate(
                        DateTime.parse(approvalData!['items_received_date']),
                      )
                    : '________________',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ', all in good condition.',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
            ],
          ),
          textAlign: pw.TextAlign.justify,
        ),
        pw.SizedBox(height: 6),
        // Section 3
        pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: '3. Borrowing Period.',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' The ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' may use the bicycle from ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: approvalData?['borrowing_start_date'] != null
                    ? _formatDate(
                        DateTime.parse(approvalData!['borrowing_start_date']),
                      )
                    : '_______________',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' until ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: approvalData?['borrowing_end_date'] != null
                    ? _formatDate(
                        DateTime.parse(approvalData!['borrowing_end_date']),
                      )
                    : '_______________',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' or until the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'UNIVERSITY',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ' directs its return, whichever comes first. The renewal of the borrowing period may be granted upon the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: '\'s application, subject to the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'UNIVERSITY',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: '\'s approval, priority rules, and bicycle availability.',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
            ],
          ),
          textAlign: pw.TextAlign.justify,
        ),
        pw.SizedBox(height: 6),
        // Section 4
        pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: '4. Duties and Responsibilities of the BORROWER.',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' The ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ' shall be bound to observe the diligence of a good father of the family in the care and preservation of the bicycle. The ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ' shall be obliged to shoulder the ordinary expenses which include routine maintenance (e.g., lubricating the chain, adjusting brakes, inflating tires), minor repairs (e.g., fixing flat tires, tightening screws or bolts), cleaning the bicycle, and other expenses of similar nature. In the event of loss or damage, the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' shall promptly notify the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'UNIVERSITY',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    '\'s Office of the Vice Chancellor for Academic Affairs and the Campus Sustainable Development Office to assess the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    '\'s liability, if any. Provided, That, in case of deterioration due to normal use and without fault, the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ' shall not be liable. Failure to exercise the required care and preservation of the bicycle and its accessories, or to notify the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'UNIVERSITY',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ' in the event of loss or damage, shall constitute grounds for the termination of this Agreement and the immediate return of the bicycle and its accessories, without prejudice to any additional disciplinary action that the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'UNIVERSITY',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' may impose.',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
            ],
          ),
          textAlign: pw.TextAlign.justify,
        ),
        pw.SizedBox(height: 6),
        // Section 5
        pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: '5. Consequences and Incidents.',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' The rights obtained by the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ' from the grant of the free use of the bicycle is intransmissible, and the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ' has no right to delegate the right of use to third persons, including the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: '\'s member of the household. If the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ' delegates his/her right to use the bicycle to another, such unauthorized delegation shall have the following consequences: (1) in the event that the bicycle is lost, the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ' is liable for the loss even if it should be through a fortuitous event; (2) if the "extraordinary expenses" for the preservation of the bicycle arise from the fault of the person to whom the use was delegated, the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'UNIVERSITY',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' shall not be liable for said expenses.',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
            ],
          ),
          textAlign: pw.TextAlign.justify,
        ),
        pw.SizedBox(height: 6),
        // Section 6
        pw.Text(
          '6. Duties and Responsibilities of the UNIVERSITY.',
          style: pw.TextStyle(font: bold, fontSize: 9),
        ),
        pw.SizedBox(height: 4),
        pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: 'a. ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    'The Office of the Vice Chancellor for Academic Affairs and Campus Sustainable Development Office shall maintain the records of the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ', including borrowing periods, and condition of the bicycle upon issuance and return. It shall report any violations or issues related to misuse, damage, or negligence to the appropriate office for further action. In coordination with the General Services Office (',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'GSO',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ') concerned, processing of requests for renewals of borrowing agreements, and handle the termination thereof if necessary.',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
            ],
          ),
          textAlign: pw.TextAlign.justify,
        ),
        pw.SizedBox(height: 4),
        pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: 'b. ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'The ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'GSO',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ' shall facilitate the physical issuance of the bicycle and its accessories to the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ' and ensure their proper return at the end of the borrowing period. It shall also process the requests for renewals of borrowing periods and handle the termination of the Agreement.',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
            ],
          ),
          textAlign: pw.TextAlign.justify,
        ),
        pw.SizedBox(height: 4),
        pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: 'c. ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    'The Property and Supply Office shall report matters that need the action of the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'GSO',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' or Project and Facilities Management Office (',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'PFMO',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ') such as routine maintenance of the bicycles, addressing issues such as tire inflation, brake adjustments, and minor repairs.',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
            ],
          ),
          textAlign: pw.TextAlign.justify,
        ),
        pw.SizedBox(height: 4),
        pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: 'd. ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'The ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'GSO',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' and ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'PFMO',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ' shall be responsible for ensuring that bicycle lanes, parking stations, and other infrastructure related to bicycle use are properly maintained, marked, and safe for the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    '. They shall provide logistical assistance in retrieving bicycles that are left unattended, abandoned, or reported missing within University premises.',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
            ],
          ),
          textAlign: pw.TextAlign.justify,
        ),
        pw.SizedBox(height: 4),
        pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: 'e. ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    'The Medical Services Office shall be responsible for offering re-assessments upon request or as needed by the ',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
              pw.TextSpan(
                text: 'BORROWER',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: '.',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
            ],
          ),
          textAlign: pw.TextAlign.justify,
        ),
        pw.SizedBox(height: 6),
        // Section 7
        pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: '7. Applicable Laws.',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ' Any and all matters not expressly stipulated in this agreement shall be governed by the provisions on commodatum under the Civil Code of the Philippines, as well as other applicable laws, rules, and regulations concerning the use of government property.',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
            ],
          ),
          textAlign: pw.TextAlign.justify,
        ),
        pw.SizedBox(height: 12),
        // Signatures section
        // Signatures section
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Column(
              children: [
                pw.Text(
                  'For the UNIVERSITY:',
                  style: pw.TextStyle(font: bold, fontSize: 9),
                ),
                // GSO Signature - reuse gsoSignatureImage from Page 1
                if (gsoSignatureImage != null) ...[
                  pw.Container(
                    width: 150,
                    height: 30,
                    child: pw.Image(gsoSignatureImage, fit: pw.BoxFit.contain),
                  ),
                ] else ...[
                  pw.SizedBox(height: 30),
                ],
                pw.Container(width: 200, height: 0.5, color: PdfColors.black),
                pw.Text(
                  approvalData?['gso_head_name'] ?? '',
                  style: pw.TextStyle(font: bold, fontSize: 8),
                ),
                pw.Text(
                  'Head of General Services Office',
                  style: pw.TextStyle(font: regular, fontSize: 8),
                ),
                pw.Text(
                  'Valid ID:',
                  style: pw.TextStyle(font: regular, fontSize: 8),
                ),
              ],
            ),
            pw.Column(
              children: [
                pw.SizedBox(height: 9),
                // Applicant Signature - use the parameter passed to this method
                if (applicantSignatureImage != null &&
                    approvalData?['released_at'] != null) ...[
                  pw.Container(
                    width: 150,
                    height: 30,
                    child: pw.Image(
                      applicantSignatureImage,
                      fit: pw.BoxFit.contain,
                    ),
                  ),
                ] else ...[
                  pw.SizedBox(height: 30),
                ],
                pw.Container(width: 200, height: 0.5, color: PdfColors.black),
                pw.Text(
                  approvalData?['applicant_name'] ?? '',
                  style: pw.TextStyle(font: bold, fontSize: 8),
                ),
                pw.Text(
                  'Borrower',
                  style: pw.TextStyle(font: regular, fontSize: 8),
                ),
                pw.Text(
                  'Valid ID:',
                  style: pw.TextStyle(font: regular, fontSize: 8),
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 12),
        pw.Center(
          child: pw.Text(
            'SIGNED IN THE PRESENCE OF:',
            style: pw.TextStyle(font: bold, fontSize: 9),
          ),
        ),
        pw.SizedBox(height: 20),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Container(width: 200, height: 0.5, color: PdfColors.black),
            pw.Container(width: 200, height: 0.5, color: PdfColors.black),
          ],
        ),
      ],
    );
  }

  static pw.Widget _buildAcknowledgement(pw.Font regular, pw.Font bold) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Center(
          child: pw.Text(
            'ACKNOWLEDGEMENT',
            style: pw.TextStyle(font: bold, fontSize: 12),
          ),
        ),
        pw.SizedBox(height: 10),
        pw.Text(
          'REPUBLIC OF THE PHILIPPINES)',
          style: pw.TextStyle(font: bold, fontSize: 10),
        ),
        pw.Text(
          '________________________________) S.S.',
          style: pw.TextStyle(font: regular, fontSize: 10),
        ),
        pw.SizedBox(height: 8),
        pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: 'BEFORE ME',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text:
                    ', a Notary Public for and in the above jurisdiction, the above-named persons personally appeared this __________ day of _______________ at _________________, Philippines. Known to me to be the same persons who executed this Agreement and they acknowledged to me that the same is their free and voluntary acts and of the entities they represent.',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
            ],
          ),
          textAlign: pw.TextAlign.justify,
        ),
        pw.SizedBox(height: 6),
        pw.RichText(
          text: pw.TextSpan(
            children: [
              pw.TextSpan(
                text: 'WITNESS MY HAND AND SEAL',
                style: pw.TextStyle(font: bold, fontSize: 9),
              ),
              pw.TextSpan(
                text: ' on the date and at the place first above written.',
                style: pw.TextStyle(font: regular, fontSize: 9),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 6),
        pw.Text(
          'Doc. No. ____; Page No. ____; Book No. ____; Series of 20___.',
          style: pw.TextStyle(font: regular, fontSize: 9),
        ),
      ],
    );
  }

  static String _formatDate(dynamic date) {
    if (date == null) return '';
    if (date is String) {
      try {
        final dt = DateTime.parse(date);
        return '${dt.month}/${dt.day}/${dt.year}';
      } catch (e) {
        return date;
      }
    }
    if (date is DateTime) {
      return '${date.month}/${date.day}/${date.year}';
    }
    return date.toString();
  }

  static bool _isDistanceLessThan1(dynamic distance) {
    if (distance == null) return false;
    double dist;
    if (distance is String) {
      dist = double.tryParse(distance) ?? 0;
    } else if (distance is num) {
      dist = distance.toDouble();
    } else {
      return false;
    }
    return dist < 1.0;
  }

  static bool _isDistanceBetween1And5(dynamic distance) {
    if (distance == null) return false;
    double dist;
    if (distance is String) {
      dist = double.tryParse(distance) ?? 0;
    } else if (distance is num) {
      dist = distance.toDouble();
    } else {
      return false;
    }
    return dist >= 1.0 && dist < 5.0;
  }

  static bool _isDistance5OrAbove(dynamic distance) {
    if (distance == null) return false;
    double dist;
    if (distance is String) {
      dist = double.tryParse(distance) ?? 0;
    } else if (distance is num) {
      dist = distance.toDouble();
    } else {
      return false;
    }
    return dist >= 5.0;
  }

  static String _getScoreDisplay(Map<String, dynamic>? approvalData) {
    if (approvalData == null || approvalData['weighted_score'] == null) {
      return '____________________';
    }

    final score = approvalData['weighted_score'];
    if (score is num) {
      return score.toStringAsFixed(2);
    }
    return score.toString();
  }
}
