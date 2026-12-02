import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lumina_finances/models/transaction.dart';
import 'package:lumina_finances/services/recurrence_service.dart';

class _MemStore implements RecurrenceStateStore {
  Map<String, String> data = {};
  @override
  Future<Map<String, String>> read() async => Map.of(data);
  @override
  Future<void> write(Map<String, String> v) async => data = Map.of(v);
}

const _e = 'a@teste.dev';

Future<TransactionModel> _model(List<Transaction> txs) async {
  SharedPreferences.setMockInitialValues({
    'users': jsonEncode([
      {'name': 'A', 'email': _e, 'passwordHash': '', 'profileType': 'Pessoal'}
    ]),
    'loggedUserEmail': _e,
    'transactions_$_e': txs.map((t) => jsonEncode(t.toMap())).toList(),
  });
  final m = TransactionModel();
  await m.loadTransactions();
  return m;
}

Transaction _rec(DateTime d, String freq, {bool recurring = true}) =>
    Transaction(
      id: 1,
      title: 'Aluguel',
      amount: 1000,
      date: d,
      category: 'Moradia',
      type: 'expense',
      isRecurring: recurring,
      recurrenceFrequency: freq,
    );

void main() {
  group('datas devidas', () {
    test('mensal mantém o dia e ajusta no fim do mês', () {
      expect(
        RecurrenceService.dueDates(
            DateTime(2026, 1, 31), 'monthly', null, DateTime(2026, 3, 31)),
        [DateTime(2026, 2, 28), DateTime(2026, 3, 31)],
      );
    });
    test('semanal a partir da última gerada', () {
      expect(
        RecurrenceService.dueDates(DateTime(2026, 11, 1), 'weekly',
            DateTime(2026, 11, 8), DateTime(2026, 11, 22)),
        [DateTime(2026, 11, 15), DateTime(2026, 11, 22)],
      );
    });
    test('anual e diária', () {
      expect(
          RecurrenceService.dueDates(
              DateTime(2024, 2, 29), 'yearly', null, DateTime(2026, 3, 1)),
          [DateTime(2025, 2, 28), DateTime(2026, 2, 28)]);
      expect(
          RecurrenceService.dueDates(
                  DateTime(2026, 12, 1), 'daily', null, DateTime(2026, 12, 4))
              .length,
          3);
    });
    test('nunca passa do limite por execução', () {
      expect(
          RecurrenceService.dueDates(
                  DateTime(2000, 1, 1), 'daily', null, DateTime(2026, 1, 1))
              .length,
          RecurrenceService.maxPerRun);
    });
  });

  group('geração', () {
    test('cria as ocorrências vencidas uma vez só', () async {
      final m = await _model([_rec(DateTime(2026, 10, 15), 'monthly')]);
      final store = _MemStore();
      final now = DateTime(2026, 12, 20);

      expect(await RecurrenceService.generate(m, store, now: now), 2);
      expect(await RecurrenceService.generate(m, store, now: now), 0);
      expect(m.transactions, hasLength(3));
      final geradas = m.transactions.where((t) => !t.isRecurring);
      expect(geradas.map((t) => t.date),
          unorderedEquals([DateTime(2026, 11, 15), DateTime(2026, 12, 15)]));
    });

    test('ocorrência editada ou excluída não volta', () async {
      final m = await _model([_rec(DateTime(2026, 11, 15), 'monthly')]);
      final store = _MemStore();
      await RecurrenceService.generate(m, store, now: DateTime(2026, 12, 20));
      final gerada = m.transactions.firstWhere((t) => !t.isRecurring);
      await m.deleteTransaction(gerada.id!);

      expect(
          await RecurrenceService.generate(m, store,
              now: DateTime(2026, 12, 21)),
          0);
    });

    test('desligar a recorrência para as próximas', () async {
      final m = await _model(
          [_rec(DateTime(2026, 10, 15), 'monthly', recurring: false)]);
      expect(
          await RecurrenceService.generate(m, _MemStore(),
              now: DateTime(2026, 12, 20)),
          0);
    });
  });
}
