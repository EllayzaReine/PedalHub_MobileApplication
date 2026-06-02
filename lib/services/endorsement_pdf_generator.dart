// lib/services/endorsement_pdf_generator.dart
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class EndorsementPdfGenerator {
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
      final bytes = await rootBundle.load('assets/images/batstateu_logo.png');
      logo = pw.MemoryImage(bytes.buffer.asUint8List());
    } catch (_) {}

    final fullName = (data['full_name'] as String? ?? '').toUpperCase();
    final programOrOffice = data['program_or_office'] as String? ?? '';
    final isPersonnel = data['is_personnel'] as bool? ?? false;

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

    final endorserTitle = isPersonnel
        ? 'a Permanent Employee'
        : 'the Dean of the College';
    final endorserNote = isPersonnel
        ? 'This letter must be signed by a permanent employee of '
              'Batangas State University who endorses the above-named '
              'personnel\'s application.'
        : 'This letter must be signed by the Dean of the college/department '
              'of the above-named student.';

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(72, 40, 72, 40),
        build: (pw.Context ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            // ── University Header ────────────────────────────────────────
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
                      'Tel. No.: (+63 43) 779-8400',
                      style: pw.TextStyle(font: regular, fontSize: 7.5),
                    ),
                    pw.Text(
                      'Website: http://www.batstate-u.edu.ph',
                      style: pw.TextStyle(font: regular, fontSize: 7),
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 6),
            pw.Divider(thickness: 0.8),
            pw.SizedBox(height: 28),

            // ── Title ───────────────────────────────────────────────────
            pw.Center(
              child: pw.Text(
                'ENDORSEMENT',
                style: pw.TextStyle(
                  font: bold,
                  fontSize: 14,
                  decoration: pw.TextDecoration.underline,
                ),
              ),
            ),
            pw.SizedBox(height: 28),

            // ── Date ────────────────────────────────────────────────────
            pw.Text(
              '$issuedDay $issuedMonth $issuedYear',
              style: pw.TextStyle(font: regular, fontSize: 11),
            ),
            pw.SizedBox(height: 20),

            // ── Salutation ──────────────────────────────────────────────
            pw.Text(
              'To Whom It May Concern:',
              style: pw.TextStyle(font: bold, fontSize: 11),
            ),
            pw.SizedBox(height: 16),

            // ── Body ────────────────────────────────────────────────────
            pw.Text(
              'This is to endorse $fullName, '
              '${isPersonnel ? 'an employee' : 'a student'} of '
              '$programOrOffice, Batangas State University — '
              'The National Engineering University, in connection with '
              'his/her application for the renewal of university bicycle use '
              'for another ${isPersonnel ? 'six (6) months' : 'semester'}.',
              style: pw.TextStyle(font: regular, fontSize: 11),
              textAlign: pw.TextAlign.justify,
            ),
            pw.SizedBox(height: 14),
            pw.Text(
              'The above-named ${isPersonnel ? 'personnel' : 'student'} has '
              'met the necessary requirements for the renewal of this '
              'privilege and is hereby endorsed for the consideration of the '
              'concerned offices.',
              style: pw.TextStyle(font: regular, fontSize: 11),
              textAlign: pw.TextAlign.justify,
            ),
            pw.SizedBox(height: 14),
            pw.Text(
              'Your favorable action on this endorsement is highly appreciated.',
              style: pw.TextStyle(font: regular, fontSize: 11),
              textAlign: pw.TextAlign.justify,
            ),
            pw.SizedBox(height: 28),

            // ── Signature placeholder note ───────────────────────────────
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(width: 0.5, color: PdfColors.grey600),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'FOR SIGNATURE OF $endorserTitle:',
                    style: pw.TextStyle(
                      font: bold,
                      fontSize: 10,
                      color: PdfColors.grey700,
                    ),
                  ),
                  pw.SizedBox(height: 6),
                  pw.Text(
                    endorserNote,
                    style: pw.TextStyle(
                      font: italic,
                      fontSize: 9,
                      color: PdfColors.grey700,
                    ),
                  ),
                  pw.SizedBox(height: 32),
                  pw.Row(
                    children: [
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Container(
                              height: 1,
                              color: PdfColors.black,
                              width: double.infinity,
                            ),
                            pw.SizedBox(height: 4),
                            pw.Text(
                              'Signature over Printed Name',
                              style: pw.TextStyle(font: regular, fontSize: 9),
                            ),
                          ],
                        ),
                      ),
                      pw.SizedBox(width: 32),
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Container(
                              height: 1,
                              color: PdfColors.black,
                              width: double.infinity,
                            ),
                            pw.SizedBox(height: 4),
                            pw.Text(
                              'Position / Designation',
                              style: pw.TextStyle(font: regular, fontSize: 9),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 16),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Container(
                        height: 1,
                        color: PdfColors.black,
                        width: double.infinity,
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        'Date',
                        style: pw.TextStyle(font: regular, fontSize: 9),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            pw.Spacer(),

            // ── Footer ──────────────────────────────────────────────────
            pw.Divider(color: PdfColors.red700, thickness: 2),
            pw.SizedBox(height: 4),
            pw.Center(
              child: pw.Text(
                'Leading Innovations, Transforming Lives, Building the Nation',
                style: pw.TextStyle(
                  font: italic,
                  fontSize: 9,
                  color: PdfColors.red700,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/endorsement_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
    await file.writeAsBytes(await pdf.save());
    return file;
  }
}
