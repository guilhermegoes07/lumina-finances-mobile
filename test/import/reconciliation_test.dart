import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/import/reconciliation.dart';
import 'package:lumina_finances/import/statement_model.dart';

ParsedEntry _e(double amount, {double? bal}) =>
    ParsedEntry(date: DateTime(2026, 11, 1), description: 'x', amount: amount, balanceAfter: bal);

void main() {
  group('reconcile conta corrente', () {
    test('ok: saldo anterior + movimentos = saldo final (sem erro de float)', () {
      final st = ParsedStatement(
        source: StatementSource.pdfText,
        openingBalance: 1000.10,
        closingBalance: 1000.40,
        entries: [_e(0.1), _e(0.2), _e(-0.0)],
      );
      final r = reconcile(st);
      expect(r.checked, isTrue);
      expect(r.ok, isTrue);
      expect(r.expected, closeTo(1000.40, 1e-9));
      expect(r.found, closeTo(1000.40, 1e-9));
      expect(r.difference, closeTo(0, 1e-9));
    });

    test('diferença: falta um movimento', () {
      final st = ParsedStatement(
        source: StatementSource.pdfText,
        openingBalance: 1000,
        closingBalance: 900,
        entries: [_e(-50)],
      );
      final r = reconcile(st);
      expect(r.checked, isTrue);
      expect(r.ok, isFalse);
      expect(r.expected, 900);
      expect(r.found, 950);
      expect(r.difference, closeTo(50, 1e-9));
    });

    test('sem saldos: não confere', () {
      final r = reconcile(ParsedStatement(source: StatementSource.csv, closingBalance: 10, entries: [_e(1)]));
      expect(r.checked, isFalse);
      expect(r.ok, isFalse);
    });
  });

  group('reconcile fatura', () {
    test('compras − créditos = total da fatura', () {
      final st = ParsedStatement(
        source: StatementSource.pdfText,
        kind: StatementKind.creditCard,
        closingBalance: 111.45,
        entries: [_e(-23.45), _e(-100), _e(12)],
      );
      final r = reconcile(st);
      expect(r.checked, isTrue);
      expect(r.ok, isTrue);
      expect(r.found, closeTo(111.45, 1e-9));
    });

    test('fatura anterior entra na conta quando o pagamento dela está nos lançamentos', () {
      final st = ParsedStatement(
        source: StatementSource.pdfText,
        kind: StatementKind.creditCard,
        previousBalance: 900,
        closingBalance: 375.95,
        entries: [_e(-385.95), _e(900), _e(10)],
      );
      final r = reconcile(st);
      expect(r.ok, isTrue, reason: '$r');
      expect(r.found, closeTo(375.95, 1e-9));
    });

    test('fatura com diferença e fatura sem total', () {
      final st = ParsedStatement(
        source: StatementSource.pdfText,
        kind: StatementKind.creditCard,
        closingBalance: 200,
        entries: [_e(-23.45)],
      );
      expect(reconcile(st).ok, isFalse);
      expect(reconcile(st).difference, closeTo(-176.55, 1e-9));
      final semTotal = ParsedStatement(
        source: StatementSource.pdfText,
        kind: StatementKind.creditCard,
        entries: [_e(-1)],
      );
      expect(reconcile(semTotal).checked, isFalse);
    });
  });

  group('firstBalanceMismatch', () {
    test('acha a primeira linha cujo saldo não bate', () {
      final entries = [
        _e(-50, bal: 950),
        _e(-20), // saldo só no fim do dia
        _e(-30, bal: 900),
        _e(100, bal: 1100), // deveria ser 1000: valor lido errado aqui
        _e(-10, bal: 1090),
      ];
      final m = firstBalanceMismatch(entries, openingBalance: 1000)!;
      expect(m.index, 3);
      expect(m.expectedBalance, closeTo(1000, 1e-9));
      expect(m.printedBalance, 1100);
    });

    test('sem saldo anterior começa no primeiro saldo impresso', () {
      final entries = [_e(-50, bal: 950), _e(-20, bal: 930)];
      expect(firstBalanceMismatch(entries), isNull);
      expect(firstBalanceMismatch([_e(-50, bal: 950), _e(-20, bal: 940)])!.index, 1);
    });

    test('saldo anterior errado aponta a linha 0', () {
      expect(firstBalanceMismatch([_e(-50, bal: 950)], openingBalance: 999)!.index, 0);
    });
  });
}
