import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../finance/import_history.dart';
import '../../finance/ledger.dart';
import '../../models/bank_account_model.dart';
import '../../models/transaction.dart';
import '../../services/database_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/money.dart';
import '../../widgets/responsive.dart';

class _Linha {
  final data = TextEditingController();
  final descricao = TextEditingController();
  final valor = TextEditingController();
  final focoData = FocusNode();
  String tipo = 'expense';
  String? categoria;

  bool get vazia =>
      descricao.text.trim().isEmpty && valor.text.trim().isEmpty;

  void dispose() {
    data.dispose();
    descricao.dispose();
    valor.dispose();
    focoData.dispose();
  }
}

/// Lançar vários de uma vez (histórico de meses passados ou contas futuras).
/// A data se repete da linha anterior; Enter no valor abre a próxima linha.
class BatchEntryScreen extends StatefulWidget {
  const BatchEntryScreen({super.key});

  @override
  State<BatchEntryScreen> createState() => _BatchEntryScreenState();
}

class _BatchEntryScreenState extends State<BatchEntryScreen> {
  final _formKey = GlobalKey<FormState>();
  final List<_Linha> _linhas = [];
  List<String> _catSaida = [];
  List<String> _catEntrada = [];
  String? _accountId;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    _novaLinha(DateFormat('dd/MM/yyyy').format(DateTime.now()));
    _carregarCategorias();
  }

  Future<void> _carregarCategorias() async {
    try {
      final s = await DatabaseService.getCategories('expense');
      final e = await DatabaseService.getCategories('income');
      if (!mounted) return;
      setState(() {
        _catSaida = s.map((c) => c['name'] as String).toList();
        _catEntrada = e.map((c) => c['name'] as String).toList();
      });
    } catch (_) {
      // Sem categorias do banco local: usa "Outros".
    }
  }

  @override
  void dispose() {
    for (final l in _linhas) {
      l.dispose();
    }
    super.dispose();
  }

  void _novaLinha([String? data]) {
    final l = _Linha();
    l.data.text = data ?? (_linhas.isEmpty ? '' : _linhas.last.data.text);
    setState(() => _linhas.add(l));
  }

  void _depoisDoValor(int i) {
    if (i == _linhas.length - 1) {
      _novaLinha();
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => _linhas.last.focoData.requestFocus());
    } else {
      _linhas[i + 1].focoData.requestFocus();
    }
  }

  List<String> _categorias(String tipo) {
    final l = tipo == 'expense' ? _catSaida : _catEntrada;
    return l.isEmpty ? const ['Outros'] : l;
  }

  Future<void> _salvar() async {
    if (!_formKey.currentState!.validate()) return;
    final preenchidas = _linhas.where((l) => !l.vazia).toList();
    if (preenchidas.isEmpty) return;
    setState(() => _salvando = true);
    final model = Provider.of<TransactionModel>(context, listen: false);
    final itens = [
      for (final l in preenchidas)
        Transaction(
          title: l.descricao.text.trim(),
          amount: parseMoney(l.valor.text)!,
          date: parseBrDate(l.data.text)!,
          category: l.categoria ?? _categorias(l.tipo).last,
          type: l.tipo,
          source: 'manual',
          accountId: _accountId,
        ),
    ];
    final datas = itens.map((t) => t.date).toList()..sort();
    final lote = ImportBatch(
      source: 'lote',
      label: 'Lançamento em lote',
      count: itens.length,
      accountId: _accountId,
      firstDate: datas.first,
      lastDate: datas.last,
    );
    final n = await model.addTransactions(itens,
        importBatchId: lote.id, dedupe: false);
    await ImportHistory.add(lote);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(appSnackBar(
        context, n == 1 ? '1 lançamento adicionado' : '$n lançamentos adicionados',
        kind: AppFeedback.success));
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final contas =
        Provider.of<BankAccountModel?>(context)?.accounts ?? const [];
    final hoje = dateOnly(DateTime.now());
    final validas = _linhas.where((l) => !l.vazia).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Lançar vários')),
      body: ResponsiveCenter(
        maxWidth: 1000,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Text(
                'Digite um lançamento por linha. A data se repete da linha de '
                'cima; Enter no valor abre a próxima. Datas futuras ficam '
                'agendadas.',
                style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
              if (contas.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                DropdownButtonFormField<String?>(
                  value: _accountId,
                  decoration:
                      const InputDecoration(labelText: 'Conta (opcional)'),
                  items: [
                    const DropdownMenuItem<String?>(
                        value: null, child: Text('Nenhuma')),
                    for (final a in contas)
                      DropdownMenuItem<String?>(
                          value: a.id, child: Text('${a.name} · ${a.bankName}')),
                  ],
                  onChanged: (v) => setState(() => _accountId = v),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              for (var i = 0; i < _linhas.length; i++)
                _linha(context, i, hoje),
              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _novaLinha(),
                  icon: const Icon(Icons.add),
                  label: const Text('Adicionar linha'),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: _salvando || validas == 0 ? null : _salvar,
                child: Text(validas <= 1
                    ? 'Salvar lançamento'
                    : 'Salvar $validas lançamentos'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _linha(BuildContext context, int i, DateTime hoje) {
    final l = _linhas[i];
    final app = AppColors.of(context);
    final cats = _categorias(l.tipo);
    if (l.categoria == null || !cats.contains(l.categoria)) {
      l.categoria = cats.contains('Outros') ? 'Outros' : cats.first;
    }
    String? obrigatorio(String? v) =>
        l.vazia ? null : ((v ?? '').trim().isEmpty ? 'Obrigatório' : null);

    final data = SizedBox(
      width: 130,
      child: TextFormField(
        controller: l.data,
        focusNode: l.focoData,
        keyboardType: TextInputType.datetime,
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(labelText: 'Data', hintText: 'dd/mm/aaaa'),
        validator: (v) {
          if (l.vazia) return null;
          final d = parseBrDate(v);
          if (d == null) return 'Data inválida';
          if (d.year < 1970) return 'Antes de 1970';
          return null;
        },
        onChanged: (_) => setState(() {}),
      ),
    );
    final tipo = IconButton(
      tooltip: l.tipo == 'expense' ? 'Saída (toque para entrada)' : 'Entrada (toque para saída)',
      onPressed: () => setState(
          () => l.tipo = l.tipo == 'expense' ? 'income' : 'expense'),
      icon: Icon(l.tipo == 'expense' ? Icons.north_east : Icons.south_west,
          color: l.tipo == 'expense' ? app.expense : app.income),
    );
    final descricao = TextFormField(
      controller: l.descricao,
      textInputAction: TextInputAction.next,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(labelText: 'Descrição'),
      validator: obrigatorio,
      onChanged: (_) => setState(() {}),
    );
    final valor = SizedBox(
      width: 140,
      child: TextFormField(
        controller: l.valor,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(labelText: 'Valor', prefixText: r'R$ '),
        validator: (v) => l.vazia ? null : validateMoney(v),
        onChanged: (_) => setState(() {}),
        onFieldSubmitted: (_) => _depoisDoValor(i),
      ),
    );
    final categoria = SizedBox(
      width: 170,
      child: DropdownButtonFormField<String>(
        value: l.categoria,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Categoria'),
        items: [
          for (final c in cats) DropdownMenuItem(value: c, child: Text(c)),
        ],
        onChanged: (v) => setState(() => l.categoria = v),
      ),
    );
    final remover = IconButton(
      tooltip: 'Remover linha',
      onPressed: _linhas.length == 1
          ? null
          : () => setState(() => _linhas.removeAt(i).dispose()),
      icon: const Icon(Icons.close),
    );
    final d = parseBrDate(l.data.text);
    final agendado = d != null && d.isAfter(hoje) && !l.vazia;

    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: LayoutBuilder(builder: (context, c) {
          final largo = c.maxWidth >= 760;
          final conteudo = largo
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    data,
                    tipo,
                    Expanded(child: descricao),
                    const SizedBox(width: AppSpacing.sm),
                    valor,
                    const SizedBox(width: AppSpacing.sm),
                    categoria,
                    remover,
                  ],
                )
              : Column(
                  children: [
                    Row(children: [data, tipo, const Spacer(), remover]),
                    descricao,
                    Row(
                      children: [
                        valor,
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(child: categoria),
                      ],
                    ),
                  ],
                );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              conteudo,
              if (agendado)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text('Agendado: entra no saldo na data.',
                      style: Theme.of(context).textTheme.bodySmall),
                ),
            ],
          );
        }),
      ),
    );
  }
}
