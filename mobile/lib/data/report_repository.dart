import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/medicine.dart' show dateToDb;
import '../models/report.dart';
import 'backend_api.dart';

class AnalysisResult {
  AnalysisResult(this.summary, this.values, this.medicines);

  final String summary;
  final List<ReportValue> values;
  final List<ExtractedMedicine> medicines;
}

class ReportRepository {
  ReportRepository(this._db, this._api);

  final SupabaseClient _db;
  final BackendApi _api;

  static const bucket = 'reports';

  Future<List<Report>> list(String userId) async {
    final rows = await _db
        .from('reports')
        .select()
        .eq('user_id', userId)
        .order('report_date', ascending: false, nullsFirst: false)
        .order('created_at', ascending: false);
    return rows.map(Report.fromMap).toList();
  }

  /// Uploads the file to the private bucket (folder = user id) and records it.
  Future<Report> upload({
    required String userId,
    required Uint8List bytes,
    required String extension,
    required String mimeType,
    required String title,
    required String reportType,
    DateTime? reportDate,
  }) async {
    final path = '$userId/${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(1000000000)}.$extension';
    await _db.storage.from(bucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mimeType));
    try {
      final row = await _db
          .from('reports')
          .insert({
            'user_id': userId,
            'title': title.trim(),
            'report_type': reportType,
            'report_date': reportDate == null ? null : dateToDb(reportDate),
            'file_path': path,
            'mime_type': mimeType,
          })
          .select()
          .single();
      return Report.fromMap(row);
    } catch (_) {
      await _db.storage.from(bucket).remove([path]); // don't leave an orphan file behind
      rethrow;
    }
  }

  /// A link to the file that works for 10 minutes.
  Future<String> fileUrl(Report r) => _db.storage.from(bucket).createSignedUrl(r.filePath, 600);

  Future<void> delete(Report r) async {
    await _db.from('reports').delete().eq('id', r.id);
    await _db.storage.from(bucket).remove([r.filePath]);
  }

  Future<List<ReportValue>> values(String reportId) async {
    final rows = await _db.from('report_values').select().eq('report_id', reportId).order('test_name');
    return rows.map(ReportValue.fromMap).toList();
  }

  /// Every stored value of one test over time (for trend charts), oldest first.
  Future<List<ReportValue>> history(String userId, String testName) async {
    final rows = await _db
        .from('report_values')
        .select()
        .eq('user_id', userId)
        .ilike('test_name', testName)
        .not('value', 'is', null)
        .order('measured_on');
    return rows.map(ReportValue.fromMap).toList();
  }

  /// Asks the backend AI to read the report. Prescriptions also return medicines to confirm.
  Future<AnalysisResult> analyze(String reportId) async {
    final data = await _api.post('/api/reports/$reportId/analyze');
    return AnalysisResult(
      (data['summary'] as String?) ?? '',
      ((data['values'] as List?) ?? const []).map((v) => ReportValue.fromMap(v as Map<String, dynamic>)).toList(),
      ((data['medicines'] as List?) ?? const [])
          .map((m) => ExtractedMedicine.fromMap(m as Map<String, dynamic>))
          .toList(),
    );
  }
}
