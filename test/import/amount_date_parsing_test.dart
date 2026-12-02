import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/import/amount_date_parsing.dart';

void main() {
  group('parseStatementAmount', () {
    void ok(String s, double v, {bool explicit = true, bool corrected = false}) {
      final r = parseStatementAmount(s, allowOcrFixes: true);
      expect(r, isNotNull, reason: s);
      expect(r!.value, closeTo(v, 1e-9), reason: s);
      expect(r.explicitSign, explicit, reason: s);
      expect(r.corrected, corrected, reason: s);
    }

    test('formatos pt-BR com e sem sinal', () {
      ok('1.234,56', 1234.56, explicit: false);
      ok('1234,56', 1234.56, explicit: false);
      ok('0,99', 0.99, explicit: false);
      ok('-1.234,56', -1234.56);
      ok('+1.234,56', 1234.56);
      ok('1.234,56-', -1234.56);
      ok('(1.234,56)', -1234.56);
      ok('R\$ 1.234,56', 1234.56, explicit: false);
      ok('R\$1.234,56', 1234.56, explicit: false);
      ok('- R\$ 12,00', -12);
      ok('-R\$ 12,00', -12);
      ok('R\$ -12,00', -12);
      ok('−12,00', -12); // sinal unicode U+2212
      ok('− R\$ 50,00', -50);
      ok('–12,00', -12); // travessão curto
      ok('1.234,56 D', -1234.56);
      ok('1.234,56 C', 1234.56);
      ok('1.234,56D', -1234.56);
      ok('12,00 +', 12);
      ok('R\$ 1.234.567,89', 1234567.89, explicit: false);
    });

    test('ponto decimal (CSV/OFX) e inteiro com milhar', () {
      ok('-45.90', -45.9);
      ok('1234.5', 1234.5, explicit: false);
      ok('1,234.56', 1234.56, explicit: false);
      ok('1.234', 1234, explicit: false);
      ok('150', 150, explicit: false);
    });

    test('separador decimal forçado', () {
      expect(parseStatementAmount('1.234', decimalSeparator: '.')!.value, 1.234);
      expect(parseStatementAmount('1.234,5', decimalSeparator: ',')!.value, 1234.5);
      expect(parseStatementAmount('12,5', decimalSeparator: '.'), isNull);
    });

    test('correção de OCR só quando pedida e marcada', () {
      ok('1O,00', 10, explicit: false, corrected: true);
      ok('l.2O0,50', 1200.5, explicit: false, corrected: true);
      expect(parseStatementAmount('1O,00'), isNull);
    });

    test('lixo devolve null', () {
      for (final s in ['', 'abc', 'R\$', '-', '1,2,3', '12/11', '1e5', '--5', 'D']) {
        expect(parseStatementAmount(s, allowOcrFixes: true), isNull, reason: s);
      }
    });

    test('looksLikeStatementAmount exige centavos com vírgula', () {
      expect(looksLikeStatementAmount('1.234,56'), isTrue);
      expect(looksLikeStatementAmount('12,00'), isTrue);
      expect(looksLikeStatementAmount('1O,00'), isTrue);
      expect(looksLikeStatementAmount('15/11'), isFalse);
      expect(looksLikeStatementAmount('2026'), isFalse);
      expect(looksLikeStatementAmount('3/10'), isFalse);
      expect(looksLikeStatementAmount('ABC,00'), isFalse);
    });
  });

  group('parseStatementDate', () {
    void ok(String s, int d, int m, [int? y]) {
      final r = parseStatementDate(s);
      expect(r, isNotNull, reason: s);
      expect([r!.day, r.month, r.year], [d, m, y], reason: s);
    }

    test('numéricas', () {
      ok('15/11/2026', 15, 11, 2026);
      ok('5/1/2026', 5, 1, 2026);
      ok('15/11/26', 15, 11, 2026);
      ok('15/11', 15, 11);
      ok('15-11-2026', 15, 11, 2026);
      ok('2026-11-15', 15, 11, 2026);
    });

    test('mês por extenso abreviado pt-BR', () {
      ok('15 NOV', 15, 11);
      ok('15 nov 2026', 15, 11, 2026);
      ok('01 FEV', 1, 2);
      ok('3 ago.', 3, 8);
      ok('15/NOV', 15, 11);
      ok('15 DEZ 2026', 15, 12, 2026);
      ok('10 de novembro de 2026', 10, 11, 2026);
      for (final (i, m) in ['JAN', 'FEV', 'MAR', 'ABR', 'MAI', 'JUN', 'JUL', 'AGO', 'SET', 'OUT', 'NOV', 'DEZ'].indexed) {
        ok('02 $m', 2, i + 1);
      }
    });

    test('datas inválidas devolvem null', () {
      for (final s in ['32/01/2026', '31/02/2026', '15/13', '00/10', '15 XYZ', '1/3', 'abc', '3/10']) {
        expect(parseStatementDate(s), isNull, reason: s);
      }
    });
  });

  group('resolveYear', () {
    test('usa o período do extrato', () {
      const d = PartialDate(15, 11);
      expect(
        resolveDate(d, periodStart: DateTime(2025, 11, 1), periodEnd: DateTime(2025, 11, 30)),
        DateTime(2025, 11, 15),
      );
    });

    test('virada dez→jan dentro do período', () {
      final start = DateTime(2026, 12, 15);
      final end = DateTime(2027, 1, 14);
      expect(resolveDate(const PartialDate(28, 12), periodStart: start, periodEnd: end), DateTime(2026, 12, 28));
      expect(resolveDate(const PartialDate(3, 1), periodStart: start, periodEnd: end), DateTime(2027, 1, 3));
    });

    test('sem período: data mais recente que não passa de hoje', () {
      final today = DateTime(2027, 1, 5);
      expect(resolveDate(const PartialDate(20, 12), today: today), DateTime(2026, 12, 20));
      expect(resolveDate(const PartialDate(2, 1), today: today), DateTime(2027, 1, 2));
    });

    test('ano explícito é respeitado; 29/02 em ano não bissexto devolve null', () {
      expect(resolveDate(const PartialDate(1, 2, 2024), today: DateTime(2026)), DateTime(2024, 2, 1));
      expect(resolveDate(const PartialDate(29, 2), periodEnd: DateTime(2026, 3, 10)), isNull);
    });
  });

  group('parseDateWithFormat', () {
    test('formatos do CSV', () {
      expect(parseDateWithFormat('15/11/2026', 'dd/MM/yyyy'), DateTime(2026, 11, 15));
      expect(parseDateWithFormat('2026-11-15', 'yyyy-MM-dd'), DateTime(2026, 11, 15));
      expect(parseDateWithFormat('15/11/26', 'dd/MM/yy'), DateTime(2026, 11, 15));
      expect(parseDateWithFormat('11/15/2026', 'MM/dd/yyyy'), DateTime(2026, 11, 15));
      expect(parseDateWithFormat(' 5/1/2026 ', 'dd/MM/yyyy'), DateTime(2026, 1, 5));
      expect(parseDateWithFormat('2026-11-15T10:00:00', 'yyyy-MM-dd'), DateTime(2026, 11, 15));
      expect(parseDateWithFormat('31/02/2026', 'dd/MM/yyyy'), isNull);
      expect(parseDateWithFormat('lixo', 'dd/MM/yyyy'), isNull);
    });
  });

  group('findDateRange', () {
    test('acha período em frases comuns', () {
      final a = findDateRange('Período: 01/11/2026 a 30/11/2026');
      expect([a!.$1.day, a.$1.month, a.$1.year, a.$2.day, a.$2.month, a.$2.year], [1, 11, 2026, 30, 11, 2026]);
      final b = findDateRange('TRANSAÇÕES DE 03 OUT A 03 NOV');
      expect([b!.$1.day, b.$1.month, b.$1.year, b.$2.day, b.$2.month], [3, 10, null, 3, 11]);
      final c = findDateRange('01 DE NOVEMBRO DE 2026 a 30 DE NOVEMBRO DE 2026');
      expect([c!.$1.day, c.$1.month, c.$1.year, c.$2.day], [1, 11, 2026, 30]);
      expect(findDateRange('Compra no débito 15/11'), isNull);
    });
  });
}
