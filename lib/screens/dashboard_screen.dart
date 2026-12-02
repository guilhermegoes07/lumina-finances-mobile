import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/transaction.dart';
import '../models/user_profile.dart';
import '../models/financial_goal.dart';
import 'transaction_screen.dart';
import 'settings_screen.dart';
import 'financial_goals_screen.dart';
import '../services/auth_service.dart';
import 'login_screen.dart';
import 'package:fl_chart/fl_chart.dart';
import 'ai_assistant_screen.dart';
import '../widgets/responsive.dart';
import '../services/session_service.dart';
import '../models/investment.dart';
import '../utils/finance_math.dart';
import '../widgets/transaction_tile.dart';
import 'transactions_screen.dart';
import 'home_shell.dart';
import '../widgets/user_avatar.dart';
import '../theme/app_theme.dart';
import '../utils/money.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {

  @override
  void initState() {
    super.initState();
    // Checa a sessão só ao abrir. Antes rodava a cada mudança de Provider e,
    // no logout, competia com a navegação para a tela de boas-vindas.
    _checkIfLoggedIn();
    _loadData();
  }

  Future<void> _checkIfLoggedIn() async {
    final loggedIn = await AuthService.isLoggedIn();
    if (!loggedIn && mounted) {
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen(isLogin: true)),
        (route) => false,
      );
    }
  }

  Future<void> _loadData() async {
    // Recarrega tudo do usuário logado: sem isso, metas e carteira ficavam
    // vazias (ou do usuário anterior) logo após o login.
    await SessionService.reloadAll(
      transactions: Provider.of<TransactionModel>(context, listen: false),
      goals: Provider.of<FinancialGoalModel>(context, listen: false),
      investments: Provider.of<InvestmentModel>(context, listen: false),
    );
  }

  List<Map<String, dynamic>> _getMonthlySummary(
      List<Transaction> transactions) {
    // Agrupa transações por mês/ano
    final Map<String, double> monthTotals = {};
    for (var t in transactions) {
      final key = '${t.date.year}-${t.date.month.toString().padLeft(2, '0')}';
      monthTotals[key] =
          (monthTotals[key] ?? 0) + (t.type == 'income' ? t.amount : -t.amount);
    }
    // Ordena do mais recente para o mais antigo
    final sortedKeys = monthTotals.keys.toList()
      ..sort((a, b) => b.compareTo(a));
    return sortedKeys.map((key) {
      final parts = key.split('-');
      final year = int.parse(parts[0]);
      final month = int.parse(parts[1]);
      final date = DateTime(year, month);
      return {
        'label': '${_monthName(month)} ${year}',
        'value': monthTotals[key]!,
        'date': date,
      };
    }).toList();
  }

  String _monthName(int month) {
    const months = [
      '',
      'Janeiro',
      'Fevereiro',
      'Março',
      'Abril',
      'Maio',
      'Junho',
      'Julho',
      'Agosto',
      'Setembro',
      'Outubro',
      'Novembro',
      'Dezembro'
    ];
    return months[month];
  }

  @override
  Widget build(BuildContext context) {
    final transactionModel = Provider.of<TransactionModel>(context);
    final userProfile = Provider.of<UserProfile>(context);
    final goalModel = Provider.of<FinancialGoalModel>(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final app = AppColors.of(context);

    // Visão mensal dinâmica
    final monthlySummary = _getMonthlySummary(transactionModel.transactions);
    // Resultado (entradas - saídas) do mês mais recente com movimento.
    final resultadoMes = monthlySummary.isNotEmpty
        ? monthlySummary.first['value'] as double
        : 0.0;
    // Variação em relação ao mês anterior; null quando não há base.
    final double? variacao = monthlySummary.length > 1
        ? percentChange(monthlySummary[1]['value'] as double, resultadoMes)
        : null;

    final balanceSection = <Widget>[
      // Saldo Atual
      Card(
        child: Padding(
          padding: AppSpacing.card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Saldo Atual',
                style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                brl.format(transactionModel.balance),
                style: AppTypography.money(tt.displaySmall),
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  _buildSummaryItem(
                    'Entradas',
                    brl.format(transactionModel.incomes
                        .fold(0.0, (sum, item) => sum + item.amount)),
                    app.incomeContainer,
                    app.onIncomeContainer,
                    Icons.south_west,
                    'income',
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  _buildSummaryItem(
                    'Saídas',
                    brl.format(transactionModel.expenses
                        .fold(0.0, (sum, item) => sum + item.amount)),
                    app.expenseContainer,
                    app.onExpenseContainer,
                    Icons.north_east,
                    'expense',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ];
    final goalsSection = <Widget>[
      // Metas Financeiras
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Padding(
            padding:
                const EdgeInsets.only(left: 0.8), // Aproximadamente 0.05rem
            child: Text('Metas', style: tt.titleMedium),
          ),
          TextButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (context) => const FinancialGoalsScreen()),
              );
            },
            child: const Text('Ver todas'),
          ),
        ],
      ),

      // Lista de metas
      if (goalModel.goals.isEmpty)
        _buildEmptyGoalsCard()
      else
        ...goalModel.goals.take(2).map((goal) => _buildGoalCard(goal)).toList(),
    ];
    final monthlySection = <Widget>[
      // Visão Mensal
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Padding(
            padding:
                const EdgeInsets.only(left: 0.8), // Aproximadamente 0.05rem
            child: Text('Visão Mensal', style: tt.titleMedium),
          ),
        ],
      ),

      const SizedBox(height: AppSpacing.lg),

      Card(
        child: Padding(
          padding: AppSpacing.card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Resultado do mês',
                        style:
                            tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        brl.format(resultadoMes),
                        style: AppTypography.money(tt.titleLarge),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Variação',
                        style:
                            tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        formatPercentChange(variacao),
                        style: AppTypography.money(tt.titleLarge).copyWith(
                          color: variacao == null
                              ? cs.onSurfaceVariant
                              : app.signed(variacao),
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: AppSpacing.xl),

              Padding(
                padding:
                    const EdgeInsets.only(left: 0.8), // Aproximadamente 0.05rem
                child: Text('Evolução do saldo', style: tt.titleSmall),
              ),

              const SizedBox(height: AppSpacing.lg),

              monthlySummary.length >= 2
                  ? Semantics(
                      label: _chartSemanticsLabel(monthlySummary),
                      child: ExcludeSemantics(
                        child: SizedBox(
                          height: 200,
                          width: double.infinity,
                          child: Padding(
                            padding: const EdgeInsets.only(
                                right: AppSpacing.lg, top: AppSpacing.lg),
                            child: _buildMonthlyChart(monthlySummary),
                          ),
                        ),
                      ),
                    )
                  : SizedBox(
                      height: 64,
                      width: double.infinity,
                      child: Center(
                        child: Text(
                          'Dados insuficientes para gerar o gráfico',
                          style: tt.bodyMedium
                              ?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ),
                    ),

              const SizedBox(height: AppSpacing.lg),

              // Lista de meses reais
              ...monthlySummary.take(6).toList().asMap().entries.map((e) {
                final m = e.value;
                final i = e.key;
                final anterior = i + 1 < monthlySummary.length
                    ? monthlySummary[i + 1]['value'] as double
                    : null;
                return _buildMonthItem(
                    m['label'],
                    m['value'],
                    transactionModel
                        .getTransactionsByMonth(m['date'].year, m['date'].month)
                        .length,
                    anterior == null
                        ? null
                        : percentChange(anterior, m['value'] as double));
              }),
            ],
          ),
        ),
      ),
    ];
    final transactionsSection = <Widget>[
      // Últimas Transações
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Padding(
            padding:
                const EdgeInsets.only(left: 0.8), // Aproximadamente 0.05rem
            child: Text('Últimas Transações', style: tt.titleMedium),
          ),
          TextButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (context) => const TransactionListScreen()),
              );
            },
            child: const Text('Ver todas'),
          ),
        ],
      ),

      const SizedBox(height: AppSpacing.sm),

      if (transactionModel.transactions.isEmpty)
        _buildEmptyTransactionsCard()
      else
        ...transactionModel.transactions
            .take(5)
            .map((t) => TransactionTile(transaction: t))
            .toList(),
    ];

    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= Breakpoints.medium;

    final Widget content;
    if (isWide) {
      content = ListView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1400),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ...balanceSection,
                        const SizedBox(height: AppSpacing.xl),
                        ...goalsSection,
                        const SizedBox(height: AppSpacing.xl),
                        ...transactionsSection,
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xl),
                  Expanded(
                    flex: 6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [...monthlySection],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    } else {
      content = ResponsiveCenter(
        maxWidth: 720,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            ...balanceSection,
            const SizedBox(height: AppSpacing.xl),
            ...goalsSection,
            const SizedBox(height: AppSpacing.xl),
            ...monthlySection,
            const SizedBox(height: AppSpacing.xl),
            ...transactionsSection,
            const SizedBox(height: AppSpacing.lg),
          ],
        ),
      );
    }

    final body = RefreshIndicator(onRefresh: _loadData, child: content);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            const Flexible(
              child: Text(
                'Lumina Finances',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm, vertical: AppSpacing.xxs),
              decoration: BoxDecoration(
                color: cs.secondaryContainer,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Text(
                userProfile.profileType,
                style: tt.labelMedium?.copyWith(color: cs.onSecondaryContainer),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(
              Icons.psychology_alt_outlined,
              color: cs.primary,
            ),
            tooltip: 'Assistente de IA',
            onPressed: () {
              // Mostrar o assistente de IA
              Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (context) => const AIAssistantScreen()),
              );
            },
          ),
          IconButton(
            tooltip: 'Perfil e configurações',
            icon: UserAvatar(
                name: userProfile.name, avatarUrl: userProfile.avatarUrl),
            onPressed: () {
              final shell = HomeShell.maybeOf(context);
              if (shell != null) {
                shell.select(HomeTab.configuracoes);
              } else {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const SettingsScreen()),
                );
              }
            },
          ),
        ],
      ),
      body: body,
    );
  }

  String _chartSemanticsLabel(List<Map<String, dynamic>> summary) {
    final ordered = List<Map<String, dynamic>>.from(summary)
      ..sort((a, b) => (a['date'] as DateTime).compareTo(b['date'] as DateTime));
    final first = ordered.first;
    final last = ordered.last;
    return 'Gráfico de linha: evolução do saldo mensal de ${first['label']} '
        '(${brl.format(first['value'])}) a ${last['label']} '
        '(${brl.format(last['value'])})';
  }

  Widget _buildSummaryItem(String title, String value, Color container,
      Color onContainer, IconData directionIcon, String transactionType) {
    final tt = Theme.of(context).textTheme;
    final message = 'Adicionar ${title == 'Entradas' ? 'entrada' : 'saída'}';

    return Expanded(
      child: Tooltip(
        message: message,
        child: Semantics(
          button: true,
          label: '$title: $value. $message',
          excludeSemantics: true,
          child: Material(
            color: container,
            borderRadius: AppRadius.smAll,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) =>
                        TransactionScreen(initialType: transactionType),
                  ),
                ).then((result) {
                  // Recarregar dados quando retornar da tela de transação
                  if (result == true) {
                    _loadData();
                  }
                });
              },
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(directionIcon, size: 16, color: onContainer),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            title,
                            style:
                                tt.bodyMedium?.copyWith(color: onContainer),
                          ),
                        ),
                        Icon(
                          Icons.add_circle_outline,
                          size: 16,
                          color: onContainer,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      value,
                      style: AppTypography.money(tt.titleMedium)
                          .copyWith(color: onContainer),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGoalCard(FinancialGoal goal) {
    final progress = goal.progressPercentage * 100;
    final daysLeft = goal.daysLeft;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final app = AppColors.of(context);
    final mutedTextColor = cs.onSurfaceVariant;

    return Card(
      margin: const EdgeInsets.only(top: AppSpacing.md),
      child: Padding(
        padding: AppSpacing.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.savings, color: cs.primary),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(goal.name, style: tt.titleMedium),
                ),
                Text(
                  '${brl.format(goal.currentAmount)} / ${brl.format(goal.targetAmount)}',
                  style: AppTypography.money(tt.bodyMedium)
                      .copyWith(color: mutedTextColor),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Semantics(
              label: 'Progresso da meta ${goal.name}',
              value: '${progress.toStringAsFixed(0)}%',
              child: LinearProgressIndicator(
                value: progress / 100,
                color: app.progressColor(progress / 100, higherIsBetter: true),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${progress.toStringAsFixed(0)}%',
                  style: tt.titleSmall,
                ),
                Text(
                  goal.daysLeftText,
                  style: tt.bodyMedium?.copyWith(
                    color: (daysLeft == null || daysLeft > 0)
                        ? mutedTextColor
                        : app.expense,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyGoalsCard() {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Card(
      margin: const EdgeInsets.only(top: AppSpacing.md),
      child: Padding(
        padding: AppSpacing.card,
        child: Column(
          children: [
            Icon(
              Icons.savings_outlined,
              size: 48,
              color: cs.outline,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Nenhuma meta ainda', style: tt.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Defina suas metas e acompanhe seu progresso',
              textAlign: TextAlign.center,
              style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.lg),
            ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => const FinancialGoalsScreen()),
                );
              },
              child: const Text('Criar uma meta'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMonthItem(
      String month, double value, int transactions, double? change) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final app = AppColors.of(context);
    final textColor = cs.onSurfaceVariant;

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: app.cardSurface,
        border: Border(
          left: BorderSide(
            color: cs.primary,
            width: 3,
          ),
        ),
      ),
      child: Row(
        children: [
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(month, style: tt.titleSmall),
                Text(
                  pluralTransacoes(transactions),
                  style: tt.bodySmall?.copyWith(color: textColor),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                brl.format(value),
                style: AppTypography.money(tt.titleSmall),
              ),
              Text(
                formatPercentChange(change),
                style: tt.bodySmall?.copyWith(
                  color: change == null ? textColor : app.signed(change),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyTransactionsCard() {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Card(
      margin: const EdgeInsets.only(top: AppSpacing.md),
      child: Padding(
        padding: AppSpacing.card,
        child: Column(
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 48,
              color: cs.outline,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Nenhum lançamento ainda', style: tt.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Registre seu último gasto e veja seu saldo de verdade.',
              textAlign: TextAlign.center,
              style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.lg),
            ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => const TransactionScreen()),
                );
              },
              child: const Text('Registrar gasto'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMonthlyChart(List<Map<String, dynamic>> data) {
    // Garantir que temos dados suficientes
    if (data.length < 2) {
      return const Center(child: Text('Dados insuficientes'));
    }

    // Organizar os dados do mais antigo para o mais recente
    final sortedData = List<Map<String, dynamic>>.from(data)
      ..sort(
          (a, b) => (a['date'] as DateTime).compareTo(b['date'] as DateTime));

    // Escala do eixo Y (inclui o zero, com margem e faixa nunca nula).
    final bounds =
        chartBounds(sortedData.map((item) => item['value'] as double));
    final minY = bounds.minY;
    final maxY = bounds.maxY;

    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final app = AppColors.of(context);

    final axisStyle = tt.labelSmall?.copyWith(color: cs.onSurfaceVariant);
    final lineColor = cs.primary;
    final areaColor = cs.primary.withValues(alpha: 0.15);

    return LineChart(
      LineChartData(
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: bounds.interval,
          getDrawingHorizontalLine: (value) {
            return FlLine(
              color: app.chartGrid,
              strokeWidth: 1,
            );
          },
        ),
        titlesData: FlTitlesData(
          show: true,
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              getTitlesWidget: (double value, TitleMeta meta) {
                if (value == 0) return const SizedBox();
                return Text(
                  brl.format(value).split(',')[0],
                  style: axisStyle,
                );
              },
            ),
          ),
          rightTitles: AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 30,
              interval: 1,
              getTitlesWidget: (double value, TitleMeta meta) {
                if (value.toInt() >= sortedData.length || value.toInt() < 0) {
                  return const SizedBox();
                }

                // Abreviação do mês
                final month =
                    sortedData[value.toInt()]['label'].toString().split(' ')[0];
                return Text(
                  month.substring(0, 3), // Primeiros 3 caracteres
                  style: axisStyle,
                );
              },
            ),
          ),
          topTitles: AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(
            spots: List.generate(sortedData.length, (index) {
              return FlSpot(
                  index.toDouble(), sortedData[index]['value'] as double);
            }),
            isCurved: true,
            color: lineColor,
            barWidth: 3,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, barData, index) {
                return FlDotCirclePainter(
                  radius: 4,
                  color: lineColor,
                  strokeWidth: 2,
                  strokeColor: app.cardSurface,
                );
              },
            ),
            belowBarData: BarAreaData(
              show: true,
              color: areaColor,
            ),
          ),
        ],
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (touchedSpot) => cs.inverseSurface,
            tooltipBorderRadius: BorderRadius.circular(AppRadius.sm),
            getTooltipItems: (List<LineBarSpot> touchedBarSpots) {
              return touchedBarSpots.map((barSpot) {
                final value = barSpot.y;
                return LineTooltipItem(
                  brl.format(value),
                  AppTypography.money(tt.labelLarge)
                      .copyWith(color: cs.onInverseSurface),
                );
              }).toList();
            },
          ),
        ),
        minX: 0,
        maxX: sortedData.length - 1.0,
        minY: minY,
        maxY: maxY,
      ),
    );
  }
}
