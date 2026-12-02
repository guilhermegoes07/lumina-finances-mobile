// Contrato comum da importação de extratos (OFX, CSV, PDF com texto, OCR).
//
// Os leitores produzem um [ParsedStatement]; a tela de revisão converte cada
// [ParsedEntry] aceito em `Transaction`. Nada aqui conhece o modelo de
// transação do app, para os leitores serem testáveis em Dart puro.

/// Pedaço de texto com posição na página, vindo do PDF ou do OCR.
///
/// Coordenadas normalizadas de 0 a 1, origem no canto superior esquerdo da
/// página (y cresce para baixo).
class TextFragment {
  final String text;
  final int page;
  final double left;
  final double top;
  final double right;
  final double bottom;

  /// 0..1. PDF com texto embutido usa 1.0.
  final double confidence;

  const TextFragment({
    required this.text,
    required this.page,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    this.confidence = 1.0,
  });

  double get centerY => (top + bottom) / 2;
  double get height => bottom - top;

  Map<String, Object?> toJson() => {
        'text': text,
        'page': page,
        'left': left,
        'top': top,
        'right': right,
        'bottom': bottom,
        'confidence': confidence,
      };

  factory TextFragment.fromJson(Map<String, Object?> j) => TextFragment(
        text: j['text'] as String,
        page: (j['page'] as num).toInt(),
        left: (j['left'] as num).toDouble(),
        top: (j['top'] as num).toDouble(),
        right: (j['right'] as num).toDouble(),
        bottom: (j['bottom'] as num).toDouble(),
        confidence: (j['confidence'] as num?)?.toDouble() ?? 1.0,
      );

  @override
  String toString() => 'TextFragment(p$page, ${top.toStringAsFixed(3)}, '
      '${left.toStringAsFixed(3)}: "$text")';
}

enum StatementSource { ofx, csv, pdfText, ocr }

enum StatementKind {
  /// Conta corrente / conta de pagamento: saldo anterior + movimentos = saldo final.
  checking,

  /// Fatura de cartão: total da fatura = soma das compras − pagamentos/estornos.
  creditCard,
}

/// Um movimento lido do extrato.
class ParsedEntry {
  final DateTime date;
  final String description;

  /// Valor com sinal: positivo = entrada (crédito), negativo = saída (débito).
  /// Na fatura de cartão, compra é negativa e estorno/pagamento é positivo.
  final double amount;

  /// Saldo impresso na linha depois do movimento, quando o extrato mostra.
  final double? balanceAfter;

  /// 0..1. Abaixo de 0.8 a tela de revisão destaca a linha.
  final double confidence;

  /// Identificador estável do banco (FITID do OFX). Usado contra duplicata.
  final String? externalId;

  /// Parcela atual e total ("3/10") em compras parceladas de cartão.
  final int? installment;
  final int? installments;

  /// Texto original da linha, para o usuário conferir.
  final String raw;

  const ParsedEntry({
    required this.date,
    required this.description,
    required this.amount,
    this.balanceAfter,
    this.confidence = 1.0,
    this.externalId,
    this.installment,
    this.installments,
    this.raw = '',
  });

  bool get isIncome => amount > 0;

  ParsedEntry copyWith({
    DateTime? date,
    String? description,
    double? amount,
    double? confidence,
  }) =>
      ParsedEntry(
        date: date ?? this.date,
        description: description ?? this.description,
        amount: amount ?? this.amount,
        balanceAfter: balanceAfter,
        confidence: confidence ?? this.confidence,
        externalId: externalId,
        installment: installment,
        installments: installments,
        raw: raw,
      );

  @override
  String toString() =>
      'ParsedEntry(${date.toIso8601String().substring(0, 10)}, $description, $amount)';
}

class ParsedStatement {
  final StatementSource source;
  final StatementKind kind;

  /// 'nubank', 'itau' ou null (leitor genérico).
  final String? bankId;

  /// Final da conta/cartão quando aparece no extrato (ex.: "1234").
  final String? accountHint;

  final DateTime? periodStart;
  final DateTime? periodEnd;

  /// Conta corrente: saldo anterior e saldo final impressos.
  /// Cartão: openingBalance null; closingBalance = total da fatura (positivo).
  final double? openingBalance;
  final double? closingBalance;

  final List<ParsedEntry> entries;

  /// Avisos para o usuário (linhas que não deu para ler, ano deduzido etc.).
  final List<String> warnings;

  /// Cartão: data de vencimento da fatura, quando impressa.
  final DateTime? dueDate;

  /// Cartão: saldo da fatura anterior impresso no resumo ("Fatura
  /// anterior"). Entra na conciliação porque o pagamento dela aparece entre
  /// os lançamentos: total = anterior + compras − pagamentos/estornos.
  final double? previousBalance;

  const ParsedStatement({
    required this.source,
    required this.entries,
    this.kind = StatementKind.checking,
    this.bankId,
    this.accountHint,
    this.periodStart,
    this.periodEnd,
    this.openingBalance,
    this.closingBalance,
    this.warnings = const [],
    this.dueDate,
    this.previousBalance,
  });
}
