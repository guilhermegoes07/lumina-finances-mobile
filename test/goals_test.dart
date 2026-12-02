import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/models/financial_goal.dart';

FinancialGoal _g({DateTime? deadline, double current = 0, double target = 1000}) =>
    FinancialGoal(
      name: 'Viagem',
      targetAmount: target,
      currentAmount: current,
      deadline: deadline,
    );

void main() {
  final agora = DateTime(2026, 12, 2, 15, 30);

  test('prazo amanhã é 1 dia, não "Último dia"', () {
    final g = _g(deadline: DateTime(2026, 12, 3));
    expect(g.daysLeftFrom(agora), 1);
  });
  test('prazo em 10 dias conta 10', () {
    expect(_g(deadline: DateTime(2026, 12, 12)).daysLeftFrom(agora), 10);
  });
  test('prazo hoje é 0 e ontem é negativo', () {
    expect(_g(deadline: DateTime(2026, 12, 2)).daysLeftFrom(agora), 0);
    expect(_g(deadline: DateTime(2026, 12, 1)).daysLeftFrom(agora), -1);
  });
  test('sem prazo é null', () {
    expect(_g().daysLeftFrom(agora), isNull);
    expect(_g().daysLeftText, 'Sem prazo');
  });
  test('contribuição limitada ao que falta', () {
    final g = _g(current: 90, target: 100);
    expect(g.cappedContribution(50), 10);
    expect(g.cappedContribution(-5), 0);
  });
}
