// Leitor de extrato a partir de texto posicionado (PDF com texto ou OCR).
//
// Etapas: agrupa fragmentos em linhas por página → quebra em palavras com x →
// acha data no começo da linha, valores no fim e colunas valor/saldo →
// aplica as regras do perfil (palavras de sinal, saldos, totais) → monta os
// movimentos, juntando descrição quebrada em duas linhas e herdando a data
// do cabeçalho do dia.

import 'dart:math' as math;

import 'amount_date_parsing.dart';
import 'installments.dart';
import 'statement_model.dart';
import 'text_normalize.dart';

// ---------------------------------------------------------------- linhas --

/// Palavra com posição horizontal. Quando o extrator entrega a linha inteira
/// num fragmento só, o x de cada palavra é interpolado pela posição do
/// caractere (aproximado, mas suficiente para separar colunas).
class TextWord {
  final String text;
  final double left;
  final double right;
  final double confidence;

  const TextWord(this.text, this.left, this.right, this.confidence);

  @override
  String toString() => 'TextWord($text, ${left.toStringAsFixed(3)}..${right.toStringAsFixed(3)})';
}

/// Linha visual de uma página.
class TextLine {
  final int page;
  final double top;
  final double bottom;

  /// Ordenadas por x.
  final List<TextWord> words;

  const TextLine(this.page, this.top, this.bottom, this.words);

  String get text => words.map((w) => w.text).join(' ');

  /// Menor confiança entre as palavras.
  double get confidence => words.isEmpty ? 1 : words.map((w) => w.confidence).reduce(math.min);

  double get height => bottom - top;

  @override
  String toString() => 'TextLine(p$page, ${top.toStringAsFixed(3)}: "$text")';
}

final _wordRe = RegExp(r'\S+');

List<TextWord> _wordsOf(TextFragment f) {
  final t = f.text;
  if (t.isEmpty) return const [];
  final width = f.right - f.left;
  return [
    for (final m in _wordRe.allMatches(t))
      TextWord(
        m.group(0)!,
        f.left + width * m.start / t.length,
        f.left + width * m.end / t.length,
        f.confidence,
      ),
  ];
}

class _LineGroup {
  final List<TextFragment> frags = [];
  double top = 0, bottom = 0;

  void add(TextFragment f) {
    frags.add(f);
    final n = frags.length;
    top += (f.top - top) / n;
    bottom += (f.bottom - bottom) / n;
  }

  bool accepts(TextFragment f) {
    final overlap = math.min(bottom, f.bottom) - math.max(top, f.top);
    final minH = math.min(bottom - top, f.height);
    if (minH <= 0) return (f.centerY - (top + bottom) / 2).abs() < 0.002;
    return overlap >= 0.5 * minH;
  }
}

/// Agrupa fragmentos em linhas por página: um fragmento entra na linha
/// corrente quando a sobreposição vertical é de pelo menos metade da altura
/// do menor dos dois (tolerância relativa ao tamanho do texto, que absorve o
/// desalinhamento do OCR). Aceita fragmento por palavra ou por trecho de
/// linha, em qualquer ordem.
List<TextLine> groupIntoLines(List<TextFragment> fragments) {
  final byPage = <int, List<TextFragment>>{};
  for (final f in fragments) {
    if (f.text.trim().isEmpty) continue;
    byPage.putIfAbsent(f.page, () => []).add(f);
  }
  final lines = <TextLine>[];
  for (final page in byPage.keys.toList()..sort()) {
    final frs = byPage[page]!..sort((a, b) => a.centerY.compareTo(b.centerY));
    final groups = <_LineGroup>[];
    for (final f in frs) {
      if (groups.isNotEmpty && groups.last.accepts(f)) {
        groups.last.add(f);
      } else {
        groups.add(_LineGroup()..add(f));
      }
    }
    for (final g in groups) {
      final words = [for (final f in g.frags) ..._wordsOf(f)]..sort((a, b) => a.left.compareTo(b.left));
      lines.add(TextLine(page, g.top, g.bottom, words));
    }
  }
  return lines;
}

// ---------------------------------------------------------------- regras --

/// Papel especial de uma linha, decidido pelo texto da descrição.
enum LineRole { none, opening, closing, previousBalance, sectionCredit, sectionDebit, skip }

final _openingRe = RegExp(r'^saldo (anterior|inicial)\b');
final _closingRe = RegExp(r'^saldo final\b');
final _sectionCreditRe = RegExp(r'^(total de (entradas|creditos)\b|(entradas|creditos)$)');
final _sectionDebitRe = RegExp(r'^(total de (saidas|debitos)\b|(saidas|debitos)$)');
final _skipRe = RegExp(
  r'^(saldo do dia|s ?a ?l ?d ?o( d ?o d ?i ?a)?$|saldo (atual|disponivel|bloqueado|total|em c ?/ ?c)\b|'
  r'total( (de|do|da|dos|das|geral|em|no|na|a|por)\b|$)|subtotal\b|lancamentos futuros)',
);

final _creditWords = RegExp(
  r'\b(recebid[ao]s?|recebimento|credito|deposito|salario|estorno|rendimentos?|resgate|reembolso|devolucao|cashback)\b',
);
final _debitWords = RegExp(
  r'\b(enviad[ao]s?|compras?|pagamento|pagto|pgto|pag|saque|tarifa|tar|debito|boleto|iof|juros|aplicacao|encargos?|anuidade|mensalidade)\b',
);

/// Regras de leitura. A base é o comportamento genérico de conta corrente;
/// os perfis de banco sobrescrevem o que muda.
class StatementRules {
  const StatementRules();

  StatementKind get kind => StatementKind.checking;

  /// Linha com valor e sem data usa a data da última linha datada (extratos
  /// que agrupam por dia).
  bool get inheritDates => true;

  /// Coluna de saldo à direita do valor. null = deduzir pelas linhas.
  bool? get hasBalanceColumn => null;

  /// Sinal (no contrato: + entrada, − saída) de valor impresso sem sinal
  /// quando o layout do banco define isso. null = deduzir (saldo, seção,
  /// palavra) e, sem pista, assumir saída com confiança reduzida.
  int? get unsignedDefault => null;

  /// O sinal impresso é o oposto do contrato (fatura: compra impressa
  /// positiva, crédito impresso com "−").
  bool get printedSignInverted => false;

  /// Ler "3/10" / "Parcela 3/10" na descrição.
  bool get detectInstallments => false;

  /// [norm]: descrição sem data e sem valores, normalizada
  /// (minúsculas, sem acento).
  LineRole roleOf(String norm) {
    if (_openingRe.hasMatch(norm)) return LineRole.opening;
    if (_closingRe.hasMatch(norm)) return LineRole.closing;
    if (_sectionCreditRe.hasMatch(norm)) return LineRole.sectionCredit;
    if (_sectionDebitRe.hasMatch(norm)) return LineRole.sectionDebit;
    if (_skipRe.hasMatch(norm)) return LineRole.skip;
    return LineRole.none;
  }

  /// Sinal sugerido pela descrição, ou null.
  int? keywordSign(String norm) {
    if (_creditWords.hasMatch(norm)) return 1;
    if (_debitWords.hasMatch(norm)) return -1;
    return null;
  }
}

final _cardClosingRe = RegExp(r'^(total (a pagar|da fatura|desta fatura)|valor total (da fatura|a pagar))\b');
final _cardPreviousRe = RegExp(r'^(fatura anterior|saldo anterior|saldo da fatura anterior)\b');
final _cardSkipRe = RegExp(
  r'^(pagamento minimo|valor minimo|limite|total de compras|outros lancamentos|saldo restante|saldo em atraso|'
  r'pagamentos? e financiamentos|resumo)',
);
final _cardCreditWords = RegExp(r'\b(pagamento|estorno|credito|reembolso|cashback|devolucao)\b');

/// Comportamento de fatura de cartão: compra impressa positiva vira saída,
/// "−" é crédito (pagamento/estorno), cada linha tem a própria data.
mixin CardRules on StatementRules {
  @override
  StatementKind get kind => StatementKind.creditCard;

  @override
  bool get inheritDates => false;

  @override
  bool? get hasBalanceColumn => false;

  @override
  int? get unsignedDefault => -1;

  @override
  bool get printedSignInverted => true;

  @override
  bool get detectInstallments => true;

  @override
  LineRole roleOf(String norm) {
    if (_cardClosingRe.hasMatch(norm)) return LineRole.closing;
    if (_cardPreviousRe.hasMatch(norm)) return LineRole.previousBalance;
    if (_cardSkipRe.hasMatch(norm)) return LineRole.skip;
    final base = super.roleOf(norm);
    return base == LineRole.opening ? LineRole.previousBalance : base;
  }

  @override
  int? keywordSign(String norm) => _cardCreditWords.hasMatch(norm) ? 1 : null;
}

// ----------------------------------------------------------------- leitura --

class _Amount {
  final int start, end; // índices de palavra, inclusivos
  final ParsedAmount value;
  final double right;
  const _Amount(this.start, this.end, this.value, this.right);
}

const _amountPrefixes = {'R\$', 'r\$', '-', '+', '−', '–', '-R\$', '−R\$', '+R\$', '–R\$'};
const _amountSuffixes = {'D', 'C', '-', '+'};

List<_Amount> _findAmounts(List<TextWord> words, int from) {
  final out = <_Amount>[];
  var i = from;
  while (i < words.length) {
    if (!looksLikeStatementAmount(words[i].text)) {
      i++;
      continue;
    }
    // Sinal/"R\$"/"D"/"C" só contam colados ao número (no máximo ~2
    // caracteres de distância): um " - " da descrição não é sinal.
    final w = words[i];
    final maxGap = 2 * (w.right - w.left) / w.text.length;
    var s = i, e = i;
    while (s - 1 >= from &&
        _amountPrefixes.contains(words[s - 1].text) &&
        words[s].left - words[s - 1].right <= maxGap) {
      s--;
    }
    if (e + 1 < words.length &&
        _amountSuffixes.contains(words[e + 1].text) &&
        words[e + 1].left - words[e].right <= maxGap) {
      e++;
    }
    final text = words.sublist(s, e + 1).map((w) => w.text).join(' ');
    final v = parseStatementAmount(text, allowOcrFixes: true) ??
        parseStatementAmount(words[i].text, allowOcrFixes: true);
    if (v != null) {
      out.add(_Amount(s, e, v, words[e].right));
      i = e + 1;
    } else {
      i++;
    }
  }
  return out;
}

final _ocrDateWord = RegExp(r'^[\dOolI|]{1,2}[/.-][\dOolI|]{1,2}([/.-][\dOolI|]{2,4})?$');

/// Data no começo da linha: (data, nº de palavras, corrigida por OCR).
(PartialDate, int, bool)? _leadingDate(List<TextWord> words) {
  for (final k in const [5, 3, 2, 1]) {
    if (k > words.length) continue;
    final d = parseStatementDate(words.take(k).map((w) => w.text).join(' '));
    if (d != null) return (d, k, false);
  }
  if (words.isNotEmpty && _ocrDateWord.hasMatch(words.first.text)) {
    final fixed = words.first.text
        .replaceAll(RegExp('[Oo]'), '0')
        .replaceAll(RegExp('[lI|]'), '1');
    final d = parseStatementDate(fixed);
    if (d != null) return (d, 1, true);
  }
  return null;
}

final _strongFooterRe = RegExp(r'^(pagina \d+|\d+ ?(de|/) ?\d+$|\d+$)|\bpagina \d+ ?(de|/) ?\d+');
final _weakFooterRe = RegExp(
  r'ouvidoria|\bsac\b|central de atendimento|atendimento|duvida|extrato gerado|emitido em|cnpj|'
  r'nu pagamentos|instituicao de pagamento|itau unibanco|www\.|\.com\.br',
);
const _headerVocab = {
  'data', 'dia', 'lancamento', 'lancamentos', 'descricao', 'historico', 'valor', 'valores', 'saldo', 'saldos',
  'r', 'documento', 'doc', 'movimentacao', 'movimentacoes', 'debito', 'credito', 'debitos', 'creditos',
  'detalhes', 'transacao', 'transacoes', 'operacao', 'agencia', 'origem',
};

bool _isColumnHeader(String norm) {
  final tokens = norm.replaceAll(RegExp(r'[^a-z0-9 ]'), ' ').split(' ').where((t) => t.isNotEmpty).toList();
  return tokens.length >= 2 && tokens.every(_headerVocab.contains);
}

class _Draft {
  final DateTime date;
  final List<String> desc;
  final double amount;
  final double? balance;
  double confidence;
  final List<String> raw;
  final int page;
  double lastBottom;
  final double descLeft;

  _Draft({
    required this.date,
    required this.desc,
    required this.amount,
    required this.balance,
    required this.confidence,
    required this.raw,
    required this.page,
    required this.lastBottom,
    required this.descLeft,
  });
}

class _Analyzed {
  final TextLine line;
  final (PartialDate, int, bool)? date;
  final List<_Amount> amounts;
  const _Analyzed(this.line, this.date, this.amounts);
}

double _median(List<double> v) {
  if (v.isEmpty) return 0;
  final s = [...v]..sort();
  return s[s.length ~/ 2];
}

final _accountFinalRe = RegExp(r'\bfinal (\d{4})\b');
final _accountRe = RegExp(r'\bconta(?: corrente)?:? ?(\d[\d.\-]*\d)');

/// Penalidade para valor corrigido pelo OCR ("1O,00").
const correctedPenalty = 0.7;

/// Penalidade para sinal deduzido só pela descrição ou por falta de pista.
const guessedSignPenalty = 0.75;

/// Motor de leitura parametrizado por [StatementRules].
class StatementTextParser {
  final StatementRules rules;

  const StatementTextParser([this.rules = const StatementRules()]);

  ParsedStatement parse(
    List<TextLine> lines, {
    DateTime? today,
    StatementSource source = StatementSource.pdfText,
    String? bankId,
  }) {
    final warnings = <String>[];
    final analyzed = [
      for (final l in lines)
        if (l.words.isNotEmpty) _analyze(l),
    ];
    final medH = _median([for (final a in analyzed) a.line.height]);

    // --- colunas valor/saldo
    final twoAmount = analyzed.where((a) => a.amounts.length >= 2).toList();
    final anyAmount = analyzed.where((a) => a.amounts.isNotEmpty).length;
    final hasBalance = rules.hasBalanceColumn ??
        (twoAmount.length >= 2 && twoAmount.length >= 0.2 * anyAmount);
    final valRight = _median([for (final a in twoAmount) a.amounts[a.amounts.length - 2].right]);
    final balRight = _median([for (final a in twoAmount) a.amounts.last.right]);

    // --- pré-varredura: período, vencimento, conta
    (PartialDate, PartialDate)? range;
    DateTime? due;
    String? hint;
    for (final a in analyzed) {
      final text = a.line.text;
      final norm = normalizeForMatch(text);
      if (range == null && a.amounts.isEmpty) range = findDateRange(text);
      if (due == null && norm.contains('vencimento')) {
        final ds = findDates(text);
        if (ds.isNotEmpty) {
          final d = ds.firstWhere((d) => d.year != null, orElse: () => ds.first);
          due = resolveDate(d, today: today);
        }
      }
      if (hint == null) {
        final m = _accountFinalRe.firstMatch(norm) ?? _accountRe.firstMatch(norm);
        if (m != null) {
          final digits = m.group(1)!.replaceAll(RegExp(r'\D'), '');
          if (digits.length >= 4) hint = digits.substring(digits.length - 4);
        }
      }
    }
    DateTime? periodStart, periodEnd;
    if (range != null) {
      final (a, b) = range;
      periodEnd = b.year != null
          ? resolveDate(b)
          : (due != null ? resolveDate(b, periodEnd: due) : resolveDate(b, today: today));
      if (periodEnd != null) periodStart = resolveDate(a, periodEnd: periodEnd);
    }
    var yearFromToday = false;
    DateTime? resolve(PartialDate d) {
      if (d.year == null && periodEnd == null && due == null) yearFromToday = true;
      return resolveDate(d, periodStart: periodStart, periodEnd: periodEnd ?? due, today: today);
    }

    // --- leitura linha a linha
    final drafts = <_Draft>[];
    double? opening, closing, previous;
    DateTime? currentDate;
    int? section;
    double? running;
    var prevLineInDraft = false;
    TextLine? pending;
    var seenEntry = false;

    String lineRef(TextLine l) => 'Página ${l.page}: linha ignorada "${l.text}"';

    for (final a in analyzed) {
      final line = a.line;
      final words = line.words;
      final text = line.text;
      final norm = normalizeForMatch(text);

      // período impresso ("01/11/2026 a 30/11/2026")
      if (a.amounts.isEmpty && findDateRange(text) != null) {
        pending = null;
        prevLineInDraft = false;
        continue;
      }

      final dateInfo = a.date;
      final dateWords = dateInfo?.$2 ?? 0;
      if (dateInfo != null) {
        final d = resolve(dateInfo.$1);
        if (d != null) {
          currentDate = d;
          section = null;
        }
      }

      // escolhe valor e saldo
      _Amount? value, balance;
      if (a.amounts.isNotEmpty) {
        if (hasBalance && a.amounts.length >= 2) {
          value = a.amounts[a.amounts.length - 2];
          balance = a.amounts.last;
        } else if (hasBalance &&
            twoAmount.isNotEmpty &&
            (a.amounts.last.right - balRight).abs() < (a.amounts.last.right - valRight).abs()) {
          balance = a.amounts.last;
        } else {
          value = a.amounts.last;
        }
      }
      final used = <int>{
        for (var i = 0; i < dateWords; i++) i,
        if (value != null) for (var i = value.start; i <= value.end; i++) i,
        if (balance != null) for (var i = balance.start; i <= balance.end; i++) i,
      };
      final descWords = [
        for (var i = 0; i < words.length; i++)
          if (!used.contains(i)) words[i],
      ];
      final desc = descWords.map((w) => w.text).join(' ').trim();
      final descNorm = normalizeForMatch(desc);
      final role = rules.roleOf(descNorm);

      if (role != LineRole.none) {
        pending = null;
        prevLineInDraft = false;
        final printed = (balance ?? value)?.value.value;
        switch (role) {
          case LineRole.opening:
            if (printed != null) {
              opening ??= printed;
              running ??= printed;
            }
          case LineRole.closing:
            if (printed != null) closing ??= rules.kind == StatementKind.creditCard ? printed.abs() : printed;
          case LineRole.previousBalance:
            if (printed != null) previous ??= printed.abs();
          case LineRole.sectionCredit:
            section = 1;
          case LineRole.sectionDebit:
            section = -1;
          case LineRole.skip:
          case LineRole.none:
            break;
        }
        continue;
      }

      final inMargin = line.top < 0.08 || line.bottom > 0.9;
      if (value == null && balance == null) {
        if (dateInfo != null && desc.isEmpty) {
          // cabeçalho do dia ("15 NOV")
          pending = null;
          prevLineInDraft = false;
          continue;
        }
        if (dateInfo == null &&
            (_strongFooterRe.hasMatch(norm) || (inMargin && _weakFooterRe.hasMatch(norm)) || _isColumnHeader(norm))) {
          pending = null;
          prevLineInDraft = false;
          continue;
        }
        // texto sem valor: continuação da descrição anterior ou começo da próxima
        final first = descWords.isEmpty ? words.first : descWords.first;
        final last = drafts.isEmpty ? null : drafts.last;
        if (dateInfo == null &&
            prevLineInDraft &&
            last != null &&
            last.page == line.page &&
            line.top - last.lastBottom < 1.5 * medH &&
            (first.left - last.descLeft).abs() <= 0.05) {
          last.desc.add(desc);
          last.raw.add(text);
          last.lastBottom = line.bottom;
          last.confidence = math.min(last.confidence, line.confidence);
        } else {
          pending = line;
          prevLineInDraft = false;
        }
        continue;
      }

      if (value == null) {
        // só saldo, sem valor de movimento
        running = balance!.value.value;
        if (desc.isNotEmpty) warnings.add('${lineRef(line)} — só tem saldo, sem valor de movimento.');
        pending = null;
        prevLineInDraft = false;
        continue;
      }

      final hasOwnDate = dateInfo != null && currentDate != null;
      final date = hasOwnDate || rules.inheritDates ? currentDate : null;
      if (date == null) {
        final warn = rules.inheritDates || seenEntry;
        if (warn && desc.isNotEmpty) warnings.add('${lineRef(line)} — tem valor, mas não tem data.');
        pending = null;
        prevLineInDraft = false;
        continue;
      }
      if (desc.isEmpty) {
        warnings.add('${lineRef(line)} — tem data e valor, mas não tem descrição.');
        pending = null;
        prevLineInDraft = false;
        continue;
      }

      // sinal
      var confidence = line.confidence;
      final pa = value.value;
      if (pa.corrected) confidence *= correctedPenalty;
      if (dateInfo != null && dateInfo.$3) confidence *= correctedPenalty;
      final magnitude = pa.value.abs();
      double amount;
      final balanceValue = balance?.value.value;
      if (pa.explicitSign) {
        amount = rules.printedSignInverted ? -pa.value : pa.value;
      } else if (running != null &&
          balanceValue != null &&
          ((running + magnitude - balanceValue).abs() < 0.005 ||
              (running - magnitude - balanceValue).abs() < 0.005)) {
        amount = (running + magnitude - balanceValue).abs() < 0.005 ? magnitude : -magnitude;
      } else if (section != null) {
        amount = section * magnitude;
      } else {
        final kw = rules.keywordSign(descNorm);
        if (kw != null) {
          amount = kw * magnitude;
          confidence *= guessedSignPenalty;
        } else if (rules.unsignedDefault != null) {
          amount = rules.unsignedDefault! * magnitude;
        } else {
          amount = -magnitude;
          confidence *= guessedSignPenalty;
        }
      }
      if (amount == 0) amount = 0; // evita -0.0
      running = balanceValue ?? (running == null ? null : running + amount);

      final descParts = <String>[];
      final raw = <String>[];
      final firstDesc = descWords.first;
      final p = pending;
      if (p != null &&
          p.page == line.page &&
          line.top - p.bottom < 1.0 * medH &&
          (p.words.first.left - firstDesc.left).abs() <= 0.05) {
        descParts.add(p.text);
        raw.add(p.text);
        confidence = math.min(confidence, p.confidence);
      }
      descParts.add(desc);
      raw.add(text);
      drafts.add(_Draft(
        date: date,
        desc: descParts,
        amount: amount,
        balance: balanceValue,
        confidence: confidence,
        raw: raw,
        page: line.page,
        lastBottom: line.bottom,
        descLeft: firstDesc.left,
      ));
      seenEntry = true;
      pending = null;
      prevLineInDraft = true;
    }

    if (yearFromToday && drafts.isNotEmpty) {
      warnings.add('As datas sem ano foram completadas com o ano mais provável até hoje; confira as datas.');
    }

    final entries = [
      for (final d in drafts) _entry(d),
    ];
    final isCard = rules.kind == StatementKind.creditCard;
    return ParsedStatement(
      source: source,
      kind: rules.kind,
      bankId: bankId,
      accountHint: hint,
      periodStart: periodStart,
      periodEnd: periodEnd,
      openingBalance: isCard ? null : opening,
      closingBalance: closing,
      entries: entries,
      warnings: warnings,
      dueDate: isCard ? due : null,
      previousBalance: isCard ? previous : null,
    );
  }

  ParsedEntry _entry(_Draft d) {
    final description = d.desc.where((s) => s.isNotEmpty).join(' ').replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    final marker = rules.detectInstallments ? parseInstallmentMarker(description) : null;
    return ParsedEntry(
      date: d.date,
      description: description,
      amount: d.amount,
      balanceAfter: d.balance,
      confidence: d.confidence,
      installment: marker?.current,
      installments: marker?.total,
      raw: d.raw.join('\n'),
    );
  }

  _Analyzed _analyze(TextLine l) {
    final date = _leadingDate(l.words);
    final from = date?.$2 ?? 0;
    return _Analyzed(l, date, _findAmounts(l.words, from));
  }
}
