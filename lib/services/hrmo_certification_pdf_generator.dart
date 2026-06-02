import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'dart:convert';
import 'package:http/http.dart' as http;

class HrmoCertificationPdfGenerator {
  static Future<File> generate(Map<String, dynamic> data) async {
    final pdf = pw.Document();

    pw.Font? regular, bold, italic;
    try {
      regular = pw.Font.ttf(
        await rootBundle.load('assets/fonts/times_new_roman.ttf'),
      );
      bold = pw.Font.ttf(
        await rootBundle.load('assets/fonts/times_new_roman_bold.ttf'),
      );
      italic = pw.Font.ttf(
        await rootBundle.load('assets/fonts/times_new_roman_italic.ttf'),
      );
    } catch (_) {
      regular = pw.Font.helvetica();
      bold = pw.Font.helveticaBold();
      italic = pw.Font.helveticaOblique();
    }

    pw.ImageProvider? logo;
    try {
      final data0 = await rootBundle.load('assets/images/batstateu_logo.png');
      logo = pw.MemoryImage(data0.buffer.asUint8List());
    } catch (_) {}

    // Pre-load HRMO signature before building PDF
    pw.MemoryImage? hrmoSignatureImage;
    final sigUrl = data['hrmo_signature_url'] as String? ?? '';
    if (sigUrl.isNotEmpty) {
      hrmoSignatureImage = await _loadSignatureImage(sigUrl);
    }

    final fullName = (data['full_name'] as String? ?? '').toUpperCase();

    final position = data['position_title'] as String? ?? '[Position Title]';
    final office =
        data['program_or_office'] as String? ?? '[Office/College/Department]';
    final now = DateTime.now();
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final issuedDay = now.day.toString();
    final issuedMonth = months[now.month - 1];
    final issuedYear = now.year.toString();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(72, 40, 72, 40),
        build: (pw.Context ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            // ── University Header ──────────────────────────────────
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                if (logo != null) ...[
                  pw.Image(logo, width: 64, height: 64),
                  pw.SizedBox(width: 14),
                ],
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text(
                      'Republic of the Philippines',
                      style: pw.TextStyle(font: regular, fontSize: 9),
                    ),
                    pw.Text(
                      'BATANGAS STATE UNIVERSITY',
                      style: pw.TextStyle(font: bold, fontSize: 13),
                    ),
                    pw.Text(
                      'The National Engineering University',
                      style: pw.TextStyle(font: italic, fontSize: 9),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'Rizal Avenue Ext., Batangas City, Batangas, Philippines 4200',
                      style: pw.TextStyle(font: regular, fontSize: 7.5),
                    ),
                    pw.Text(
                      'Tel. No.: (+63 43) 779-8400; (+63 908) 766 | 0947787',
                      style: pw.TextStyle(font: regular, fontSize: 7.5),
                    ),
                    pw.Text(
                      'E-mail Address: hrmo.central@g.batstate-u.edu.ph  |  Website Address: http://www.batstate-u.edu.ph',
                      style: pw.TextStyle(font: regular, fontSize: 7),
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 6),
            pw.Divider(thickness: 0.8),
            pw.SizedBox(height: 4),
            pw.Align(
              alignment: pw.Alignment.centerLeft,
              child: pw.Text(
                'Human Resource Management Office',
                style: pw.TextStyle(font: bold, fontSize: 10),
              ),
            ),
            pw.SizedBox(height: 36),

            // ── Title ──────────────────────────────────────────────
            pw.Text(
              'CERTIFICATION',
              style: pw.TextStyle(
                font: bold,
                fontSize: 13,
                decoration: pw.TextDecoration.underline,
              ),
            ),
            pw.SizedBox(height: 32),

            // ── Body ───────────────────────────────────────────────
            pw.Text(
              'This is to certify that $fullName, holding the position of $position '
              'under the $office, has no disciplinary sanctions with final judgment '
              'on record relating to misuse of government properties, based on '
              'verification from the official records of the Human Resource '
              'Management Office (HRMO).',
              style: pw.TextStyle(font: regular, fontSize: 11),
              textAlign: pw.TextAlign.justify,
            ),
            pw.SizedBox(height: 18),
            pw.Text(
              'This certification is issued upon the request of the above-named '
              'personnel for his/her application for the use of university bicycle.',
              style: pw.TextStyle(font: regular, fontSize: 11),
              textAlign: pw.TextAlign.justify,
            ),
            pw.SizedBox(height: 18),
            pw.Text(
              'Issued this $issuedDay day of $issuedMonth, $issuedYear at '
              'Batangas State University, Batangas City, Philippines.',
              style: pw.TextStyle(font: regular, fontSize: 11),
              textAlign: pw.TextAlign.justify,
            ),
            pw.SizedBox(height: 64),

            // ── Signature block ────────────────────────────────────
            pw.Align(
              alignment: pw.Alignment.center,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  // Load and show HRMO signature image if available
                  if (hrmoSignatureImage != null)
                    pw.Container(
                      width: 120,
                      height: 40,
                      child: pw.Image(
                        hrmoSignatureImage,
                        fit: pw.BoxFit.contain,
                      ),
                    )
                  else
                    pw.Container(height: 40, width: 200),
                  pw.Container(
                    width: 200,
                    decoration: const pw.BoxDecoration(
                      border: pw.Border(top: pw.BorderSide(width: 0.8)),
                    ),
                    padding: const pw.EdgeInsets.only(top: 4),
                    child: pw.Center(
                      child: pw.Column(
                        children: [
                          pw.Text(
                            data['hrmo_signatory_name'] as String? ?? 'HRMO',
                            style: pw.TextStyle(font: bold, fontSize: 11),
                          ),
                          pw.Text(
                            'Asst. Director/Head, HRMO',
                            style: pw.TextStyle(font: regular, fontSize: 9),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            pw.Spacer(),

            // ── Footer ─────────────────────────────────────────────
            pw.Divider(color: PdfColors.red700, thickness: 2),
            pw.SizedBox(height: 4),
            pw.Text(
              'Leading Innovations, Transforming Lives, Building the Nation',
              style: pw.TextStyle(
                font: italic,
                fontSize: 9,
                color: PdfColors.red700,
              ),
              textAlign: pw.TextAlign.center,
            ),
          ],
        ),
      ),
    );

    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/hrmo_cert_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
    await file.writeAsBytes(await pdf.save());
    return file;
  }

  static Future<pw.MemoryImage?> _loadSignatureImage(String url) async {
    try {
      if (url.startsWith('http://') || url.startsWith('https://')) {
        final response = await http.get(Uri.parse(url));
        if (response.statusCode == 200)
          return pw.MemoryImage(response.bodyBytes);
      } else {
        // base64
        final clean = url.contains(',') ? url.split(',').last : url;
        return pw.MemoryImage(base64Decode(clean));
      }
    } catch (e) {
      print('⚠️ HRMO signature load failed: $e');
    }
    return null;
  }
}
