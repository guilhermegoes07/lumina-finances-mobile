import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/import/bank_profiles.dart';
import 'package:lumina_finances/import/reconciliation.dart';
import 'package:lumina_finances/import/statement_model.dart';

import 'fixtures/statement_layouts.dart';

TextFragment _f(String t, double left, double top, {int page = 1, double h = 0.012, double conf = 1}) =>
    TextFragment(text: t, page: page, left: left, top: top, right: left + t.length * 0.008, bottom: top + h, confidence: conf);

void main() {
  group('groupIntoLines', () {
    test('agrupa por sobreposição vertical, ordena por x, separa páginas', () {
      final lines = groupIntoLines([
        _f('100,00', 0.8, 0.101),
        _f('Padaria', 0.2, 0.099),
        _f('15/11', 0.05, 0.1),
        _f('Mercado', 0.2, 0.12),
        _f('15/11', 0.05, 0.1, page: 2),
      ]);
      expect(lines.map((l) => '${l.page}:${l.text}'), ['1:15/11 Padaria 100,00', '1:Mercado', '2:15/11']);
    });

    test('tolerância relativa à altura do texto', () {
      // fonte grande: deslocamento de 0,006 ainda é a mesma linha
      final big = groupIntoLines([_f('A', 0.1, 0.100, h: 0.03), _f('B', 0.3, 0.106, h: 0.03)]);
      expect(big, hasLength(1));
      // fonte pequena: o mesmo deslocamento separa linhas
      final small = groupIntoLines([_f('A', 0.1, 0.100, h: 0.005), _f('B', 0.3, 0.106, h: 0.005)]);
      expect(small, hasLength(2));
    });

    test('confiança da linha é a menor dos fragmentos', () {
      final l = groupIntoLines([_f('A', 0.1, 0.1, conf: 0.9), _f('B', 0.3, 0.1, conf: 0.7)]).single;
      expect(l.confidence, 0.7);
    });

    test('fragmento de linha inteira vira palavras com x interpolado', () {
      final l = groupIntoLines([
        const TextFragment(text: '15/11 Padaria 10,00', page: 1, left: 0.0, top: 0.1, right: 0.19, bottom: 0.11),
      ]).single;
      expect(l.words.map((w) => w.text), ['15/11', 'Padaria', '10,00']);
      expect(l.words[1].left, closeTo(0.06, 1e-9));
      expect(l.words[2].right, closeTo(0.19, 1e-9));
    });
  });

  group('Nubank conta', () {
    for (final mode in [FragMode.cells, FragMode.words]) {
      test('lê movimentos, seções de sinal, data herdada e descrição em 2 linhas ($mode)', () {
        final st = parseStatementText(buildFragments(nubankContaPages, mode: mode), today: DateTime(2026, 12, 2));
        expect(st.bankId, 'nubank');
        expect(st.kind, StatementKind.checking);
        expect(st.source, StatementSource.pdfText);
        expect(st.periodStart, DateTime(2026, 11, 1));
        expect(st.periodEnd, DateTime(2026, 11, 30));
        expect(st.openingBalance, 1000.0);
        expect(st.closingBalance, 4823.54);
        expect(st.accountHint, '1234');
        expect(st.entries.map((e) => e.amount), [5000.0, -1200.0, -45.90, -80.56, 150.0]);
        expect(st.entries.map((e) => e.date), [
          DateTime(2026, 11, 3),
          DateTime(2026, 11, 3),
          DateTime(2026, 11, 3),
          DateTime(2026, 11, 15),
          DateTime(2026, 11, 16),
        ]);
        expect(st.entries[0].description,
            'Transferência recebida pelo Pix EMPRESA FICTICIA LTDA - 00.000.000/0001-00 - BANCO FICTICIO (0000)');
        expect(st.entries[2].description, 'Compra no débito PADARIA FICTICIA');
        expect(st.entries[3].description, 'Pagamento de boleto efetuado ENERGIA FICTICIA S.A.');
        expect(st.entries[0].raw, contains('\n'));
        expect(st.warnings.where((w) => w.contains('ignorada')), isEmpty);
        expect(reconcile(st).ok, isTrue);
        if (mode == FragMode.cells) {
          expect(st.entries.every((e) => e.confidence == 1.0), isTrue);
        }
      });
    }
  });

  group('Nubank fatura', () {
    late ParsedStatement st;
    setUpAll(() => st = parseStatementText(buildFragments(nubankFaturaPages), today: DateTime(2027, 1, 5)));

    test('perfil, total, fatura anterior, vencimento e período com virada de ano', () {
      expect(st.bankId, 'nubank');
      expect(st.kind, StatementKind.creditCard);
      expect(st.closingBalance, 375.95);
      expect(st.previousBalance, 900.0);
      expect(st.openingBalance, isNull);
      expect(st.dueDate, DateTime(2027, 1, 10));
      expect(st.periodStart, DateTime(2026, 12, 3));
      expect(st.periodEnd, DateTime(2027, 1, 3));
      expect(st.accountHint, '4321');
    });

    test('compras negativas, pagamento e estorno positivos, ano por movimento', () {
      expect(st.entries.map((e) => e.amount), [-23.45, -100.0, 900.0, 10.0, -250.50, -12.0]);
      expect(st.entries.map((e) => e.date), [
        DateTime(2026, 12, 5),
        DateTime(2026, 12, 10),
        DateTime(2026, 12, 12),
        DateTime(2026, 12, 20),
        DateTime(2026, 12, 28),
        DateTime(2027, 1, 2),
      ]);
      expect(st.entries[3].confidence, lessThan(0.8)); // sinal deduzido pela palavra "Estorno"
    });

    test('parcela 3/10', () {
      expect(st.entries[1].installment, 3);
      expect(st.entries[1].installments, 10);
    });

    test('linha com valor e sem data depois das compras gera aviso; resumo não', () {
      expect(st.warnings.where((w) => w.contains('Ajuste fictício sem data')), hasLength(1));
      expect(st.warnings.where((w) => w.contains('Pagamento mínimo') || w.contains('FULANO')), isEmpty);
    });

    test('concilia: anterior + compras − créditos = total a pagar', () {
      final r = reconcile(st);
      expect(r.checked, isTrue);
      expect(r.ok, isTrue, reason: '$r');
    });
  });

  group('Itaú conta', () {
    void checkItau(ParsedStatement st, {bool ocr = false}) {
      expect(st.bankId, 'itau');
      expect(st.kind, StatementKind.checking);
      expect(st.openingBalance, 2000.0);
      expect(st.closingBalance, 3639.70);
      expect(st.periodStart, DateTime(2026, 12, 20));
      expect(st.periodEnd, DateTime(2027, 1, 5));
      expect(st.accountHint, '7654');
      expect(st.entries.map((e) => e.amount), [-150.0, -320.40, 3000.0, -850.0, -39.90]);
      expect(st.entries.map((e) => e.date), [
        DateTime(2026, 12, 22),
        DateTime(2026, 12, 22),
        DateTime(2026, 12, 28),
        DateTime(2027, 1, 2),
        DateTime(2027, 1, 2),
      ]);
      expect(st.entries.map((e) => e.balanceAfter), [null, 1529.60, 4529.60, null, 3639.70]);
      expect(st.entries[1].description, 'SUPERMERCADO EXEMPLO');
      expect(reconcile(st).ok, isTrue);
      expect(firstBalanceMismatch(st.entries, openingBalance: st.openingBalance), isNull);
    }

    test('PDF com texto (fragmento por célula)', () {
      final st = parseStatementText(buildFragments(itauContaPages), today: DateTime(2027, 1, 10));
      checkItau(st);
      expect(st.entries.every((e) => e.confidence == 1.0), isTrue);
    });

    test('PDF com linha inteira por fragmento', () {
      checkItau(parseStatementText(buildFragments(itauContaPages, mode: FragMode.lines), today: DateTime(2027, 1, 10)));
    });

    test('OCR sujo: palavra por fragmento, y desalinhado, "O" no lugar de "0"', () {
      final frags = buildFragments(itauContaPages, mode: FragMode.words, ocrReplace: {'-150,00': '-15O,00'});
      final st = parseStatementText(frags, source: StatementSource.ocr, today: DateTime(2027, 1, 10));
      expect(st.source, StatementSource.ocr);
      checkItau(st, ocr: true);
      expect(st.entries[0].confidence, lessThan(0.8)); // valor corrigido
      for (final e in st.entries.skip(1)) {
        expect(e.confidence, inInclusiveRange(0.85, 0.97));
      }
    });
  });

  group('genérico', () {
    List<TextFragment> page(List<Row> rows) => buildFragments([rows]);

    test('sem banco conhecido: data herdada, sinal por palavra, aviso de linha sem data', () {
      final st = parseStatementText(page([
        Row([L(0.05, 'Extrato da conta')]),
        Row([L(0.05, 'Período: 01/11/2026 a 30/11/2026')]),
        Row([L(0.05, 'Saldo anterior'), R(0.95, '100,00')]),
        Row([L(0.15, 'Taxa misteriosa'), R(0.95, '3,00')]),
        Row([L(0.05, '05/11/2026'), L(0.15, 'Compra mercado exemplo'), R(0.95, '-20,00')]),
        Row([L(0.15, 'Pix recebido fulano'), R(0.95, '50,00')]),
        Row([L(0.05, 'Saldo final'), R(0.95, '130,00')]),
      ]), today: DateTime(2026, 12, 2));
      expect(st.bankId, isNull);
      expect(st.entries.map((e) => e.amount), [-20.0, 50.0]);
      expect(st.entries[1].date, DateTime(2026, 11, 5));
      expect(st.entries[1].confidence, lessThan(0.8));
      expect(st.entries[0].confidence, 1.0);
      expect(st.warnings.where((w) => w.contains('Taxa misteriosa')), hasLength(1));
      expect(reconcile(st).ok, isTrue);
    });

    test('valores sem sinal e sem palavra-chave: sinal pela coluna de saldo', () {
      final st = parseStatementText(page([
        Row([L(0.05, 'Saldo anterior'), R(0.95, '1.000,00')]),
        Row([L(0.05, '05/11/2026'), L(0.15, 'LOJA EXEMPLO'), R(0.75, '200,00'), R(0.95, '800,00')]),
        Row([L(0.05, '06/11/2026'), L(0.15, 'EMPRESA FICTICIA'), R(0.75, '50,00'), R(0.95, '850,00')]),
        Row([L(0.05, '07/11/2026'), L(0.15, 'OUTRA LOJA'), R(0.75, '30,00')]),
      ]), today: DateTime(2026, 12, 2));
      expect(st.entries.map((e) => e.amount), [-200.0, 50.0, -30.0]);
      expect(st.entries.map((e) => e.confidence), [1.0, 1.0, lessThan(0.8)]);
    });

    test('descrição quebrada antes da linha do valor e data com "O" de OCR', () {
      final st = parseStatementText(page([
        Row([L(0.05, '05/11/2026')]),
        Row([L(0.15, 'COMPRA PARCELADA LOJA')]),
        Row([L(0.15, 'EXEMPLO CENTRO'), R(0.95, '-99,00')]),
        Row([L(0.05, 'O6/11/2026'), L(0.15, 'PADARIA'), R(0.95, '-5,00')]),
      ]), today: DateTime(2026, 12, 2));
      expect(st.entries.map((e) => e.description), ['COMPRA PARCELADA LOJA EXEMPLO CENTRO', 'PADARIA']);
      expect(st.entries.map((e) => e.date), [DateTime(2026, 11, 5), DateTime(2026, 11, 6)]);
      expect(st.entries[0].confidence, 1.0);
      expect(st.entries[1].confidence, lessThan(0.8));
    });

    test('"TOTAL PASS"/"Entradas Cinema" são movimento; traço da descrição longe do valor não é sinal', () {
      final st = parseStatementText(page([
        Row([L(0.05, '05/11/2026'), L(0.15, 'TOTAL PASS ACADEMIA'), R(0.95, '-99,90')]),
        Row([L(0.05, '05/11/2026'), L(0.15, 'Entradas Cinema Exemplo'), R(0.95, '-40,00')]),
        Row([L(0.05, '06/11/2026'), L(0.15, 'Pix recebido - FULANO -'), R(0.95, '10,00')]),
      ]), today: DateTime(2026, 12, 2));
      expect(st.entries.map((e) => e.amount), [-99.90, -40.0, 10.0]);
      expect(st.entries[2].description, 'Pix recebido - FULANO -');
    });

    test('sem período: ano deduzido por hoje, com aviso', () {
      final st = parseStatementText(page([
        Row([L(0.05, '20/12'), L(0.15, 'Compra loja exemplo'), R(0.95, '-10,00')]),
        Row([L(0.05, '02/01'), L(0.15, 'Compra loja exemplo'), R(0.95, '-11,00')]),
      ]), today: DateTime(2027, 1, 5));
      expect(st.entries.map((e) => e.date), [DateTime(2026, 12, 20), DateTime(2027, 1, 2)]);
      expect(st.warnings.where((w) => w.contains('ano')), hasLength(1));
    });

    test('lista vazia não quebra', () {
      final st = parseStatementText(const []);
      expect(st.entries, isEmpty);
      expect(st.bankId, isNull);
    });
  });

  group('detecção de perfil', () {
    List<String> textOf(List<List<Row>> pages) => groupIntoLines(buildFragments(pages)).map((l) => l.text).toList();

    test('maior score vence', () {
      String best(List<String> lines) {
        final scored = defaultBankProfiles.map((p) => (p.id, p.detect(lines))).toList()
          ..sort((a, b) => b.$2.compareTo(a.$2));
        return scored.first.$1;
      }

      expect(best(textOf(nubankContaPages)), 'nubank_checking');
      expect(best(textOf(nubankFaturaPages)), 'nubank_card');
      expect(best(textOf(itauContaPages)), 'itau_checking');
      expect(best(['Extrato', '05/11/2026 Compra 10,00']), 'generic');
    });

    test('scores ficam entre 0 e 1', () {
      for (final p in defaultBankProfiles) {
        for (final pages in [nubankContaPages, nubankFaturaPages, itauContaPages]) {
          expect(p.detect(textOf(pages)), inInclusiveRange(0, 1));
        }
      }
    });
  });
}
