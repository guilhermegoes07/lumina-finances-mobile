import '../models/transaction.dart';

/// Data sem hora.
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Último dia do mês de [d].
DateTime endOfMonth(DateTime d) => DateTime(d.year, d.month + 1, 0);

/// "Eu tinha R$ [amount] no começo do dia [date]".
///
/// Lançamentos anteriores a [date] continuam no histórico e nos relatórios,
/// mas não entram no saldo (já estão contidos no valor informado). O saldo
/// inicial também não conta como entrada de nenhum mês.
class OpeningBalance {
  final double amount;
  final DateTime date;

  OpeningBalance({required this.amount, required DateTime date})
      : date = dateOnly(date);

  Map<String, Object?> toJson() => {
        'amount': amount,
        'date': date.toIso8601String().substring(0, 10),
      };

  /// Aceita também o formato antigo (só o número), tratado como saldo no
  /// início de 1970: vale para todo o histórico.
  static OpeningBalance? fromJson(Object? j) {
    if (j is num) {
      return OpeningBalance(amount: j.toDouble(), date: DateTime(1970));
    }
    if (j is! Map) return null;
    final amount = j['amount'];
    final date = DateTime.tryParse('${j['date']}');
    if (amount is! num || date == null) return null;
    return OpeningBalance(amount: amount.toDouble(), date: date);
  }
}

class MonthSummary {
  final double realizedIncome;
  final double realizedExpense;

  /// Agendados (data futura) e ocorrências recorrentes projetadas.
  final double scheduledIncome;
  final double scheduledExpense;

  const MonthSummary({
    this.realizedIncome = 0,
    this.realizedExpense = 0,
    this.scheduledIncome = 0,
    this.scheduledExpense = 0,
  });

  double get income => realizedIncome + scheduledIncome;
  double get expense => realizedExpense + scheduledExpense;
  double get result => income - expense;
  double get realizedResult => realizedIncome - realizedExpense;
  bool get hasScheduled => scheduledIncome != 0 || scheduledExpense != 0;
}

class BalancePoint {
  final DateTime month;
  final double balance;

  /// O fim do mês ainda não chegou: o valor inclui agendados/projeções.
  final bool projected;

  const BalancePoint(this.month, this.balance, {required this.projected});
}

/// Visão do dinheiro no tempo: o que já aconteceu (até hoje) e o que está
/// agendado. Lançamento com data futura é "agendado": não entra no saldo de
/// hoje e passa a contar sozinho quando a data chega.
class Ledger {
  Ledger({
    required DateTime today,
    required List<Transaction> transactions,
    this.opening,
    this.projections = const [],
  })  : today = dateOnly(today),
        transactions = List.unmodifiable(transactions);

  final DateTime today;
  final List<Transaction> transactions;
  final OpeningBalance? opening;

  /// Ocorrências recorrentes futuras calculadas (não gravadas).
  final List<Transaction> projections;

  bool isScheduled(Transaction t) => dateOnly(t.date).isAfter(today);

  bool _countsForBalance(Transaction t) {
    final o = opening;
    return o == null || !dateOnly(t.date).isBefore(o.date);
  }

  double get _openingAmount => opening?.amount ?? 0;

  /// Agendados gravados, do mais próximo para o mais distante.
  List<Transaction> get scheduled =>
      transactions.where(isScheduled).toList()
        ..sort((a, b) => a.date.compareTo(b.date));

  /// Agendados + projeções recorrentes nos próximos [days] dias.
  List<Transaction> upcoming({int days = 60}) {
    final limit = today.add(Duration(days: days));
    return [...scheduled, ...projections]
        .where((t) => isScheduled(t) && !dateOnly(t.date).isAfter(limit))
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  /// Saldo no fim do dia [day] considerando o que já aconteceu até lá.
  double balanceAt(DateTime day, {bool includeProjections = false}) {
    final d = dateOnly(day);
    final source = includeProjections
        ? [...transactions, ...projections]
        : transactions;
    return source
        .where((t) => _countsForBalance(t) && !dateOnly(t.date).isAfter(d))
        .fold(_openingAmount, (sum, t) => sum + t.signedAmount);
  }

  /// Saldo de hoje: só o que tem data até hoje.
  double get currentBalance => balanceAt(today);

  /// Saldo previsto no último dia do mês corrente.
  double get projectedEndOfMonth =>
      balanceAt(endOfMonth(today), includeProjections: true);

  /// Novo valor do saldo inicial ao mover a data para [newDate], mantendo o
  /// saldo de hoje (usado ao importar histórico mais antigo).
  double rebasedOpeningAmount(DateTime newDate) {
    final d = dateOnly(newDate);
    final movimentos = transactions
        .where((t) =>
            !dateOnly(t.date).isBefore(d) && !dateOnly(t.date).isAfter(today))
        .fold(0.0, (sum, t) => sum + t.signedAmount);
    return currentBalance - movimentos;
  }

  MonthSummary month(int year, int month) {
    var ri = 0.0, re = 0.0, si = 0.0, se = 0.0;
    for (final t in [...transactions, ...projections]) {
      if (t.date.year != year || t.date.month != month) continue;
      final futuro = isScheduled(t);
      if (t.isIncome) {
        futuro ? si += t.amount : ri += t.amount;
      } else {
        futuro ? se += t.amount : re += t.amount;
      }
    }
    return MonthSummary(
      realizedIncome: ri,
      realizedExpense: re,
      scheduledIncome: si,
      scheduledExpense: se,
    );
  }

  /// Saldo no fim de cada mês de [from] até [to] (inclusive); no mês
  /// corrente, o saldo de hoje.
  ///
  /// Ordena uma vez e acumula (O(n log n)), para aguentar anos de histórico.
  List<BalancePoint> monthEndSeries(DateTime from, DateTime to) {
    List<Transaction> ordenar(Iterable<Transaction> ts) =>
        ts.where(_countsForBalance).toList()
          ..sort((a, b) => a.date.compareTo(b.date));
    final reais = ordenar(transactions);
    final projetadas = ordenar(projections);
    var iReal = 0, iProj = 0;
    var saldoReal = _openingAmount;
    var somaProj = 0.0;

    final out = <BalancePoint>[];
    var m = DateTime(from.year, from.month);
    final last = DateTime(to.year, to.month);
    while (!m.isAfter(last)) {
      final fim = endOfMonth(m);
      while (iReal < reais.length && !dateOnly(reais[iReal].date).isAfter(fim)) {
        saldoReal += reais[iReal++].signedAmount;
      }
      while (iProj < projetadas.length &&
          !dateOnly(projetadas[iProj].date).isAfter(fim)) {
        somaProj += projetadas[iProj++].signedAmount;
      }
      // Mês corrente: o ponto é o saldo de hoje (real). Meses seguintes:
      // previsão com agendados e recorrências.
      final corrente = m.year == today.year && m.month == today.month;
      final projected = fim.isAfter(today) && !corrente;
      final double valor;
      if (corrente) {
        valor = balanceAt(today);
      } else {
        valor = projected ? saldoReal + somaProj : saldoReal;
      }
      out.add(BalancePoint(m, valor, projected: projected));
      m = DateTime(m.year, m.month + 1);
    }
    return out;
  }

  /// Meses com algum lançamento (gravado), do mais antigo ao mais recente.
  List<DateTime> get monthsWithActivity {
    final set = <DateTime>{
      for (final t in transactions) DateTime(t.date.year, t.date.month)
    };
    return set.toList()..sort();
  }
}
