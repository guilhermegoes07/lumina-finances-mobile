// Sugestão de categoria por descrição: regras-base pt-BR + o que o usuário
// ensinou. Sem I/O: o app persiste com toJson/fromJson.

import 'text_normalize.dart';

class _Rule {
  final RegExp pattern;

  /// Nomes de categoria em ordem de preferência; vale o primeiro que existe
  /// na lista do app.
  final List<String> candidates;
  final bool income;

  _Rule(String pattern, this.candidates, {this.income = false}) : pattern = RegExp(pattern);
}

// A ordem importa: a primeira regra com categoria disponível vence
// ("uber eats" antes de "uber", "amazon prime" antes de "amazon",
// "mercado livre" antes de "mercado").
final _rules = <_Rule>[
  // ---- entradas
  _Rule(r'\b(salario|folha de pagamento|proventos|vencimentos|remuneracao)\b', ['Salário'], income: true),
  _Rule(r'\b(rendimento|rendimentos|resgate|dividendo|dividendos|jcp|juros sobre capital|cdb|tesouro direto)\b',
      ['Investimentos', 'Rendimentos'],
      income: true),
  _Rule(r'\b(estorno|reembolso|cashback)\b', ['Reembolso', 'Reembolsos', 'Estorno', 'Outros'], income: true),
  _Rule(
    r'\b(transferencia recebida|transf recebida|pix recebido|pix recebida|recebido pix|recebimento pix|ted recebida|doc recebido|deposito)\b',
    ['Transferência', 'Transferências', 'Pix', 'Outras receitas', 'Outros'],
    income: true,
  ),
  // ---- saídas
  _Rule(r'\b(ifood|ifd|rappi|uber ?eats|aiqfome|ze delivery|restaurante|padaria|panificadora|lanchonete|pizzaria|'
      r'hamburgueria|burger|mcdonald|mc donalds|habibs|subway|starbucks|cafeteria|acougue|hortifruti|sorveteria|'
      r'doceria|confeitaria|bar|boteco)\b', ['Alimentação', 'Restaurante', 'Restaurantes', 'Comida']),
  // Pagamento da fatura do cartão (sai da conta corrente).
  _Rule(r'\b(pagamento (de |da )?fatura|pagto fatura|pgto fatura|fatura (do )?cartao|pagamento cartao)\b',
      ['Cartão de crédito', 'Cartão', 'Outros']),
  // Serviços por assinatura.
  _Rule(r'\b(netflix|spotify|disney|hbo|max|globoplay|deezer|prime video|amazon prime|youtube premium|'
      r'apple com bill|icloud|google one|crunchyroll|paramount|chatgpt|openai|microsoft 365|office 365|adobe|'
      r'canva|dropbox|assinatura|assinaturas)\b',
      ['Assinaturas', 'Lazer', 'Entretenimento']),
  _Rule(r'\b(steam|playstation|xbox|nintendo|cinema|cinemark|ingresso|ingressos|sympla|eventim)\b',
      ['Lazer', 'Entretenimento']),
  _Rule(r'\b(mercado ?livre|mercado ?pago|amazon|shopee|aliexpress|magalu|magazine luiza|americanas|shein|'
      r'casas bahia|renner|riachuelo|c&a|centauro|netshoes|kabum)\b', ['Compras']),
  _Rule(r'\b(supermercado|supermercados|hipermercado|mercado|mercadinho|mercearia|carrefour|assai|atacadao|'
      r'atacadista|pao de acucar|zaffari|savegnago|condor|sams club|bompreco|sacolao)\b',
      ['Mercado', 'Supermercado', 'Alimentação']),
  _Rule(r'\b(farmacia|drogaria|drogasil|raia|pacheco|panvel|drogao|pague menos|hospital|clinica|laboratorio|'
      r'odonto|dentista|unimed|amil|hapvida|sulamerica|academia|smartfit|smart fit)\b', ['Saúde', 'Farmácia']),
  _Rule(r'\b(uber|cabify|indriver|99 ?(pop|taxi|app)|99app|posto|combustivel|gasolina|estacionamento|metro|'
      r'sem parar|veloe|conectcar|bilhete unico|passagem)\b|^99\b', ['Transporte']),
  _Rule(r'\b(aluguel|condominio|iptu|enel|light|cemig|copel|celesc|sabesp|cedae|copasa|comgas|energia eletrica|'
      r'agua e esgoto)\b', ['Moradia', 'Casa', 'Contas']),
  _Rule(r'\b(vivo|claro|tim|oi fibra|internet|telefonia)\b', ['Contas', 'Internet', 'Telefone', 'Moradia']),
  _Rule(r'\b(escola|colegio|faculdade|universidade|curso|cursos|udemy|alura|livraria|mensalidade escolar)\b',
      ['Educação']),
];

/// Palavras que não identificam o estabelecimento/pessoa e ficam fora da
/// chave de aprendizado.
const _boilerplate = {
  'compra', 'compras', 'no', 'na', 'nos', 'nas', 'de', 'do', 'da', 'dos', 'das', 'em', 'com', 'para',
  'pelo', 'pela', 'e', 'a', 'o', 'debito', 'credito', 'pix', 'transferencia', 'transf', 'ted', 'doc',
  'enviada', 'enviado', 'recebida', 'recebido', 'pagamento', 'pagto', 'pgto', 'pag', 'boleto', 'cartao',
  'aut', 'autorizacao', 'efetuado', 'efetuada', 'via', 'ltda', 'me', 'sa', 'eireli', 'epp', 'cpf', 'cnpj',
};

final _nonAlnum = RegExp(r'[^a-z0-9]+');
final _hasDigit = RegExp(r'\d');

String _matchText(String s) => normalizeForMatch(s).replaceAll(_nonAlnum, ' ').trim();

class CategorySuggester {
  /// Chave de aprendizado → categoria.
  final Map<String, String> _learned;

  CategorySuggester({Map<String, String>? learned}) : _learned = {...?learned};

  /// Até 3 palavras significativas da descrição: sem acento, minúsculas,
  /// sem números/datas/códigos e sem palavras de ligação ou de meio de
  /// pagamento ("Compra no débito - PADARIA São João 15/11" → "padaria sao
  /// joao"). Vazia quando não sobra nada.
  static String learningKey(String description) => _matchText(description)
      .split(' ')
      .where((t) => t.length > 1 && !_hasDigit.hasMatch(t) && !_boilerplate.contains(t))
      .take(3)
      .join(' ');

  /// Guarda que esta descrição (pela [learningKey]) é desta categoria.
  void learn(String description, String category) {
    final key = learningKey(description);
    if (key.isEmpty || category.trim().isEmpty) return;
    _learned[key] = category;
  }

  /// Esquece o aprendido para esta descrição.
  void forget(String description) => _learned.remove(learningKey(description));

  /// Categoria sugerida, sempre uma de [categories] (com a grafia de lá), ou
  /// null. O aprendido vence a regra-base; uma chave aprendida mais curta
  /// (≥ 2 palavras) vale para descrições que começam por ela.
  String? suggest(String description, {required bool isIncome, required List<String> categories}) {
    final available = {for (final c in categories) normalizeForMatch(c): c};
    String? pick(String name) => available[normalizeForMatch(name)];

    final key = learningKey(description);
    if (key.isNotEmpty) {
      final exact = _learned[key];
      if (exact != null && pick(exact) != null) return pick(exact);
      final words = key.split(' ');
      for (var n = words.length - 1; n >= 2; n--) {
        final c = _learned[words.take(n).join(' ')];
        if (c != null && pick(c) != null) return pick(c);
      }
    }

    final text = _matchText(description);
    for (final r in _rules) {
      if (r.income != isIncome || !r.pattern.hasMatch(text)) continue;
      for (final c in r.candidates) {
        final found = pick(c);
        if (found != null) return found;
      }
    }
    return null;
  }

  Map<String, Object?> toJson() => {'version': 1, 'learned': Map<String, String>.of(_learned)};

  factory CategorySuggester.fromJson(Map<String, Object?> j) {
    final raw = j['learned'];
    return CategorySuggester(
      learned: raw is Map ? {for (final e in raw.entries) '${e.key}': '${e.value}'} : null,
    );
  }
}
