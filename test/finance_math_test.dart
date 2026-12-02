import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/utils/finance_math.dart';

void main() {
  test('melhora a partir de mês negativo é positiva', () {
    expect(percentChange(-100, 50), closeTo(150, 1e-9));
  });
  test('piora a partir de mês positivo é negativa', () {
    expect(percentChange(200, 100), closeTo(-50, 1e-9));
  });
  test('sem base de comparação retorna null', () {
    expect(percentChange(0, 100), isNull);
    expect(formatPercentChange(null), '—');
  });
  test('formato pt-BR', () {
    expect(formatPercentChange(12.34), '+12,3%');
    expect(formatPercentChange(-3), '-3,0%');
  });
  test('plural', () {
    expect(pluralTransacoes(1), '1 transação');
    expect(pluralTransacoes(2), '2 transações');
  });
}
