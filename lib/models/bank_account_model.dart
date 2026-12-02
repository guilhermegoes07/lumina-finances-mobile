import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../finance/ledger.dart';
import '../security/secure_store.dart';
import '../security/user_data_repository.dart';
import '../services/auth_service.dart';
import 'bank_account.dart';
import 'transaction.dart';

/// Contas bancárias do usuário logado, compartilhadas entre as telas
/// (contas, formulário de lançamento, importação de extrato).
class BankAccountModel extends ChangeNotifier {
  static const _storeName = 'bankAccounts';

  List<BankAccount> _accounts = [];
  bool _loaded = false;

  List<BankAccount> get accounts => List.unmodifiable(_accounts);
  bool get loaded => _loaded;

  BankAccount? byId(String? id) {
    if (id == null) return null;
    for (final a in _accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  UserDataRepository get _repo => UserDataRepository.instance;

  /// Lê as contas. Conta de versão anterior (sem data do saldo) passa a ter
  /// o saldo informado valendo a partir de [today], sem mudar o valor.
  Future<void> load({DateTime? today}) async {
    final epoch = AuthService.sessionEpoch.value;
    final hoje = dateOnly(today ?? DateTime.now());
    List<BankAccount> lidas = [];
    var falhou = false;
    try {
      final raw = await _repo.readUserList(_storeName);
      lidas = raw.map((j) => BankAccount.fromJson(jsonDecode(j))).toList();
    } on SecureStoreException {
      falhou = true;
    }
    var migrou = false;
    for (final a in lidas) {
      if (a.balanceDate == null) {
        a.balanceDate = hoje;
        migrou = true;
      }
    }
    if (AuthService.sessionEpoch.value != epoch) return;
    _accounts = lidas;
    _loaded = true;
    _readFailed = falhou;
    if (migrou) await _save();
    notifyListeners();
  }

  /// A lista gravada não pôde ser decifrada: gravar apagaria as contas.
  bool _readFailed = false;
  bool get readFailed => _readFailed;

  Future<void> _save() async {
    if (_readFailed) {
      throw const SecureStoreException('bankAccounts');
    }
    await _writeAll();
  }

  Future<void> _writeAll() => _repo.writeUserList(
      _storeName, _accounts.map((a) => jsonEncode(a.toJson())).toList());

  Future<void> add(BankAccount account) async {
    account.balanceDate ??= dateOnly(DateTime.now());
    _accounts = [..._accounts, account];
    await _save();
    notifyListeners();
  }

  Future<void> update(BankAccount account) async {
    _accounts = [
      for (final a in _accounts) a.id == account.id ? account : a,
    ];
    await _save();
    notifyListeners();
  }

  Future<void> delete(String id) async {
    _accounts = _accounts.where((a) => a.id != id).toList();
    await _save();
    notifyListeners();
  }

  /// Substitui a lista inteira (operações que mexem em duas contas).
  Future<void> replaceAll(List<BankAccount> accounts) async {
    _accounts = List.of(accounts);
    await _save();
    notifyListeners();
  }

  void reset() {
    _accounts = [];
    _loaded = false;
    _readFailed = false;
    notifyListeners();
  }

  /// Saldo da conta no fim do dia [at] (padrão: hoje): saldo informado na
  /// data do saldo + lançamentos ligados a ela a partir dessa data.
  static double balanceOf(BankAccount account, List<Transaction> transactions,
      {DateTime? today, DateTime? at}) {
    final limite = dateOnly(at ?? today ?? DateTime.now());
    final desde = account.balanceDate == null
        ? null
        : dateOnly(account.balanceDate!);
    if (desde != null && limite.isBefore(desde)) {
      // Antes da data do saldo: volta desfazendo o que saiu/entrou entre o
      // fim de [limite] e o começo de [desde].
      return transactions
          .where((t) =>
              t.accountId == account.id &&
              dateOnly(t.date).isAfter(limite) &&
              dateOnly(t.date).isBefore(desde))
          .fold(account.balance, (sum, t) => sum - t.signedAmount);
    }
    return transactions
        .where((t) =>
            t.accountId == account.id &&
            (desde == null || !dateOnly(t.date).isBefore(desde)) &&
            !dateOnly(t.date).isAfter(limite))
        .fold(account.balance, (sum, t) => sum + t.signedAmount);
  }

  double totalBalance(List<Transaction> transactions, {DateTime? today}) =>
      _accounts.fold(
          0.0, (sum, a) => sum + balanceOf(a, transactions, today: today));

  /// Novo valor do saldo informado para a conta ficar com [target] hoje
  /// (ajuste manual de saldo e conciliação com extrato).
  static double baseFor(BankAccount account, List<Transaction> transactions,
      double target,
      {DateTime? today}) {
    final atual = balanceOf(account, transactions, today: today);
    return account.balance + (target - atual);
  }
}
