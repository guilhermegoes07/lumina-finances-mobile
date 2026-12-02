import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/import/installments.dart';
import 'package:lumina_finances/import/statement_model.dart';

void main() {
  group('parseInstallmentMarker', () {
    test('formatos comuns', () {
      final a = parseInstallmentMarker('Loja Ficticia - Parcela 3/10')!;
      expect([a.current, a.total, a.cleanDescription], [3, 10, 'Loja Ficticia']);
      final b = parseInstallmentMarker('MERCADO*LOJA 03/12')!;
      expect([b.current, b.total, b.cleanDescription], [3, 12, 'MERCADO*LOJA']);
      final c = parseInstallmentMarker('Curso Online (2/6)')!;
      expect([c.current, c.total, c.cleanDescription], [2, 6, 'Curso Online']);
      final d = parseInstallmentMarker('PARC 01/03 SAPATARIA')!;
      expect([d.current, d.total, d.cleanDescription], [1, 3, 'SAPATARIA']);
      final e = parseInstallmentMarker('Parcela 2 de 5 - Geladeira')!;
      expect([e.current, e.total, e.cleanDescription], [2, 5, 'Geladeira']);
    });

    test('não confunde com outras frações', () {
      expect(parseInstallmentMarker('Uber *Trip'), isNull);
      expect(parseInstallmentMarker('Loja 11/10'), isNull); // parcela > total
      expect(parseInstallmentMarker('Loja 1/1'), isNull); // à vista
      expect(parseInstallmentMarker('Pedido 3/10 entregue'), isNull); // não está no fim
      expect(parseInstallmentMarker('Loja 3/99'), isNull); // total implausível
    });
  });

  group('futureInstallments', () {
    ParsedEntry compra(DateTime d, {int k = 3, int n = 10}) => ParsedEntry(
          date: d,
          description: 'Loja Ficticia - Parcela $k/$n',
          amount: -100,
          installment: k,
          installments: n,
          externalId: 'x1',
          confidence: 0.9,
        );

    test('gera as n−k parcelas seguintes, mesmo valor e dia', () {
      final f = futureInstallments(compra(DateTime(2026, 11, 10)));
      expect(f, hasLength(7));
      expect(f.first.date, DateTime(2026, 12, 10));
      expect(f.first.description, 'Loja Ficticia (4/10)');
      expect(f.first.installment, 4);
      expect(f.first.installments, 10);
      expect(f.first.amount, -100);
      expect(f.first.externalId, isNull);
      expect(f.first.confidence, 0.9);
      expect(f[1].date, DateTime(2027, 1, 10)); // virada de ano
      expect(f.last.date, DateTime(2027, 6, 10));
      expect(f.last.description, 'Loja Ficticia (10/10)');
    });

    test('dia 31 vira o último dia dos meses curtos', () {
      final f = futureInstallments(compra(DateTime(2027, 1, 31), k: 1, n: 4));
      expect(f.map((e) => e.date), [DateTime(2027, 2, 28), DateTime(2027, 3, 31), DateTime(2027, 4, 30)]);
      final bis = futureInstallments(compra(DateTime(2027, 12, 30), k: 1, n: 3));
      expect(bis.map((e) => e.date), [DateTime(2028, 1, 30), DateTime(2028, 2, 29)]);
    });

    test('sem parcela ou última parcela: nada a gerar', () {
      expect(futureInstallments(compra(DateTime(2026, 11, 10), k: 10, n: 10)), isEmpty);
      expect(
        futureInstallments(ParsedEntry(date: DateTime(2026, 11, 10), description: 'x', amount: -1)),
        isEmpty,
      );
    });

    test('addMonthsClamped', () {
      expect(addMonthsClamped(DateTime(2026, 8, 31), 1), DateTime(2026, 9, 30));
      expect(addMonthsClamped(DateTime(2026, 11, 15), 14), DateTime(2028, 1, 15));
    });
  });
}
