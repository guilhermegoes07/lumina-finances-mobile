import '../models/transaction.dart';

/// Onde guardar, por transação-modelo, a data da última ocorrência gerada.
abstract class RecurrenceStateStore {
  Future<Map<String, String>> read();
  Future<void> write(Map<String, String> state);
}

/// Gera os lançamentos de transações recorrentes que já venceram.
///
/// A transação marcada como recorrente é o modelo (primeira ocorrência).
/// As ocorrências geradas são transações comuns, então editar ou excluir uma
/// delas afeta só ela. A data da última gerada fica no [RecurrenceStateStore],
/// por isso uma ocorrência excluída não volta. Desligar "recorrente" no modelo
/// para as próximas.
class RecurrenceService {
  /// Recorrentes que formam a mesma série (mesmo título, valor, categoria,
  /// tipo e frequência) viram um modelo só: o mais recente. Versões antigas
  /// do app não geravam nada, e muita gente marcava "recorrente" em cada
  /// aluguel digitado à mão; sem isso, cada um viraria uma série paralela.
  static List<Transaction> seriesTemplates(Iterable<Transaction> transactions) {
    final porSerie = <String, Transaction>{};
    for (final t in transactions) {
      if (!t.isRecurring || t.id == null) continue;
      final k = [
        t.title.trim().toLowerCase(),
        (t.amount * 100).round(),
        t.category,
        t.type,
        t.recurrenceFrequency,
      ].join('|');
      final atual = porSerie[k];
      if (atual == null ||
          t.date.isAfter(atual.date) ||
          (t.date == atual.date && t.id! > atual.id!)) {
        porSerie[k] = t;
      }
    }
    return porSerie.values.toList();
  }

  /// Limite por modelo e por execução (evita gerar milhares de diárias).
  static const maxPerRun = 400;

  static DateTime _addMonthsClamped(DateTime anchor, int months) {
    final y = anchor.year + (anchor.month - 1 + months) ~/ 12;
    final m = (anchor.month - 1 + months) % 12 + 1;
    final lastDay = DateTime(y, m + 1, 0).day;
    final d = anchor.day > lastDay ? lastDay : anchor.day;
    return DateTime(y, m, d);
  }

  /// k-ésima ocorrência depois do [anchor] (k >= 1).
  static DateTime occurrence(DateTime anchor, String freq, int k) {
    final a = DateTime(anchor.year, anchor.month, anchor.day);
    return switch (freq) {
      'daily' => DateTime(a.year, a.month, a.day + k),
      'weekly' => DateTime(a.year, a.month, a.day + 7 * k),
      'yearly' => _addMonthsClamped(a, 12 * k),
      _ => _addMonthsClamped(a, k), // monthly (padrão)
    };
  }

  /// Datas vencidas (até [today], inclusive) depois de [lastGenerated]
  /// (ou do próprio [anchor], se nunca gerou).
  static List<DateTime> dueDates(
      DateTime anchor, String freq, DateTime? lastGenerated, DateTime today) {
    final limit = DateTime(today.year, today.month, today.day);
    final after = lastGenerated ?? anchor;
    final out = <DateTime>[];
    for (var k = 1; out.length < maxPerRun; k++) {
      final d = occurrence(anchor, freq, k);
      if (d.isAfter(limit)) break;
      if (d.isAfter(after)) out.add(d);
    }
    return out;
  }

  static Transaction _occurrenceOf(Transaction t, DateTime d,
          {required String source}) =>
      Transaction(
        title: t.title,
        amount: t.amount,
        date: d,
        category: t.category,
        type: t.type,
        isRecurring: false,
        recurrenceFrequency: t.recurrenceFrequency,
        description: t.description,
        source: source,
        accountId: t.accountId,
        recurrenceOf: t.id,
      );

  /// Ocorrências futuras (depois de hoje) até o fim do mês daqui a [months]
  /// meses, calculadas e NUNCA gravadas (source 'projection', sem id). O
  /// lançamento de verdade só é criado por [generate] quando a data chega.
  static List<Transaction> project(
    List<Transaction> transactions, {
    required DateTime today,
    int months = 12,
    Map<String, String> state = const {},
  }) {
    final hoje = DateTime(today.year, today.month, today.day);
    final horizon = DateTime(hoje.year, hoje.month + months + 1, 0);
    final out = <Transaction>[];
    for (final t in seriesTemplates(transactions)) {
      final last = state['${t.id}'] == null
          ? null
          : DateTime.tryParse(state['${t.id}']!);
      final anchor = DateTime(t.date.year, t.date.month, t.date.day);
      var after = last ?? anchor;
      if (after.isBefore(hoje)) after = hoje;
      for (var k = 1; k <= maxPerRun; k++) {
        final d = occurrence(anchor, t.recurrenceFrequency, k);
        if (d.isAfter(horizon)) break;
        if (d.isAfter(after)) out.add(_occurrenceOf(t, d, source: 'projection'));
      }
    }
    out.sort((a, b) => a.date.compareTo(b.date));
    return out;
  }

  static String _fmt(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Cria as ocorrências vencidas e retorna quantas foram adicionadas.
  static Future<int> generate(
    TransactionModel model,
    RecurrenceStateStore store, {
    DateTime? now,
  }) async {
    final today = now ?? DateTime.now();
    final state = await store.read();
    final novas = <Transaction>[];
    var changed = false;

    for (final t in seriesTemplates(model.transactions)) {
      final key = '${t.id}';
      final last = state[key] == null ? null : DateTime.tryParse(state[key]!);
      final dates = dueDates(t.date, t.recurrenceFrequency, last, today);
      if (dates.isEmpty) continue;
      for (final d in dates) {
        novas.add(_occurrenceOf(t, d, source: 'recurrence'));
      }
      state[key] = _fmt(dates.last);
      changed = true;
    }

    if (!changed) return 0;
    final added = await model.addTransactions(novas);
    await store.write(state);
    return added;
  }
}
