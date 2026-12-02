import 'package:intl/intl.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'category_spending_screen.dart';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import '../models/transaction.dart';
import '../services/export_import_service.dart';
import '../security/app_lock_controller.dart';
import '../security/security_service.dart';
import '../widgets/responsive.dart';
import '../theme/app_theme.dart';
import '../utils/money.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({Key? key}) : super(key: key);

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  String _selectedPeriod = '1M';
  late DateTime _startDate;
  late DateTime _endDate;

  @override
  void initState() {
    super.initState();
    _setPeriod('1M');
  }

  /// Deslocamento em meses do fim do período em relação ao mês atual
  /// (negativo = passado, positivo = meses futuros com agendados).
  int _offset = 0;

  static const _meses = {'1M': 1, '3M': 3, '6M': 6, '1A': 12};

  void _setPeriod(String period, {int? offset}) {
    final now = DateTime.now();
    final o = offset ?? _offset;
    final fim = DateTime(now.year, now.month + o);
    final n = _meses[period] ?? 1;
    setState(() {
      _selectedPeriod = period;
      _offset = o;
      _startDate = DateTime(fim.year, fim.month - (n - 1), 1);
      _endDate = DateTime(fim.year, fim.month + 1, 0);
    });
  }

  String get _periodLabel {
    String mes(DateTime d) {
      final t = DateFormat.yMMMM('pt_BR').format(d);
      return t[0].toUpperCase() + t.substring(1);
    }
    if (_selectedPeriod == '1M') return mes(_startDate);
    final f = DateFormat('MMM/yy', 'pt_BR');
    return '${f.format(_startDate)} – ${f.format(_endDate)}';
  }

  /// SnackBar padronizado (cores do tema). Só mostra se a tela ainda existe.
  void _snack(String message, AppFeedback kind, {Duration? duration}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      appSnackBar(context, message,
          kind: kind, duration: duration ?? const Duration(seconds: 4)),
    );
  }

  /// Confere se há o que exportar e pede reautenticação (o arquivo
  /// exportado sai do armazenamento cifrado).
  Future<List<Transaction>?> _prepareExport() async {
    final transactions =
        Provider.of<TransactionModel>(context, listen: false).transactions;
    if (transactions.isEmpty) {
      _snack('Não há transações para exportar', AppFeedback.warning);
      return null;
    }
    final ok = await SecurityService.requireReauth(context,
        title: 'Exportar extrato');
    return ok ? transactions : null;
  }

  Future<void> _exportTransactions() async {
    final transactions = await _prepareExport();
    if (transactions == null) return;
    try {
      final path = await AppLockController.suspend(
          () => ExportImportService.saveWithDialog(transactions));
      if (path == null) return; // cancelado no diálogo do sistema
      _snack(
        'Extrato salvo em: $path\n'
        'O arquivo exportado não é criptografado.',
        AppFeedback.success,
        duration: const Duration(seconds: 6),
      );
    } catch (_) {
      _snack('Não foi possível salvar o extrato.', AppFeedback.error);
    }
  }

  Future<void> _exportAndShareTransactions() async {
    final transactions = await _prepareExport();
    if (transactions == null) return;
    try {
      // Arquivo temporário apagado logo depois do compartilhamento.
      await ExportImportService.withTempExport(
        transactions,
        use: (file) async {
          final result = await AppLockController.suspend(
            () => Share.shareXFiles(
              [XFile(file.path)],
              subject: 'Extrato Lumina Finances',
              text: 'Extrato com ${transactions.length} transações exportado '
                  'do Lumina Finances',
            ),
          );
          if (result.status == ShareResultStatus.success) {
            _snack('Extrato compartilhado.', AppFeedback.success);
          }
        },
      );
    } catch (_) {
      _snack('Não foi possível compartilhar o extrato.', AppFeedback.error);
    }
  }

  Future<void> _importTransactions() async {
    final transactionModel =
        Provider.of<TransactionModel>(context, listen: false);
    try {
      final picked = await AppLockController.suspend(
        () => FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['json'],
        ),
      );
      final path = picked?.files.single.path;
      if (picked == null || path == null) return;

      final ImportResult parsed;
      try {
        parsed = await ExportImportService.importTransactions(File(path));
      } on FormatException catch (e) {
        _snack('Arquivo inválido: ${e.message}.', AppFeedback.error);
        return;
      }

      final incomes = parsed.transactions.where((t) => t.type == 'income');
      final expenses = parsed.transactions.where((t) => t.type == 'expense');
      double sum(Iterable<Transaction> it) =>
          it.fold(0.0, (a, t) => a + t.amount);
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            title: const Text('Confirmar Importação'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Arquivo: ${picked.files.single.name}'),
                const SizedBox(height: 8),
                Text('Transações válidas: ${parsed.transactions.length}'),
                Text('Entradas: ${incomes.length} '
                    '(${brl.format(sum(incomes))})'),
                Text('Saídas: ${expenses.length} '
                    '(${brl.format(sum(expenses))})'),
                if (parsed.skipped > 0)
                  Text('${parsed.skipped} inválidas serão ignoradas'),
                const SizedBox(height: 8),
                const Text('Deseja importar essas transações?'),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Importar'),
              ),
            ],
          );
        },
      );
      if (confirmed != true) return;

      final added = await transactionModel.addTransactions(parsed.transactions);
      final duplicated = parsed.transactions.length - added;
      final partes = <String>['$added importadas'];
      if (duplicated > 0) partes.add('$duplicated já existiam');
      if (parsed.skipped > 0) partes.add('${parsed.skipped} inválidas ignoradas');
      _snack(partes.join(' · '),
          added > 0 ? AppFeedback.success : AppFeedback.warning);
    } catch (_) {
      _snack('Não foi possível importar o extrato.', AppFeedback.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final transactionModel = Provider.of<TransactionModel>(context);
    final transactions = transactionModel.getTransactionsByPeriod(
      startDate: _startDate,
      endDate: _endDate,
    );
    final expenses = transactions.where((t) => t.type == 'expense').toList();
    final incomes = transactions.where((t) => t.type == 'income').toList();
    final totalExpenses = expenses.fold(0.0, (sum, t) => sum + t.amount);
    final totalIncomes = incomes.fold(0.0, (sum, t) => sum + t.amount);
    final balance = totalIncomes - totalExpenses;
    final expensesByCategory = <String, double>{};
    for (var t in expenses) {
      expensesByCategory[t.category] = (expensesByCategory[t.category] ?? 0) + t.amount;
    }
    final sortedCategories = expensesByCategory.keys.toList()
      ..sort((a, b) => expensesByCategory[b]!.compareTo(expensesByCategory[a]!));
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final app = AppColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Relatórios'),
      ),
      body: ResponsiveCenter(maxWidth: 1100, child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Filtros de período
          Text('Período', style: tt.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: '1M', label: Text('1M'), tooltip: 'Mês atual'),
                ButtonSegment(value: '3M', label: Text('3M'), tooltip: 'Últimos 3 meses'),
                ButtonSegment(value: '6M', label: Text('6M'), tooltip: 'Últimos 6 meses'),
                ButtonSegment(value: '1A', label: Text('1A'), tooltip: 'Últimos 12 meses'),
              ],
              selected: {_selectedPeriod},
              showSelectedIcon: false,
              onSelectionChanged: (sel) => _setPeriod(sel.first),
            ),
          ),
          Row(
            children: [
              IconButton(
                tooltip: 'Período anterior',
                onPressed: () => _setPeriod(_selectedPeriod, offset: _offset - 1),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(_periodLabel,
                    textAlign: TextAlign.center, style: tt.titleSmall),
              ),
              IconButton(
                tooltip: 'Próximo período',
                onPressed: _offset >= 12
                    ? null
                    : () => _setPeriod(_selectedPeriod, offset: _offset + 1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          // Ações de Extrato
          Card(
            child: Padding(
              padding: AppSpacing.card,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Gerenciar Extrato',
                    style: tt.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      FilledButton.icon(
                        onPressed: _exportTransactions,
                        icon: const Icon(Icons.save_alt, size: 20),
                        label: const Text('Salvar'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _exportAndShareTransactions,
                        icon: const Icon(Icons.share, size: 20),
                        label: const Text('Compartilhar'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _importTransactions,
                        icon: const Icon(Icons.file_upload, size: 20),
                        label: const Text('Importar'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Salve uma cópia onde quiser, compartilhe ou importe de '
                    'outro aparelho (o arquivo exportado não é criptografado).',
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Gráfico de pizza (despesas por categoria)
          Card(
            child: Padding(
              padding: AppSpacing.card,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Despesas por Categoria',
                          style: tt.titleMedium,
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => CategorySpendingScreen(
                                  month: _endDate)),
                        ),
                        child: const Text('Ver detalhes'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  expensesByCategory.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                          child: Center(
                            child: Text(
                              'Sem despesas no período',
                              style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                            ),
                          ),
                        )
                      : Semantics(
                          label: 'Gráfico de despesas por categoria. '
                              '${sortedCategories.map((c) => '$c ${brl.format(expensesByCategory[c])}').join(', ')}',
                          child: ExcludeSemantics(
                            child: Center(
                              child: AspectRatio(
                                aspectRatio: 1.2,
                                child: _buildPieChart(expensesByCategory),
                              ),
                            ),
                          ),
                        ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Gráfico de barras (entradas/saídas por mês)
          Card(
            child: Padding(
              padding: AppSpacing.card,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Entradas e Saídas Mensais',
                    style: tt.titleMedium,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      _legendDot(app.income, 'Entradas', tt),
                      const SizedBox(width: AppSpacing.lg),
                      _legendDot(app.expense, 'Saídas', tt),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Semantics(
                    label: 'Gráfico de entradas e saídas por mês. '
                        'Entradas ${brl.format(totalIncomes)}, '
                        'saídas ${brl.format(totalExpenses)} no período.',
                    child: ExcludeSemantics(
                      child: AspectRatio(
                        aspectRatio: 1.8, // Proporção mais larga para gráfico de barras
                        child: _buildBarChart(transactions),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Lista detalhada de categorias
          Card(
            child: Padding(
              padding: AppSpacing.card,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Detalhamento por Categoria',
                    style: tt.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  if (sortedCategories.isEmpty)
                    Text(
                      'Sem despesas no período',
                      style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ...sortedCategories.map((cat) => ListTile(
                        leading: Icon(Icons.circle, size: 12, color: app.categoryColor(cat)),
                        title: Text(cat),
                        trailing: Text(
                          brl.format(expensesByCategory[cat]),
                          style: AppTypography.money(tt.titleSmall),
                        ),
                      )),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Resumo
          Card(
            child: Padding(
              padding: AppSpacing.card,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Resumo', style: tt.titleMedium),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Entradas:'),
                      Text('+${brl.format(totalIncomes)}',
                          style: AppTypography.money(tt.bodyMedium)
                              .copyWith(color: app.income)),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Saídas:'),
                      Text('−${brl.format(totalExpenses)}',
                          style: AppTypography.money(tt.bodyMedium)
                              .copyWith(color: app.expense)),
                    ],
                  ),
                  const Divider(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Saldo no período:'),
                      Text(brl.format(balance),
                          style: AppTypography.money(tt.bodyMedium)
                              .copyWith(color: app.signed(balance))),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      )),
    );
  }

  Widget _legendDot(Color color, String label, TextTheme tt) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, size: 12, color: color),
        const SizedBox(width: AppSpacing.xs),
        Text(label, style: tt.bodySmall),
      ],
    );
  }

  Widget _buildPieChart(Map<String, double> data) {
    final total = data.values.fold(0.0, (a, b) => a + b);
    if (total == 0) {
      return const Center(child: Text('Sem dados'));
    }
    final app = AppColors.of(context);
    final colors = data.keys.map(app.categoryColor).toList();
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = (constraints.maxHeight < constraints.maxWidth ? constraints.maxHeight : constraints.maxWidth) * 0.6;
        return Stack(
          children: [
            Center(
              child: SizedBox(
                width: size,
                height: size,
                child: CustomPaint(
                  painter: _PieChartPainter(data, total, colors),
                ),
              ),
            ),
            Positioned.fill(
              child: Center(
                child: Container(
                  margin: EdgeInsets.all(size * 0.13),
                  child: Text(
                    'Total\n${brl.format(total)}',
                    textAlign: TextAlign.center,
                    style: AppTypography.money(Theme.of(context).textTheme.titleSmall),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildBarChart(List<Transaction> transactions) {
    // Agrupa por mês
    final Map<String, double> incomes = {};
    final Map<String, double> expenses = {};
    for (var t in transactions) {
      final key = '${t.date.year}-${t.date.month.toString().padLeft(2, '0')}';
      if (t.type == 'income') {
        incomes[key] = (incomes[key] ?? 0) + t.amount;
      } else if (t.type == 'expense') {
        expenses[key] = (expenses[key] ?? 0) + t.amount;
      }
    }
    final allKeys = {...incomes.keys, ...expenses.keys}.toList()
      ..sort((a, b) => a.compareTo(b));
    return LayoutBuilder(
      builder: (context, constraints) {
        final barWidth = 18.0;
        final maxBarHeight = constraints.maxHeight - 40;
        final maxIncome = incomes.values.isEmpty ? 0 : incomes.values.reduce((a, b) => a > b ? a : b);
        final maxExpense = expenses.values.isEmpty ? 0 : expenses.values.reduce((a, b) => a > b ? a : b);
        final maxValue = [maxIncome, maxExpense, 1.0].reduce((a, b) => a > b ? a : b);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: allKeys.map((key) {
            final income = incomes[key] ?? 0;
            final expense = expenses[key] ?? 0;
            return Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(_monthLabel(key),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: barWidth,
                        height: (income / maxValue) * maxBarHeight,
                        color: AppColors.of(context).income,
                      ),
                      const SizedBox(width: 4),
                      Container(
                        width: barWidth,
                        height: (expense / maxValue) * maxBarHeight,
                        color: AppColors.of(context).expense,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  String _monthLabel(String key) {
    final parts = key.split('-');
    final year = parts[0];
    final month = int.parse(parts[1]);
    const months = [
      '', 'Jan', 'Fev', 'Mar', 'Abr', 'Mai', 'Jun',
      'Jul', 'Ago', 'Set', 'Out', 'Nov', 'Dez'
    ];
    return '${months[month]}/$year';
  }
}

class _PieChartPainter extends CustomPainter {
  final Map<String, double> data;
  final double total;
  final List<Color> colors;

  _PieChartPainter(this.data, this.total, this.colors);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.22;
    final radius = size.width / 2;
    double start = -3.14 / 2;
    int colorIndex = 0;
    data.forEach((cat, value) {
      final sweep = (value / total) * 3.14 * 2;
      paint.color = colors[colorIndex % colors.length];
      canvas.drawArc(
        Rect.fromCircle(center: Offset(radius, radius), radius: radius / 1.18),
        start,
        sweep,
        false,
        paint,
      );
      start += sweep;
      colorIndex++;
    });
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
} 