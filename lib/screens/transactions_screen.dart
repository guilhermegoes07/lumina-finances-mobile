import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/transaction.dart';
import '../widgets/responsive.dart';
import '../widgets/transaction_tile.dart';

/// Filtra por texto (título, descrição ou categoria, sem acento/caixa) e tipo.
List<Transaction> filterTransactions(
  List<Transaction> all, {
  String query = '',
  String? type,
}) {
  final q = normalizeSearch(query);
  return all.where((t) {
    if (type != null && t.type != type) return false;
    if (q.isEmpty) return true;
    final hay = normalizeSearch('${t.title} ${t.description} ${t.category}');
    return hay.contains(q);
  }).toList();
}

/// Minúsculas e sem acentos, para "alimentacao" achar "Alimentação".
String normalizeSearch(String s) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const to = 'aaaaaeeeeiiiiooooouuuucn';
  final lower = s.toLowerCase().trim();
  final buf = StringBuffer();
  for (final ch in lower.split('')) {
    final i = from.indexOf(ch);
    buf.write(i == -1 ? ch : to[i]);
  }
  return buf.toString();
}

class TransactionListScreen extends StatefulWidget {
  const TransactionListScreen({super.key});

  @override
  State<TransactionListScreen> createState() => _TransactionListScreenState();
}

class _TransactionListScreenState extends State<TransactionListScreen> {
  final _search = TextEditingController();
  String? _type; // null = todas

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = Provider.of<TransactionModel>(context).transactions;
    final list = filterTransactions(all, query: _search.text, type: _type);

    return Scaffold(
      appBar: AppBar(title: const Text('Todas as Transações')),
      body: ResponsiveCenter(
        maxWidth: 720,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Buscar por título, descrição ou categoria',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Limpar busca',
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(_search.clear),
                        ),
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final (label, value) in [
                    ('Todas', null),
                    ('Entradas', 'income'),
                    ('Saídas', 'expense'),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _type == value,
                      onSelected: (_) => setState(() => _type = value),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: list.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          all.isEmpty
                              ? 'Nenhum lançamento ainda'
                              : 'Nada encontrado para esse filtro',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      itemCount: list.length,
                      itemBuilder: (_, i) => TransactionTile(transaction: list[i]),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
