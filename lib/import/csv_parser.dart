// Leitor de extrato em CSV (Nubank conta, Nubank cartão, planilhas pt-BR).

import 'amount_date_parsing.dart';
import 'installments.dart';
import 'statement_model.dart';
import 'statement_parse_exception.dart';
import 'text_normalize.dart';

export 'statement_parse_exception.dart';

/// Onde está cada informação no CSV. O app guarda um por banco/arquivo
/// ([toJson]/[fromJson]) para não perguntar de novo.
///
/// Colunas são índices a partir de 0. Use [amountColumn] (valor com sinal)
/// ou o par [creditColumn]/[debitColumn] (valor = crédito − débito).
class CsvColumnMapping {
  final int dateColumn;
  final int descriptionColumn;
  final int? amountColumn;
  final int? creditColumn;
  final int? debitColumn;

  /// Saldo depois do movimento, quando a planilha traz.
  final int? balanceColumn;

  /// Identificador do banco (o "Identificador" do Nubank) → externalId.
  final int? idColumn;

  /// Tokens `dd`, `MM`, `yyyy`, `yy` (ver [parseDateWithFormat]).
  final String dateFormat;

  /// "," ou "."; null = deduzir valor a valor.
  final String? decimalSeparator;

  /// Inverte o sinal lido. Fatura do Nubank em CSV traz compra positiva; no
  /// contrato compra é saída (negativa).
  final bool invertSign;

  final bool hasHeader;
  final StatementKind kind;
  final String? bankId;

  const CsvColumnMapping({
    required this.dateColumn,
    required this.descriptionColumn,
    this.amountColumn,
    this.creditColumn,
    this.debitColumn,
    this.balanceColumn,
    this.idColumn,
    this.dateFormat = 'dd/MM/yyyy',
    this.decimalSeparator,
    this.invertSign = false,
    this.hasHeader = true,
    this.kind = StatementKind.checking,
    this.bankId,
  });

  Map<String, Object?> toJson() => {
        'dateColumn': dateColumn,
        'descriptionColumn': descriptionColumn,
        'amountColumn': amountColumn,
        'creditColumn': creditColumn,
        'debitColumn': debitColumn,
        'balanceColumn': balanceColumn,
        'idColumn': idColumn,
        'dateFormat': dateFormat,
        'decimalSeparator': decimalSeparator,
        'invertSign': invertSign,
        'hasHeader': hasHeader,
        'kind': kind.name,
        'bankId': bankId,
      };

  factory CsvColumnMapping.fromJson(Map<String, Object?> j) => CsvColumnMapping(
        dateColumn: (j['dateColumn'] as num).toInt(),
        descriptionColumn: (j['descriptionColumn'] as num).toInt(),
        amountColumn: (j['amountColumn'] as num?)?.toInt(),
        creditColumn: (j['creditColumn'] as num?)?.toInt(),
        debitColumn: (j['debitColumn'] as num?)?.toInt(),
        balanceColumn: (j['balanceColumn'] as num?)?.toInt(),
        idColumn: (j['idColumn'] as num?)?.toInt(),
        dateFormat: j['dateFormat'] as String? ?? 'dd/MM/yyyy',
        decimalSeparator: j['decimalSeparator'] as String?,
        invertSign: j['invertSign'] as bool? ?? false,
        hasHeader: j['hasHeader'] as bool? ?? true,
        kind: StatementKind.values.firstWhere(
          (k) => k.name == j['kind'],
          orElse: () => StatementKind.checking,
        ),
        bankId: j['bankId'] as String?,
      );

  bool get _valid => amountColumn != null || creditColumn != null || debitColumn != null;
}

class _Row {
  final List<String> cells;
  final int line;
  const _Row(this.cells, this.line);
}

const _dateFormats = ['dd/MM/yyyy', 'yyyy-MM-dd', 'dd/MM/yy', 'dd-MM-yyyy', 'dd.MM.yyyy', 'MM/dd/yyyy'];

class CsvParser {
  CsvParser._();

  /// Separador mais consistente entre `;`, tab e `,` nas primeiras linhas,
  /// contando só fora de aspas.
  static String detectDelimiter(String text) {
    final lines = text.split(RegExp(r'\r?\n')).where((l) => l.trim().isNotEmpty).take(10).toList();
    if (lines.isEmpty) return ',';
    var best = ',';
    var bestScore = -1.0;
    for (final d in const [';', '\t', ',']) {
      final counts = lines.map((l) => _countOutsideQuotes(l, d)).toList();
      final freq = <int, int>{};
      for (final c in counts) {
        if (c > 0) freq[c] = (freq[c] ?? 0) + 1;
      }
      if (freq.isEmpty) continue;
      final mode = freq.entries.reduce((a, b) => a.value >= b.value ? a : b);
      final score = mode.value / lines.length + mode.key / 1000;
      if (score > bestScore) {
        best = d;
        bestScore = score;
      }
    }
    return best;
  }

  static int _countOutsideQuotes(String line, String d) {
    var inQuotes = false, n = 0;
    for (var i = 0; i < line.length; i++) {
      final c = line[i];
      if (c == '"') {
        inQuotes = !inQuotes;
      } else if (!inQuotes && c == d) {
        n++;
      }
    }
    return n;
  }

  /// Linhas do CSV (RFC 4180: aspas, `""` escapado, quebra de linha dentro de
  /// aspas, CRLF). Remove BOM e ignora linhas totalmente vazias.
  static List<List<String>> parseRows(String text, {String? delimiter}) =>
      _parseRows(text, delimiter: delimiter).map((r) => r.cells).toList();

  static List<_Row> _parseRows(String text, {String? delimiter}) {
    var s = text.startsWith('﻿') ? text.substring(1) : text;
    s = s.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final d = delimiter ?? detectDelimiter(s);
    final rows = <_Row>[];
    var cells = <String>[];
    final cell = StringBuffer();
    var inQuotes = false;
    var line = 1, rowStart = 1;

    void endRow() {
      cells.add(cell.toString());
      cell.clear();
      if (cells.any((c) => c.trim().isNotEmpty)) rows.add(_Row(cells, rowStart));
      cells = <String>[];
    }

    for (var i = 0; i < s.length; i++) {
      final c = s[i];
      if (inQuotes) {
        if (c == '"') {
          if (i + 1 < s.length && s[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          if (c == '\n') line++;
          cell.write(c);
        }
      } else if (c == '"') {
        inQuotes = true;
      } else if (c == d) {
        cells.add(cell.toString());
        cell.clear();
      } else if (c == '\n') {
        endRow();
        line++;
        rowStart = line;
      } else {
        cell.write(c);
      }
    }
    if (cell.isNotEmpty || cells.isNotEmpty) endRow();
    return rows;
  }

  static String _norm(String h) => normalizeForMatch(h).replaceAll(RegExp(r'[^a-z0-9 ]'), ' ').trim();

  static bool _isDateCell(String s) {
    final p = parseStatementDate(s.trim());
    return p != null && p.year != null;
  }

  static bool _isAmountCell(String s) => !_isDateCell(s) && parseStatementAmount(s.trim()) != null;

  /// Palpite de mapeamento pelos nomes das colunas e, na falta, pelo
  /// conteúdo das linhas de amostra. Reconhece o CSV da conta Nubank
  /// (`Data,Valor,Identificador,Descrição`), da fatura Nubank
  /// (`date,title,amount`) e planilhas pt-BR (`Data;Descrição;Valor`,
  /// `Crédito`/`Débito`, `Saldo`). Devolve null quando não acha data,
  /// descrição e valor.
  static CsvColumnMapping? guessMapping(List<String> header, List<List<String>> sampleRows) {
    final hasHeader = !header.any(_isDateCell);
    final samples = [
      if (!hasHeader) header,
      ...sampleRows.where((r) => !identical(r, header)),
    ].take(30).toList();
    final names = hasHeader ? header.map(_norm).toList() : <String>[];

    int? date, desc, amount, credit, debit, balance, id;
    for (var i = 0; i < names.length; i++) {
      final n = names[i];
      if (n.isEmpty) continue;
      if (date == null && (n == 'date' || n == 'dt' || n.startsWith('data'))) {
        date = i;
      } else if (amount == null && (n.startsWith('valor') || n == 'amount' || n == 'quantia')) {
        amount = i;
      } else if (credit == null && (n.startsWith('credito') || n.startsWith('entrada'))) {
        credit = i;
      } else if (debit == null && (n.startsWith('debito') || n.startsWith('saida'))) {
        debit = i;
      } else if (balance == null && (n.startsWith('saldo') || n == 'balance')) {
        balance = i;
      } else if (id == null && (n == 'identificador' || n == 'id' || n == 'fitid')) {
        id = i;
      } else if (desc == null &&
          RegExp(r'^(descricao|description|title|historico|lancamento|estabelecimento|memo|detalhes|nome)')
              .hasMatch(n)) {
        desc = i;
      }
    }

    final width = [header.length, ...samples.map((r) => r.length)].reduce((a, b) => a > b ? a : b);
    List<String> col(int i) => [
          for (final r in samples)
            if (i < r.length && r[i].trim().isNotEmpty) r[i].trim(),
        ];
    bool mostly(int i, bool Function(String) f) {
      final v = col(i);
      return v.isNotEmpty && v.where(f).length >= (v.length * 0.8).ceil();
    }

    final used = {date, amount, credit, debit, balance, id}.whereType<int>().toSet();
    if (date == null) {
      for (var i = 0; i < width && date == null; i++) {
        if (!used.contains(i) && mostly(i, _isDateCell)) date = i;
      }
      if (date != null) used.add(date);
    }
    if (amount == null && credit == null && debit == null) {
      for (var i = 0; i < width && amount == null; i++) {
        if (!used.contains(i) && mostly(i, _isAmountCell)) amount = i;
      }
      if (amount != null) used.add(amount);
    }
    if (desc == null) {
      var bestLen = 0.0;
      for (var i = 0; i < width; i++) {
        if (used.contains(i)) continue;
        final v = col(i);
        if (v.isEmpty || mostly(i, _isAmountCell)) continue;
        final avg = v.fold<int>(0, (a, s) => a + s.length) / v.length;
        if (avg > bestLen) {
          bestLen = avg;
          desc = i;
        }
      }
    }
    if (date == null || desc == null || (amount == null && credit == null && debit == null)) return null;

    final dateSamples = col(date);
    final format = _dateFormats.firstWhere(
      (f) => dateSamples.isNotEmpty && dateSamples.every((s) => parseDateWithFormat(s, f) != null),
      orElse: () => 'dd/MM/yyyy',
    );

    final amountSamples = [for (final c in [amount, credit, debit, balance]) if (c != null) ...col(c)];
    String? decimal;
    if (amountSamples.any((s) => RegExp(r',\d{1,2}\s*[DCdc-]?$').hasMatch(s))) {
      decimal = ',';
    } else if (amountSamples.any((s) => RegExp(r'\.\d{1,2}$').hasMatch(s))) {
      decimal = '.';
    }

    final isNubankCard = names.contains('date') && names.contains('title') && names.contains('amount');
    final isNubankChecking = names.length >= 4 &&
        names.contains('data') &&
        names.contains('valor') &&
        names.contains('identificador') &&
        names.contains('descricao');

    return CsvColumnMapping(
      dateColumn: date,
      descriptionColumn: desc,
      amountColumn: amount,
      creditColumn: credit,
      debitColumn: debit,
      balanceColumn: balance,
      idColumn: id,
      dateFormat: format,
      decimalSeparator: decimal,
      invertSign: isNubankCard,
      hasHeader: hasHeader,
      kind: isNubankCard ? StatementKind.creditCard : StatementKind.checking,
      bankId: isNubankCard || isNubankChecking ? 'nubank' : null,
    );
  }

  static final _openingRe = RegExp(r'^saldo (anterior|inicial)');
  static final _ignoredRe = RegExp(r'^(saldo (do dia|final|atual|disponivel)|total)');

  /// Lê o CSV. Sem [mapping], usa [guessMapping]; se não der, lança
  /// [StatementParseException] (o app pode então pedir as colunas ao usuário).
  /// Linhas com data ou valor ilegível viram aviso.
  static ParsedStatement parse(String text, {CsvColumnMapping? mapping}) {
    if (text.trim().isEmpty) throw const StatementParseException('O arquivo CSV está vazio.');
    final rows = _parseRows(text);
    if (rows.isEmpty) throw const StatementParseException('O arquivo CSV está vazio.');
    final m = mapping ??
        guessMapping(rows.first.cells, rows.skip(1).take(30).map((r) => r.cells).toList());
    if (m == null || !m._valid) {
      throw const StatementParseException(
        'Não reconheci as colunas do CSV (data, descrição e valor). '
        'Escolha as colunas manualmente.',
      );
    }

    String cell(_Row r, int? i) => i == null || i >= r.cells.length ? '' : r.cells[i].trim();
    double? money(String s) =>
        s.isEmpty ? null : parseStatementAmount(s, decimalSeparator: m.decimalSeparator)?.value;

    final entries = <ParsedEntry>[];
    final warnings = <String>[];
    double? opening;
    final delimiter = detectDelimiter(text);
    for (final r in m.hasHeader ? rows.skip(1) : rows) {
      final raw = r.cells.join(delimiter == '\t' ? '\t' : delimiter);
      final description = cell(r, m.descriptionColumn);
      final norm = normalizeForMatch(description);
      final balance = money(cell(r, m.balanceColumn));

      if (_openingRe.hasMatch(norm)) {
        opening = balance ?? money(cell(r, m.amountColumn));
        continue;
      }
      if (_ignoredRe.hasMatch(norm)) continue;

      final dateText = cell(r, m.dateColumn);
      final date = parseDateWithFormat(dateText, m.dateFormat) ?? _fallbackDate(dateText);
      if (date == null) {
        warnings.add('Linha ${r.line} ignorada: data ilegível ("$dateText").');
        continue;
      }

      double? amount;
      if (m.amountColumn != null) {
        amount = money(cell(r, m.amountColumn));
      } else {
        final c = money(cell(r, m.creditColumn));
        final d = money(cell(r, m.debitColumn));
        if (c != null || d != null) amount = (c?.abs() ?? 0) - (d?.abs() ?? 0);
      }
      if (amount == null) {
        warnings.add('Linha ${r.line} ignorada: valor ilegível.');
        continue;
      }
      if (m.invertSign) amount = -amount;
      if (amount == 0) amount = 0; // evita -0.0

      final marker = m.kind == StatementKind.creditCard ? parseInstallmentMarker(description) : null;
      final id = cell(r, m.idColumn);
      entries.add(ParsedEntry(
        date: date,
        description: description.isEmpty ? 'Movimento' : description,
        amount: amount,
        balanceAfter: balance,
        externalId: id.isEmpty ? null : id,
        installment: marker?.current,
        installments: marker?.total,
        raw: raw,
      ));
    }

    DateTime? first, last;
    for (final e in entries) {
      if (first == null || e.date.isBefore(first)) first = e.date;
      if (last == null || e.date.isAfter(last)) last = e.date;
    }
    final withBalance = entries.where((e) => e.balanceAfter != null);
    return ParsedStatement(
      source: StatementSource.csv,
      kind: m.kind,
      bankId: m.bankId,
      periodStart: first,
      periodEnd: last,
      openingBalance: m.kind == StatementKind.checking ? opening : null,
      closingBalance: withBalance.isEmpty ? null : withBalance.last.balanceAfter,
      entries: entries,
      warnings: warnings,
    );
  }

  static DateTime? _fallbackDate(String s) {
    final p = parseStatementDate(s);
    if (p == null || p.year == null) return null;
    return resolveDate(p);
  }
}
