import 'dart:math';

class BankAccount {
  final String id;
  String name;
  String bankName;
  String accountType;
  double balance;
  String iconName;

  /// Dia a que [balance] se refere ("saldo no começo do dia"). Lançamentos
  /// ligados a esta conta com data a partir dele (até hoje) somam no saldo.
  DateTime? balanceDate;

  /// Banco para o leitor de extrato ('nubank', 'itau' ou null).
  String? bankId;
  
  BankAccount({
    String? id,
    required this.name,
    required this.bankName,
    required this.accountType,
    this.balance = 0.0,
    this.iconName = 'account_balance',
    this.balanceDate,
    this.bankId,
  }) : id = id ?? _generateId();
  
  // Método simples para gerar IDs únicos
  static String _generateId() {
    final random = Random();
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    
    return List.generate(16, (index) => chars[random.nextInt(chars.length)]).join();
  }
  
  // Adicionar saldo à conta
  void deposit(double amount) {
    if (amount <= 0) return;
    balance += amount;
  }
  
  // Retirar saldo da conta
  bool withdraw(double amount) {
    if (amount <= 0) return false;
    if (amount > balance) return false;
    
    balance -= amount;
    return true;
  }
  
  // Transferir saldo para outra conta
  bool transfer(BankAccount destination, double amount) {
    if (amount <= 0 || amount > balance) return false;
    
    balance -= amount;
    destination.balance += amount;
    return true;
  }
  
  // Converter a conta para JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'bankName': bankName,
      'accountType': accountType,
      'balance': balance,
      'iconName': iconName,
      if (balanceDate != null)
        'balanceDate': balanceDate!.toIso8601String().substring(0, 10),
      if (bankId != null) 'bankId': bankId,
    };
  }
  
  // Criar uma conta a partir de JSON
  factory BankAccount.fromJson(Map<String, dynamic> json) {
    return BankAccount(
      id: json['id'] as String,
      name: json['name'] as String,
      bankName: json['bankName'] as String,
      accountType: json['accountType'] as String,
      balance: (json['balance'] as num).toDouble(),
      iconName: json['iconName'] as String? ?? 'account_balance',
      balanceDate: DateTime.tryParse('${json['balanceDate']}'),
      bankId: json['bankId'] as String?,
    );
  }
  
  // Criar uma cópia da conta com alterações opcionais
  BankAccount copyWith({
    String? name,
    String? bankName,
    String? accountType,
    double? balance,
    String? iconName,
    DateTime? balanceDate,
    String? bankId,
  }) {
    return BankAccount(
      id: id,
      name: name ?? this.name,
      bankName: bankName ?? this.bankName,
      accountType: accountType ?? this.accountType,
      balance: balance ?? this.balance,
      iconName: iconName ?? this.iconName,
      balanceDate: balanceDate ?? this.balanceDate,
      bankId: bankId ?? this.bankId,
    );
  }
} 