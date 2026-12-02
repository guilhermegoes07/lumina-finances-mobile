import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/import/csv_parser.dart';
import 'package:lumina_finances/import/statement_model.dart';

String _fixture(String name) => File('test/import/fixtures/$name').readAsStringSync();

void main() {
  group('detecção de separador e leitura de linhas', () {
    test('separadores', () {
      expect(CsvParser.detectDelimiter(_fixture('nubank_conta.csv')), ',');
      expect(CsvParser.detectDelimiter(_fixture('generico_ptbr.csv')), ';');
      expect(CsvParser.detectDelimiter(_fixture('generico_credito_debito.tsv')), '\t');
    });

    test('aspas, aspas escapadas, CRLF, linha vazia e BOM', () {
      final rows = CsvParser.parseRows('﻿${_fixture('generico_ptbr.csv')}');
      expect(rows, hasLength(4));
      expect(rows[0], ['Data', 'Descrição', 'Valor']);
      expect(rows[2], ['10/11/2026', 'Aluguel; apto "101"', '-1.234,56']);
    });

    test('quebra de linha dentro de aspas', () {
      final rows = CsvParser.parseRows('a,b\n1,"x\ny"\n', delimiter: ',');
      expect(rows, [
        ['a', 'b'],
        ['1', 'x\ny'],
      ]);
    });
  });

  group('guessMapping', () {
    test('Nubank conta', () {
      final rows = CsvParser.parseRows(_fixture('nubank_conta.csv'));
      final m = CsvParser.guessMapping(rows.first, rows.skip(1).toList())!;
      expect([m.dateColumn, m.amountColumn, m.idColumn, m.descriptionColumn], [0, 1, 2, 3]);
      expect(m.dateFormat, 'dd/MM/yyyy');
      expect(m.decimalSeparator, '.');
      expect(m.invertSign, isFalse);
      expect(m.bankId, 'nubank');
      expect(m.kind, StatementKind.checking);
    });

    test('Nubank cartão', () {
      final rows = CsvParser.parseRows(_fixture('nubank_cartao.csv'));
      final m = CsvParser.guessMapping(rows.first, rows.skip(1).toList())!;
      expect([m.dateColumn, m.descriptionColumn, m.amountColumn], [0, 1, 2]);
      expect(m.dateFormat, 'yyyy-MM-dd');
      expect(m.invertSign, isTrue);
      expect(m.kind, StatementKind.creditCard);
      expect(m.bankId, 'nubank');
    });

    test('genérico pt-BR e colunas crédito/débito', () {
      var rows = CsvParser.parseRows(_fixture('generico_ptbr.csv'));
      var m = CsvParser.guessMapping(rows.first, rows.skip(1).toList())!;
      expect([m.dateColumn, m.descriptionColumn, m.amountColumn], [0, 1, 2]);
      expect(m.decimalSeparator, ',');
      expect(m.bankId, isNull);

      rows = CsvParser.parseRows(_fixture('generico_credito_debito.tsv'));
      m = CsvParser.guessMapping(rows.first, rows.skip(1).toList())!;
      expect(m.amountColumn, isNull);
      expect([m.creditColumn, m.debitColumn, m.balanceColumn], [2, 3, 4]);
    });

    test('sem cabeçalho: deduz pelo conteúdo', () {
      final rows = [
        ['05/11/2026', 'Mercado Exemplo', '-12,50'],
        ['06/11/2026', 'Posto Teste', '-100,00'],
      ];
      final m = CsvParser.guessMapping(rows.first, rows)!;
      expect(m.hasHeader, isFalse);
      expect([m.dateColumn, m.descriptionColumn, m.amountColumn], [0, 1, 2]);
    });

    test('colunas irreconhecíveis devolvem null', () {
      expect(CsvParser.guessMapping(['a', 'b'], [
        ['x', 'y'],
      ]), isNull);
    });

    test('mapeamento ida e volta em JSON', () {
      const m = CsvColumnMapping(
        dateColumn: 0,
        descriptionColumn: 3,
        amountColumn: 1,
        idColumn: 2,
        dateFormat: 'dd/MM/yyyy',
        decimalSeparator: '.',
        bankId: 'nubank',
        kind: StatementKind.creditCard,
        invertSign: true,
      );
      final back = CsvColumnMapping.fromJson(jsonDecode(jsonEncode(m.toJson())) as Map<String, Object?>);
      expect(back.toJson(), m.toJson());
      expect(back.kind, StatementKind.creditCard);
    });
  });

  group('parse', () {
    test('Nubank conta: sinal, ponto decimal, Identificador → externalId', () {
      final st = CsvParser.parse(_fixture('nubank_conta.csv'));
      expect(st.source, StatementSource.csv);
      expect(st.bankId, 'nubank');
      expect(st.entries.map((e) => e.amount), [-45.90, 1500.0, -1234.5]);
      expect(st.entries[1].description, startsWith('Transferência recebida pelo Pix - FULANO'));
      expect(st.entries[0].externalId, '00000000-0000-4000-8000-000000000001');
      expect(st.entries[0].date, DateTime(2026, 11, 1));
      expect(st.periodStart, DateTime(2026, 11, 1));
      expect(st.periodEnd, DateTime(2026, 11, 5));
      expect(st.warnings, isEmpty);
    });

    test('Nubank cartão: compra vira saída, pagamento e estorno viram entrada, parcela', () {
      final st = CsvParser.parse(_fixture('nubank_cartao.csv'));
      expect(st.kind, StatementKind.creditCard);
      expect(st.entries.map((e) => e.amount), [-23.45, -100.0, 500.0, 12.0]);
      expect(st.entries[1].installment, 3);
      expect(st.entries[1].installments, 10);
      expect(st.entries[0].date, DateTime(2026, 11, 5));
    });

    test('genérico pt-BR com 1.234,56 e ano de 2 dígitos', () {
      final st = CsvParser.parse(_fixture('generico_ptbr.csv'));
      expect(st.entries.map((e) => e.amount), [5000.0, -1234.56, -89.90]);
      expect(st.entries[2].date, DateTime(2026, 11, 15));
      expect(st.entries[1].description, 'Aluguel; apto "101"');
    });

    test('crédito/débito, saldo por linha, SALDO ANTERIOR e linha inválida', () {
      final st = CsvParser.parse(_fixture('generico_credito_debito.tsv'));
      expect(st.openingBalance, 1000.0);
      expect(st.entries.map((e) => e.amount), [200.0, -15.0]);
      expect(st.entries.map((e) => e.balanceAfter), [1200.0, 1185.0]);
      expect(st.closingBalance, 1185.0);
      expect(st.warnings.single, allOf(contains('Linha 5'), contains('data')));
    });

    test('mapeamento salvo é usado em vez do palpite', () {
      const m = CsvColumnMapping(
        dateColumn: 0,
        descriptionColumn: 1,
        amountColumn: 2,
        dateFormat: 'yyyy-MM-dd',
        decimalSeparator: '.',
      );
      final st = CsvParser.parse(_fixture('nubank_cartao.csv'), mapping: m);
      expect(st.entries.first.amount, 23.45);
      expect(st.kind, StatementKind.checking);
    });

    test('CSV ilegível lança exceção em pt-BR', () {
      expect(
        () => CsvParser.parse('foo,bar\nbaz,qux\n'),
        throwsA(isA<StatementParseException>().having((e) => e.message, 'message', contains('colunas'))),
      );
      expect(() => CsvParser.parse('   '), throwsA(isA<StatementParseException>()));
    });
  });
}
