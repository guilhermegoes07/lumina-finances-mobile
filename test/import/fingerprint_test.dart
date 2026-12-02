import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/import/fingerprint.dart';
import 'package:lumina_finances/import/statement_model.dart';

ParsedEntry _e(DateTime d, double v, String desc) => ParsedEntry(date: d, description: desc, amount: v);

void main() {
  group('normalizeDescriptionForMatch', () {
    test('tira acento, caixa, pontuação, espaços e números de autenticação', () {
      expect(normalizeDescriptionForMatch('  Compra no Débito -  PADARIA   São João  '),
          'compra no debito padaria sao joao');
      expect(normalizeDescriptionForMatch('PIX ENVIADO AUT 123456789 FULANO'), 'pix enviado aut fulano');
      expect(normalizeDescriptionForMatch('UBER *TRIP 0X7F3A9C21'), 'uber trip');
      expect(normalizeDescriptionForMatch('Posto 24h'), 'posto 24h');
    });
  });

  group('entryFingerprint', () {
    test('estável e igual para variações cosméticas', () {
      final a = entryFingerprint(DateTime(2026, 11, 15, 13, 45), -45.9, 'Padaria São João  AUT 998877');
      final b = entryFingerprint(DateTime(2026, 11, 15), -45.90000000001, 'PADARIA SAO JOAO aut 112233');
      expect(a, b);
      expect(a, '2026-11-15|-4590|padaria sao joao aut');
    });

    test('muda com data, valor ou descrição', () {
      final base = entryFingerprint(DateTime(2026, 11, 15), -45.9, 'Padaria');
      expect(entryFingerprint(DateTime(2026, 11, 16), -45.9, 'Padaria'), isNot(base));
      expect(entryFingerprint(DateTime(2026, 11, 15), 45.9, 'Padaria'), isNot(base));
      expect(entryFingerprint(DateTime(2026, 11, 15), -45.9, 'Mercado'), isNot(base));
    });
  });

  group('isLikelyDuplicate', () {
    final a = _e(DateTime(2026, 11, 15), -45.9, 'Compra no débito - PADARIA SAO JOAO');

    test('mesmo valor, ±1 dia, descrição parecida', () {
      expect(isLikelyDuplicate(a, _e(DateTime(2026, 11, 16), -45.9, 'PADARIA SÃO JOÃO')), isTrue);
      expect(isLikelyDuplicate(a, _e(DateTime(2026, 11, 14), -45.9, 'Padaria Sao Joao Ltda')), isTrue);
      expect(isLikelyDuplicate(a, a), isTrue);
    });

    test('não é duplicata', () {
      expect(isLikelyDuplicate(a, _e(DateTime(2026, 11, 17), -45.9, 'PADARIA SAO JOAO')), isFalse);
      expect(isLikelyDuplicate(a, _e(DateTime(2026, 11, 15), -45.0, 'PADARIA SAO JOAO')), isFalse);
      expect(isLikelyDuplicate(a, _e(DateTime(2026, 11, 15), 45.9, 'PADARIA SAO JOAO')), isFalse);
      expect(isLikelyDuplicate(a, _e(DateTime(2026, 11, 15), -45.9, 'Posto Ipiranga')), isFalse);
    });

    test('mesmo externalId é duplicata; externalIds diferentes não são', () {
      final d = DateTime(2026, 11, 15);
      final x = ParsedEntry(date: d, description: 'A', amount: -1, externalId: 'F1');
      final y = ParsedEntry(date: DateTime(2026, 11, 20), description: 'B', amount: -2, externalId: 'F1');
      final z = ParsedEntry(date: d, description: 'A', amount: -1, externalId: 'F2');
      expect(isLikelyDuplicate(x, y), isTrue);
      expect(isLikelyDuplicate(x, z), isFalse);
    });
  });
}
