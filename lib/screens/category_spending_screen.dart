import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../finance/category_breakdown.dart';
import '../models/transaction.dart';
import '../theme/app_theme.dart';
import '../utils/finance_math.dart';
import '../utils/money.dart';
import '../widgets/responsive.dart';
import '../widgets/transaction_tile.dart';

String _mesRotulo(DateTime m) {
  final t = DateFormat.yMMMM('pt_BR').format(m);
  return t[0].toUpperCase() + t.substring(1);
}

/// Período da tela: um mês ou um ano.
class _Periodo {
  final DateTime ref; // primeiro dia do mês (ou do ano)
  final bool ano;
  const _Periodo(this.ref, {this.ano = false});

  DateTime get from => ano ? DateTime(ref.year, 1, 1) : DateTime(ref.year, ref.month, 1);
  DateTime get to =>
      ano ? DateTime(ref.year, 12, 31) : DateTime(ref.year, ref.month + 1, 0);
  String get rotulo => ano ? '${ref.year}' : _mesRotulo(ref);
  String get anteriorRotulo => ano ? 'ano anterior' : 'mês anterior';

  _Periodo mover(int delta) => ano
      ? _Periodo(DateTime(ref.year + delta), ano: true)
      : _Periodo(DateTime(ref.year, ref.month + delta));
}

/// Gastos detalhados por categoria, com navegação entre meses/anos.
class CategorySpendingScreen extends StatefulWidget {
  const CategorySpendingScreen({super.key, this.month});

  /// Mês inicial (padrão: o atual).
  final DateTime? month;

  @override
  State<CategorySpendingScreen> createState() => _CategorySpendingScreenState();
}

class _CategorySpendingScreenState extends State<CategorySpendingScreen> {
  late _Periodo _p;

  @override
  void initState() {
    super.initState();
    final m = widget.month ?? DateTime.now();
    _p = _Periodo(DateTime(m.year, m.month));
  }

  @override
  Widget build(BuildContext context) {
    final model = Provider.of<TransactionModel>(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final app = AppColors.of(context);
    final r = categoryBreakdown(model.transactions, from: _p.from, to: _p.to);
    final variacao = percentChange(r.previousTotal, r.total);
    final agendado = r.categories.fold(0.0, (a, c) => a + c.scheduled);

    return Scaffold(
      appBar: AppBar(title: const Text('Gastos por categoria')),
      body: ResponsiveCenter(
        maxWidth: 900,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Mês')),
                  ButtonSegment(value: true, label: Text('Ano')),
                ],
                selected: {_p.ano},
                showSelectedIcon: false,
                onSelectionChanged: (v) => setState(() => _p = v.first
                    ? _Periodo(DateTime(_p.ref.year), ano: true)
                    : _Periodo(DateTime(_p.ref.year,
                        _p.ano ? DateTime.now().month : _p.ref.month))),
              ),
            ),
            Row(
              children: [
                IconButton(
                  tooltip: 'Período anterior',
                  onPressed: () => setState(() => _p = _p.mover(-1)),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(_p.rotulo,
                      textAlign: TextAlign.center, style: tt.titleMedium),
                ),
                IconButton(
                  tooltip: 'Próximo período',
                  onPressed: () => setState(() => _p = _p.mover(1)),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            Card(
              child: Padding(
                padding: AppSpacing.card,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Total de saídas',
                        style: tt.bodyMedium
                            ?.copyWith(color: cs.onSurfaceVariant)),
                    Text(brl.format(r.total),
                        style: AppTypography.money(tt.headlineMedium)),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      variacao == null
                          ? 'Sem gastos no ${_p.anteriorRotulo} para comparar'
                          : '${formatPercentChange(variacao)} em relação ao ${_p.anteriorRotulo} '
                              '(${brl.format(r.previousTotal)})',
                      style: tt.bodySmall?.copyWith(
                          color: variacao == null
                              ? cs.onSurfaceVariant
                              // gastar mais é ruim: sinal invertido na cor
                              : app.signed(-variacao)),
                    ),
                    if (agendado > 0)
                      Text('Inclui ${brl.format(agendado)} agendado',
                          style: tt.bodySmall
                              ?.copyWith(color: cs.onSurfaceVariant)),
                    if (r.categories.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.lg),
                      Semantics(
                        label: 'Gráfico de pizza dos gastos por categoria: ' +
                            r.categories
                                .map((c) =>
                                    '${c.category} ${(c.share * 100).toStringAsFixed(0)}%')
                                .join(', '),
                        child: ExcludeSemantics(
                          child: SizedBox(
                            height: 200,
                            child: PieChart(PieChartData(
                              centerSpaceRadius: 56,
                              sectionsSpace: 2,
                              sections: [
                                for (final c in r.categories)
                                  PieChartSectionData(
                                    value: c.total,
                                    color: app.categoryColor(c.category),
                                    radius: 36,
                                    showTitle: false,
                                  ),
                              ],
                            )),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (r.categories.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Text(
                  'Nenhuma saída em ${_p.rotulo.toLowerCase()}.',
                  textAlign: TextAlign.center,
                  style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
              )
            else
              for (final c in r.categories)
                _LinhaCategoria(
                  total: c,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CategoryDetailScreen(
                        category: c.category,
                        from: _p.from,
                        to: _p.to,
                        periodLabel: _p.rotulo,
                      ),
                    ),
                  ),
                ),
            if (r.droppedCategories.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                'Sem gastos neste período, mas com gastos no ${_p.anteriorRotulo}: '
                '${r.droppedCategories.join(', ')}.',
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LinhaCategoria extends StatelessWidget {
  const _LinhaCategoria({required this.total, required this.onTap});
  final CategoryTotal total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = total;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final app = AppColors.of(context);
    final cor = app.categoryColor(c.category);
    final pct = (c.share * 100).toStringAsFixed(c.share < 0.1 ? 1 : 0);
    final mudanca = c.change;

    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration:
                        BoxDecoration(color: cor, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: Text(c.category, style: tt.titleSmall)),
                  Text(brl.format(c.total),
                      style: AppTypography.money(tt.titleSmall)),
                  const Icon(Icons.chevron_right, size: 20),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Semantics(
                label: '${c.category}: $pct% das saídas',
                child: LinearProgressIndicator(
                  value: c.share,
                  color: cor,
                  minHeight: 6,
                  borderRadius: AppRadius.smAll,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '$pct% · ${c.count} ${c.count == 1 ? 'lançamento' : 'lançamentos'}'
                      '${c.scheduled > 0 ? ' · ${brl.format(c.scheduled)} agendado' : ''}',
                      style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
                  if (mudanca != null)
                    Text(
                      formatPercentChange(mudanca),
                      style: tt.bodySmall
                          ?.copyWith(color: app.signed(-mudanca)),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Uma categoria: total do período, histórico dos últimos 6 meses e os
/// lançamentos (tocar abre o detalhe, onde dá para trocar a categoria).
class CategoryDetailScreen extends StatelessWidget {
  const CategoryDetailScreen({
    super.key,
    required this.category,
    required this.from,
    required this.to,
    required this.periodLabel,
  });

  final String category;
  final DateTime from;
  final DateTime to;
  final String periodLabel;

  @override
  Widget build(BuildContext context) {
    final model = Provider.of<TransactionModel>(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final app = AppColors.of(context);
    final cor = app.categoryColor(category);
    final lista = transactionsOfCategory(model.transactions, category,
        from: from, to: to);
    final total = lista.fold(0.0, (a, t) => a + t.amount);
    final historico = categoryMonthlyHistory(model.transactions, category,
        end: DateTime(to.year, to.month), months: 6);
    final maior = historico.fold(0.0, (a, m) => m.total > a ? m.total : a);
    final media = lista.isEmpty ? 0.0 : total / lista.length;

    return Scaffold(
      appBar: AppBar(title: Text(category)),
      body: ResponsiveCenter(
        maxWidth: 900,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            Card(
              child: Padding(
                padding: AppSpacing.card,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(periodLabel,
                        style: tt.bodyMedium
                            ?.copyWith(color: cs.onSurfaceVariant)),
                    Text(brl.format(total),
                        style: AppTypography.money(tt.headlineMedium)),
                    Text(
                      '${lista.length} ${lista.length == 1 ? 'lançamento' : 'lançamentos'}'
                      '${lista.isEmpty ? '' : ' · média de ${brl.format(media)}'}',
                      style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text('Últimos 6 meses', style: tt.titleSmall),
                    const SizedBox(height: AppSpacing.sm),
                    Semantics(
                      label: 'Gastos com $category por mês: ' +
                          historico
                              .map((m) =>
                                  '${DateFormat.MMM('pt_BR').format(m.month)} ${brl.format(m.total)}')
                              .join(', '),
                      child: ExcludeSemantics(
                        child: SizedBox(
                          height: 140,
                          child: BarChart(BarChartData(
                            maxY: maior == 0 ? 1 : maior * 1.15,
                            gridData: const FlGridData(show: false),
                            borderData: FlBorderData(show: false),
                            barTouchData: BarTouchData(
                              touchTooltipData: BarTouchTooltipData(
                                getTooltipColor: (_) => cs.inverseSurface,
                                getTooltipItem: (g, gi, rod, ri) =>
                                    BarTooltipItem(
                                  brl.format(rod.toY),
                                  AppTypography.money(tt.labelLarge)
                                      .copyWith(color: cs.onInverseSurface),
                                ),
                              ),
                            ),
                            titlesData: FlTitlesData(
                              leftTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false)),
                              rightTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false)),
                              topTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false)),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 24,
                                  getTitlesWidget: (v, meta) {
                                    final i = v.toInt();
                                    if (i < 0 || i >= historico.length) {
                                      return const SizedBox();
                                    }
                                    return Text(
                                      DateFormat.MMM('pt_BR')
                                          .format(historico[i].month)
                                          .replaceAll('.', ''),
                                      style: tt.labelSmall?.copyWith(
                                          color: cs.onSurfaceVariant),
                                    );
                                  },
                                ),
                              ),
                            ),
                            barGroups: [
                              for (var i = 0; i < historico.length; i++)
                                BarChartGroupData(x: i, barRods: [
                                  BarChartRodData(
                                    toY: historico[i].total,
                                    color: cor,
                                    width: 18,
                                    borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(4)),
                                  ),
                                ]),
                            ],
                          )),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Lançamentos', style: tt.titleMedium),
            Text('Toque num lançamento para ver, editar ou trocar a categoria.',
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: AppSpacing.sm),
            if (lista.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Text('Nenhum lançamento nesta categoria no período.',
                    textAlign: TextAlign.center,
                    style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
              )
            else
              for (final t in lista) TransactionTile(transaction: t),
          ],
        ),
      ),
    );
  }
}
