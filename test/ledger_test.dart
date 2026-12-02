import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/finance/ledger.dart';
import 'package:lumina_finances/models/transaction.dart';
import 'package:lumina_finances/services/recurrence_service.dart';

import 'helpers/seed.dart';

Transaction _t(DateTime d, double v,
        {String type = 'expense',
        int? id,
        bool recurring = false,
        String freq = 'monthly',
        String title = 'x'}) =>
    Transaction(
      id: id,
      title: title,
      amount: v,
      date: d,
      category: 'Outros',
      type: type,
      isRecurring: recurring,
      recurrenceFrequency: freq,
    );

void main() {
  final hoje = DateTime(2026, 12, 2);

  group('formato salvo', () {
    test('lançamento no formato antigo é lido sem perder nada', () {
      final antigo = {
        'id': 7,
        'title': 'Mercado',
        'amount': 50, // int: versões antigas/importação podiam gravar assim
        'date': '2026-11-03',
        'category': 'Alimentação',
        'type': 'expense',
        'isRecurring': 0,
        'recurrenceFrequency': 'monthly',
        'description': 'feira',
      };
      final t = Transaction.fromMap(antigo);
      expect(t.amount, 50.0);
      expect(t.source, 'manual');
      expect(t.accountId, isNull);
      final volta = t.toMap();
      for (final k in antigo.keys) {
        expect(volta[k], antigo[k], reason: k);
      }
    });

    test('campos novos fazem ida e volta', () {
      final t = Transaction(
        id: 1,
        title: 'Pix',
        amount: 10,
        date: DateTime(2026, 12, 1),
        category: 'Outros',
        type: 'income',
        source: 'import',
        accountId: 'abc',
        importBatchId: 'lote1',
        externalId: 'FIT123',
        recurrenceOf: 3,
        createdAt: DateTime(2026, 12, 2, 10, 30),
      );
      final r = Transaction.fromMap(jsonDecode(jsonEncode(t.toMap())));
      expect(r.source, 'import');
      expect(r.accountId, 'abc');
      expect(r.importBatchId, 'lote1');
      expect(r.externalId, 'FIT123');
      expect(r.recurrenceOf, 3);
      expect(r.createdAt, DateTime(2026, 12, 2, 10, 30));
    });
  });

  group('saldo no tempo', () {
    test('lançamento futuro não entra no saldo de hoje', () {
      final l = Ledger(today: hoje, transactions: [
        _t(DateTime(2026, 11, 30), 1000, type: 'income'),
        _t(DateTime(2026, 12, 2), 100), // hoje conta
        _t(DateTime(2027, 2, 10), 300), // fevereiro: agendado
      ]);
      expect(l.currentBalance, 900);
      expect(l.scheduled.map((t) => t.amount), [300]);
      expect(l.isScheduled(_t(DateTime(2026, 12, 3), 1)), isTrue);
      expect(l.isScheduled(_t(DateTime(2026, 12, 2), 1)), isFalse);
    });

    test('quando a data chega, o agendado passa a contar sozinho', () {
      final txs = [
        _t(DateTime(2026, 11, 30), 1000, type: 'income'),
        _t(DateTime(2027, 2, 10), 300),
      ];
      expect(Ledger(today: hoje, transactions: txs).currentBalance, 1000);
      expect(
          Ledger(today: DateTime(2027, 2, 10), transactions: txs)
              .currentBalance,
          700);
    });

    test('previsto no fim do mês soma os agendados do mês', () {
      final l = Ledger(today: hoje, transactions: [
        _t(DateTime(2026, 12, 1), 1000, type: 'income'),
        _t(DateTime(2026, 12, 20), 200),
        _t(DateTime(2027, 1, 5), 999), // outro mês: fora
      ]);
      expect(l.currentBalance, 1000);
      expect(l.projectedEndOfMonth, 800);
    });

    test('resumo do mês separa realizado e agendado', () {
      final l = Ledger(today: hoje, transactions: [
        _t(DateTime(2026, 12, 1), 1000, type: 'income'),
        _t(DateTime(2026, 12, 2), 100),
        _t(DateTime(2026, 12, 20), 200),
        _t(DateTime(2026, 11, 20), 50),
      ]);
      final m = l.month(2026, 12);
      expect(m.income, 1000);
      expect(m.expense, 300);
      expect(m.result, 700);
      expect(m.realizedExpense, 100);
      expect(m.scheduledExpense, 200);
      expect(l.month(2026, 11).expense, 50);
    });
  });

  group('saldo inicial com data', () {
    final abertura = OpeningBalance(amount: 500, date: DateTime(2026, 11, 1));

    test('soma o saldo inicial e ignora o que é anterior a ele', () {
      final l = Ledger(today: hoje, opening: abertura, transactions: [
        _t(DateTime(2026, 10, 15), 9999), // antes do saldo inicial
        _t(DateTime(2026, 11, 1), 100), // no dia: conta
        _t(DateTime(2026, 11, 20), 200, type: 'income'),
      ]);
      expect(l.currentBalance, 600);
      // ...mas o histórico antigo continua nos relatórios do mês
      expect(l.month(2026, 10).expense, 9999);
    });

    test('mover a data para trás mantém o saldo de hoje', () {
      final txs = [
        _t(DateTime(2026, 10, 5), 300, type: 'income'),
        _t(DateTime(2026, 10, 15), 100),
        _t(DateTime(2026, 11, 1), 100),
      ];
      final antes = Ledger(today: hoje, opening: abertura, transactions: txs);
      final novaData = DateTime(2026, 10, 1);
      final novo = OpeningBalance(
          amount: antes.rebasedOpeningAmount(novaData), date: novaData);
      expect(novo.amount, 300); // 400 hoje − (300 − 100 − 100)
      final depois = Ledger(today: hoje, opening: novo, transactions: txs);
      expect(depois.currentBalance, antes.currentBalance);
    });

    test('saldo inicial não entra como entrada do mês', () {
      final l = Ledger(today: hoje, opening: abertura, transactions: const []);
      expect(l.month(2026, 11).income, 0);
      expect(l.currentBalance, 500);
    });

    test('json', () {
      final r = OpeningBalance.fromJson(abertura.toJson())!;
      expect(r.amount, 500);
      expect(r.date, DateTime(2026, 11, 1));
      expect(OpeningBalance.fromJson('lixo'), isNull);
      // formato antigo do onboarding: só o número
      expect(OpeningBalance.fromJson(120.5)?.amount, 120.5);
    });
  });

  group('recorrência projetada', () {
    test('projeta 12 meses sem gravar e sem repetir o que já existe', () {
      final aluguel = _t(DateTime(2026, 11, 10), 1000,
          id: 1, recurring: true, title: 'Aluguel');
      final proj = RecurrenceService.project([aluguel],
          today: hoje, months: 12, state: {'1': '2026-11-10'});
      expect(proj.first.date, DateTime(2026, 12, 10));
      expect(proj.last.date, DateTime(2027, 12, 10));
      expect(proj, hasLength(13));
      expect(proj.every((t) => t.id == null && t.source == 'projection'),
          isTrue);
      expect(proj.first.recurrenceOf, 1);
    });

    test('modelo com data futura: a 1ª ocorrência é ele mesmo', () {
      final m = _t(DateTime(2027, 2, 10), 50,
          id: 2, recurring: true, title: 'Seguro');
      final proj = RecurrenceService.project([m], today: hoje, months: 3);
      expect(proj.map((t) => t.date),
          [DateTime(2027, 3, 10)]); // horizonte: fim de março/2027
    });

    test('projeção entra no previsto, não no saldo de hoje', () {
      final aluguel = _t(DateTime(2026, 11, 10), 1000,
          id: 1, recurring: true, title: 'Aluguel');
      final txs = [_t(DateTime(2026, 11, 1), 5000, type: 'income'), aluguel];
      final l = Ledger(
        today: hoje,
        transactions: txs,
        projections:
            RecurrenceService.project(txs, today: hoje, state: {'1': '2026-11-10'}),
      );
      expect(l.currentBalance, 4000);
      expect(l.projectedEndOfMonth, 3000);
      expect(l.upcoming().first.title, 'Aluguel');
      expect(l.month(2026, 12).scheduledExpense, 1000);
    });
  });

  group('série do gráfico', () {
    test('saldo no fim de cada mês, futuro marcado como previsto', () {
      final l = Ledger(today: hoje, transactions: [
        _t(DateTime(2026, 10, 1), 1000, type: 'income'),
        _t(DateTime(2026, 11, 1), 100),
        _t(DateTime(2027, 1, 5), 200),
      ]);
      final s = l.monthEndSeries(DateTime(2026, 10), DateTime(2027, 1));
      expect(s.map((p) => p.balance), [1000, 900, 900, 700]);
      expect(s.map((p) => p.projected), [false, false, false, true]);
    });
  });

  group('importação com lote', () {
    const e = 'a@teste.dev';
    Future<TransactionModel> modelo(List<Transaction> txs) async {
      await seedLegacyPrefs({
        'users': jsonEncode([
          {'name': 'A', 'email': e, 'passwordHash': '', 'profileType': 'Pessoal'}
        ]),
        'loggedUserEmail': e,
        'transactions_$e': txs.map((t) => jsonEncode(t.toMap())).toList(),
      });
      final m = TransactionModel();
      await m.loadTransactions();
      return m;
    }

    test('mesmo FITID não entra duas vezes; desfazer apaga só o lote',
        () async {
      final m = await modelo([_t(DateTime(2026, 11, 1), 10, id: 1)]);
      Transaction imp(String fit, double v) => Transaction(
            title: 'Pix $fit',
            amount: v,
            date: DateTime(2026, 11, 5),
            category: 'Outros',
            type: 'expense',
            source: 'import',
            externalId: fit,
          );
      expect(
          await m.addTransactions([imp('A', 1), imp('B', 2)],
              importBatchId: 'L1'),
          2);
      // reimportar o mesmo arquivo com título diferente: FITID decide
      expect(
          await m.addTransactions(
              [imp('A', 1).copyWith(title: 'outro'), imp('C', 3)],
              importBatchId: 'L2'),
          1);
      expect(m.transactions, hasLength(4));
      expect(await m.deleteBatch('L1'), 2);
      expect(m.transactions.map((t) => t.externalId).toSet(), {null, 'C'});
    });
  });

  group('modelo', () {
    const e = 'b@teste.dev';
    Future<TransactionModel> abrir(List<Transaction> txs,
        {Map<String, Object> extra = const {}}) async {
      await seedLegacyPrefs({
        'users': jsonEncode([
          {'name': 'B', 'email': e, 'passwordHash': '', 'profileType': 'Pessoal'}
        ]),
        'loggedUserEmail': e,
        'transactions_$e': txs.map((t) => jsonEncode(t.toMap())).toList(),
        ...extra,
      });
      final m = TransactionModel();
      await m.loadTransactions();
      return m;
    }

    test('saldo e totais ignoram agendados; saldo inicial persiste', () async {
      final amanha = DateTime.now().add(const Duration(days: 1));
      final m = await abrir([
        _t(DateTime(2026, 1, 1), 1000, type: 'income', id: 1),
        _t(amanha, 400, id: 2),
      ]);
      expect(m.balance, 1000);
      expect(m.totalExpenses, 0);
      expect(m.transactions, hasLength(2)); // a lista mostra o agendado
      await m.setOpeningBalance(
          OpeningBalance(amount: 50, date: DateTime(2025, 12, 31)));
      final reaberto = TransactionModel();
      await reaberto.loadTransactions();
      expect(reaberto.openingBalance?.amount, 50);
      expect(reaberto.balance, 1050);
    });

    test('recorrência gera o que venceu e não duplica ao reabrir', () async {
      final hoje = DateTime.now();
      final inicio = DateTime(hoje.year, hoje.month - 2, 1);
      // App já em uso (1ª abertura grava o estado), depois o usuário cria
      // um recorrente com data de 2 meses atrás.
      final m = await abrir([]);
      expect(await m.runRecurrence(), 0);
      await m.addTransaction(
          _t(inicio, 100, recurring: true, title: 'Academia'));
      expect(await m.runRecurrence(), 2);
      final reaberto = TransactionModel();
      await reaberto.loadTransactions();
      expect(await reaberto.runRecurrence(), 0);
      expect(reaberto.transactions, hasLength(3));
      expect(
          reaberto.transactions.where((t) => t.source == 'recurrence').length,
          2);
      // as próximas aparecem só como projeção
      expect(reaberto.ledger().upcoming(days: 40).first.source, 'projection');
    });
  });
}
