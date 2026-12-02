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

/// Limites do eixo Y de um gráfico: sempre incluem o zero, têm 10% de
/// margem e nunca ficam com faixa (nem intervalo de grade) zero — intervalo
/// zero faz o fl_chart lançar em debug e entrar em laço infinito em release.
({double minY, double maxY, double interval}) chartBounds(
    Iterable<double> values) {
  var minY = 0.0;
  var maxY = 0.0;
  for (final v in values) {
    if (!v.isFinite) continue;
    if (v < minY) minY = v;
    if (v > maxY) maxY = v;
  }
  minY *= 1.1;
  maxY *= 1.1;
  if (maxY - minY < 1e-9) {
    maxY = minY + 1;
  }
  return (minY: minY, maxY: maxY, interval: (maxY - minY) / 5);
}

/// "1 mês", "2 meses", "1 ano", "1 ano e 1 mês", "2 anos e 3 meses".
/// Arredonda para cima ([months] fracionário conta o mês inteiro).
String formatMonthsDuration(double months) {
  final total = months <= 0 ? 0 : months.ceil();
  final anos = total ~/ 12;
  final meses = total % 12;
  String a(int n) => n == 1 ? '1 ano' : '$n anos';
  String m(int n) => n == 1 ? '1 mês' : '$n meses';
  if (anos > 0 && meses > 0) return '${a(anos)} e ${m(meses)}';
  if (anos > 0) return a(anos);
  return m(meses);
}
