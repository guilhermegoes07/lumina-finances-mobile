import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/import/category_suggester.dart';

// Categorias padrão do app (DatabaseService._insertDefaultCategories).
const _despesas = ['Alimentação', 'Transporte', 'Moradia', 'Lazer', 'Saúde', 'Educação', 'Compras', 'Outros'];
const _receitas = ['Salário', 'Investimentos', 'Freelance', 'Outros'];

void main() {
  final s = CategorySuggester();
  String? out(String d, {List<String> cats = _despesas}) => s.suggest(d, isIncome: false, categories: cats);
  String? inc(String d, {List<String> cats = _receitas}) => s.suggest(d, isIncome: true, categories: cats);

  group('regras-base', () {
    test('despesas comuns', () {
      expect(out('UBER *TRIP HELP.UBER.COM'), 'Transporte');
      expect(out('99 *Pop corrida'), 'Transporte');
      expect(out('Compra no débito - IFD*IFOOD'), 'Alimentação');
      expect(out('RAPPI BRASIL'), 'Alimentação');
      expect(out('Padaria Pão Quente'), 'Alimentação');
      expect(out('Restaurante Sabor Fictício'), 'Alimentação');
      expect(out('DROGASIL 1234'), 'Saúde');
      expect(out('Drogaria Raia'), 'Saúde');
      expect(out('Farmácia Popular'), 'Saúde');
      expect(out('NETFLIX.COM'), 'Lazer');
      expect(out('Spotify P0A1B2'), 'Lazer');
      expect(out('UBER *EATS PEDIDO'), 'Alimentação');
      expect(out('MERCADOLIVRE*LOJA'), 'Compras');
      expect(out('Mercado Livre'), 'Compras');
      expect(out('Algo desconhecido XYZ'), isNull);
    });

    test('mercado respeita a lista: "Mercado" se existir, senão Alimentação', () {
      expect(out('CARREFOUR HIPER'), 'Alimentação');
      expect(out('Assaí Atacadista'), 'Alimentação');
      expect(out('Pão de Açúcar'), 'Alimentação');
      expect(out('Supermercado Exemplo', cats: [..._despesas, 'Mercado']), 'Mercado');
    });

    test('só sugere categoria que existe na lista e com a caixa da lista', () {
      expect(out('UBER *TRIP', cats: ['Alimentação', 'Outros']), isNull);
      expect(out('UBER *TRIP', cats: ['transporte']), 'transporte');
      expect(out('Farmacia', cats: ['SAUDE']), 'SAUDE');
    });

    test('entradas', () {
      expect(inc('SALARIO EMPRESA FICTICIA'), 'Salário');
      expect(inc('Pagamento de salário'), 'Salário');
      expect(inc('Transferência recebida pelo Pix - FULANO'), 'Outros');
      expect(inc('PIX RECEBIDO FULANO'), 'Outros');
      expect(inc('Rendimento da conta'), 'Investimentos');
      expect(inc('Transferência recebida', cats: [..._receitas, 'Transferências']), 'Transferências');
      // regra de despesa não vale para entrada
      expect(inc('UBER *TRIP'), isNull);
    });
  });

  group('aprendizado', () {
    test('chave de aprendizado normalizada', () {
      expect(CategorySuggester.learningKey('Compra no débito - PADARIA São João 15/11 AUT 1234'), 'padaria sao joao');
      expect(CategorySuggester.learningKey('Transferência enviada pelo Pix - Maria Fictícia - •••.123.456-••'),
          'maria ficticia');
      expect(CategorySuggester.learningKey('UBER *TRIP'), 'uber trip');
      expect(CategorySuggester.learningKey('123 456'), '');
    });

    test('aprendido vence regra-base e vale para variações da mesma descrição', () {
      final c = CategorySuggester();
      expect(c.suggest('POSTO EXEMPLO CONVENIENCIA 123', isIncome: false, categories: _despesas), 'Transporte');
      c.learn('POSTO EXEMPLO CONVENIENCIA 123', 'Alimentação');
      expect(c.suggest('Posto Exemplo Conveniência 999', isIncome: false, categories: _despesas), 'Alimentação');
      // chave aprendida mais curta vale para a descrição mais específica…
      c.learn('Mercearia Fictícia', 'Compras');
      expect(c.suggest('MERCEARIA FICTICIA FILIAL 2', isIncome: false, categories: _despesas), 'Compras');
      // …mas não o contrário, nem para outro posto
      expect(c.suggest('POSTO EXEMPLO', isIncome: false, categories: _despesas), 'Transporte');
      expect(c.suggest('POSTO OUTRO', isIncome: false, categories: _despesas), 'Transporte');
    });

    test('aprende pessoas do Pix sem contaminar outros Pix', () {
      final c = CategorySuggester();
      c.learn('Transferência enviada pelo Pix - IMOBILIARIA EXEMPLO', 'Moradia');
      expect(c.suggest('Transferência enviada pelo Pix - IMOBILIARIA EXEMPLO - 00.000.000/0001-00',
          isIncome: false, categories: _despesas), 'Moradia');
      expect(c.suggest('Transferência enviada pelo Pix - FULANO', isIncome: false, categories: _despesas), isNull);
    });

    test('aprendido com categoria que sumiu da lista cai na regra-base', () {
      final c = CategorySuggester();
      c.learn('UBER *TRIP', 'Viagens');
      expect(c.suggest('UBER *TRIP', isIncome: false, categories: _despesas), 'Transporte');
    });

    test('toJson/fromJson preserva o aprendido', () {
      final c = CategorySuggester()..learn('Academia Corpo Fictício', 'Saúde');
      final back = CategorySuggester.fromJson(jsonDecode(jsonEncode(c.toJson())) as Map<String, Object?>);
      expect(back.suggest('ACADEMIA CORPO FICTICIO', isIncome: false, categories: _despesas), 'Saúde');
      expect(CategorySuggester.fromJson(const {}).suggest('x', isIncome: false, categories: _despesas), isNull);
    });

    test('learn com descrição sem palavras significativas é ignorado', () {
      final c = CategorySuggester()..learn('123 456', 'Lazer');
      expect(c.toJson()['learned'], isEmpty);
    });
  });
}
