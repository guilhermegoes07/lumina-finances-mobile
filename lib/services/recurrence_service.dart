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

    for (final t in model.transactions) {
      if (!t.isRecurring || t.id == null) continue;
      final key = '${t.id}';
      final last = state[key] == null ? null : DateTime.tryParse(state[key]!);
      final dates = dueDates(t.date, t.recurrenceFrequency, last, today);
      if (dates.isEmpty) continue;
      for (final d in dates) {
        novas.add(Transaction(
          title: t.title,
          amount: t.amount,
          date: d,
          category: t.category,
          type: t.type,
          isRecurring: false,
          recurrenceFrequency: t.recurrenceFrequency,
          description: t.description,
        ));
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
