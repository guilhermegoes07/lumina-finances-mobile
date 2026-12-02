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
import '../models/bank_account_model.dart';
import '../utils/finance_math.dart';
import '../widgets/transaction_tile.dart';
import 'transactions_screen.dart';
import 'category_spending_screen.dart';
import 'home_shell.dart';
import '../widgets/user_avatar.dart';
import '../theme/app_theme.dart';
import '../utils/money.dart';
import '../finance/ledger.dart';
import 'package:intl/intl.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  /// Mês mostrado na Visão Mensal (padrão: o mês de hoje).
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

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
    final transactions = Provider.of<TransactionModel>(context, listen: false);
    await SessionService.reloadAll(
      transactions: transactions,
      goals: Provider.of<FinancialGoalModel>(context, listen: false),
      investments: Provider.of<InvestmentModel>(context, listen: false),
      accounts: Provider.of<BankAccountModel?>(context, listen: false),
    );
    // Recorrentes que venceram desde a última abertura.
    final novos = await transactions.runRecurrence();
    if (novos > 0 && mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          content: Text(novos == 1
              ? '1 lançamento recorrente adicionado'
              : '$novos lançamentos recorrentes adicionados')));
    }
  }

  static String monthLabel(DateTime m) {
    final t = DateFormat.yMMMM('pt_BR').format(m);
    return t[0].toUpperCase() + t.substring(1);
  }

  void _shiftMonth(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  @override
  Widget build(BuildContext context) {
    final transactionModel = Provider.of<TransactionModel>(context);
    final userProfile = Provider.of<UserProfile>(context);
    final goalModel = Provider.of<FinancialGoalModel>(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final app = AppColors.of(context);

    final now = DateTime.now();
    final ledger = transactionModel.ledger(today: now);
    final mesAtual = DateTime(now.year, now.month);
    final ativos = ledger.monthsWithActivity;
    final primeiroMes =
        ativos.isNotEmpty && ativos.first.isBefore(mesAtual) ? ativos.first : mesAtual;
    final ultimoMes = DateTime(mesAtual.year, mesAtual.month + 12);
    final podeVoltar = _month.isAfter(primeiroMes);
    final podeAvancar = _month.isBefore(ultimoMes);

    final resumo = ledger.month(_month.year, _month.month);
    final anterior = DateTime(_month.year, _month.month - 1);
    final resumoAnterior = ledger.month(anterior.year, anterior.month);
    final temAnterior = !anterior.isBefore(primeiroMes);
    final double? variacao =
        temAnterior ? percentChange(resumoAnterior.result, resumo.result) : null;

    // Gráfico: 6 meses terminando no mês escolhido.
    // Começa no primeiro mês com movimento (sem meses vazios antes dele),
    // com pelo menos 2 pontos.
    var inicioSerie = DateTime(_month.year, _month.month - 5);
    if (inicioSerie.isBefore(primeiroMes)) inicioSerie = primeiroMes;
    if (!inicioSerie.isBefore(_month)) {
      inicioSerie = DateTime(_month.year, _month.month - 1);
    }
    final serie = ledger.monthEndSeries(inicioSerie, _month);
    final resumoHoje = ledger.month(now.year, now.month);
    final previsto = ledger.projectedEndOfMonth;
    final proximos = ledger.upcoming(days: 366);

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
                brl.format(ledger.currentBalance),
                style: AppTypography.money(tt.displaySmall),
              ),
              if ((previsto - ledger.currentBalance).abs() >= 0.005) ...[
                const SizedBox(height: AppSpacing.xs),
                Tooltip(
                  message:
                      'Saldo de hoje mais os agendados e recorrentes até o fim do mês',
                  child: Text(
                    'Previsto no fim do mês: ${brl.format(previsto)}',
                    style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  _buildSummaryItem(
                    'Entradas',
                    brl.format(resumoHoje.realizedIncome),
                    app.incomeContainer,
                    app.onIncomeContainer,
                    Icons.south_west,
                    'income',
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  _buildSummaryItem(
                    'Saídas',
                    brl.format(resumoHoje.realizedExpense),
                    app.expenseContainer,
                    app.onExpenseContainer,
                    Icons.north_east,
                    'expense',
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Entradas e saídas de ${monthLabel(mesAtual).toLowerCase()} até hoje',
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
      if (proximos.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.xl),
        Text('Próximos', style: tt.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        ...proximos.take(4).map((t) => TransactionTile(transaction: t)),
        if (proximos.length > 4)
          Text(
            '+ ${proximos.length - 4} nos próximos 12 meses',
            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
      ],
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
        children: [
          Expanded(child: Text('Visão Mensal', style: tt.titleMedium)),
          IconButton(
            tooltip: 'Mês anterior',
            onPressed: podeVoltar ? () => _shiftMonth(-1) : null,
            icon: const Icon(Icons.chevron_left),
          ),
          GestureDetector(
            onTap: _month == mesAtual
                ? null
                : () => setState(() => _month = mesAtual),
            child: Semantics(
              label: 'Mês mostrado',
              child: Text(monthLabel(_month), style: tt.titleSmall),
            ),
          ),
          IconButton(
            tooltip: 'Próximo mês',
            onPressed: podeAvancar ? () => _shiftMonth(1) : null,
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),

      const SizedBox(height: AppSpacing.sm),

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
                        brl.format(resumo.result),
                        style: AppTypography.money(tt.titleLarge),
                      ),
                      if (resumo.hasScheduled)
                        Text(
                          'Inclui ${brl.format(resumo.scheduledIncome - resumo.scheduledExpense)} agendado',
                          style: tt.bodySmall
                              ?.copyWith(color: cs.onSurfaceVariant),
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

              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => CategorySpendingScreen(month: _month)),
                  ),
                  icon: const Icon(Icons.donut_large),
                  label: const Text('Gastos por categoria'),
                ),
              ),

              const SizedBox(height: AppSpacing.md),

              Padding(
                padding:
                    const EdgeInsets.only(left: 0.8), // Aproximadamente 0.05rem
                child: Text('Evolução do saldo', style: tt.titleSmall),
              ),

              const SizedBox(height: AppSpacing.lg),

              ledger.transactions.isNotEmpty || ledger.opening != null
                  ? Semantics(
                      label: _chartSemanticsLabel(serie),
                      child: ExcludeSemantics(
                        child: SizedBox(
                          height: 200,
                          width: double.infinity,
                          child: Padding(
                            padding: const EdgeInsets.only(
                                right: AppSpacing.lg, top: AppSpacing.lg),
                            child: _buildMonthlyChart(serie),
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

              // Resultado dos meses do gráfico, do escolhido para trás
              ...serie.reversed.map((p) {
                final r = ledger.month(p.month.year, p.month.month);
                final ant = DateTime(p.month.year, p.month.month - 1);
                final rAnt = ledger.month(ant.year, ant.month);
                return _buildMonthItem(
                  monthLabel(p.month) + (p.projected ? ' (previsto)' : ''),
                  r.result,
                  transactionModel
                      .getTransactionsByMonth(p.month.year, p.month.month)
                      .length,
                  ant.isBefore(primeiroMes)
                      ? null
                      : percentChange(rAnt.result, r.result),
                );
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
            .where((t) => !ledger.isScheduled(t))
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

  String _chartSemanticsLabel(List<BalancePoint> serie) {
    final first = serie.first;
    final last = serie.last;
    return 'Gráfico de linha: saldo no fim do mês de ${monthLabel(first.month)} '
        '(${brl.format(first.balance)}) a ${monthLabel(last.month)} '
        '(${brl.format(last.balance)})'
        '${last.projected ? ', a parte tracejada é previsão' : ''}';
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

  Widget _buildMonthlyChart(List<BalancePoint> serie) {
    final bounds = chartBounds(serie.map((p) => p.balance));
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final app = AppColors.of(context);

    final axisStyle = tt.labelSmall?.copyWith(color: cs.onSurfaceVariant);
    final lineColor = cs.primary;
    final areaColor = cs.primary.withValues(alpha: 0.15);

    // Linha cheia até o último mês fechado; tracejada daí em diante.
    final firstProjected = serie.indexWhere((p) => p.projected);
    final realEnd = firstProjected == -1 ? serie.length - 1 : firstProjected - 1;
    List<FlSpot> spots(int from, int to) => [
          for (var i = from; i <= to; i++) FlSpot(i.toDouble(), serie[i].balance)
        ];
    FlDotData dots() => FlDotData(
          show: true,
          getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
            radius: 4,
            color: lineColor,
            strokeWidth: 2,
            strokeColor: app.cardSurface,
          ),
        );

    final bars = <LineChartBarData>[
      if (realEnd >= 0)
        LineChartBarData(
          spots: spots(0, realEnd),
          isCurved: true,
          preventCurveOverShooting: true,
          color: lineColor,
          barWidth: 3,
          isStrokeCapRound: true,
          dotData: dots(),
          belowBarData: BarAreaData(show: true, color: areaColor),
        ),
      if (firstProjected != -1)
        LineChartBarData(
          spots: spots(realEnd >= 0 ? realEnd : firstProjected, serie.length - 1),
          isCurved: true,
          preventCurveOverShooting: true,
          color: lineColor,
          barWidth: 2,
          dashArray: const [6, 4],
          dotData: dots(),
        ),
    ];

    return LineChart(
      LineChartData(
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: bounds.interval,
          getDrawingHorizontalLine: (value) =>
              FlLine(color: app.chartGrid, strokeWidth: 1),
        ),
        titlesData: FlTitlesData(
          show: true,
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 64,
              getTitlesWidget: (double value, TitleMeta meta) {
                // Bordas da escala ficam sem rótulo (sobrepunham o vizinho).
                if (value == 0 || value == meta.min || value == meta.max) {
                  return const SizedBox();
                }
                return Text(brl.format(value).split(',')[0], style: axisStyle);
              },
            ),
          ),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 30,
              interval: 1,
              getTitlesWidget: (double value, TitleMeta meta) {
                final i = value.toInt();
                if (i < 0 || i >= serie.length || value != i) {
                  return const SizedBox();
                }
                final m = DateFormat.MMM('pt_BR')
                    .format(serie[i].month)
                    .replaceAll('.', '');
                return Text(m, style: axisStyle);
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: bars,
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (touchedSpot) => cs.inverseSurface,
            tooltipBorderRadius: BorderRadius.circular(AppRadius.sm),
            getTooltipItems: (List<LineBarSpot> touched) => touched
                .map((barSpot) => LineTooltipItem(
                      brl.format(barSpot.y),
                      AppTypography.money(tt.labelLarge)
                          .copyWith(color: cs.onInverseSurface),
                    ))
                .toList(),
          ),
        ),
        minX: 0,
        maxX: (serie.length - 1).toDouble(),
        minY: bounds.minY,
        maxY: bounds.maxY,
      ),
    );
  }
}
