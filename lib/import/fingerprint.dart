// Impressão digital de movimentos, para achar duplicatas entre importações
// e contra lançamentos digitados à mão.

import 'statement_model.dart';
import 'text_normalize.dart';

final _nonAlnum = RegExp(r'[^a-z0-9]+');
final _fourDigits = RegExp(r'\d{4}|(\d\D*){4}');

/// Descrição para comparação: sem acento, minúsculas, sem pontuação, espaços
/// simples e sem códigos de autenticação/NSU (palavra com 4+ dígitos).
String normalizeDescriptionForMatch(String description) => normalizeForMatch(description)
    .replaceAll(_nonAlnum, ' ')
    .split(' ')
    .where((t) => t.isNotEmpty && !_fourDigits.hasMatch(t))
    .join(' ');

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Chave estável `yyyy-MM-dd|centavos|descrição normalizada`. Mesma data
/// (hora ignorada), mesmo valor em centavos e mesma descrição normalizada
/// geram a mesma chave em qualquer importação. Texto legível de propósito:
/// dá para guardar no banco e depurar.
String entryFingerprint(DateTime date, double amount, String description) =>
    '${_day(date)}|${(amount * 100).round()}|${normalizeDescriptionForMatch(description)}';

/// Palavras que não identificam o movimento (meio de pagamento, ligação).
const _noise = {
  'compra', 'no', 'na', 'de', 'do', 'da', 'dos', 'das', 'em', 'e', 'pelo', 'pela', 'para',
  'debito', 'credito', 'pix', 'ted', 'doc', 'transferencia', 'transf', 'enviada', 'enviado',
  'recebida', 'recebido', 'pagamento', 'pgto', 'pag', 'cartao', 'aut', 'ltda', 'me', 'sa',
  'eireli', 'epp', 'cpf', 'cnpj',
};

Set<String> _tokens(String description) =>
    normalizeDescriptionForMatch(description).split(' ').where((t) => t.length > 1 && !_noise.contains(t)).toSet();

bool _tokenMatch(String a, String b) =>
    a == b || (a.length >= 4 && b.length >= 4 && (a.startsWith(b) || b.startsWith(a)));

/// Semelhança 0..1 entre descrições: fração das palavras significativas da
/// descrição mais curta que aparecem na outra. Sem palavras significativas
/// em alguma das duas, devolve 1 (não dá para distinguir pela descrição).
double descriptionSimilarity(String a, String b) {
  final ta = _tokens(a), tb = _tokens(b);
  if (ta.isEmpty || tb.isEmpty) return 1;
  final (small, big) = ta.length <= tb.length ? (ta, tb) : (tb, ta);
  final hits = small.where((t) => big.any((u) => _tokenMatch(t, u))).length;
  return hits / small.length;
}

/// Provável duplicata, para a tela de revisão perguntar (não para descartar
/// sozinho): mesmo valor com sinal, datas a no máximo 1 dia e descrição
/// parecida (≥ 50% das palavras). Se os dois têm externalId, vale só ele.
bool isLikelyDuplicate(ParsedEntry a, ParsedEntry b) {
  if (a.externalId != null && b.externalId != null) return a.externalId == b.externalId;
  if ((a.amount * 100).round() != (b.amount * 100).round()) return false;
  final da = DateTime.utc(a.date.year, a.date.month, a.date.day);
  final db = DateTime.utc(b.date.year, b.date.month, b.date.day);
  if (da.difference(db).inDays.abs() > 1) return false;
  return descriptionSimilarity(a.description, b.description) >= 0.5;
}
