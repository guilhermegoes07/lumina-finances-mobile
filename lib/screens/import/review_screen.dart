import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../finance/import_history.dart';
import '../../finance/ledger.dart';
import '../../import/statement_model.dart';
import '../../models/bank_account_model.dart';
import '../../models/transaction.dart';
import '../../services/database_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/money.dart';
import '../../widgets/responsive.dart';

/// Ganchos da revisão: o que depende dos leitores (sugestão de categoria,
/// duplicata, parcelas, conciliação) entra por aqui.
class ReviewHooks {
  const ReviewHooks({
    required this.suggestCategory,
    required this.isDuplicate,
    required this.futureInstallments,
    required this.reconcile,
    required this.learn,
  });

  final String? Function(String description,
      {required bool isIncome, required List<String> categories}) suggestCategory;
  final bool Function(ParsedEntry entry, Transaction existing) isDuplicate;
  final List<ParsedEntry> Function(ParsedEntry entry) futureInstallments;

  /// null = não deu para conferir; senão a diferença (0 = bateu).
  final double? Function(ParsedStatement s) reconcile;

  /// Correção de categoria feita pelo usuário (para aprender).
  final Future<void> Function(String description, String category) learn;
}

class _Linha {
  _Linha(this.entry, {required this.categoria, required this.duplicada})
      : selecionada = !duplicada;

  ParsedEntry entry;
  String categoria;
  bool duplicada;
  bool selecionada;
  bool categoriaEditada = false;
}

/// Revisão antes de gravar: uma linha por movimento, duplicatas desmarcadas,
/// pouca confiança destacada, conferência do saldo do extrato.
class ImportReviewScreen extends StatefulWidget {
  const ImportReviewScreen({
    super.key,
    required this.statement,
    required this.label,
    required this.hooks,
    this.accountId,
  });

  final ParsedStatement statement;
  final String label;
  final ReviewHooks hooks;
  final String? accountId;

  @override
  State<ImportReviewScreen> createState() => _ImportReviewScreenState();
}

class _ImportReviewScreenState extends State<ImportReviewScreen> {
  List<_Linha> _linhas = [];
  List<String> _catSaida = const ['Outros'];
  List<String> _catEntrada = const ['Outros'];
  String? _accountId;
  bool _parcelas = true;
  bool _salvando = false;
  bool _pronto = false;

  ParsedStatement get _s => widget.statement;

  @override
  void initState() {
    super.initState();
    _accountId = widget.accountId;
    _preparar();
  }

  Future<void> _preparar() async {
    try {
      final s = await DatabaseService.getCategories('expense');
      final e = await DatabaseService.getCategories('income');
      if (s.isNotEmpty) _catSaida = s.map((c) => c['name'] as String).toList();
      if (e.isNotEmpty) _catEntrada = e.map((c) => c['name'] as String).toList();
    } catch (_) {}
    if (!mounted) return;
    final existentes =
        Provider.of<TransactionModel>(context, listen: false).transactions;
    // Índice por dia: compara cada linha só com lançamentos de ±1 dia.
    final porDia = <int, List<Transaction>>{};
    int dia(DateTime d) => DateTime.utc(d.year, d.month, d.day)
        .millisecondsSinceEpoch ~/ 86400000;
    for (final t in existentes) {
      (porDia[dia(t.date)] ??= []).add(t);
    }
    final fitids = existentes.map((t) => t.externalId).whereType<String>().toSet();
    final parcelas = existentes.where((t) => t.source == 'installment').toList();

    bool duplicada(ParsedEntry e) {
      if (e.externalId != null && fitids.contains(e.externalId)) return true;
      final d = dia(e.date);
      for (final t in [...?porDia[d - 1], ...?porDia[d], ...?porDia[d + 1]]) {
        if (widget.hooks.isDuplicate(e, t)) return true;
      }
      // Parcela que o app já criou numa importação anterior (a data da
      // linha pode ser a da compra original).
      if (e.installment != null && e.installments != null) {
        final marca = '(${e.installment}/${e.installments})';
        return parcelas.any((t) =>
            t.title.contains(marca) &&
            (t.amount - e.amount.abs()).abs() < 0.005);
      }
      return false;
    }

    final cartao = _s.kind == StatementKind.creditCard;
    final pagamento = RegExp(r'pagamento|pgto', caseSensitive: false);
    setState(() {
      _linhas = [
        for (final e in _s.entries)
          _Linha(
            e,
            categoria: _sugerir(e),
            duplicada: duplicada(e),
          )..selecionada = !duplicada(e) &&
              // Pagamento da fatura é transferência da conta, não entrada.
              !(cartao && e.isIncome && pagamento.hasMatch(e.description)),
      ];
      _pronto = true;
    });
  }

  List<String> _cats(bool entrada) => entrada ? _catEntrada : _catSaida;

  String _sugerir(ParsedEntry e) {
    final cats = _cats(e.isIncome);
    final s = widget.hooks
        .suggestCategory(e.description, isIncome: e.isIncome, categories: cats);
    if (s != null && cats.contains(s)) return s;
    return cats.contains('Outros') ? 'Outros' : cats.first;
  }

  Future<void> _editar(_Linha l) async {
    final desc = TextEditingController(text: l.entry.description);
    final valor = TextEditingController(
        text: NumberFormat('#,##0.00', 'pt_BR').format(l.entry.amount.abs()));
    final data = TextEditingController(
        text: DateFormat('dd/MM/yyyy').format(l.entry.date));
    var entrada = l.entry.isIncome;
    var categoria = l.categoria;
    final formKey = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        final cats = _cats(entrada);
        if (!cats.contains(categoria)) categoria = cats.first;
        return AlertDialog(
          title: const Text('Editar lançamento'),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (l.entry.raw.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Text('Lido: ${l.entry.raw}',
                        style: Theme.of(ctx).textTheme.bodySmall),
                  ),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Entrada')),
                    ButtonSegment(value: false, label: Text('Saída')),
                  ],
                  selected: {entrada},
                  onSelectionChanged: (v) => setD(() => entrada = v.first),
                ),
                TextFormField(
                  controller: data,
                  decoration: const InputDecoration(labelText: 'Data'),
                  validator: (v) =>
                      parseBrDate(v) == null ? 'Data inválida' : null,
                ),
                TextFormField(
                  controller: desc,
                  decoration: const InputDecoration(labelText: 'Descrição'),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Obrigatório' : null,
                ),
                TextFormField(
                  controller: valor,
                  decoration: const InputDecoration(
                      labelText: 'Valor', prefixText: r'R$ '),
                  validator: validateMoney,
                ),
                DropdownButtonFormField<String>(
                  value: categoria,
                  decoration: const InputDecoration(labelText: 'Categoria'),
                  items: [
                    for (final c in cats)
                      DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: (v) => setD(() => categoria = v ?? categoria),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () {
                  if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
                },
                child: const Text('OK')),
          ],
        );
      }),
    );
    if (ok == true) {
      final v = parseMoney(valor.text)!;
      setState(() {
        if (categoria != l.categoria) l.categoriaEditada = true;
        l.categoria = categoria;
        l.entry = l.entry.copyWith(
          description: desc.text.trim(),
          date: parseBrDate(data.text),
          amount: entrada ? v : -v,
          confidence: 1.0,
        );
        l.selecionada = true;
      });
    }
  }

  /// Parcelas seguintes. Se a fatura imprime a data da compra original, as
  /// parcelas calculadas a partir dela cairiam no passado (e entrariam no
  /// saldo de hoje): empurra a série para depois do fim da fatura.
  List<ParsedEntry> _parcelasFuturas(ParsedEntry e) {
    final ps = widget.hooks.futureInstallments(e);
    final ref = _s.dueDate ?? _s.periodEnd;
    if (ps.isEmpty || ref == null || ps.first.date.isAfter(ref)) return ps;
    var meses = 0;
    DateTime mover(DateTime d, int m) {
      final alvo = DateTime(d.year, d.month + m, 1);
      final ultimo = DateTime(alvo.year, alvo.month + 1, 0).day;
      return DateTime(alvo.year, alvo.month, d.day > ultimo ? ultimo : d.day);
    }
    while (!mover(ps.first.date, meses).isAfter(ref) && meses < 600) {
      meses++;
    }
    return [for (final p in ps) p.copyWith(date: mover(p.date, meses))];
  }

  Future<void> _importar() async {
    final escolhidas = _linhas.where((l) => l.selecionada).toList();
    if (escolhidas.isEmpty) return;
    setState(() => _salvando = true);
    final model = Provider.of<TransactionModel>(context, listen: false);
    final contas = Provider.of<BankAccountModel?>(context, listen: false);
    final aberturaAntes = model.openingBalance;

    Transaction paraTransacao(ParsedEntry e, String categoria, String source) =>
        Transaction(
          title: e.description,
          amount: e.amount.abs(),
          date: dateOnly(e.date),
          category: categoria,
          type: e.isIncome ? 'income' : 'expense',
          source: source,
          externalId: e.externalId,
          accountId: _accountId,
        );

    final itens = <Transaction>[];
    for (final l in escolhidas) {
      itens.add(paraTransacao(l.entry, l.categoria, 'import'));
      if (_parcelas && l.entry.installment != null) {
        for (final p in _parcelasFuturas(l.entry)) {
          itens.add(paraTransacao(p, l.categoria, 'installment'));
        }
      }
      if (l.categoriaEditada) {
        await widget.hooks.learn(l.entry.description, l.categoria);
      }
    }
    final datas = itens.map((t) => t.date).toList()..sort();
    final lote = ImportBatch(
      source: switch (_s.source) {
        StatementSource.ofx => 'ofx',
        StatementSource.csv => 'csv',
        StatementSource.pdfText => 'pdf',
        StatementSource.ocr => 'ocr',
      },
      label: widget.label,
      count: 0,
      accountId: _accountId,
      bankId: _s.bankId,
      firstDate: datas.first,
      lastDate: datas.last,
    );
    final n = await model.addTransactions(itens, importBatchId: lote.id);
    ImportBatch? registro;
    if (n > 0) {
      registro = ImportBatch(
        id: lote.id,
        source: lote.source,
        label: lote.label,
        count: n,
        accountId: lote.accountId,
        bankId: lote.bankId,
        firstDate: lote.firstDate,
        lastDate: lote.lastDate,
      );
      await ImportHistory.add(registro);
    }
    if (!mounted) return;

    // Saldo inicial: histórico mais antigo que a data dele.
    final maisAntiga = datas.first;
    if (aberturaAntes != null &&
        aberturaAntes.date.year > 1970 &&
        maisAntiga.isBefore(aberturaAntes.date)) {
      final mover = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Ajustar o saldo inicial?'),
          content: Text(
              'Seu saldo inicial é de ${DateFormat('dd/MM/yyyy').format(aberturaAntes.date)} '
              'e o extrato vai até ${DateFormat('dd/MM/yyyy').format(maisAntiga)}. '
              'Mover a data para ${DateFormat('dd/MM/yyyy').format(maisAntiga)} '
              'mantendo o saldo de hoje? Assim o gráfico mostra a evolução desde lá.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Agora não')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Mover')),
          ],
        ),
      );
      if (mover == true) {
        final l = model.ledger();
        await model.setOpeningBalance(OpeningBalance(
            amount: l.rebasedOpeningAmount(maisAntiga), date: maisAntiga));
        if (registro != null) {
          registro = registro.copyWith(
              openingChanged: true, openingBefore: aberturaAntes.toJson());
          await ImportHistory.update(registro);
        }
      }
    }

    // Conta: saldo final do extrato x saldo calculado na mesma data.
    final conta = contas?.byId(_accountId);
    if (mounted &&
        conta != null &&
        _s.kind == StatementKind.checking &&
        _s.closingBalance != null &&
        _s.periodEnd != null) {
      final calculado = BankAccountModel.balanceOf(conta, model.transactions,
          at: _s.periodEnd);
      final dif = _s.closingBalance! - calculado;
      if (dif.abs() >= 0.01) {
        final ajustar = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Saldo da conta diferente do extrato'),
            content: Text(
                'No extrato, ${conta.name} fecha ${DateFormat('dd/MM/yyyy').format(_s.periodEnd!)} '
                'com ${brl.format(_s.closingBalance)}. No app dá ${brl.format(calculado)} '
                '(diferença de ${brl.format(dif)}). Ajustar o saldo da conta?'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Manter')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Ajustar')),
            ],
          ),
        );
        if (ajustar == true) {
          await contas!.update(conta.copyWith(balance: conta.balance + dif));
          if (registro != null) {
            registro = registro.copyWith(
                adjustedAccountId: conta.id, accountDelta: dif);
            await ImportHistory.update(registro);
          }
        }
      }
    }

    if (!mounted) return;
    final ignoradas = itens.length - n;
    ScaffoldMessenger.of(context).showSnackBar(appSnackBar(
      context,
      '$n importados${ignoradas > 0 ? ' · $ignoradas já existiam' : ''}',
      kind: AppFeedback.success,
    ));
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final app = AppColors.of(context);
    final contas =
        Provider.of<BankAccountModel?>(context)?.accounts ?? const [];
    final selecionadas = _linhas.where((l) => l.selecionada).length;
    final duplicadas = _linhas.where((l) => l.duplicada && !l.selecionada).length;
    final temParcelas = _linhas.any((l) => l.entry.installment != null);
    final dif = widget.hooks.reconcile(_s);
    final fmt = DateFormat('dd/MM/yy');

    return Scaffold(
      appBar: AppBar(title: const Text('Revisar importação')),
      body: !_pronto
          ? const Center(child: CircularProgressIndicator())
          : ResponsiveCenter(
              maxWidth: 900,
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      children: [
                        Text(widget.label, style: tt.titleMedium),
                        if (_s.periodStart != null && _s.periodEnd != null)
                          Text(
                              'Período: ${fmt.format(_s.periodStart!)} a ${fmt.format(_s.periodEnd!)}',
                              style: tt.bodySmall
                                  ?.copyWith(color: cs.onSurfaceVariant)),
                        const SizedBox(height: AppSpacing.sm),
                        if (dif != null)
                          _Aviso(
                            ok: dif.abs() < 0.01,
                            texto: dif.abs() < 0.01
                                ? 'Saldo conferido: os movimentos lidos fecham com o total do extrato.'
                                : 'Os movimentos lidos não fecham com o total do extrato '
                                    '(diferença de ${brl.format(dif)}). Confira as linhas destacadas '
                                    'ou que faltam antes de importar.',
                          ),
                        for (final w in _s.warnings) _Aviso(ok: false, texto: w),
                        if (contas.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.sm),
                          DropdownButtonFormField<String?>(
                            value: contas.any((a) => a.id == _accountId)
                                ? _accountId
                                : null,
                            decoration: const InputDecoration(
                                labelText: 'Conta deste extrato'),
                            items: [
                              const DropdownMenuItem<String?>(
                                  value: null, child: Text('Nenhuma')),
                              for (final a in contas)
                                DropdownMenuItem<String?>(
                                    value: a.id,
                                    child: Text('${a.name} · ${a.bankName}')),
                            ],
                            onChanged: (v) => setState(() => _accountId = v),
                          ),
                        ],
                        if (temParcelas)
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _parcelas,
                            onChanged: (v) => setState(() => _parcelas = v),
                            title: const Text('Criar as parcelas futuras'),
                            subtitle: const Text(
                                'Compras parceladas ganham as próximas parcelas como agendadas.'),
                          ),
                        Row(
                          children: [
                            TextButton(
                              onPressed: () => setState(() {
                                for (final l in _linhas) {
                                  l.selecionada = true;
                                }
                              }),
                              child: const Text('Marcar todas'),
                            ),
                            TextButton(
                              onPressed: () => setState(() {
                                for (final l in _linhas) {
                                  l.selecionada = false;
                                }
                              }),
                              child: const Text('Desmarcar todas'),
                            ),
                          ],
                        ),
                        for (final l in _linhas)
                          Card(
                            margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                            color: l.entry.confidence < 0.8
                                ? app.warningContainer
                                : null,
                            child: ListTileTheme.merge(
                             textColor: l.entry.confidence < 0.8
                                 ? app.onWarningContainer
                                 : null,
                             child: CheckboxListTile(
                              value: l.selecionada,
                              onChanged: (v) =>
                                  setState(() => l.selecionada = v ?? false),
                              controlAffinity: ListTileControlAffinity.leading,
                              title: Text(l.entry.description,
                                  maxLines: 2, overflow: TextOverflow.ellipsis),
                              subtitle: Text([
                                fmt.format(l.entry.date),
                                l.categoria,
                                if (l.entry.installment != null)
                                  'parcela ${l.entry.installment}/${l.entry.installments}',
                                if (l.duplicada) 'já existe',
                                if (l.entry.confidence < 0.8) 'confira a leitura',
                              ].join(' · ')),
                              secondary: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${l.entry.isIncome ? '+' : '-'}${brl.format(l.entry.amount.abs())}',
                                    style: AppTypography.money(tt.titleSmall)
                                        .copyWith(
                                            color: l.entry.isIncome
                                                ? app.income
                                                : app.expense),
                                  ),
                                  IconButton(
                                    tooltip: 'Editar',
                                    onPressed: () => _editar(l),
                                    icon: const Icon(Icons.edit_outlined),
                                  ),
                                ],
                              ),
                            ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed:
                              _salvando || selecionadas == 0 ? null : _importar,
                          child: Text('Importar $selecionadas'
                              '${duplicadas > 0 ? ' · $duplicadas duplicadas ignoradas' : ''}'),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso({required this.ok, required this.texto});
  final bool ok;
  final String texto;

  @override
  Widget build(BuildContext context) {
    final app = AppColors.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: ok ? app.incomeContainer : app.warningContainer,
        borderRadius: AppRadius.mdAll,
      ),
      child: Row(
        children: [
          Icon(ok ? Icons.check_circle_outline : Icons.warning_amber,
              color: ok ? app.onIncomeContainer : null),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
              child: Text(texto,
                  style: TextStyle(color: ok ? app.onIncomeContainer : null))),
        ],
      ),
    );
  }
}
