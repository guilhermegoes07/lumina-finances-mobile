// Leitor de OFX 1.x (SGML, tags sem fechamento) e 2.x (XML).

import 'dart:convert';

import 'amount_date_parsing.dart';
import 'installments.dart';
import 'statement_model.dart';
import 'statement_parse_exception.dart';

export 'statement_parse_exception.dart';

// ------------------------------------------------------------ encoding --

/// Caracteres do Windows-1252 nas posições 0x80–0x9F (onde o latin1 tem
/// controles C1). Posições indefinidas ficam como estão.
const _cp1252High = <int, int>{
  0x80: 0x20AC, 0x82: 0x201A, 0x83: 0x0192, 0x84: 0x201E, 0x85: 0x2026,
  0x86: 0x2020, 0x87: 0x2021, 0x88: 0x02C6, 0x89: 0x2030, 0x8A: 0x0160,
  0x8B: 0x2039, 0x8C: 0x0152, 0x8E: 0x017D, 0x91: 0x2018, 0x92: 0x2019,
  0x93: 0x201C, 0x94: 0x201D, 0x95: 0x2022, 0x96: 0x2013, 0x97: 0x2014,
  0x98: 0x02DC, 0x99: 0x2122, 0x9A: 0x0161, 0x9B: 0x203A, 0x9C: 0x0153,
  0x9E: 0x017E, 0x9F: 0x0178,
};

String _decodeCp1252(List<int> bytes) {
  final s = latin1.decode(bytes);
  if (!bytes.any((b) => b >= 0x80 && b <= 0x9F)) return s;
  return String.fromCharCodes(s.codeUnits.map((c) => _cp1252High[c] ?? c));
}

/// Decodifica os bytes de um arquivo OFX conforme o cabeçalho.
///
/// - BOM UTF-8, `encoding="UTF-8"` (2.x) ou `ENCODING:UTF-8` (1.x) → UTF-8.
/// - `CHARSET:1252`, `USASCII` ou sem declaração → Windows-1252 (o latin1
///   com aspas curvas, travessão e € nas posições 0x80–0x9F).
/// - `CHARSET:ISO-8859-1` → latin1.
///
/// Bancos brasileiros às vezes declaram 1252/USASCII e gravam UTF-8: se os
/// bytes não-ASCII formarem UTF-8 válido, vale o UTF-8 (texto latin1 real
/// quase nunca é UTF-8 válido por acaso).
String decodeOfxBytes(List<int> bytes) {
  if (bytes.length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF) {
    return utf8.decode(bytes.sublist(3), allowMalformed: true);
  }
  final head = latin1.decode(bytes.take(2048).toList()).toUpperCase();
  final declaredUtf8 = RegExp(r'ENCODING\s*[:=]\s*"?\s*UTF-?8').hasMatch(head);
  final hasHigh = bytes.any((b) => b >= 0x80);
  if (declaredUtf8 || hasHigh) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      if (declaredUtf8) return utf8.decode(bytes, allowMalformed: true);
    }
  }
  if (RegExp(r'CHARSET\s*:\s*ISO-?8859-?1').hasMatch(head)) return latin1.decode(bytes);
  return _decodeCp1252(bytes);
}

// --------------------------------------------------------------- datas --

final _ofxDate = RegExp(r'^\s*(\d{4})(\d{2})(\d{2})');

/// Data de campo OFX (`YYYYMMDD[HHMMSS[.XXX]][[±H[:TZ]]]`). Usa o dia como
/// impresso pelo banco (o fuso é o da própria instituição), sem converter
/// para UTC: o lançamento de 15/11 23h BRT continua em 15/11.
DateTime? parseOfxDate(String s) {
  final m = _ofxDate.firstMatch(s);
  if (m == null) return null;
  final y = int.parse(m.group(1)!), mo = int.parse(m.group(2)!), d = int.parse(m.group(3)!);
  if (mo < 1 || mo > 12 || d < 1) return null;
  if (d > DateTime(y, mo + 1, 0).day) return null;
  return DateTime(y, mo, d);
}

// ---------------------------------------------------------------- árvore --

class _Node {
  final String name;
  final String? value;
  final List<_Node> children = [];

  _Node(this.name, [this.value]);

  _Node? child(String n) {
    for (final c in children) {
      if (c.name == n) return c;
    }
    return null;
  }

  String? text(String n) {
    final v = child(n)?.value;
    return v == null || v.isEmpty ? null : v;
  }

  _Node? find(String n) {
    for (final c in children) {
      if (c.name == n) return c;
      final f = c.find(n);
      if (f != null) return f;
    }
    return null;
  }

  void findAll(Set<String> names, List<_Node> out) {
    for (final c in children) {
      if (names.contains(c.name)) {
        out.add(c);
      } else {
        c.findAll(names, out);
      }
    }
  }
}

final _token = RegExp(r'<([^>]*)>|([^<]+)');

String _decodeEntities(String s) {
  if (!s.contains('&')) return s;
  return s.replaceAllMapped(RegExp(r'&(#x[0-9a-fA-F]+|#\d+|amp|lt|gt|quot|apos|nbsp);'), (m) {
    final e = m.group(1)!;
    if (e.startsWith('#x')) return String.fromCharCode(int.parse(e.substring(2), radix: 16));
    if (e.startsWith('#')) return String.fromCharCode(int.parse(e.substring(1)));
    return const {'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': ' '}[e]!;
  });
}

/// Constrói a árvore aceitando os dois dialetos: no SGML um elemento seguido
/// de texto é folha e não precisa de `</TAG>`; agregados sempre fecham.
_Node _buildTree(String body) {
  final tokens = _token.allMatches(body).toList();
  final root = _Node('#root');
  final stack = <_Node>[root];
  for (var i = 0; i < tokens.length; i++) {
    final tag = tokens[i].group(1);
    if (tag == null) continue; // texto solto entre agregados
    final t = tag.trim();
    if (t.isEmpty || t.startsWith('?') || t.startsWith('!')) continue;
    if (t.startsWith('/')) {
      final name = t.substring(1).trim().toUpperCase();
      final idx = stack.lastIndexWhere((n) => n.name == name);
      if (idx > 0) stack.removeRange(idx, stack.length);
      continue;
    }
    final selfClosing = t.endsWith('/');
    final name = (selfClosing ? t.substring(0, t.length - 1) : t).trim().split(RegExp(r'\s')).first.toUpperCase();
    if (selfClosing) {
      stack.last.children.add(_Node(name, ''));
      continue;
    }
    final next = i + 1 < tokens.length ? tokens[i + 1] : null;
    final text = next?.group(2);
    if (text != null && text.trim().isNotEmpty) {
      stack.last.children.add(_Node(name, _decodeEntities(text.trim())));
      i++;
      final close = i + 1 < tokens.length ? tokens[i + 1].group(1)?.trim() : null;
      if (close != null && close.startsWith('/') && close.substring(1).trim().toUpperCase() == name) i++;
      continue;
    }
    final node = _Node(name);
    stack.last.children.add(node);
    stack.add(node);
  }
  return root;
}

// --------------------------------------------------------------- leitor --

class OfxParser {
  OfxParser._();

  static const _notOfx = 'O arquivo não parece ser um extrato OFX: não encontrei o '
      'cabeçalho OFXHEADER nem a marca <OFX>. Exporte de novo no app do banco '
      'escolhendo o formato OFX (Money/Quicken).';

  /// Lê o primeiro extrato (conta ou cartão) do arquivo. Se houver mais de um,
  /// avisa em [ParsedStatement.warnings].
  static ParsedStatement parse(String text) {
    final all = parseAll(text);
    if (all.length == 1) return all.first;
    final first = all.first;
    return ParsedStatement(
      source: first.source,
      kind: first.kind,
      bankId: first.bankId,
      accountHint: first.accountHint,
      periodStart: first.periodStart,
      periodEnd: first.periodEnd,
      openingBalance: first.openingBalance,
      closingBalance: first.closingBalance,
      entries: first.entries,
      warnings: [
        ...first.warnings,
        'O arquivo tem ${all.length} extratos (contas ou cartões); só o primeiro foi lido.',
      ],
    );
  }

  /// Todos os extratos do arquivo, na ordem em que aparecem.
  static List<ParsedStatement> parseAll(String text) {
    final start = text.toUpperCase().indexOf('<OFX>');
    if (start < 0) throw const StatementParseException(_notOfx);
    final root = _buildTree(text.substring(start));
    final stmts = <_Node>[];
    root.findAll({'STMTRS', 'CCSTMTRS'}, stmts);
    if (stmts.isEmpty) {
      throw const StatementParseException(
        'O arquivo OFX não tem extrato de conta nem de cartão (STMTRS/CCSTMTRS).',
      );
    }
    return [for (final s in stmts) _statement(s)];
  }

  static ParsedStatement _statement(_Node st) {
    final isCard = st.name == 'CCSTMTRS';
    final kind = isCard ? StatementKind.creditCard : StatementKind.checking;
    final acct = st.child(isCard ? 'CCACCTFROM' : 'BANKACCTFROM')?.text('ACCTID');
    final digits = acct?.replaceAll(RegExp(r'\D'), '') ?? '';
    final hint = digits.isEmpty ? null : digits.substring(digits.length > 4 ? digits.length - 4 : 0);

    final list = st.child('BANKTRANLIST');
    final warnings = <String>[];
    final entries = <ParsedEntry>[];
    for (final t in list?.children.where((c) => c.name == 'STMTTRN') ?? const <_Node>[]) {
      final e = _entry(t, isCard);
      if (e == null) {
        final id = t.text('FITID');
        warnings.add('Movimento ignorado${id == null ? '' : ' (FITID $id)'}: data ou valor ilegível.');
      } else {
        entries.add(e);
      }
    }

    final balStr = st.child('LEDGERBAL')?.text('BALAMT');
    final bal = balStr == null ? null : _amount(balStr);
    double? opening, closing;
    if (bal != null) {
      if (isCard) {
        closing = bal.abs();
      } else {
        closing = bal;
        if (warnings.isEmpty) {
          final sumCents = entries.fold<int>(0, (a, e) => a + (e.amount * 100).round());
          opening = ((bal * 100).round() - sumCents) / 100;
        }
      }
    }

    return ParsedStatement(
      source: StatementSource.ofx,
      kind: kind,
      accountHint: hint,
      periodStart: list?.text('DTSTART') == null ? null : parseOfxDate(list!.text('DTSTART')!),
      periodEnd: list?.text('DTEND') == null ? null : parseOfxDate(list!.text('DTEND')!),
      openingBalance: opening,
      closingBalance: closing,
      entries: entries,
      warnings: warnings,
    );
  }

  static double? _amount(String s) {
    final t = s.trim();
    final dec = t.contains(',') && !t.contains('.') ? ',' : '.';
    return parseStatementAmount(t, decimalSeparator: dec)?.value;
  }

  static ParsedEntry? _entry(_Node t, bool isCard) {
    final dateStr = t.text('DTPOSTED') ?? t.text('DTUSER');
    final date = dateStr == null ? null : parseOfxDate(dateStr);
    final amtStr = t.text('TRNAMT');
    final amount = amtStr == null ? null : _amount(amtStr);
    if (date == null || amount == null) return null;

    final name = t.text('NAME')?.trim() ?? '';
    final memo = t.text('MEMO')?.trim() ?? '';
    final String description;
    if (name.isEmpty || memo.isEmpty) {
      description = name.isEmpty ? memo : name;
    } else if (memo.toLowerCase().contains(name.toLowerCase())) {
      description = memo;
    } else if (name.toLowerCase().contains(memo.toLowerCase())) {
      description = name;
    } else {
      description = '$name - $memo';
    }

    final marker = isCard ? parseInstallmentMarker(description) : null;
    final raw = [
      for (final c in t.children)
        if (c.value != null) '${c.name}=${c.value}',
    ].join('; ');
    return ParsedEntry(
      date: date,
      description: description.isEmpty ? (t.text('TRNTYPE') ?? 'Movimento') : description,
      amount: amount,
      externalId: t.text('FITID'),
      installment: marker?.current,
      installments: marker?.total,
      raw: raw,
    );
  }
}
