import 'package:flutter_test/flutter_test.dart';
import 'package:resqlife/data/catalog_repository.dart';
import 'package:resqlife/logic/ocr_candidates.dart';

void main() {
  test('cleans packaging words, units and batch codes', () {
    expect(cleanLine('DOLO-650'), 'DOLO 650');
    expect(cleanLine('Paracetamol Tablets IP 650mg'), 'Paracetamol 650');
    expect(cleanLine('Calcium Carbonate 1250MG'), 'Calcium Carbonate 1250');
    expect(cleanLine('B.No. DOBS3975  EXP. 08/2027'), isNull);
    expect(cleanLine('M.R.P. Rs. 33.60 incl. of all taxes'), isNull);
    expect(cleanLine('15 x 10'), isNull);
  });

  test('ranks the largest print first and removes duplicates', () {
    final lines = [
      const OcrLine('Each uncoated tablet contains:', 12),
      const OcrLine('Paracetamol IP 650 mg', 14),
      const OcrLine('DOLO-650', 60),
      const OcrLine('Dolo 650', 40),
      const OcrLine('Mfd. by: Micro Labs Ltd', 10),
      const OcrLine('B.No. DOBS3975', 11),
    ];
    final c = nameCandidates(lines);
    expect(c.first, 'DOLO 650');
    expect(c, ['DOLO 650', 'Paracetamol 650', 'Micro']);
  });

  test('catalogue product form comes from its name', () {
    CatalogMedicine p(String name) => CatalogMedicine(id: 1, name: name);
    expect(p('Dolo 650 Tablet').form, 'tablet');
    expect(p('Omez 20 Capsule').form, 'capsule');
    expect(p('Ascoril LS Syrup').form, 'syrup');
    expect(p('Calpol 120mg Suspension').form, 'syrup');
    expect(p('Volini Gel').form, 'other');
  });

  test('AI expiry month means the end of that month', () {
    expect(AiRead({'expiry': '2027-08'}).expiry, DateTime(2027, 8, 31));
    expect(AiRead({'expiry': '2028-02'}).expiry, DateTime(2028, 2, 29));
    expect(AiRead({'expiry': 'soon'}).expiry, isNull);
  });

  test('ingredient-only matches are flagged', () {
    final brand = CatalogMedicine.fromMap({'id': 1, 'name': 'Dolo 650 Tablet', 'score': 0.6, 'matched_on': 'name'});
    final generic = CatalogMedicine.fromMap({'id': 2, 'name': 'Calpol 650', 'score': 0.7, 'matched_on': 'ingredient'});
    final old = CatalogMedicine.fromMap({'id': 3, 'name': 'X', 'score': 0.5});
    expect(brand.byIngredient, isFalse);
    expect(generic.byIngredient, isTrue);
    expect(old.byIngredient, isFalse); // before migration 0002 the column is missing
  });
}
