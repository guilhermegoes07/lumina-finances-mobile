// Perfis de banco para extratos em PDF/OCR e a escolha automática do perfil.
//
// ATENÇÃO: os perfis Nubank e Itaú foram montados pelo layout PÚBLICO
// conhecido desses documentos e testados só com fixtures sintéticas. Ainda
// não foram conferidos com extrato real; as suposições estão anotadas em
// cada perfil.

import 'statement_model.dart';
import 'statement_text_parser.dart';
import 'text_normalize.dart';

export 'statement_text_parser.dart' show groupIntoLines, TextLine, TextWord, StatementRules, LineRole;

/// Perfil de leitura de um tipo de documento.
abstract class BankProfile extends StatementRules {
  const BankProfile();

  /// Identificador do perfil ('nubank_checking', 'nubank_card', ...).
  String get id;

  /// Banco para [ParsedStatement.bankId] ('nubank', 'itau' ou null).
  String? get bankId;

  /// 0..1: quanto as linhas do documento parecem deste perfil.
  double detect(List<String> lines);

  /// Regras efetivas para este documento (o genérico troca para cartão
  /// quando vê sinais de fatura).
  StatementRules rulesFor(List<String> lines) => this;
}

String _joined(List<String> lines) => normalizeForMatch(lines.join('\n'));

double _clamp(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

/// Sem o nome do banco no texto, os sinais estruturais valem só 30%: frases
/// como "saldo anterior" existem em qualquer extrato.
double _withName(bool hasName, double structural) => _clamp(hasName ? 0.4 + structural : structural * 0.3);

bool _hasNubank(String t) => t.contains('nu pagamentos') || t.contains('nubank');

final _nubankRendimentoRe = RegExp(r'^rendimento liquido\b');

/// Extrato da conta Nubank (suposição de layout, não validada com documento
/// real): cabeçalho do dia "03 NOV 2026"; dentro do dia, seções "Total de
/// entradas" / "Total de saídas" definem o sinal de valores impressos sem
/// sinal; descrição em duas linhas ("Transferência recebida pelo Pix" +
/// nome/documento); resumo com "Saldo inicial" e "Saldo final do período".
/// "Rendimento líquido" do resumo é ignorado.
class NubankCheckingProfile extends BankProfile {
  const NubankCheckingProfile();

  @override
  String get id => 'nubank_checking';

  @override
  String? get bankId => 'nubank';

  @override
  double detect(List<String> lines) {
    final t = _joined(lines);
    var s = 0.0;
    if (t.contains('total de entradas') || t.contains('total de saidas')) s += 0.3;
    if (t.contains('saldo final do periodo') || t.contains('saldo inicial')) s += 0.2;
    if (t.contains('pelo pix')) s += 0.1;
    if (t.contains('total a pagar') || t.contains('fatura')) s -= 0.3;
    return _withName(_hasNubank(t), s);
  }

  @override
  LineRole roleOf(String norm) =>
      _nubankRendimentoRe.hasMatch(norm) ? LineRole.skip : super.roleOf(norm);
}

/// Fatura do cartão Nubank (suposição de layout, não validada com documento
/// real): resumo com "Fatura anterior", "Pagamento recebido", "Total a
/// pagar" e "Data de vencimento"; lista "TRANSAÇÕES DE 03 DEZ A 03 JAN" com
/// "dd MMM" sem ano, compra sem sinal, pagamento/estorno com "−" (ou sem
/// sinal, reconhecido pela palavra), parcelas "Parcela 3/10".
class NubankCardProfile extends BankProfile with CardRules {
  const NubankCardProfile();

  @override
  String get id => 'nubank_card';

  @override
  String? get bankId => 'nubank';

  @override
  double detect(List<String> lines) {
    final t = _joined(lines);
    var s = 0.0;
    if (t.contains('total a pagar')) s += 0.25;
    if (t.contains('fatura')) s += 0.15;
    if (t.contains('transacoes de')) s += 0.15;
    if (t.contains('vencimento')) s += 0.05;
    if (t.contains('total de entradas') || t.contains('total de saidas')) s -= 0.3;
    return _withName(_hasNubank(t), s);
  }
}

/// Extrato da conta Itaú (suposição de layout, não validada com documento
/// real): colunas data | lançamentos | valor (R$) | saldo (R$), data
/// "dd/MM" sem ano, débito com "-" ou sufixo "D", crédito sem sinal (ou
/// "C"), "SALDO ANTERIOR", "SALDO DO DIA" e "SALDO FINAL".
class ItauCheckingProfile extends BankProfile {
  const ItauCheckingProfile();

  @override
  String get id => 'itau_checking';

  @override
  String? get bankId => 'itau';

  @override
  int? get unsignedDefault => 1;

  @override
  double detect(List<String> lines) {
    final t = _joined(lines);
    var s = 0.0;
    if (t.contains('saldo anterior')) s += 0.2;
    if (t.contains('lancamentos')) s += 0.15;
    if (t.contains('saldo do dia') || t.contains('saldo final') || RegExp(r's a l d o').hasMatch(t)) s += 0.15;
    if (t.contains('total a pagar')) s -= 0.2;
    return _withName(t.contains('itau'), s);
  }
}

final _cardHintRe = RegExp(r'total a pagar|total da fatura|vencimento da fatura|fatura anterior');

class _GenericCardRules extends StatementRules with CardRules {
  const _GenericCardRules();
}

/// Qualquer outro banco: regras genéricas de conta corrente (colunas
/// deduzidas, sinal por saldo/seção/palavra) ou de fatura, se o texto tiver
/// "Total a pagar"/"Total da fatura".
class GenericProfile extends BankProfile {
  const GenericProfile();

  @override
  String get id => 'generic';

  @override
  String? get bankId => null;

  @override
  double detect(List<String> lines) => 0.2;

  @override
  StatementRules rulesFor(List<String> lines) =>
      _cardHintRe.hasMatch(_joined(lines)) ? const _GenericCardRules() : this;
}

const defaultBankProfiles = <BankProfile>[
  NubankCheckingProfile(),
  NubankCardProfile(),
  ItauCheckingProfile(),
  GenericProfile(),
];

/// Perfil de maior score para as linhas (empate fica com o primeiro da
/// lista; o genérico vem por último).
BankProfile pickProfile(List<String> lines, {List<BankProfile> profiles = defaultBankProfiles}) {
  var best = profiles.last;
  var bestScore = -1.0;
  for (final p in profiles) {
    final s = p.detect(lines);
    if (s > bestScore) {
      best = p;
      bestScore = s;
    }
  }
  return best;
}

/// Lê um extrato a partir dos fragmentos de texto (PDF ou OCR, várias
/// páginas): agrupa em linhas, escolhe o perfil de maior score e devolve o
/// [ParsedStatement] com [ParsedStatement.bankId] do perfil.
///
/// [today] completa o ano de datas sem ano quando o extrato não traz
/// período nem vencimento (padrão: agora).
ParsedStatement parseStatementText(
  List<TextFragment> fragments, {
  DateTime? today,
  StatementSource source = StatementSource.pdfText,
  List<BankProfile> profiles = defaultBankProfiles,
}) {
  final lines = groupIntoLines(fragments);
  final texts = [for (final l in lines) l.text];
  final profile = pickProfile(texts, profiles: profiles);
  return StatementTextParser(profile.rulesFor(texts)).parse(
    lines,
    today: today,
    source: source,
    bankId: profile.bankId,
  );
}
