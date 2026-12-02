// Compras parceladas de cartão: leitura do marcador "3/10" e geração das
// parcelas futuras.

import 'statement_model.dart';

/// Marcador de parcela encontrado numa descrição.
class InstallmentMarker {
  final int current;
  final int total;

  /// Descrição sem o marcador ("Loja - Parcela 3/10" → "Loja").
  final String cleanDescription;

  const InstallmentMarker(this.current, this.total, this.cleanDescription);
}

final _parcelaWord = RegExp(
  r'(^|[\s\-–(])parcela\s*(\d{1,2})\s*(?:/|de)\s*(\d{1,2})\)?',
  caseSensitive: false,
);
final _parcPrefix = RegExp(r'^parc\.?\s*(\d{1,2})\s*/\s*(\d{1,2})\s+', caseSensitive: false);
final _fractionAtEnd = RegExp(r'(^|[\s\-–(]+)(\d{1,2})\s*/\s*(\d{1,2})\)?$');
final _edgeSeparators = RegExp(r'^[\s\-–:]+|[\s\-–:]+$');

/// Total máximo aceito: acima disso "3/99" é mais provável ser outra coisa.
const maxInstallments = 48;

bool _plausible(int k, int n) => n >= 2 && n <= maxInstallments && k >= 1 && k <= n;

String _clean(String s) => s.replaceAll(_edgeSeparators, '').replaceAll(RegExp(r'\s{2,}'), ' ');

/// Lê "Parcela 3/10", "Parcela 3 de 10", "PARC 03/10 ...", "... 3/10" e
/// "... (3/10)". A fração solta só vale no fim da descrição, para não pegar
/// número de pedido no meio do texto. Devolve null se não houver marcador
/// plausível (1 ≤ k ≤ n, 2 ≤ n ≤ 48).
InstallmentMarker? parseInstallmentMarker(String description) {
  final s = description.trim();
  var m = _parcelaWord.firstMatch(s);
  if (m != null) {
    final k = int.parse(m.group(2)!), n = int.parse(m.group(3)!);
    if (_plausible(k, n)) {
      return InstallmentMarker(k, n, _clean(s.replaceRange(m.start, m.end, ' ')));
    }
  }
  m = _parcPrefix.firstMatch(s);
  if (m != null) {
    final k = int.parse(m.group(1)!), n = int.parse(m.group(2)!);
    if (_plausible(k, n)) return InstallmentMarker(k, n, _clean(s.substring(m.end)));
  }
  m = _fractionAtEnd.firstMatch(s);
  if (m != null && m.start > 0) {
    final k = int.parse(m.group(2)!), n = int.parse(m.group(3)!);
    if (_plausible(k, n)) return InstallmentMarker(k, n, _clean(s.substring(0, m.start)));
  }
  return null;
}

/// Soma [months] meses mantendo o dia; se o mês de destino for mais curto,
/// usa o último dia dele (31/01 + 1 → 28/02).
DateTime addMonthsClamped(DateTime d, int months) {
  final total = d.year * 12 + (d.month - 1) + months;
  final y = total ~/ 12, m = total % 12 + 1;
  final last = DateTime(y, m + 1, 0).day;
  return DateTime(y, m, d.day > last ? last : d.day);
}

/// Parcelas futuras de uma compra parcelada: para "k/n" gera k+1..n, com o
/// mesmo valor, o mesmo dia (ajustado ao fim do mês) nos meses seguintes e
/// descrição "<descrição sem marcador> (j/n)". Sem externalId: são previsões,
/// não lançamentos do banco.
List<ParsedEntry> futureInstallments(ParsedEntry e) {
  final k = e.installment, n = e.installments;
  if (k == null || n == null || k >= n) return const [];
  final base = parseInstallmentMarker(e.description)?.cleanDescription ?? e.description.trim();
  return [
    for (var j = k + 1; j <= n; j++)
      ParsedEntry(
        date: addMonthsClamped(e.date, j - k),
        description: '$base ($j/$n)',
        amount: e.amount,
        confidence: e.confidence,
        installment: j,
        installments: n,
        raw: e.raw,
      ),
  ];
}
