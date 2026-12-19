import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'backend_api.dart';

/// A product from the Indian medicine catalogue.
class CatalogMedicine {
  CatalogMedicine({
    required this.id,
    required this.name,
    this.composition,
    this.manufacturer,
    this.packSize,
    this.uses,
    this.sideEffects,
    this.score = 0,
    this.matchedOn = 'name',
  });

  final int id;
  final String name;
  final String? composition;
  final String? manufacturer;
  final String? packSize;
  final String? uses;
  final String? sideEffects;

  /// 0..1: trigram similarity to the product name, or 0.85 x the match inside its ingredients.
  final double score;

  /// 'name' (brand name matched) or 'ingredient' (only the ingredients matched: same drug, maybe another brand).
  final String matchedOn;

  bool get byIngredient => matchedOn == 'ingredient';

  factory CatalogMedicine.fromMap(Map<String, dynamic> m) => CatalogMedicine(
        id: (m['id'] as num).toInt(),
        name: m['name'] as String,
        composition: m['composition'] as String?,
        manufacturer: m['manufacturer'] as String?,
        packSize: m['pack_size'] as String?,
        uses: m['uses'] as String?,
        sideEffects: m['side_effects'] as String?,
        score: (m['score'] as num?)?.toDouble() ?? 0,
        matchedOn: (m['matched_on'] as String?) ?? 'name',
      );

  /// "tablet", "capsule"... from the product name, for the medicine form.
  String get form {
    final n = name.toLowerCase();
    for (final f in ['capsule', 'syrup', 'injection', 'drops', 'inhaler']) {
      if (n.contains(f)) return f;
    }
    if (n.contains('suspension') || n.contains('oral solution')) return 'syrup';
    return n.contains('tablet') ? 'tablet' : 'other';
  }
}

/// What the AI read on the pack (fallback path).
class AiRead {
  AiRead(this.raw);

  final Map<String, dynamic> raw;

  bool get isPack => raw['is_medicine_pack'] != false;
  String? get brandName => raw['brand_name'] as String?;
  String? get strength => raw['strength'] as String?;
  String? get composition => raw['composition'] as String?;
  String? get form => raw['form'] as String?;
  String? get manufacturer => raw['manufacturer'] as String?;
  String? get confidence => raw['confidence'] as String?;

  /// "2027-08" -> last day of August 2027 (medicines expire at the end of the month).
  DateTime? get expiry {
    final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch((raw['expiry'] as String?) ?? '');
    if (m == null) return null;
    return DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!) + 1, 0);
  }
}

class CatalogRepository {
  CatalogRepository(this._db, this._api);

  final SupabaseClient _db;
  final BackendApi _api;

  static List<CatalogMedicine> _rows(dynamic data) =>
      [for (final r in (data as List)) CatalogMedicine.fromMap((r as Map).cast<String, dynamic>())];

  /// Best products for text lines read from a pack.
  Future<List<CatalogMedicine>> match(List<String> candidates) async {
    if (candidates.isEmpty) return [];
    return _rows(await _db.rpc('match_medicines', params: {'candidates': candidates, 'p_limit': 5}));
  }

  /// Name search for what the user types.
  Future<List<CatalogMedicine>> search(String query) async {
    if (query.trim().length < 3) return [];
    return _rows(await _db.rpc('search_medicines', params: {'q': query.trim(), 'p_limit': 10}));
  }

  /// Fallback: the AI reads the photo on the server, which also matches the catalogue.
  Future<(AiRead, List<CatalogMedicine>)> identifyWithAi(Uint8List jpeg) async {
    final res = await _api.post('/api/medicines/identify', {'image': base64Encode(jpeg), 'mime': 'image/jpeg'});
    return (
      AiRead((res['read'] as Map).cast<String, dynamic>()),
      _rows(res['matches'] ?? const []),
    );
  }
}
