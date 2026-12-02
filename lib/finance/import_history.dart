import 'dart:convert';
import 'dart:math';

import '../security/secure_store.dart';
import '../security/user_data_repository.dart';

/// Uma importação (arquivo do banco, foto de extrato ou lançamento em lote).
class ImportBatch {
  final String id;
  final DateTime createdAt;

  /// 'ofx', 'csv', 'pdf', 'ocr' ou 'lote'.
  final String source;

  /// Nome do arquivo ou descrição curta.
  final String label;
  final String? accountId;
  final String? bankId;
  final int count;
  final DateTime? firstDate;
  final DateTime? lastDate;

  /// A importação moveu o saldo inicial: valor anterior (JSON do
  /// OpeningBalance; null = não havia) para restaurar ao desfazer.
  final bool openingChanged;
  final Object? openingBefore;

  /// Ajuste feito no saldo informado da conta (para desfazer).
  final String? adjustedAccountId;
  final double accountDelta;

  ImportBatch({
    String? id,
    DateTime? createdAt,
    required this.source,
    required this.label,
    required this.count,
    this.accountId,
    this.bankId,
    this.firstDate,
    this.lastDate,
    this.openingChanged = false,
    this.openingBefore,
    this.adjustedAccountId,
    this.accountDelta = 0,
  })  : id = id ?? newBatchId(),
        createdAt = createdAt ?? DateTime.now();

  static String newBatchId() {
    final r = Random.secure();
    return 'imp${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}'
        '${List.generate(6, (_) => r.nextInt(36).toRadixString(36)).join()}';
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'source': source,
        'label': label,
        'count': count,
        if (accountId != null) 'accountId': accountId,
        if (bankId != null) 'bankId': bankId,
        if (firstDate != null) 'firstDate': firstDate!.toIso8601String(),
        if (lastDate != null) 'lastDate': lastDate!.toIso8601String(),
        if (openingChanged) 'openingChanged': true,
        if (openingChanged) 'openingBefore': openingBefore,
        if (adjustedAccountId != null) 'adjustedAccountId': adjustedAccountId,
        if (adjustedAccountId != null) 'accountDelta': accountDelta,
      };

  ImportBatch copyWith({
    bool? openingChanged,
    Object? openingBefore,
    String? adjustedAccountId,
    double? accountDelta,
  }) =>
      ImportBatch(
        id: id,
        createdAt: createdAt,
        source: source,
        label: label,
        count: count,
        accountId: accountId,
        bankId: bankId,
        firstDate: firstDate,
        lastDate: lastDate,
        openingChanged: openingChanged ?? this.openingChanged,
        openingBefore: openingBefore ?? this.openingBefore,
        adjustedAccountId: adjustedAccountId ?? this.adjustedAccountId,
        accountDelta: accountDelta ?? this.accountDelta,
      );

  static ImportBatch? fromJson(Object? j) {
    if (j is! Map) return null;
    final created = DateTime.tryParse('${j['createdAt']}');
    if (j['id'] is! String || created == null) return null;
    return ImportBatch(
      id: j['id'] as String,
      createdAt: created,
      source: '${j['source'] ?? 'lote'}',
      label: '${j['label'] ?? ''}',
      count: (j['count'] as num?)?.toInt() ?? 0,
      accountId: j['accountId'] as String?,
      bankId: j['bankId'] as String?,
      firstDate: DateTime.tryParse('${j['firstDate']}'),
      lastDate: DateTime.tryParse('${j['lastDate']}'),
      openingChanged: j['openingChanged'] == true,
      openingBefore: j['openingBefore'],
      adjustedAccountId: j['adjustedAccountId'] as String?,
      accountDelta: (j['accountDelta'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// Histórico de importações do usuário logado (cifrado), mais recente primeiro.
class ImportHistory {
  static const _name = 'importBatches';

  static Future<List<ImportBatch>> load() async {
    try {
      final raw = await UserDataRepository.instance.readUserList(_name);
      return raw
          .map((j) => ImportBatch.fromJson(jsonDecode(j)))
          .whereType<ImportBatch>()
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } on SecureStoreException {
      return [];
    }
  }

  static Future<void> _save(List<ImportBatch> list) => UserDataRepository
      .instance
      .writeUserList(_name, list.map((b) => jsonEncode(b.toJson())).toList());

  static Future<void> add(ImportBatch batch) async =>
      _save([batch, ...await load()]);

  static Future<void> update(ImportBatch batch) async => _save([
        for (final b in await load()) b.id == batch.id ? batch : b,
      ]);

  static Future<void> remove(String id) async =>
      _save((await load()).where((b) => b.id != id).toList());
}

/// Valor JSON livre por usuário (regras de categoria aprendidas, mapeamento
/// de colunas de CSV por banco).
class UserPrefsJson {
  static Future<Object?> read(String name) async {
    try {
      return await UserDataRepository.instance.readUserJson(name);
    } on SecureStoreException {
      return null;
    }
  }

  static Future<void> write(String name, Object? value) =>
      UserDataRepository.instance.writeUserJson(name, value);
}
