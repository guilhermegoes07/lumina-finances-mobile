import '../models/transaction.dart';
import 'ledger.dart';

/// Saídas de uma categoria num período.
class CategoryTotal {
  final String category;

  /// Tudo do período (já aconteceu + agendado).
  final double total;

  /// Parte agendada (data depois de hoje), incluída em [total].
  final double scheduled;
  final int count;

  /// Fração do total de saídas do período (0..1).
  final double share;

  /// Mesma categoria no período anterior de mesmo tamanho.
  final double previous;

  const CategoryTotal({
    required this.category,
    required this.total,
    required this.scheduled,
    required this.count,
    required this.share,
    required this.previous,
  });

  /// Variação percentual em relação ao período anterior (12,5 = +12,5%;
  /// null sem base), no mesmo formato de `percentChange`.
  double? get change =>
      previous == 0 ? null : (total - previous) / previous.abs() * 100;
}

class CategoryBreakdown {
  final DateTime from;
  final DateTime to;
  final double total;
  final double previousTotal;

  /// Do maior para o menor gasto.
  final List<CategoryTotal> categories;

  /// Categorias com gasto no período anterior e nenhum neste.
  final List<String> droppedCategories;

  const CategoryBreakdown({
    required this.from,
    required this.to,
    required this.total,
    required this.previousTotal,
    required this.categories,
    required this.droppedCategories,
  });
}

bool _inRange(Transaction t, DateTime from, DateTime to) {
  final d = dateOnly(t.date);
  return !d.isBefore(dateOnly(from)) && !d.isAfter(dateOnly(to));
}

/// Período anterior com o mesmo número de meses (o app trabalha por mês).
(DateTime, DateTime) previousPeriod(DateTime from, DateTime to) {
  final meses = (to.year - from.year) * 12 + to.month - from.month + 1;
  final ini = DateTime(from.year, from.month - meses, 1);
  final fim = DateTime(from.year, from.month, 0);
  return (ini, fim);
}

/// Saídas por categoria entre [from] e [to] (inclusive), com comparação com o
/// período anterior de mesmo tamanho.
CategoryBreakdown categoryBreakdown(
  List<Transaction> transactions, {
  required DateTime from,
  required DateTime to,
  DateTime? today,
}) {
  final hoje = dateOnly(today ?? DateTime.now());
  final (pFrom, pTo) = previousPeriod(from, to);
  final totais = <String, double>{};
  final agendados = <String, double>{};
  final contagem = <String, int>{};
  final anteriores = <String, double>{};

  for (final t in transactions) {
    if (t.type != 'expense') continue;
    if (_inRange(t, from, to)) {
      totais[t.category] = (totais[t.category] ?? 0) + t.amount;
      contagem[t.category] = (contagem[t.category] ?? 0) + 1;
      if (dateOnly(t.date).isAfter(hoje)) {
        agendados[t.category] = (agendados[t.category] ?? 0) + t.amount;
      }
    } else if (_inRange(t, pFrom, pTo)) {
      anteriores[t.category] = (anteriores[t.category] ?? 0) + t.amount;
    }
  }

  final total = totais.values.fold(0.0, (a, b) => a + b);
  final categorias = [
    for (final e in totais.entries)
      CategoryTotal(
        category: e.key,
        total: e.value,
        scheduled: agendados[e.key] ?? 0,
        count: contagem[e.key] ?? 0,
        share: total == 0 ? 0 : e.value / total,
        previous: anteriores[e.key] ?? 0,
      ),
  ]..sort((a, b) => b.total.compareTo(a.total));

  return CategoryBreakdown(
    from: from,
    to: to,
    total: total,
    previousTotal: anteriores.values.fold(0.0, (a, b) => a + b),
    categories: categorias,
    droppedCategories: [
      for (final c in anteriores.keys)
        if (!totais.containsKey(c)) c,
    ]..sort(),
  );
}

/// Saídas de [category] no período, mais recentes primeiro.
List<Transaction> transactionsOfCategory(
  List<Transaction> transactions,
  String category, {
  required DateTime from,
  required DateTime to,
}) =>
    transactions
        .where((t) =>
            t.type == 'expense' &&
            t.category == category &&
            _inRange(t, from, to))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));

class MonthTotal {
  final DateTime month;
  final double total;
  const MonthTotal(this.month, this.total);
}

/// Total de [category] em cada um dos [months] meses terminando em [end].
List<MonthTotal> categoryMonthlyHistory(
  List<Transaction> transactions,
  String category, {
  required DateTime end,
  int months = 6,
}) {
  final out = <MonthTotal>[];
  for (var i = months - 1; i >= 0; i--) {
    final m = DateTime(end.year, end.month - i);
    final fim = DateTime(m.year, m.month + 1, 0);
    final soma = transactions
        .where((t) =>
            t.type == 'expense' && t.category == category && _inRange(t, m, fim))
        .fold(0.0, (a, t) => a + t.amount);
    out.add(MonthTotal(m, soma));
  }
  return out;
}
