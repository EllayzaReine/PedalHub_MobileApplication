// lib/dev/services/csv_export_service.dart

import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/test_location_record.dart';

class CsvExportService {
  static Future<void> exportAndShare(
    List<TestLocationRecord> records,
    String environment,
  ) async {
    final buffer = StringBuffer();

    // Header
    buffer.writeln(
      'trial,bike_id,environment,latitude,longitude,'
      'reference_lat,reference_lon,error_distance_m,'
      'delay_seconds,success,created_at',
    );

    // Rows
    for (var i = 0; i < records.length; i++) {
      final r = records[i];
      buffer.writeln(
        '${i + 1},'
        '${r.bikeId},'
        '${r.environment},'
        '${r.latitude},'
        '${r.longitude},'
        '${r.referenceLat ?? ""},'
        '${r.referenceLon ?? ""},'
        '${r.errorDistance?.toStringAsFixed(4) ?? ""},'
        '${r.delaySeconds?.toStringAsFixed(3) ?? ""},'
        '${r.success ?? ""},'
        '${r.createdAt.toIso8601String()}',
      );
    }

    // Save to temp file
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/pedalhub_test_${environment}_${DateTime.now().millisecondsSinceEpoch}.csv',
    );
    await file.writeAsString(buffer.toString());

    // Share
    await Share.shareXFiles([
      XFile(file.path),
    ], subject: 'PedalHub GPS Test Results — $environment');
  }
}
