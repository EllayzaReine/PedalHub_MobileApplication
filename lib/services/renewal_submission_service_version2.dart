import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import './renewal_pdf_generator_version2.dart';

class RenewalSubmissionServiceVersion2 {
  static Future<int> submit(Map<String, dynamic> data) async {
    debugPrint('📄 Starting renewal submission...');

    final String? userId = SupabaseConfig.client.auth.currentUser?.id;
    final int? originalApplicationId = data['original_application_id'] as int?;

    if (userId == null || originalApplicationId == null) {
      throw Exception(
        'Missing required renewal data: user_id or original_application_id',
      );
    }

    final originalApplication = await SupabaseConfig.client
        .from('borrowing_applications_version2')
        .select()
        .eq('id', originalApplicationId)
        .single();

    debugPrint('✅ Original borrowing application loaded');

    final currentRenewalCount =
        (originalApplication['renewal_count'] as int?) ?? 0;
    // ── 2. Merge — renewal data wins over original ────────────────────────
    final mergedData = <String, dynamic>{...originalApplication, ...data};

    // ── 3. Generate renewal request PDF ───────────────────────────────────
    final renewalFile =
        await RenewalPdfGeneratorVersion2.generateApplicationPDF(
          controlNumber: DateTime.now().millisecondsSinceEpoch.toString(),
          formData: mergedData,
        );
    debugPrint('✅ Renewal request PDF generated');

    // ── 5. Upload files to Supabase Storage ───────────────────────────────
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final basePath = 'renewal_applications/$userId/$timestamp';

    final renewalUrl = await _uploadFile(
      file: renewalFile,
      storagePath: '$basePath/renewal_request.pdf',
      contentType: 'application/pdf',
    );

    // Note: URL not stored — no column exists in borrowing_applications_version2

    debugPrint('✅ Files uploaded to storage');

    await SupabaseConfig.client
        .from('borrowing_applications_version2')
        .update({
          'last_name': data['last_name'],
          'first_name': data['first_name'],
          'middle_name': data['middle_name'],
          'sex': data['sex'],
          'date_of_birth': data['date_of_birth'],
          'phone_number': data['phone'],
          'house_no': data['house_no'],
          'street_name': data['street_name'],
          'barangay': data['barangay'],
          'municipality': data['municipality'],
          'province': data['province'],
          'family_income': data['family_income'],
          'status': 'renewal_applied',
          'renewal_pdf_url': renewalUrl,
          'e_signature_url': data['e_signature_url'],
          'renewal_applied_at': DateTime.now().toUtc().toIso8601String(),
          'renewal_count': currentRenewalCount + 1,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('id', originalApplicationId);
    debugPrint('✅ borrowing_applications_version2 updated with renewal data');
    return originalApplicationId;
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
