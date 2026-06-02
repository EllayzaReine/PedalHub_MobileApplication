import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import './renewal_pdf_generator.dart';

class RenewalSubmissionService {
  static Future<int> submit(Map<String, dynamic> data) async {
    debugPrint('📄 Starting renewal submission...');

    final String? userId = SupabaseConfig.client.auth.currentUser?.id;
    final int? originalApplicationId = data['original_application_id'] as int?;

    if (userId == null || originalApplicationId == null) {
      throw Exception(
        'Missing required renewal data: user_id or original_application_id',
      );
    }

    // ── 1. Fetch original borrowing application ───────────────────────────
    final originalApplication = await SupabaseConfig.client
        .from('borrowing_applications')
        .select()
        .eq('id', originalApplicationId)
        .single();

    debugPrint('✅ Original borrowing application loaded');

    // ── 2. Merge — renewal data wins over original ────────────────────────
    final mergedData = <String, dynamic>{...originalApplication, ...data};

    // ── 3. Generate renewal request PDF ───────────────────────────────────
    final renewalFile = await RenewalPDFGenerator.generateApplicationPDF(
      controlNumber: DateTime.now().millisecondsSinceEpoch.toString(),
      formData: mergedData,
    );
    debugPrint('✅ Renewal request PDF generated');

    // ── 4. Validate signed endorsement ────────────────────────────────────
    final signedPath = data['signed_endorsement_path'] as String?;
    if (signedPath == null || !File(signedPath).existsSync()) {
      throw Exception(
        'Signed endorsement file is missing. '
        'Please upload the signed letter before submitting.',
      );
    }
    final signedEndorsementFile = File(signedPath);
    debugPrint('✅ Signed endorsement file found: $signedPath');

    // ── 5. Upload files to Supabase Storage ───────────────────────────────
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final basePath = 'renewal_applications/$userId/$timestamp';

    final renewalUrl = await _uploadFile(
      file: renewalFile,
      storagePath: '$basePath/renewal_request.pdf',
      contentType: 'application/pdf',
    );

    final ext = signedPath.split('.').last.toLowerCase();
    final signedContentType = ext == 'pdf'
        ? 'application/pdf'
        : ext == 'png'
        ? 'image/png'
        : 'image/jpeg';

    final signedEndorsementUrl = await _uploadFile(
      file: signedEndorsementFile,
      storagePath: '$basePath/signed_endorsement.$ext',
      contentType: signedContentType,
    );

    debugPrint('✅ Files uploaded to storage');

    // ── 6. Build resolved field values ────────────────────────────────────
    // id_number: prefer employee_no for personnel, sr_code for students
    final idNumber = mergedData['employee_no']?.toString().isNotEmpty == true
        ? mergedData['employee_no'].toString()
        : mergedData['sr_code']?.toString() ?? '';

    // program/office
    final programOrOffice =
        (mergedData['office']?.toString().isNotEmpty == true
                ? mergedData['office']
                : mergedData['college_program'])
            ?.toString() ??
        '';

    // date_of_birth — handle both ISO string and date string
    DateTime? dob;
    final dobRaw = mergedData['date_of_birth'];
    if (dobRaw != null) {
      dob = DateTime.tryParse(dobRaw.toString());
    }

    // monthly_family_income
    double? income;
    final incomeRaw = mergedData['monthly_family_income'];
    if (incomeRaw != null) {
      income = double.tryParse(incomeRaw.toString());
    }

    // distance_from_campus
    double? distance;
    final distanceRaw = mergedData['distance_from_campus'];
    if (distanceRaw != null) {
      distance = double.tryParse(distanceRaw.toString());
    }

    // gwa
    double? gwa;
    final gwaRaw = mergedData['gwa_last_semester'];
    if (gwaRaw != null) {
      gwa = double.tryParse(gwaRaw.toString());
    }

    // ── 7. Insert renewal_applications row ────────────────────────────────
    final inserted = await SupabaseConfig.client
        .from('renewal_applications')
        .insert({
          // ── Keys ──────────────────────────────────────────────────────
          'user_id': userId,
          'original_application_id': originalApplicationId,
          'session_id': data['session_id'],

          // ── Name ──────────────────────────────────────────────────────
          'full_name': mergedData['full_name'],
          'first_name': mergedData['first_name'],
          'last_name': mergedData['last_name'],
          'middle_name': mergedData['middle_name'],

          // ── Identity ──────────────────────────────────────────────────
          'id_number': idNumber,
          'phone_number': mergedData['phone_number'],
          'email_address': mergedData['email_address'],
          'gender': mergedData['gender'],
          'date_of_birth': dob?.toIso8601String().split('T').first,
          'campus': mergedData['campus'],
          'is_personnel': data['is_personnel'] ?? false,

          // ── Program / office ───────────────────────────────────────────
          'program_or_office': programOrOffice,

          // ── Academic (students) ────────────────────────────────────────
          'gwa_last_semester': gwa,
          'extracurricular': mergedData['extracurricular'],

          // ── Address ───────────────────────────────────────────────────
          'home_address_house_no': mergedData['home_address_house_no'],
          'home_address_street': mergedData['home_address_street'],
          'home_address_barangay': mergedData['home_address_barangay'],
          'home_address_city': mergedData['home_address_city'],
          'home_address_province': mergedData['home_address_province'],
          'distance_from_campus': distance,
          'monthly_family_income': income,

          // ── Bike / renewal ─────────────────────────────────────────────
          'bike_number': data['bike_number'],
          'reason_for_renewal': data['reason_for_renewal'],

          // ── Signature & files ──────────────────────────────────────────
          'e_signature_url': data['e_signature_url'],
          'renewal_pdf_url': renewalUrl,
          'signed_endorsement_url': signedEndorsementUrl,
          'endorsement_pdf_url': signedEndorsementUrl,

          'status': 'renewal_pending',
        })
        .select('id')
        .single();

    debugPrint('✅ Renewal application inserted into DB');

    // Update borrowing_applications status to reflect active renewal
    await SupabaseConfig.client
        .from('borrowing_applications')
        .update({'status': 'applied_renewal'})
        .eq('id', originalApplicationId);

    debugPrint('✅ Borrowing application status updated to applied_renewal');

    return inserted['id'] as int;
  }

  // ── Upload helper ─────────────────────────────────────────────────────────

  static Future<String> _uploadFile({
    required File file,
    required String storagePath,
    required String contentType,
  }) async {
    final bytes = await file.readAsBytes();

    await SupabaseConfig.client.storage
        .from('documents')
        .uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: false),
        );

    return SupabaseConfig.client.storage
        .from('documents')
        .getPublicUrl(storagePath);
  }
}
