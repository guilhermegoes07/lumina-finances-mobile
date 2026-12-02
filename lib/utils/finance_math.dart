/// Variação percentual de [previous] para [current].
///
/// Usa o valor absoluto do mês anterior no denominador, para que sair de
/// -100 para +50 apareça como melhora (+150%), não como -150%.
/// Retorna null quando não há base de comparação (anterior = 0).
double? percentChange(double previous, double current) {
  if (previous == 0) return null;
  return (current - previous) / previous.abs() * 100;
}

/// Texto da variação: "+12,5%", "-3,0%" ou "—" quando não há base.
String formatPercentChange(double? pct) {
  if (pct == null) return '—';
  final s = pct.abs().toStringAsFixed(1).replaceAll('.', ',');
  return pct >= 0 ? '+$s%' : '-$s%';
}

/// "1 transação" / "3 transações".
String pluralTransacoes(int n) => n == 1 ? '1 transação' : '$n transações';
