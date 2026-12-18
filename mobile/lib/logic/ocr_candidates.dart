/// Picks the lines from OCR text that are most likely the medicine's name.
///
/// On a strip or box the brand name is usually the largest print ("DOLO-650"), while batch
/// numbers, dates, prices and legal text are small. So lines are cleaned of packaging words
/// and ranked by text height.
library;

class OcrLine {
  const OcrLine(this.text, this.height);

  final String text;

  /// Height of the line's box in pixels: a proxy for font size.
  final double height;
}

const _noise = {
  'tablet', 'tablets', 'tab', 'tabs', 'capsule', 'capsules', 'cap', 'caps', 'syrup', 'suspension',
  'ip', 'bp', 'usp', 'each', 'film', 'coated', 'uncoated', 'contains', 'containing', 'composition',
  'mfd', 'mfg', 'manufactured', 'marketed', 'by', 'batch', 'b', 'no', 'exp', 'expiry', 'date',
  'mrp', 'rs', 'inr', 'incl', 'of', 'all', 'taxes', 'store', 'stored', 'below', 'keep', 'out', 'reach',
  'children', 'dosage', 'as', 'directed', 'physician', 'schedule', 'h', 'h1', 'drug', 'warning',
  'rx', 'only', 'the', 'and', 'for', 'use', 'in', 'a', 'dry', 'place', 'protect', 'from', 'light',
  'moisture', 'strip', 'strips', 'pack', 'sugar', 'free', 'excipients', 'colour', 'color', 'q', 's',
  'mg', 'mcg', 'ml', 'gm', 'g', 'iu', 'w', 'v', 'ltd', 'pvt', 'limited', 'india', 'pharma',
  'pharmaceuticals', 'laboratories', 'labs', 'healthcare', 'lic', 'm', 'l', 'reg', 'registered',
  'trademark', 'tm', 'retail', 'price', 'per', 'not', 'to', 'be', 'sold', 'without',
  'prescription', 'medical', 'practitioner', 'temperature', 'c', 'oc', 'do', 'exceed',
};

final _splitter = RegExp(r'[^A-Za-z0-9.]+');
final _hasLetters = RegExp(r'[A-Za-z]{3,}');
// Batch numbers, licence numbers and the like: letters and digits mixed, 6+ characters.
final _code = RegExp(r'^(?=.*[A-Za-z])(?=.*\d)[A-Za-z0-9]{6,}$');
final _number = RegExp(r'^\d+(\.\d+)?$');
final _withUnit = RegExp(r'^(\d+(?:\.\d+)?)(mg|mcg|ml|g|iu)$', caseSensitive: false);

/// The cleaned text of [line], or null if nothing useful is left.
String? cleanLine(String line) {
  final kept = <String>[];
  for (final raw in line.split(_splitter)) {
    final token = raw.replaceAll(RegExp(r'^\.+|\.+$'), '');
    if (token.isEmpty) continue;
    final lower = token.toLowerCase();
    // "650mg" -> "650", "1250MG" -> "1250" (checked first: it would look like a batch code)
    final unit = _withUnit.firstMatch(token);
    if (unit != null) {
      kept.add(unit.group(1)!);
      continue;
    }
    if (_noise.contains(lower) || _code.hasMatch(token)) continue;
    if (_number.hasMatch(token) && (double.tryParse(token) ?? 0) > 5000) continue; // years, prices, pin codes
    kept.add(token);
  }
  final text = kept.join(' ').trim();
  if (!_hasLetters.hasMatch(text)) return null;
  return text.length > 60 ? text.substring(0, 60) : text;
}

/// Up to [max] search strings, largest print first, without duplicates.
List<String> nameCandidates(List<OcrLine> lines, {int max = 8}) {
  final cleaned = <(String, double)>[];
  for (final l in lines) {
    final c = cleanLine(l.text);
    if (c != null) cleaned.add((c, l.height));
  }
  cleaned.sort((a, b) => b.$2.compareTo(a.$2));
  final seen = <String>{};
  final out = <String>[];
  for (final (text, _) in cleaned) {
    if (seen.add(text.toLowerCase())) out.add(text);
    if (out.length == max) break;
  }
  return out;
}
