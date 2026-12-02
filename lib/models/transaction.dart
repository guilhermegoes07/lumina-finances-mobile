import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import '../services/auth_service.dart';
import '../security/secure_store.dart';
import '../security/user_data_repository.dart';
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
  });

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
    };
  }

  factory Transaction.fromMap(Map<String, dynamic> map) {
    return Transaction(
      id: map['id'],
      title: map['title'],
      amount: map['amount'],
      date: DateFormat('yyyy-MM-dd').parse(map['date']),
      category: map['category'],
      type: map['type'],
      isRecurring: map['isRecurring'] == 1,
      recurrenceFrequency: map['recurrenceFrequency'],
      description: map['description'],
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

  List<Transaction> get incomes {
    final incomeTransactions = _transactions.where((t) => t.type == 'income').toList();
    incomeTransactions.sort((a, b) => b.date.compareTo(a.date)); // Mais recentes primeiro
    return incomeTransactions;
  }
  
  List<Transaction> get expenses {
    final expenseTransactions = _transactions.where((t) => t.type == 'expense').toList();
    expenseTransactions.sort((a, b) => b.date.compareTo(a.date)); // Mais recentes primeiro
    return expenseTransactions;
  }

  double get balance => incomes.fold(0.0, (sum, item) => sum + item.amount) - 
                       expenses.fold(0.0, (sum, item) => sum + item.amount);

  double get totalIncome => incomes.fold(0.0, (sum, item) => sum + item.amount);

  double get totalExpenses => expenses.fold(0.0, (sum, item) => sum + item.amount);

  TransactionModel() {
    loadTransactions();
  }

  static void reset(BuildContext context) {
    final model = Provider.of<TransactionModel>(context, listen: false);
    model._transactions = [];
    model.notifyListeners();
  }

  static const _storeName = 'transactions';
  UserDataRepository get _repo => UserDataRepository.instance;

  Future<List<String>> _readRaw(String key) async {
    try {
      return await _repo.readList(key) ?? [];
    } on SecureStoreException {
      return [];
    }
  }

  static Transaction _withId(Transaction t, int id) => Transaction(
        id: id,
        title: t.title,
        amount: t.amount,
        date: t.date,
        category: t.category,
        type: t.type,
        isRecurring: t.isRecurring,
        recurrenceFrequency: t.recurrenceFrequency,
        description: t.description,
      );

  /// Garante que toda transação gravada tenha id (dados de versões antigas).
  Future<void> migrateTransactionsAddIds() async {
    final key = await _repo.userKey(_storeName);
    if (key == null) return;
    final loaded =
        (await _readRaw(key)).map((j) => Transaction.fromMap(jsonDecode(j))).toList();
    if (loaded.every((t) => t.id != null)) return;
    var nextId = loaded
            .map((t) => t.id ?? 0)
            .fold<int>(0, (a, b) => a > b ? a : b) +
        1;
    final fixed = [
      for (final t in loaded) t.id == null ? _withId(t, nextId++) : t,
    ];
    await _repo.writeList(key, fixed.map((t) => jsonEncode(t.toMap())).toList());
  }

  Future<void> loadTransactions() async {
    // Se a sessão mudar (logout/login) durante a leitura, o resultado é de
    // outro usuário e é descartado.
    final epoch = AuthService.sessionEpoch.value;
    final key = await _repo.userKey(_storeName);
    List<Transaction> loaded = [];
    if (key != null) {
      await migrateTransactionsAddIds();
      loaded = (await _readRaw(key))
          .map((j) => Transaction.fromMap(jsonDecode(j)))
          .toList();
    }
    if (AuthService.sessionEpoch.value != epoch) return;
    _transactions = loaded;
    notifyListeners();
  }

  Future<void> addTransaction(Transaction transaction) async {
    final key = await _repo.userKey(_storeName);
    if (key == null) return;
    final jsonList = await _readRaw(key);

    // Gerar id incremental
    int newId = 1;
    if (_transactions.isNotEmpty) {
      final ids = _transactions.where((t) => t.id != null).map((t) => t.id!).toList();
      if (ids.isNotEmpty) {
        newId = ids.reduce((a, b) => a > b ? a : b) + 1;
      }
    }
    final transactionWithId =
        transaction.id == null ? _withId(transaction, newId) : transaction;

    jsonList.add(jsonEncode(transactionWithId.toMap()));
    await _repo.writeList(key, jsonList);
    await loadTransactions();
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
  /// existem (mesma assinatura). Retorna quantas foram efetivamente adicionadas.
  Future<int> addTransactions(List<Transaction> items) async {
    final key = await _repo.userKey(_storeName);
    if (key == null) return 0;
    final jsonList = await _readRaw(key);

    final existing = _transactions.map(_signature).toSet();
    var nextId = _transactions
            .map((t) => t.id ?? 0)
            .fold<int>(0, (a, b) => a > b ? a : b) +
        1;
    var added = 0;
    for (final t in items) {
      final sig = _signature(t);
      if (!existing.add(sig)) continue;
      jsonList.add(jsonEncode(_withId(t, nextId++).toMap()));
      added++;
    }
    if (added > 0) {
      await _repo.writeList(key, jsonList);
      await loadTransactions();
    }
    return added;
  }

  Future<void> updateTransaction(Transaction transaction) async {
    final key = await _repo.userKey(_storeName);
    if (key == null) return;
    final jsonList = await _readRaw(key);
    final index = jsonList
        .indexWhere((j) => Transaction.fromMap(jsonDecode(j)).id == transaction.id);
    if (index != -1) {
      jsonList[index] = jsonEncode(transaction.toMap());
      await _repo.writeList(key, jsonList);
      await loadTransactions();
    }
  }

  Future<void> deleteTransaction(int id) async {
    final key = await _repo.userKey(_storeName);
    if (key == null) return;
    final jsonList = await _readRaw(key);
    final index =
        jsonList.indexWhere((j) => Transaction.fromMap(jsonDecode(j)).id == id);
    if (index != -1) {
      jsonList.removeAt(index);
      await _repo.writeList(key, jsonList);
      await loadTransactions();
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