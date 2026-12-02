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

  group('chartBounds', () {
    test('só despesas (todos negativos) não gera intervalo zero', () {
      final b = chartBounds([-100, -50]);
      expect(b.interval, greaterThan(0));
      expect(b.maxY, greaterThan(b.minY));
      expect(b.minY, lessThanOrEqualTo(-100));
    });
    test('todos zero', () {
      final b = chartBounds([0, 0]);
      expect(b.interval, greaterThan(0));
      expect(b.maxY, greaterThan(b.minY));
    });
    test('positivos e negativos cobrem a faixa com margem', () {
      final b = chartBounds([-100, 200]);
      expect(b.minY, lessThan(-100));
      expect(b.maxY, greaterThan(200));
      expect(b.interval, closeTo((b.maxY - b.minY) / 5, 1e-9));
    });
  });

  test('duração em meses/anos em pt-BR', () {
    expect(formatMonthsDuration(1), '1 mês');
    expect(formatMonthsDuration(0.4), '1 mês');
    expect(formatMonthsDuration(23.5), '2 anos');
    expect(formatMonthsDuration(13), '1 ano e 1 mês');
    expect(formatMonthsDuration(27), '2 anos e 3 meses');
  });
}
