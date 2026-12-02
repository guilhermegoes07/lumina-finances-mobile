// Conferência dos totais do extrato: o que foi lido fecha com o que o banco
// imprimiu?

import 'statement_model.dart';

class ReconciliationResult {
  /// Havia saldos/total impressos para conferir.
  final bool checked;

  /// Fechou dentro da tolerância. Só tem sentido com [checked].
  final bool ok;

  /// Valor impresso pelo banco: saldo final (conta) ou total da fatura.
  final double expected;

  /// Valor calculado a partir do que foi lido.
  final double found;

  /// found − expected.
  final double difference;

  const ReconciliationResult({
    required this.checked,
    required this.ok,
    required this.expected,
    required this.found,
    required this.difference,
  });

  @override
  String toString() =>
      'ReconciliationResult(checked: $checked, ok: $ok, expected: $expected, found: $found, diff: $difference)';
}

int _cents(double v) => (v * 100).round();

/// Conta corrente: saldo anterior + soma dos movimentos = saldo final.
/// Cartão: soma das compras − pagamentos/estornos = total da fatura
/// (compras são negativas no contrato, então é −soma dos valores), somando
/// [ParsedStatement.previousBalance] quando impresso (o pagamento da fatura
/// anterior aparece entre os lançamentos).
/// Sem os saldos/total necessários, devolve `checked: false`.
ReconciliationResult reconcile(ParsedStatement s, {double tolerance = 0.01}) {
  final sum = s.entries.fold<int>(0, (a, e) => a + _cents(e.amount));
  final tol = _cents(tolerance);
  if (s.kind == StatementKind.creditCard) {
    final prev = s.previousBalance;
    final found = (prev == null ? 0 : _cents(prev)) - sum;
    final total = s.closingBalance;
    if (total == null) {
      return ReconciliationResult(checked: false, ok: false, expected: 0, found: found / 100, difference: 0);
    }
    final diff = found - _cents(total);
    return ReconciliationResult(
      checked: true,
      ok: diff.abs() <= tol,
      expected: _cents(total) / 100,
      found: found / 100,
      difference: diff / 100,
    );
  }
  final opening = s.openingBalance, closing = s.closingBalance;
  if (opening == null || closing == null) {
    return ReconciliationResult(
      checked: false,
      ok: false,
      expected: closing ?? 0,
      found: ((opening == null ? 0 : _cents(opening)) + sum) / 100,
      difference: 0,
    );
  }
  final found = _cents(opening) + sum;
  final diff = found - _cents(closing);
  return ReconciliationResult(
    checked: true,
    ok: diff.abs() <= tol,
    expected: _cents(closing) / 100,
    found: found / 100,
    difference: diff / 100,
  );
}

/// Primeira linha em que o saldo impresso não bate com o anterior + valor.
class BalanceMismatch {
  /// Índice em `entries`.
  final int index;

  /// Saldo que a linha deveria mostrar pelo cálculo.
  final double expectedBalance;

  /// Saldo impresso na linha.
  final double printedBalance;

  const BalanceMismatch(this.index, this.expectedBalance, this.printedBalance);

  @override
  String toString() => 'BalanceMismatch(#$index, esperado $expectedBalance, impresso $printedBalance)';
}

/// Percorre os movimentos acumulando o saldo e devolve a primeira linha cujo
/// [ParsedEntry.balanceAfter] diverge — normalmente é a linha com valor ou
/// sinal lido errado. Linhas sem saldo impresso só acumulam. Sem
/// [openingBalance], o cálculo começa no primeiro saldo impresso.
BalanceMismatch? firstBalanceMismatch(
  List<ParsedEntry> entries, {
  double? openingBalance,
  double tolerance = 0.01,
}) {
  int? running = openingBalance == null ? null : _cents(openingBalance);
  final tol = _cents(tolerance);
  for (var i = 0; i < entries.length; i++) {
    final e = entries[i];
    if (running != null) running += _cents(e.amount);
    final printed = e.balanceAfter;
    if (printed == null) continue;
    if (running != null && (running - _cents(printed)).abs() > tol) {
      return BalanceMismatch(i, running / 100, printed);
    }
    running = _cents(printed);
  }
  return null;
}
