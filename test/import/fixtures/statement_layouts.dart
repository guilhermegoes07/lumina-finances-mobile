// Fixtures sintéticas de extratos em PDF/OCR como List<TextFragment>.
//
// Os layouts seguem o formato PÚBLICO conhecido dos documentos do Nubank
// (extrato da conta e fatura) e do Itaú (extrato da conta). NÃO foram
// conferidos com documento real: nomes, valores e documentos são fictícios.

import 'package:lumina_finances/import/statement_model.dart';

/// Célula de texto: [x] é a borda esquerda, ou a direita quando [right].
class Cell {
  final double x;
  final String text;
  final bool right;
  const Cell(this.x, this.text, {this.right = false});
}

Cell L(double x, String text) => Cell(x, text); // ignore: non_constant_identifier_names
Cell R(double x, String text) => Cell(x, text, right: true); // ignore: non_constant_identifier_names

class Row {
  final List<Cell> cells;

  /// Topo da linha; null = logo abaixo da anterior.
  final double? y;
  const Row(this.cells, {this.y});
}

enum FragMode {
  /// Uma entrada por célula (PDF com texto, pdfrx).
  cells,

  /// Uma entrada por palavra, y desalinhado, confiança < 1 (OCR).
  words,

  /// Uma entrada por linha inteira (PDF que agrupa a linha).
  lines,
}

const charWidth = 0.008;
const lineHeight = 0.012;
const pitch = 0.02;

List<TextFragment> buildFragments(
  List<List<Row>> pages, {
  FragMode mode = FragMode.cells,
  Map<String, String> ocrReplace = const {},
}) {
  final out = <TextFragment>[];
  var n = 0;
  for (var p = 0; p < pages.length; p++) {
    var y = 0.05;
    for (final row in pages[p]) {
      final top = row.y ?? y;
      y = top + pitch;
      final cells = [
        for (final c in row.cells)
          (left: c.right ? c.x - c.text.length * charWidth : c.x, text: c.text),
      ]..sort((a, b) => a.left.compareTo(b.left));
      switch (mode) {
        case FragMode.cells:
          for (final c in cells) {
            out.add(TextFragment(
              text: c.text,
              page: p + 1,
              left: c.left,
              top: top,
              right: c.left + c.text.length * charWidth,
              bottom: top + lineHeight,
            ));
          }
        case FragMode.lines:
          final text = cells.map((c) => c.text).join('   ');
          final left = cells.first.left;
          final last = cells.last;
          out.add(TextFragment(
            text: text,
            page: p + 1,
            left: left,
            top: top,
            right: last.left + last.text.length * charWidth,
            bottom: top + lineHeight,
          ));
        case FragMode.words:
          for (final c in cells) {
            var offset = 0;
            for (final w in c.text.split(' ')) {
              if (w.isEmpty) {
                offset++;
                continue;
              }
              n++;
              final jitter = ((n * 7919) % 5 - 2) * 0.001;
              final conf = 0.85 + ((n * 31) % 13) / 100;
              final left = c.left + offset * charWidth;
              out.add(TextFragment(
                text: ocrReplace[w] ?? w,
                page: p + 1,
                left: left,
                top: top + jitter,
                right: left + w.length * charWidth,
                bottom: top + jitter + lineHeight,
                confidence: conf,
              ));
              offset += w.length + 1;
            }
          }
      }
    }
  }
  // A ordem de entrega do extrator não é garantida.
  return out.reversed.toList();
}

// ----------------------------------------------------------- Nubank conta --

/// Extrato da conta Nubank: dias com "Total de entradas"/"Total de saídas",
/// valores sem sinal, descrição em duas linhas.
/// Saldo inicial 1.000,00 + 5.000,00 − 1.200,00 − 45,90 − 80,56 + 150,00 =
/// 4.823,54.
final nubankContaPages = <List<Row>>[
  [
    Row([L(0.05, 'Nu Pagamentos S.A. - Instituição de Pagamento')], y: 0.02),
    Row([L(0.05, 'FULANO DE TESTE')], y: 0.05),
    Row([L(0.05, 'CPF •••.000.000-••'), L(0.40, 'Agência 0001'), L(0.60, 'Conta 0000123-4')]),
    Row([L(0.05, '01 DE NOVEMBRO DE 2026 a 30 DE NOVEMBRO DE 2026')]),
    Row([L(0.05, 'Saldo inicial'), R(0.95, '1.000,00')], y: 0.15),
    Row([L(0.05, 'Total de entradas'), R(0.95, '+ 5.150,00')]),
    Row([L(0.05, 'Total de saídas'), R(0.95, '- 1.326,46')]),
    Row([L(0.05, 'Saldo final do período'), R(0.95, '4.823,54')]),
    Row([L(0.05, 'Movimentações')], y: 0.27),
    Row([L(0.05, '03 NOV 2026'), L(0.17, 'Total de entradas'), R(0.95, '+ 5.000,00')], y: 0.31),
    Row([L(0.17, 'Transferência recebida pelo Pix'), R(0.95, '5.000,00')]),
    Row([L(0.17, 'EMPRESA FICTICIA LTDA - 00.000.000/0001-00 - BANCO FICTICIO (0000)')]),
    Row([L(0.17, 'Total de saídas'), R(0.95, '- 1.245,90')]),
    Row([L(0.17, 'Transferência enviada pelo Pix'), R(0.95, '1.200,00')]),
    Row([L(0.17, 'IMOBILIARIA EXEMPLO - •••.000.000-••')]),
    Row([L(0.17, 'Compra no débito'), R(0.95, '45,90')]),
    Row([L(0.17, 'PADARIA FICTICIA')]),
    Row([L(0.05, 'Extrato gerado dia 01 de dezembro de 2026 às 10:00:00'), R(0.95, '1 de 2')], y: 0.95),
  ],
  [
    Row([L(0.05, 'Nu Pagamentos S.A. - Instituição de Pagamento')], y: 0.02),
    Row([L(0.05, '15 NOV 2026'), L(0.17, 'Total de saídas'), R(0.95, '- 80,56')], y: 0.10),
    Row([L(0.17, 'Pagamento de boleto efetuado'), R(0.95, '80,56')]),
    Row([L(0.17, 'ENERGIA FICTICIA S.A.')]),
    Row([L(0.05, '16 NOV 2026'), L(0.17, 'Total de entradas'), R(0.95, '+ 150,00')]),
    Row([L(0.17, 'Transferência recebida pelo Pix'), R(0.95, '150,00')]),
    Row([L(0.17, 'CICRANO DE TESTE - •••.111.222-••')]),
    Row([L(0.05, 'Tem alguma dúvida? Fale com a gente pelo chat do app. Ouvidoria: 0800 000 0000')], y: 0.92),
    Row([L(0.05, 'Extrato gerado dia 01 de dezembro de 2026 às 10:00:00'), R(0.95, '2 de 2')], y: 0.95),
  ],
];

// ---------------------------------------------------------- Nubank fatura --

/// Fatura do cartão Nubank com virada de ano (dez→jan): compras sem sinal,
/// pagamento com "−", estorno sem sinal (reconhecido pela palavra).
/// Fatura anterior 900,00 − pagamento 900,00 + compras 385,95 − estorno
/// 10,00 = 375,95.
final nubankFaturaPages = <List<Row>>[
  [
    Row([L(0.05, 'Nu Pagamentos S.A.')], y: 0.02),
    Row([L(0.05, 'FATURA 10 JAN 2027'), L(0.55, 'EMISSÃO E ENVIO 03 JAN 2027')], y: 0.06),
    Row([L(0.05, 'Data de vencimento: 10 JAN 2027')]),
    Row([L(0.05, 'Cartão final 4321')]),
    Row([L(0.05, 'Resumo da fatura atual')], y: 0.16),
    Row([L(0.05, 'Fatura anterior'), R(0.95, 'R\$ 900,00')]),
    Row([L(0.05, 'Pagamento recebido'), R(0.95, '−R\$ 900,00')]),
    Row([L(0.05, 'Total de compras de todos os cartões'), R(0.95, 'R\$ 385,95')]),
    Row([L(0.05, 'Outros lançamentos'), R(0.95, '−R\$ 10,00')]),
    Row([L(0.05, 'Total a pagar'), R(0.95, 'R\$ 375,95')]),
    Row([L(0.05, 'Limite total'), R(0.95, 'R\$ 5.000,00')]),
    Row([L(0.05, 'Pagamento mínimo'), R(0.95, 'R\$ 56,39')]),
  ],
  [
    Row([L(0.05, 'TRANSAÇÕES DE 03 DEZ A 03 JAN')], y: 0.05),
    Row([L(0.05, 'FULANO DE TESTE'), R(0.95, 'R\$ 385,95')]),
    Row([L(0.05, '05 DEZ'), L(0.17, 'Uber *Trip'), R(0.95, '23,45')], y: 0.12),
    Row([L(0.05, '10 DEZ'), L(0.17, 'Loja Ficticia - Parcela 3/10'), R(0.95, '100,00')]),
    Row([L(0.05, '12 DEZ'), L(0.17, 'Pagamento em 12 DEZ'), R(0.95, '−900,00')]),
    Row([L(0.05, '20 DEZ'), L(0.17, 'Estorno de compra - Loja Exemplo'), R(0.95, '10,00')]),
    Row([L(0.05, '28 DEZ'), L(0.17, 'Mercado Exemplo'), R(0.95, '250,50')]),
    Row([L(0.05, '02 JAN'), L(0.17, 'Café Fictício'), R(0.95, '12,00')]),
    Row([L(0.17, 'Ajuste fictício sem data'), R(0.95, '5,00')], y: 0.40),
    Row([L(0.05, 'Nu Pagamentos S.A. - CNPJ 00.000.000/0001-00'), R(0.95, '2 de 2')], y: 0.95),
  ],
];

// -------------------------------------------------------------- Itaú conta --

/// Extrato da conta Itaú com colunas valor/saldo, "-" e sufixo "D" para
/// débito, crédito sem sinal, SALDO ANTERIOR/SALDO DO DIA/SALDO FINAL e
/// virada de ano. 2.000,00 − 150,00 − 320,40 + 3.000,00 − 850,00 − 39,90 =
/// 3.639,70.
final itauContaPages = <List<Row>>[
  [
    Row([L(0.05, 'Itaú Unibanco S.A.')], y: 0.02),
    Row([L(0.05, 'extrato conta corrente')], y: 0.06),
    Row([L(0.05, 'agência 0000'), L(0.30, 'conta 98765-4')]),
    Row([L(0.05, 'lançamentos do período: 20/12/2026 até 05/01/2027')]),
    Row([L(0.05, 'data'), L(0.15, 'lançamentos'), R(0.75, 'valor (R\$)'), R(0.95, 'saldo (R\$)')], y: 0.16),
    Row([L(0.05, '20/12'), L(0.15, 'SALDO ANTERIOR'), R(0.95, '2.000,00')]),
    Row([L(0.05, '22/12'), L(0.15, 'PIX TRANSF FULANO22/12'), R(0.75, '-150,00')]),
    Row([L(0.05, '22/12'), L(0.15, 'SUPERMERCADO EXEMPLO'), R(0.75, '-320,40'), R(0.95, '1.529,60')]),
    Row([L(0.05, '22/12'), L(0.15, 'SALDO DO DIA'), R(0.95, '1.529,60')]),
    Row([L(0.05, '28/12'), L(0.15, 'TED 000.0000 EMPRESA FICTICIA'), R(0.75, '3.000,00'), R(0.95, '4.529,60')]),
    Row([L(0.05, '02/01'), L(0.15, 'BOLETO PAGO CONDOMINIO'), R(0.75, '-850,00')]),
    Row([L(0.05, '02/01'), L(0.15, 'TAR PACOTE SERVICOS'), R(0.75, '39,90 D'), R(0.95, '3.639,70')]),
    Row([L(0.05, '05/01'), L(0.15, 'SALDO FINAL'), R(0.95, '3.639,70')]),
    Row([L(0.05, 'Itaú Unibanco S.A. - SAC 0800 000 0000 - Ouvidoria 0800 000 0001')], y: 0.95),
  ],
];
