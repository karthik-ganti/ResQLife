const reportTypes = {
  'lab': 'Lab report',
  'prescription': 'Prescription',
  'scan': 'Scan / X-ray',
  'discharge': 'Discharge summary',
  'other': 'Other',
};

class Report {
  Report({
    required this.id,
    required this.userId,
    required this.title,
    required this.reportType,
    this.reportDate,
    required this.filePath,
    this.mimeType,
    this.aiSummary,
    this.aiStatus = 'pending',
    required this.createdAt,
  });

  final String id;
  final String userId;
  final String title;
  final String reportType;
  final DateTime? reportDate;
  final String filePath;
  final String? mimeType;
  final String? aiSummary;
  final String aiStatus; // pending | done | failed | skipped
  final DateTime createdAt;

  bool get isImage => (mimeType ?? '').startsWith('image/');
  bool get isPdf => mimeType == 'application/pdf';

  factory Report.fromMap(Map<String, dynamic> m) => Report(
        id: m['id'] as String,
        userId: m['user_id'] as String,
        title: m['title'] as String,
        reportType: (m['report_type'] as String?) ?? 'other',
        reportDate: m['report_date'] == null ? null : DateTime.parse(m['report_date'] as String),
        filePath: m['file_path'] as String,
        mimeType: m['mime_type'] as String?,
        aiSummary: m['ai_summary'] as String?,
        aiStatus: (m['ai_status'] as String?) ?? 'pending',
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
      );
}

class ReportValue {
  ReportValue({
    required this.testName,
    this.value,
    this.valueText,
    this.unit,
    this.refLow,
    this.refHigh,
    this.flag,
    this.measuredOn,
  });

  final String testName;
  final double? value;
  final String? valueText;
  final String? unit;
  final double? refLow;
  final double? refHigh;
  final String? flag; // low | normal | high
  final DateTime? measuredOn;

  String get display => value != null ? _trim(value!) : (valueText ?? '-');

  String? get range {
    if (refLow != null && refHigh != null) return '${_trim(refLow!)} - ${_trim(refHigh!)}';
    if (refLow != null) return '> ${_trim(refLow!)}';
    if (refHigh != null) return '< ${_trim(refHigh!)}';
    return null;
  }

  factory ReportValue.fromMap(Map<String, dynamic> m) => ReportValue(
        testName: m['test_name'] as String,
        value: (m['value'] as num?)?.toDouble(),
        valueText: m['value_text'] as String?,
        unit: m['unit'] as String?,
        refLow: (m['ref_low'] as num?)?.toDouble(),
        refHigh: (m['ref_high'] as num?)?.toDouble(),
        flag: m['flag'] as String?,
        measuredOn: m['measured_on'] == null ? null : DateTime.parse(m['measured_on'] as String),
      );
}

/// A medicine the AI read from a prescription. Shown to the user to confirm, never saved silently.
class ExtractedMedicine {
  ExtractedMedicine({required this.name, this.dosage, this.timesPerDay, this.durationDays, this.instructions});

  final String name;
  final String? dosage;
  final int? timesPerDay;
  final int? durationDays;
  final String? instructions;

  factory ExtractedMedicine.fromMap(Map<String, dynamic> m) => ExtractedMedicine(
        name: m['name'] as String,
        dosage: m['dosage'] as String?,
        timesPerDay: (m['times_per_day'] as num?)?.toInt(),
        durationDays: (m['duration_days'] as num?)?.toInt(),
        instructions: m['instructions'] as String?,
      );
}

String _trim(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();
