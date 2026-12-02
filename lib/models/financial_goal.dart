import 'package:flutter/foundation.dart';
import 'dart:math';
import '../services/auth_service.dart';
import '../security/secure_store.dart';
import '../security/user_data_repository.dart';
import 'dart:convert';
import 'package:provider/provider.dart';
import 'package:flutter/material.dart';

class FinancialGoal {
  final String id;
  String name;
  double targetAmount;
  double currentAmount;
  DateTime? deadline;
  String description;
  String iconName;
  
  FinancialGoal({
    String? id,
    required this.name,
    required this.targetAmount,
    this.currentAmount = 0.0,
    this.deadline,
    this.description = '',
    this.iconName = 'savings',
  }) : id = id ?? _generateId();
  
  // Método simples para gerar IDs únicos
  static String _generateId() {
    final random = Random();
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    
    return List.generate(16, (index) => chars[random.nextInt(chars.length)]).join();
  }
  
  double get progressPercentage => 
      targetAmount > 0 ? (currentAmount / targetAmount) : 0.0;
  
  bool get isCompleted => currentAmount >= targetAmount;
  
  /// Dias até o prazo comparando só as datas (sem hora). Null = sem prazo.
  int? daysLeftFrom(DateTime now) {
    if (deadline == null) return null;
    final d = DateTime(deadline!.year, deadline!.month, deadline!.day);
    final hoje = DateTime(now.year, now.month, now.day);
    return d.difference(hoje).inDays;
  }

  int? get daysLeft => daysLeftFrom(DateTime.now());

  String get daysLeftText {
    final dias = daysLeft;
    if (dias == null) return 'Sem prazo';
    if (dias < 0) return 'Prazo expirado';
    if (dias == 0) return 'Último dia';
    if (dias == 1) return '1 dia restante';
    return '$dias dias restantes';
  }

  /// Quanto de [amount] cabe na meta sem passar do alvo.
  double cappedContribution(double amount) {
    if (amount <= 0) return 0;
    final falta = remainingAmount;
    if (falta <= 0) return 0;
    return amount > falta ? falta : amount;
  }
  
  // Calcular quanto ainda falta para atingir o objetivo
  double get remainingAmount => targetAmount - currentAmount;
  
  // Adicionar um valor ao objetivo
  void addContribution(double amount) {
    if (amount <= 0) return;
    currentAmount += amount;
    if (currentAmount > targetAmount) {
      currentAmount = targetAmount;
    }
  }
  
  // Calcular quanto falta por mês para atingir o objetivo até o prazo
  double getMonthlySavingTarget() {
    if (deadline == null || isCompleted) return 0.0;
    
    final dias = daysLeft ?? 0;

    // Se o prazo já passou ou é hoje, retorna o valor restante
    if (dias <= 0) return remainingAmount;

    // Calcula quantos meses faltam (aproximadamente)
    final monthsLeft = dias / 30.0;
    
    // Retorna quanto precisa economizar por mês
    return remainingAmount / monthsLeft;
  }
  
  double get dailySavingNeeded {
    if (isCompleted || deadline == null) return 0;
    
    final days = daysLeft ?? 0;
    if (days <= 0) return remainingAmount;
    
    return remainingAmount / days;
  }
  
  // Estimar data de conclusão baseado no ritmo atual de contribuições
  DateTime? estimatedCompletionDate(double monthlyContribution) {
    if (isCompleted) return DateTime.now();
    if (monthlyContribution <= 0) return null;
    
    // Calcula quantos meses faltam no ritmo atual
    final monthsLeft = remainingAmount / monthlyContribution;
    
    // Adiciona esses meses à data atual
    final today = DateTime.now();
    return DateTime(
      today.year,
      today.month + monthsLeft.ceil(),
      today.day,
    );
  }
  
  // Gerar dica de economia
  String getSavingTip() {
    if (isCompleted) {
      return 'Parabéns! Você atingiu seu objetivo "$name".';
    }
    
    if (deadline == null) {
      return 'Defina uma data limite para "$name" para receber dicas personalizadas.';
    }
    
    if ((daysLeft ?? 0) <= 0) {
      return 'O prazo para "$name" foi atingido. Considere ajustar a data ou aumentar suas contribuições.';
    }
    
    if (dailySavingNeeded < 10) {
      return 'Economize apenas R\$ ${dailySavingNeeded.toStringAsFixed(2)} por dia para atingir seu objetivo "$name" no prazo.';
    } else {
      final weeklyAmount = dailySavingNeeded * 7;
      return 'Economize R\$ ${weeklyAmount.toStringAsFixed(2)} por semana para atingir seu objetivo "$name" no prazo.';
    }
  }
  
  // Converter o objetivo para JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'targetAmount': targetAmount,
      'currentAmount': currentAmount,
      'deadline': deadline?.millisecondsSinceEpoch,
      'description': description,
      'iconName': iconName,
    };
  }
  
  // Criar um objetivo a partir de JSON
  factory FinancialGoal.fromJson(Map<String, dynamic> json) {
    return FinancialGoal(
      id: json['id'] as String,
      name: json['name'] as String,
      targetAmount: json['targetAmount'] as double,
      currentAmount: (json['currentAmount'] as num?)?.toDouble() ?? 0.0,
      deadline: json['deadline'] != null 
          ? DateTime.fromMillisecondsSinceEpoch(json['deadline'] as int) 
          : null,
      description: json['description'] as String? ?? '',
      iconName: json['iconName'] as String? ?? 'savings',
    );
  }
  
  // Criar uma cópia do objetivo com alterações opcionais
  FinancialGoal copyWith({
    String? name,
    double? targetAmount,
    double? currentAmount,
    DateTime? deadline,
    String? description,
    String? iconName,
  }) {
    return FinancialGoal(
      id: id,
      name: name ?? this.name,
      targetAmount: targetAmount ?? this.targetAmount,
      currentAmount: currentAmount ?? this.currentAmount,
      deadline: deadline ?? this.deadline,
      description: description ?? this.description,
      iconName: iconName ?? this.iconName,
    );
  }
}

class FinancialGoalModel extends ChangeNotifier {
  List<FinancialGoal> _goals = [];

  List<FinancialGoal> get goals => _goals;
  
  List<FinancialGoal> get activeGoals => 
      _goals.where((goal) => !goal.isCompleted).toList();
  
  List<FinancialGoal> get completedGoals => 
      _goals.where((goal) => goal.isCompleted).toList();

  FinancialGoalModel() {
    loadGoals();
  }

  static void reset(BuildContext context) {
    final model = Provider.of<FinancialGoalModel>(context, listen: false);
    model._goals = [];
    model.notifyListeners();
  }

  static const _storeName = 'goals';
  UserDataRepository get _repo => UserDataRepository.instance;

  /// Na leitura para exibir, ilegível vira lista vazia. Para gravar
  /// ([forWrite]), a falha sobe: gravar por cima apagaria os dados.
  Future<List<String>> _readRaw(String key, {bool forWrite = false}) async {
    try {
      return await _repo.readList(key) ?? [];
    } on SecureStoreException {
      if (forWrite) rethrow;
      return [];
    }
  }

  Future<void> loadGoals() async {
    // Descarta o resultado se a sessão mudou durante a leitura.
    final epoch = AuthService.sessionEpoch.value;
    final key = await _repo.userKey(_storeName);
    final loaded = key == null
        ? <FinancialGoal>[]
        : (await _readRaw(key))
            .map((json) => FinancialGoal.fromJson(jsonDecode(json)))
            .toList();
    if (AuthService.sessionEpoch.value != epoch) return;
    _goals = loaded;
    notifyListeners();
  }

  Future<void> addGoal(FinancialGoal goal) async {
    final key = await _repo.userKey(_storeName);
    if (key == null) return;
    final jsonList = await _readRaw(key, forWrite: true);
    jsonList.add(jsonEncode(goal.toJson()));
    await _repo.writeList(key, jsonList);
    await loadGoals();
  }

  Future<void> updateGoal(FinancialGoal goal) async {
    final key = await _repo.userKey(_storeName);
    if (key == null) return;
    final jsonList = await _readRaw(key, forWrite: true);
    final index = jsonList
        .indexWhere((j) => FinancialGoal.fromJson(jsonDecode(j)).id == goal.id);
    if (index != -1) {
      jsonList[index] = jsonEncode(goal.toJson());
      await _repo.writeList(key, jsonList);
      await loadGoals();
    }
  }

  Future<void> deleteGoal(String id) async {
    final key = await _repo.userKey(_storeName);
    if (key == null) return;
    final jsonList = await _readRaw(key, forWrite: true);
    final index =
        jsonList.indexWhere((j) => FinancialGoal.fromJson(jsonDecode(j)).id == id);
    if (index != -1) {
      jsonList.removeAt(index);
      await _repo.writeList(key, jsonList);
      await loadGoals();
    }
  }

  /// Soma a contribuição sem passar do alvo e retorna o valor aplicado.
  Future<double> addContribution(String goalId, double amount) async {
    final index = _goals.indexWhere((g) => g.id == goalId);
    if (index == -1) return 0;
    final aplicado = _goals[index].cappedContribution(amount);
    if (aplicado <= 0) return 0;
    final updated = _goals[index].copyWith(
      currentAmount: _goals[index].currentAmount + aplicado,
    );
    await updateGoal(updated);
    return aplicado;
  }
} 