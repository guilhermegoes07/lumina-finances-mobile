import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class Transaction {
  final String? id;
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

  /// Converte para o formato da tabela `lumina_transactions` (snake_case).
  /// O `id` é omitido (gerado pelo banco) e o `user_id` é adicionado na inserção.
  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'amount': amount,
      'date': date.toIso8601String(),
      'category': category,
      'type': type,
      'is_recurring': isRecurring,
      'recurrence_frequency': recurrenceFrequency,
      'description': description,
    };
  }

  factory Transaction.fromMap(Map<String, dynamic> map) {
    return Transaction(
      id: map['id'] as String?,
      title: (map['title'] ?? '') as String,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      date: DateTime.parse(map['date'] as String),
      category: (map['category'] ?? '') as String,
      type: (map['type'] ?? 'expense') as String,
      isRecurring: (map['is_recurring'] ?? false) as bool,
      recurrenceFrequency: (map['recurrence_frequency'] ?? 'monthly') as String,
      description: (map['description'] ?? '') as String,
    );
  }
}

class TransactionModel extends ChangeNotifier {
  static SupabaseClient get _client => Supabase.instance.client;
  static const String _table = 'lumina_transactions';

  List<Transaction> _transactions = [];

  List<Transaction> get transactions {
    final sortedTransactions = List<Transaction>.from(_transactions);
    sortedTransactions.sort((a, b) => b.date.compareTo(a.date)); // Mais recentes primeiro
    return sortedTransactions;
  }

  List<Transaction> get incomes {
    final incomeTransactions = _transactions.where((t) => t.type == 'income').toList();
    incomeTransactions.sort((a, b) => b.date.compareTo(a.date));
    return incomeTransactions;
  }

  List<Transaction> get expenses {
    final expenseTransactions = _transactions.where((t) => t.type == 'expense').toList();
    expenseTransactions.sort((a, b) => b.date.compareTo(a.date));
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

  Future<void> loadTransactions() async {
    if (_client.auth.currentUser == null) {
      _transactions = [];
      notifyListeners();
      return;
    }
    final data = await _client
        .from(_table)
        .select()
        .order('date', ascending: false);
    _transactions = List<Map<String, dynamic>>.from(data)
        .map((row) => Transaction.fromMap(row))
        .toList();
    notifyListeners();
  }

  Future<void> addTransaction(Transaction transaction) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    await _client.from(_table).insert({
      ...transaction.toMap(),
      'user_id': userId,
    });
    await loadTransactions();
  }

  Future<void> updateTransaction(Transaction transaction) async {
    if (transaction.id == null) return;
    await _client.from(_table).update(transaction.toMap()).eq('id', transaction.id!);
    await loadTransactions();
  }

  Future<void> deleteTransaction(String id) async {
    await _client.from(_table).delete().eq('id', id);
    await loadTransactions();
  }

  List<Transaction> getTransactionsByPeriod({
    required DateTime startDate,
    required DateTime endDate,
    String? category,
  }) {
    final filteredTransactions = _transactions.where((t) {
      final isInDateRange = t.date.isAfter(startDate) &&
          t.date.isBefore(endDate.add(const Duration(days: 1)));
      final matchesCategory = category == null || t.category == category;
      return isInDateRange && matchesCategory;
    }).toList();

    filteredTransactions.sort((a, b) => b.date.compareTo(a.date));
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
