import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import '../services/auth_service.dart';
import '../security/secure_store.dart';
import '../security/user_data_repository.dart';
import '../finance/ledger.dart';
import '../services/recurrence_service.dart';
import 'dart:convert';
import 'package:provider/provider.dart';
import 'package:flutter/material.dart';

class Transaction {
  final int? id;
  final String title;
  final double amount;
  final DateTime date;
  final String category;
  final String type; // 'income' ou 'expense'
  final bool isRecurring;
  final String recurrenceFrequency; // 'daily', 'weekly', 'monthly', 'yearly'
  final String description;

  /// De onde veio: 'manual', 'import', 'recurrence', 'installment' ou
  /// 'projection' (ocorrência futura calculada, nunca gravada).
  final String source;

  /// Conta bancária (BankAccount.id) a que o lançamento pertence.
  final String? accountId;

  /// Importação que criou o lançamento (para desfazer o lote inteiro).
  final String? importBatchId;

  /// Identificador do banco (FITID do OFX, "Identificador" do Nubank).
  final String? externalId;

  /// Id do lançamento recorrente que originou esta ocorrência.
  final int? recurrenceOf;

  final DateTime? createdAt;

  Transaction({
    this.id,
    required this.title,
    required this.amount,
    required this.date,
    required this.category,
    required this.type,
    this.isRecurring = false,
    this.recurrenceFrequency = 'monthly',
    this.description = '',
    this.source = 'manual',
    this.accountId,
    this.importBatchId,
    this.externalId,
    this.recurrenceOf,
    this.createdAt,
  });

  bool get isIncome => type == 'income';

  /// Valor com sinal: entrada positiva, saída negativa.
  double get signedAmount => isIncome ? amount : -amount;

  static const _unset = Object();

  Transaction copyWith({
    Object? id = _unset,
    String? title,
    double? amount,
    DateTime? date,
    String? category,
    String? type,
    bool? isRecurring,
    String? recurrenceFrequency,
    String? description,
    String? source,
    Object? accountId = _unset,
    Object? importBatchId = _unset,
    Object? externalId = _unset,
    Object? recurrenceOf = _unset,
    Object? createdAt = _unset,
  }) =>
      Transaction(
        id: identical(id, _unset) ? this.id : id as int?,
        title: title ?? this.title,
        amount: amount ?? this.amount,
        date: date ?? this.date,
        category: category ?? this.category,
        type: type ?? this.type,
        isRecurring: isRecurring ?? this.isRecurring,
        recurrenceFrequency: recurrenceFrequency ?? this.recurrenceFrequency,
        description: description ?? this.description,
        source: source ?? this.source,
        accountId:
            identical(accountId, _unset) ? this.accountId : accountId as String?,
        importBatchId: identical(importBatchId, _unset)
            ? this.importBatchId
            : importBatchId as String?,
        externalId: identical(externalId, _unset)
            ? this.externalId
            : externalId as String?,
        recurrenceOf: identical(recurrenceOf, _unset)
            ? this.recurrenceOf
            : recurrenceOf as int?,
        createdAt: identical(createdAt, _unset)
            ? this.createdAt
            : createdAt as DateTime?,
      );

  /// Campos opcionais só são gravados quando têm valor, para o formato
  /// salvo continuar igual ao das versões anteriores.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'amount': amount,
      'date': DateFormat('yyyy-MM-dd').format(date),
      'category': category,
      'type': type,
      'isRecurring': isRecurring ? 1 : 0,
      'recurrenceFrequency': recurrenceFrequency,
      'description': description,
      if (source != 'manual') 'source': source,
      if (accountId != null) 'accountId': accountId,
      if (importBatchId != null) 'importBatchId': importBatchId,
      if (externalId != null) 'externalId': externalId,
      if (recurrenceOf != null) 'recurrenceOf': recurrenceOf,
      if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
    };
  }

  factory Transaction.fromMap(Map<String, dynamic> map) {
    return Transaction(
      id: (map['id'] as num?)?.toInt(),
      title: (map['title'] as String?) ?? '',
      amount: (map['amount'] as num).toDouble(),
      date: DateFormat('yyyy-MM-dd').parse(map['date']),
      category: (map['category'] as String?) ?? 'Outros',
      type: map['type'],
      isRecurring: map['isRecurring'] == 1 || map['isRecurring'] == true,
      recurrenceFrequency:
          (map['recurrenceFrequency'] as String?) ?? 'monthly',
      description: (map['description'] as String?) ?? '',
      source: (map['source'] as String?) ?? 'manual',
      accountId: map['accountId'] as String?,
      importBatchId: map['importBatchId'] as String?,
      externalId: map['externalId'] as String?,
      recurrenceOf: (map['recurrenceOf'] as num?)?.toInt(),
      createdAt: map['createdAt'] == null
          ? null
          : DateTime.tryParse(map['createdAt'] as String),
    );
  }
}

class TransactionModel extends ChangeNotifier {
  List<Transaction> _transactions = [];

  List<Transaction> get transactions {
    final sortedTransactions = List<Transaction>.from(_transactions);
    sortedTransactions.sort((a, b) => b.date.compareTo(a.date)); // Mais recentes primeiro
    return sortedTransactions;
  }

  /// Entradas que já aconteceram (data até hoje), mais recentes primeiro.
  /// Agendadas (data futura) ficam de fora até a data chegar.
  List<Transaction> get incomes => _realized('income');

  /// Saídas que já aconteceram (data até hoje), mais recentes primeiro.
  List<Transaction> get expenses => _realized('expense');

  List<Transaction> _realized(String type) {
    final hoje = dateOnly(DateTime.now());
    return _transactions
        .where((t) => t.type == type && !dateOnly(t.date).isAfter(hoje))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  /// Saldo de hoje: saldo inicial + o que já aconteceu (agendados não entram).
  double get balance => Ledger(
          today: DateTime.now(), transactions: _transactions, opening: _opening)
      .currentBalance;

  double get totalIncome => incomes.fold(0.0, (sum, item) => sum + item.amount);

  double get totalExpenses => expenses.fold(0.0, (sum, item) => sum + item.amount);

  OpeningBalance? _opening;
  Map<String, String> _recurrenceState = {};
  bool _recurrenceStateSaved = false;

  static String _isoDate(DateTime d) =>
      dateOnly(d).toIso8601String().substring(0, 10);

  OpeningBalance? get openingBalance => _opening;

  /// Visão no tempo (saldo de hoje, agendados, previsto, meses) com as
  /// recorrências projetadas para os próximos 12 meses.
  Ledger ledger({DateTime? today}) {
    final hoje = today ?? DateTime.now();
    return Ledger(
      today: hoje,
      transactions: _transactions,
      opening: _opening,
      projections: RecurrenceService.project(_transactions,
          today: hoje, state: _recurrenceState),
    );
  }

  Future<void> setOpeningBalance(OpeningBalance? value) async {
    if (value == null) {
      await _repo.removeUserValue(_openingName);
    } else {
      await _repo.writeUserJson(_openingName, value.toJson());
    }
    _opening = value;
    notifyListeners();
  }

  /// Cria as ocorrências recorrentes que venceram até hoje (sem duplicar).
  Future<int> runRecurrence({DateTime? now}) async {
    if (!_recurrenceStateSaved) {
      // Primeira vez com o motor ligado (usuário vindo de versão que não
      // gerava nada): recorrentes existentes passam a valer de hoje em diante,
      // sem criar lançamentos retroativos.
      final hoje = dateOnly(now ?? DateTime.now());
      final iso = hoje.toIso8601String().substring(0, 10);
      final inicial = {
        for (final t in RecurrenceService.seriesTemplates(_transactions))
          '${t.id}': t.date.isAfter(hoje) ? _isoDate(t.date) : iso,
      };
      if (await _repo.writeUserJson(_recurrenceName, inicial)) {
        _recurrenceStateSaved = true;
        _setRecurrenceState(inicial);
      }
      return 0;
    }
    final added = await RecurrenceService.generate(
        this, _RepoRecurrenceStore(this),
        now: now);
    return added;
  }

  void _setRecurrenceState(Map<String, String> state) {
    _recurrenceState = Map.of(state);
    _recurrenceStateSaved = true;
    notifyListeners();
  }

  static const _openingName = 'openingBalance';
  static const _recurrenceName = 'recurrenceState';

  TransactionModel() {
    loadTransactions();
  }

  static void reset(BuildContext context) {
    final model = Provider.of<TransactionModel>(context, listen: false);
    model._transactions = [];
    model._loadedKey = null;
    model._readFailed = false;
    model._opening = null;
    model._recurrenceState = {};
    model._recurrenceStateSaved = false;
    model.notifyListeners();
  }

  static const _storeName = 'transactions';
  UserDataRepository get _repo => UserDataRepository.instance;

  /// Chave do usuário cujos lançamentos estão em memória (null = nada lido).
  String? _loadedKey;

  /// A lista gravada não pôde ser decifrada: gravar por cima apagaria o
  /// histórico, então as alterações ficam bloqueadas.
  bool _readFailed = false;
  bool get readFailed => _readFailed;

  static Transaction _withId(Transaction t, int id) => t.copyWith(id: id);

  static int _maxId(Iterable<Transaction> ts) =>
      ts.map((t) => t.id ?? 0).fold<int>(0, (a, b) => a > b ? a : b);

  Future<void> loadTransactions() async {
    // Se a sessão mudar (logout/login) durante a leitura, o resultado é de
    // outro usuário e é descartado.
    final epoch = AuthService.sessionEpoch.value;
    final writesAtStart = _writes;
    final key = await _repo.userKey(_storeName);
    List<Transaction> loaded = [];
    var failed = false;
    var needsIds = false;
    OpeningBalance? opening;
    Map<String, String> recState = {};
    var recSaved = false;
    if (key != null) {
      try {
        loaded = (await _repo.readList(key) ?? [])
            .map((j) => Transaction.fromMap(jsonDecode(j)))
            .toList();
      } on SecureStoreException {
        failed = true;
      }
      // Lançamentos sem id (versões antigas) ou com id repetido ganham um
      // id novo (uma vez): apagar por id não pode levar dois de uma vez.
      final vistos = <int>{};
      if (loaded.any((t) => t.id == null || !vistos.add(t.id!))) {
        var nextId = _maxId(loaded) + 1;
        final usados = <int>{};
        loaded = [
          for (final t in loaded)
            (t.id == null || !usados.add(t.id!)) ? _withId(t, nextId++) : t,
        ];
        needsIds = true;
      }
      try {
        opening = OpeningBalance.fromJson(await _repo.readUserJson(_openingName));
        final raw = await _repo.readUserJson(_recurrenceName);
        recSaved = raw != null;
        if (raw is Map) {
          recState = raw.map((k, v) => MapEntry('$k', '$v'));
        }
      } on SecureStoreException {
        // valores auxiliares ilegíveis: segue sem eles
      }
    }
    if (AuthService.sessionEpoch.value != epoch) return;
    // Gravou-se algo enquanto lia: a memória já está mais nova que o lido.
    if (_writes != writesAtStart && key == _loadedKey) return;
    _transactions = loaded;
    _loadedKey = key;
    _readFailed = failed;
    _opening = opening;
    _recurrenceState = recState;
    _recurrenceStateSaved = recSaved;
    if (needsIds && key != null) await _persist(key);
    notifyListeners();
  }

  /// Chave pronta para gravar: garante que a memória é do usuário logado.
  Future<String?> _writableKey() async {
    final key = await _repo.userKey(_storeName);
    if (key == null) return null;
    if (key != _loadedKey) await loadTransactions();
    if (_readFailed || key != _loadedKey) return null;
    return key;
  }

  Future<void> _persist(String key) => _repo.writeList(
      key, _transactions.map((t) => jsonEncode(t.toMap())).toList());

  /// Conta as gravações: uma leitura que começou antes de uma gravação é
  /// descartada (senão traria de volta a lista antiga).
  int _writes = 0;

  Future<void> _commit(String key, List<Transaction> next) async {
    _writes++;
    _transactions = next;
    await _persist(key);
    notifyListeners();
  }

  Future<void> addTransaction(Transaction transaction) async {
    final key = await _writableKey();
    if (key == null) return;
    final novo = (transaction.id == null
            ? _withId(transaction, _maxId(_transactions) + 1)
            : transaction)
        .copyWith(
            date: dateOnly(transaction.date),
            createdAt: transaction.createdAt ?? DateTime.now());
    await _commit(key, [..._transactions, novo]);
  }

  /// Assinatura usada para não duplicar transações em importações repetidas.
  static String _signature(Transaction t) => [
        t.type,
        t.amount.toStringAsFixed(2),
        '${t.date.year}-${t.date.month}-${t.date.day}',
        t.category,
        t.title,
        t.description,
      ].join('|');

  /// Adiciona várias transações numa única gravação, ignorando as que já
  /// existem: mesmo identificador do banco (FITID) quando há, senão mesma
  /// assinatura. Com [importBatchId], todas ficam marcadas com o lote para
  /// poder desfazer a importação. Retorna quantas foram adicionadas.
  ///
  /// [dedupe] false grava tudo (entrada em lote digitada: dois cafés iguais
  /// no mesmo dia são dois gastos de verdade).
  Future<int> addTransactions(List<Transaction> items,
      {String? importBatchId, bool dedupe = true}) async {
    final key = await _writableKey();
    if (key == null) return 0;
    final existing = _transactions.map(_signature).toSet();
    final externalIds =
        _transactions.map((t) => t.externalId).whereType<String>().toSet();
    var nextId = _maxId(_transactions) + 1;
    final now = DateTime.now();
    final novos = <Transaction>[];
    for (final t in items) {
      // Compara só com o que já estava gravado: dois gastos iguais no mesmo
      // extrato (dois cafés no mesmo dia) são dois gastos de verdade.
      final ext = t.externalId;
      if (dedupe) {
        if (ext != null ? externalIds.contains(ext) : existing.contains(_signature(t))) {
          continue;
        }
      }
      novos.add(t.copyWith(
        id: nextId++,
        date: dateOnly(t.date),
        importBatchId: importBatchId ?? t.importBatchId,
        createdAt: t.createdAt ?? now,
      ));
    }
    if (novos.isNotEmpty) await _commit(key, [..._transactions, ...novos]);
    return novos.length;
  }

  /// Desfaz uma importação: apaga todos os lançamentos do lote.
  Future<int> deleteBatch(String importBatchId) async {
    final key = await _writableKey();
    if (key == null) return 0;
    final kept =
        _transactions.where((t) => t.importBatchId != importBatchId).toList();
    final removed = _transactions.length - kept.length;
    if (removed > 0) await _commit(key, kept);
    return removed;
  }

  Future<void> updateTransaction(Transaction transaction) async {
    final key = await _writableKey();
    if (key == null) return;
    final i = _transactions.indexWhere((t) => t.id == transaction.id);
    if (i == -1) return;
    await _commit(key,
        [..._transactions]..[i] = transaction.copyWith(date: dateOnly(transaction.date)));
  }

  Future<void> deleteTransaction(int id) async {
    final key = await _writableKey();
    if (key == null) return;
    final kept = _transactions.where((t) => t.id != id).toList();
    if (kept.length != _transactions.length) await _commit(key, kept);
    // O id pode voltar a ser usado: não deixa a série antiga presa a ele.
    if (_recurrenceState.containsKey('$id')) {
      final novo = Map.of(_recurrenceState)..remove('$id');
      if (await _repo.writeUserJson(_recurrenceName, novo)) {
        _setRecurrenceState(novo);
      }
    }
  }

  List<Transaction> getTransactionsByPeriod({
    required DateTime startDate,
    required DateTime endDate,
    String? category,
  }) {
    final filteredTransactions = _transactions.where((t) {
      // Início inclusivo (a meia-noite do dia 1 conta) e fim exclusivo no dia
      // seguinte ao endDate, para incluir o último dia inteiro.
      final start = DateTime(startDate.year, startDate.month, startDate.day);
      final endExclusive = DateTime(endDate.year, endDate.month, endDate.day + 1);
      final isInDateRange =
          !t.date.isBefore(start) && t.date.isBefore(endExclusive);
      final matchesCategory = category == null || t.category == category;
      return isInDateRange && matchesCategory;
    }).toList();
    
    filteredTransactions.sort((a, b) => b.date.compareTo(a.date)); // Mais recentes primeiro
    return filteredTransactions;
  }

  List<Transaction> getTransactionsByMonth(int year, int month) {
    final startDate = DateTime(year, month, 1);
    final endDate = DateTime(year, month + 1, 0); // Último dia do mês
    
    return getTransactionsByPeriod(
      startDate: startDate,
      endDate: endDate,
    );
  }

  /// Total de saídas de uma categoria no mês de [month] (comparação sem
  /// diferenciar maiúsculas/minúsculas nem espaços nas pontas).
  double expensesByCategoryInMonth(String category, DateTime month) {
    final alvo = category.trim().toLowerCase();
    return getTransactionsByMonth(month.year, month.month)
        .where((t) =>
            t.type == 'expense' && t.category.trim().toLowerCase() == alvo)
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  double getExpensesByCategory(String category) {
    return expenses
        .where((t) => t.category == category)
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  Map<String, double> getExpensesByCategoryMap() {
    final Map<String, double> result = {};
    
    for (var transaction in expenses) {
      if (result.containsKey(transaction.category)) {
        result[transaction.category] = result[transaction.category]! + transaction.amount;
      } else {
        result[transaction.category] = transaction.amount;
      }
    }
    
    return result;
  }
}

/// Estado da recorrência (última ocorrência gerada por modelo) guardado
/// cifrado por usuário.
class _RepoRecurrenceStore implements RecurrenceStateStore {
  _RepoRecurrenceStore(this.model);
  final TransactionModel model;

  @override
  Future<Map<String, String>> read() async => Map.of(model._recurrenceState);

  @override
  Future<void> write(Map<String, String> state) async {
    await UserDataRepository.instance
        .writeUserJson(TransactionModel._recurrenceName, state);
    model._setRecurrenceState(state);
  }
}
