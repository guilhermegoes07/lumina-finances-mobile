// Valores e datas como aparecem em extratos brasileiros (PDF, OCR, CSV, OFX).

import 'text_normalize.dart';

/// Valor lido de um extrato.
class ParsedAmount {
  /// Com sinal: negativo quando havia marcador de débito.
  final double value;

  /// Havia marcador explícito de sinal: "-", "+", "−", parênteses, sufixo
  /// "D"/"C" ou "-" no fim. Sem marcador, quem chama decide o sinal pelo
  /// contexto (seção do extrato, coluna, saldo).
  final bool explicitSign;

  /// Algum caractere foi corrigido (OCR: "O" → "0", "l" → "1").
  final bool corrected;

  const ParsedAmount(this.value, {this.explicitSign = false, this.corrected = false});

  @override
  String toString() => 'ParsedAmount($value, explicit: $explicitSign, corrected: $corrected)';
}

final _trailingDc = RegExp(r'^(.*[\d)])\s*([DdCc])$');
final _ocrCore = RegExp(r'^[\dOolI|.,]+$');
final _digitsCore = RegExp(r'^\d[\d.,]*\d$|^\d$');
final _realDigit = RegExp(r'\d');

final _ptThousands = RegExp(r'^\d{1,3}(\.\d{3})+$');
final _ptFull = RegExp(r'^(\d{1,3}(\.\d{3})*|\d+),\d+$');
final _enThousands = RegExp(r'^\d{1,3}(,\d{3})+$');
final _enFull = RegExp(r'^(\d{1,3}(,\d{3})*|\d+)\.\d+$');
final _integer = RegExp(r'^\d+$');

String _unifyDashes(String s) => s
    .replaceAll('−', '-') // − sinal de menos
    .replaceAll('–', '-') // – travessão curto
    .replaceAll('—', '-') // — travessão
    .replaceAll(RegExp(r'[   ]'), ' ');

String _ocrFix(String s) => s
    .replaceAll('O', '0')
    .replaceAll('o', '0')
    .replaceAll('l', '1')
    .replaceAll('I', '1')
    .replaceAll('|', '1');

/// Lê um valor de extrato: "1.234,56", "-1.234,56", "1.234,56-",
/// "(1.234,56)", "R$ 1.234,56", "1.234,56 D"/"C", "- R$ 12,00", "−12,00",
/// e também ponto decimal ("-45.90", "1,234.56").
///
/// [decimalSeparator] força a interpretação ("," ou "."); sem ele, o
/// separador decimal é deduzido (o último separador com 1 ou 2 dígitos
/// depois; "1.234" sozinho é milhar).
///
/// [allowOcrFixes] troca "O"/"o" por "0" e "l"/"I"/"|" por "1" e marca
/// [ParsedAmount.corrected].
ParsedAmount? parseStatementAmount(
  String input, {
  bool allowOcrFixes = false,
  String? decimalSeparator,
}) {
  var s = _unifyDashes(input).trim();
  if (s.isEmpty) return null;

  var signs = 0;
  var negative = false;

  final dc = _trailingDc.firstMatch(s);
  if (dc != null) {
    s = dc.group(1)!.trim();
    signs++;
    negative = dc.group(2)!.toUpperCase() == 'D';
  }

  if (s.startsWith('(') && s.endsWith(')')) {
    s = s.substring(1, s.length - 1).trim();
    signs++;
    negative = true;
  }

  s = s.replaceAll(' ', '');
  // Prefixos: sinal e "R$" em qualquer ordem ("-R$12", "R$-12").
  var changed = true;
  while (changed && s.isNotEmpty) {
    changed = false;
    if (s.startsWith('R\$') || s.startsWith('r\$')) {
      s = s.substring(2);
      changed = true;
    } else if (s.startsWith('-') || s.startsWith('+')) {
      signs++;
      negative = s[0] == '-';
      s = s.substring(1);
      changed = true;
    }
  }
  if (s.endsWith('-') || s.endsWith('+')) {
    signs++;
    negative = s.endsWith('-');
    s = s.substring(0, s.length - 1);
  }
  if (signs > 1 || s.isEmpty) return null;

  var corrected = false;
  if (allowOcrFixes && _ocrCore.hasMatch(s) && _realDigit.hasMatch(s)) {
    final fixed = _ocrFix(s);
    corrected = fixed != s;
    s = fixed;
  }
  if (!_digitsCore.hasMatch(s)) return null;

  final number = _toDouble(s, decimalSeparator);
  if (number == null) return null;
  return ParsedAmount(
    negative ? -number : number,
    explicitSign: signs == 1,
    corrected: corrected,
  );
}

double? _toDouble(String s, String? decimal) {
  String? canonical;
  if (decimal == ',') {
    if (_integer.hasMatch(s)) {
      canonical = s;
    } else if (_ptThousands.hasMatch(s)) {
      canonical = s.replaceAll('.', '');
    } else if (_ptFull.hasMatch(s)) {
      canonical = s.replaceAll('.', '').replaceAll(',', '.');
    }
  } else if (decimal == '.') {
    if (_integer.hasMatch(s)) {
      canonical = s;
    } else if (_enThousands.hasMatch(s)) {
      canonical = s.replaceAll(',', '');
    } else if (_enFull.hasMatch(s)) {
      canonical = s.replaceAll(',', '');
    }
  } else {
    final lastComma = s.lastIndexOf(',');
    final lastDot = s.lastIndexOf('.');
    if (lastComma < 0 && lastDot < 0) {
      canonical = s;
    } else if (lastComma >= 0 && lastDot >= 0) {
      if (lastComma > lastDot && _ptFull.hasMatch(s)) {
        canonical = s.replaceAll('.', '').replaceAll(',', '.');
      } else if (lastDot > lastComma && _enFull.hasMatch(s)) {
        canonical = s.replaceAll(',', '');
      }
    } else if (lastComma >= 0) {
      if (RegExp(r'^\d+,\d{1,2}$').hasMatch(s)) {
        canonical = s.replaceAll(',', '.');
      } else if (_enThousands.hasMatch(s)) {
        canonical = s.replaceAll(',', '');
      }
    } else {
      if (_ptThousands.hasMatch(s)) {
        canonical = s.replaceAll('.', '');
      } else if (RegExp(r'^\d+\.\d+$').hasMatch(s)) {
        canonical = s;
      }
    }
  }
  return canonical == null ? null : double.tryParse(canonical);
}

final _amountLikeCore = RegExp(r'^(\d{1,3}(\.\d{3})*|\d+),\d{2}$');

/// O texto parece um valor monetário impresso em extrato PDF/OCR: exige
/// centavos com vírgula ("12,00"), aceitando sinal, "R$", parênteses e
/// sufixo D/C. Tolera "O" no lugar de "0" (para a correção ser marcada
/// depois). Datas ("15/11"), anos e parcelas ("3/10") não passam.
bool looksLikeStatementAmount(String token) {
  var s = _unifyDashes(token).replaceAll(' ', '');
  s = s.replaceAll(RegExp(r'^[(+\-]*(R\$)?[+\-]?'), '');
  s = s.replaceAll(RegExp(r'[)]?[DdCc+\-]?$'), '');
  if (s.isEmpty || !_ocrCore.hasMatch(s)) return false;
  if (_realDigit.allMatches(s).length < 2) return false;
  return _amountLikeCore.hasMatch(_ocrFix(s));
}

// ---------------------------------------------------------------- datas --

/// Data como impressa, possivelmente sem ano ("15 NOV", "15/11").
class PartialDate {
  final int day;
  final int month;
  final int? year;

  const PartialDate(this.day, this.month, [this.year]);

  @override
  bool operator ==(Object other) =>
      other is PartialDate && other.day == day && other.month == month && other.year == year;

  @override
  int get hashCode => Object.hash(day, month, year);

  @override
  String toString() => 'PartialDate($day/$month/${year ?? '?'})';
}

const _monthNames = <String, int>{
  'jan': 1, 'janeiro': 1,
  'fev': 2, 'fevereiro': 2,
  'mar': 3, 'marco': 3,
  'abr': 4, 'abril': 4,
  'mai': 5, 'maio': 5,
  'jun': 6, 'junho': 6,
  'jul': 7, 'julho': 7,
  'ago': 8, 'agosto': 8,
  'set': 9, 'setembro': 9,
  'out': 10, 'outubro': 10,
  'nov': 11, 'novembro': 11,
  'dez': 12, 'dezembro': 12,
};

const _monthAlt =
    'janeiro|fevereiro|marco|abril|maio|junho|julho|agosto|setembro|outubro|novembro|dezembro|'
    'jan|fev|mar|abr|mai|jun|jul|ago|set|out|nov|dez';

final _isoDate = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[t ].*)?$');
final _numFull = RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4}|\d{2})$');
final _numShort = RegExp(r'^(\d{2})[/.-](\d{2})$');
final _named = RegExp(
    r'^(\d{1,2})(?:\s+de\s+|\s*/\s*|\s*-\s*|\s+)(' + _monthAlt + r')\.?'
    r'(?:(?:\s+de\s+|\s*/\s*|\s*-\s*|\s+)(\d{4}))?$');

int _daysInMonth(int year, int month) => DateTime.utc(year, month + 1, 0).day;

PartialDate? _validated(int d, int m, int? y) {
  if (m < 1 || m > 12 || d < 1) return null;
  final max = y == null ? (m == 2 ? 29 : _daysInMonth(2000, m)) : _daysInMonth(y, m);
  if (d > max) return null;
  return PartialDate(d, m, y);
}

int _fullYear(String y) => y.length == 2 ? 2000 + int.parse(y) : int.parse(y);

/// Lê uma data de extrato: "dd/MM/yyyy", "dd/MM/yy", "dd/MM", "dd MMM",
/// "dd MMM yyyy", "dd de mês de yyyy", "yyyy-MM-dd". Mês por nome em pt-BR
/// (abreviado ou completo, qualquer caixa). Sem ano, [PartialDate.year] é
/// null; use [resolveDate].
///
/// "dd/MM" sem ano exige dois dígitos em cada parte, para não confundir com
/// parcela ("3/10") ou numeração de página ("1/3").
PartialDate? parseStatementDate(String input) {
  final s = normalizeForMatch(input);
  if (s.isEmpty) return null;
  var m = _isoDate.firstMatch(s);
  if (m != null) {
    return _validated(int.parse(m.group(3)!), int.parse(m.group(2)!), int.parse(m.group(1)!));
  }
  m = _numFull.firstMatch(s);
  if (m != null) {
    return _validated(int.parse(m.group(1)!), int.parse(m.group(2)!), _fullYear(m.group(3)!));
  }
  m = _numShort.firstMatch(s);
  if (m != null) return _validated(int.parse(m.group(1)!), int.parse(m.group(2)!), null);
  m = _named.firstMatch(s);
  if (m != null) {
    final month = _monthNames[m.group(2)!]!;
    final y = m.group(3);
    return _validated(int.parse(m.group(1)!), month, y == null ? null : int.parse(y));
  }
  return null;
}

/// Data completa a partir de uma [PartialDate].
///
/// Com ano impresso, só valida. Sem ano, escolhe o ano que põe a data dentro
/// do período do extrato (ou mais perto dele), o que resolve a virada
/// dez→jan. Sem período, usa a data mais recente que não passa de [today]
/// (com folga de 7 dias). Devolve null para data impossível (29/02 sem ano
/// bissexto por perto).
DateTime? resolveDate(
  PartialDate d, {
  DateTime? periodStart,
  DateTime? periodEnd,
  DateTime? today,
}) {
  if (d.year != null) {
    final v = _validated(d.day, d.month, d.year);
    return v == null ? null : DateTime(d.year!, d.month, d.day);
  }
  if (periodStart != null || periodEnd != null) {
    final end = periodEnd ?? periodStart!.add(const Duration(days: 62));
    final start = periodStart ?? end.subtract(const Duration(days: 62));
    DateTime? best;
    var bestScore = 1 << 30;
    for (final y in [end.year - 1, end.year, end.year + 1]) {
      if (_validated(d.day, d.month, y) == null) continue;
      final c = DateTime(y, d.month, d.day);
      final score = c.isBefore(start)
          ? start.difference(c).inDays
          : c.isAfter(end)
              ? c.difference(end).inDays
              : 0;
      if (score < bestScore) {
        best = c;
        bestScore = score;
      }
    }
    return best;
  }
  final ref = today ?? DateTime.now();
  final limit = DateTime(ref.year, ref.month, ref.day).add(const Duration(days: 7));
  for (final y in [ref.year, ref.year - 1]) {
    if (_validated(d.day, d.month, y) == null) continue;
    final c = DateTime(y, d.month, d.day);
    if (!c.isAfter(limit)) return c;
  }
  return null;
}

/// Lê data de CSV pelo formato configurado: tokens `dd`, `d`, `MM`, `M`,
/// `yyyy`, `yy`; o resto é separador literal. Aceita dia/mês com 1 ou 2
/// dígitos e hora depois da data ("2026-11-15T10:00:00").
DateTime? parseDateWithFormat(String input, String format) {
  final s = input.trim();
  final order = <String>[];
  final pattern = StringBuffer('^');
  var i = 0;
  while (i < format.length) {
    if (format.startsWith('yyyy', i)) {
      pattern.write(r'(\d{4})');
      order.add('y');
      i += 4;
    } else if (format.startsWith('yy', i)) {
      pattern.write(r'(\d{2})');
      order.add('y');
      i += 2;
    } else if (format.startsWith('dd', i) || format.startsWith('MM', i)) {
      pattern.write(r'(\d{1,2})');
      order.add(format[i] == 'd' ? 'd' : 'm');
      i += 2;
    } else if (format[i] == 'd' || format[i] == 'M') {
      pattern.write(r'(\d{1,2})');
      order.add(format[i] == 'd' ? 'd' : 'm');
      i += 1;
    } else {
      pattern.write(RegExp.escape(format[i]));
      i += 1;
    }
  }
  pattern.write(r'(?:[T\s].*)?$');
  final m = RegExp(pattern.toString()).firstMatch(s);
  if (m == null) return null;
  int? d, mo, y;
  for (var k = 0; k < order.length; k++) {
    final g = m.group(k + 1)!;
    switch (order[k]) {
      case 'd':
        d = int.parse(g);
      case 'm':
        mo = int.parse(g);
      case 'y':
        y = _fullYear(g);
    }
  }
  if (d == null || mo == null || y == null) return null;
  if (_validated(d, mo, y) == null) return null;
  return DateTime(y, mo, d);
}

const _dateInText = r'(\d{1,2}[/.-]\d{1,2}(?:[/.-](?:\d{4}|\d{2}))?'
    r'|\d{1,2}(?:\s+de\s+|\s*/\s*|\s+)(?:' + _monthAlt + r')\.?'
    r'(?:(?:\s+de\s+|\s*/\s*|\s+)\d{4})?)';

final _rangeRe = RegExp(
  r'(?:^|[^\d])' + _dateInText + r'\s*(?:a|ate|as|-)\s*' + _dateInText + r'(?![\d])',
);

/// Procura um intervalo de datas numa linha ("01/11/2026 a 30/11/2026",
/// "TRANSAÇÕES DE 03 OUT A 03 NOV", "01 DE NOVEMBRO DE 2026 a 30 DE ...").
(PartialDate, PartialDate)? findDateRange(String line) {
  final s = normalizeForMatch(line);
  for (final m in _rangeRe.allMatches(s)) {
    final a = parseStatementDate(m.group(1)!);
    final b = parseStatementDate(m.group(2)!);
    if (a != null && b != null) return (a, b);
  }
  return null;
}

final _anyDate = RegExp(r'(?:^|[^\d])' + _dateInText + r'(?![\d])');

/// Todas as datas legíveis de uma linha, na ordem em que aparecem.
List<PartialDate> findDates(String line) {
  final s = normalizeForMatch(line);
  final out = <PartialDate>[];
  for (final m in _anyDate.allMatches(s)) {
    final d = parseStatementDate(m.group(1)!);
    if (d != null) out.add(d);
  }
  return out;
}
