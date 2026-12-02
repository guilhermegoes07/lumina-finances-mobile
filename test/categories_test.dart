import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/finance/category_breakdown.dart';
import 'package:lumina_finances/import/category_suggester.dart';
import 'package:lumina_finances/models/transaction.dart';
import 'package:lumina_finances/services/database_service.dart';

Transaction _t(DateTime d, double v, String cat, {String type = 'expense'}) =>
    Transaction(title: 'x', amount: v, date: d, category: cat, type: type);

void main() {
  group('categorias novas', () {
    test('instalação existente ganha Cartão de crédito e Assinaturas uma vez',
        () {
      final existentes = [
        {'name': 'Alimentação', 'type': 'expense'},
        {'name': 'Outros', 'type': 'expense'},
        {'name': 'Outros', 'type': 'income'},
      ];
      final novas = DatabaseService.missingDefaultCategories(existentes);
      expect(novas.map((c) => c['name']),
          containsAll(['Cartão de crédito', 'Assinaturas']));
      expect(novas.every((c) => c['type'] == 'expense'), isTrue);
      // rodar de novo com elas já criadas não duplica
      expect(
          DatabaseService.missingDefaultCategories([...existentes, ...novas])
              .where((c) => c['type'] == 'expense' &&
                  ['Cartão de crédito', 'Assinaturas'].contains(c['name'])),
          isEmpty);
    });

    test('Outros fica por último na lista', () {
      final ordenada = DatabaseService.sortCategories([
        {'name': 'Outros'},
        {'name': 'Alimentação'},
        {'name': 'Assinaturas'},
      ]);
      expect(ordenada.last['name'], 'Outros');
    });
  });

  group('sugestão', () {
    const cats = [
      'Alimentação', 'Transporte', 'Moradia', 'Lazer', 'Saúde', 'Educação',
      'Compras', 'Cartão de crédito', 'Assinaturas', 'Outros'
    ];
    String? s(String d) =>
        CategorySuggester().suggest(d, isIncome: false, categories: cats);

    test('streaming e serviços vão para Assinaturas', () {
      expect(s('NETFLIX.COM'), 'Assinaturas');
      expect(s('Spotify P0A1B2'), 'Assinaturas');
      expect(s('APPLE.COM/BILL ICLOUD'), 'Assinaturas');
    });
    test('cinema continua Lazer', () => expect(s('CINEMARK SHOPPING'), 'Lazer'));
    test('pagamento da fatura vai para Cartão de crédito', () {
      expect(s('Pagamento de fatura'), 'Cartão de crédito');
      expect(s('PAGTO FATURA CARTAO ITAU'), 'Cartão de crédito');
    });
  });

  group('gastos por categoria', () {
    final hoje = DateTime(2026, 12, 2);
    final txs = [
      _t(DateTime(2026, 12, 1), 100, 'Alimentação'),
      _t(DateTime(2026, 12, 2), 50, 'Alimentação'),
      _t(DateTime(2026, 12, 20), 40, 'Assinaturas'), // agendado
      _t(DateTime(2026, 12, 1), 999, 'Salário', type: 'income'),
      _t(DateTime(2026, 11, 10), 300, 'Alimentação'),
      _t(DateTime(2026, 11, 10), 10, 'Lazer'),
    ];

    test('soma, conta, participação e mês anterior', () {
      final r = categoryBreakdown(txs,
          from: DateTime(2026, 12, 1), to: DateTime(2026, 12, 31), today: hoje);
      expect(r.total, 190);
      expect(r.previousTotal, 310);
      expect(r.categories.map((c) => c.category), ['Alimentação', 'Assinaturas']);
      final ali = r.categories.first;
      expect(ali.total, 150);
      expect(ali.count, 2);
      expect(ali.share, closeTo(150 / 190, 1e-9));
      expect(ali.previous, 300);
      expect(ali.change, closeTo(-50, 1e-9)); // 150 contra 300 = −50%
      expect(r.categories.last.scheduled, 40);
      // Lazer só existia no mês anterior: aparece com zero para comparar
      expect(r.droppedCategories, ['Lazer']);
    });

    test('lançamentos de uma categoria no período', () {
      final l = transactionsOfCategory(txs, 'Alimentação',
          from: DateTime(2026, 12, 1), to: DateTime(2026, 12, 31));
      expect(l.map((t) => t.amount), [50, 100]); // mais recente primeiro
    });

    test('histórico mensal da categoria', () {
      final h = categoryMonthlyHistory(txs, 'Alimentação',
          end: DateTime(2026, 12), months: 3);
      expect(h.map((p) => p.total), [0, 300, 150]);
    });
  });
}
