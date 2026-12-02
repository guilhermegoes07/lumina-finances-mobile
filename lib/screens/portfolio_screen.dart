import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../models/investment.dart';
import '../widgets/responsive.dart';
import '../models/transaction.dart';
import '../theme/app_theme.dart';

class PortfolioScreen extends StatefulWidget {
  const PortfolioScreen({super.key});

  @override
  State<PortfolioScreen> createState() => _PortfolioScreenState();
}

class _PortfolioScreenState extends State<PortfolioScreen> {
  final _moneyFormat = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

  @override
  Widget build(BuildContext context) {
    final investmentModel = Provider.of<InvestmentModel>(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final app = AppColors.of(context);

    final userInvestments = investmentModel.userInvestments;
    final totalInvested = investmentModel.getTotalInvested();
    final totalCurrentValue = investmentModel.getTotalCurrentValue();
    final totalProfit = investmentModel.getTotalProfit();
    final profitPercentage = investmentModel.getTotalProfitPercentage();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Meu Portfólio'),
        elevation: 0,
      ),
      body: ResponsiveCenter(maxWidth: 1100, child: userInvestments.isEmpty
          ? _buildEmptyState()
          : SingleChildScrollView(
              child: Column(
                children: [
                  // Resumo do Portfólio
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: app.cardSurface,
                      border: Border(
                        bottom: BorderSide(color: cs.outlineVariant),
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'Valor Total do Portfólio',
                          style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _moneyFormat.format(totalCurrentValue),
                          style: tt.displaySmall,
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _buildSummaryItem(
                              'Investido',
                              _moneyFormat.format(totalInvested),
                              Icons.arrow_upward,
                            ),
                            _buildSummaryItem(
                              'Lucro',
                              _moneyFormat.format(totalProfit),
                              Icons.trending_up,
                              valueColor: totalProfit >= 0 ? app.income : app.expense,
                            ),
                            _buildSummaryItem(
                              'Retorno',
                              '${profitPercentage.toStringAsFixed(2)}%',
                              Icons.percent,
                              valueColor: profitPercentage >= 0 ? app.income : app.expense,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Distribuição por Categoria
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Distribuição por Categoria',
                          style: tt.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        _buildCategoryDistribution(investmentModel),
                      ],
                    ),
                  ),

                  // Lista de Investimentos
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Seus Investimentos',
                          style: tt.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: userInvestments.length,
                          itemBuilder: (context, index) {
                            final investment = userInvestments[index];
                            return _buildInvestmentCard(investment);
                          },
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ],
              ),
            )),
    );
  }

  Widget _buildEmptyState() {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.account_balance_wallet_outlined,
              size: 100,
              color: cs.outline,
            ),
            const SizedBox(height: 16),
            Text(
              'Seu portfólio está vazio',
              style: tt.titleLarge?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            Text(
              'Comece a investir para construir seu patrimônio',
              textAlign: TextAlign.center,
              style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.add),
              label: const Text('Adicionar Investimento'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryItem(String label, String value, IconData icon, {Color? valueColor}) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Column(
      children: [
        Icon(icon, color: cs.onSurfaceVariant, size: 20),
        const SizedBox(height: 4),
        Text(
          label,
          style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: AppTypography.money(tt.titleMedium?.copyWith(
            color: valueColor ?? cs.onSurface,
            fontWeight: FontWeight.bold,
          )),
        ),
      ],
    );
  }

  Widget _buildCategoryDistribution(InvestmentModel model) {
    final categoryTotals = model.getInvestmentsByCategoryTotals();
    final total = model.getTotalInvested();

    if (categoryTotals.isEmpty) return const SizedBox.shrink();

    final tt = Theme.of(context).textTheme;
    final categories = {
      'conservador': {'name': 'Conservador'},
      'moderado': {'name': 'Moderado'},
      'arrojado': {'name': 'Arrojado'},
    };

    return Column(
      children: categoryTotals.entries.map((entry) {
        final percentage = total > 0 ? (entry.value / total) * 100 : 0.0;
        final categoryInfo = categories[entry.key] ?? {'name': entry.key};
        final categoryColor = _categoryColor(entry.key);
        
        return Padding(
          padding: const EdgeInsets.only(bottom: 12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: categoryColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        categoryInfo['name'] as String,
                        style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                  Text(
                    '${percentage.toStringAsFixed(1)}%',
                    style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: percentage / 100,
                  valueColor: AlwaysStoppedAnimation(categoryColor),
                  minHeight: 8,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  /// Cor de risco da categoria: baixo = entrada, médio = alerta, alto = saída.
  Color _categoryColor(String category) {
    final app = AppColors.of(context);
    switch (category) {
      case 'conservador':
        return app.income;
      case 'moderado':
        return app.warning;
      case 'arrojado':
        return app.expense;
      default:
        return Theme.of(context).colorScheme.primary;
    }
  }

  Widget _buildInvestmentCard(investment) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final app = AppColors.of(context);
    final currentValue = investment.calculateCurrentValue();
    final profit = investment.calculateProfit();
    final profitPercentage = investment.calculateProfitPercentage();
    final isPositive = profit >= 0;

    final Color categoryColor = _categoryColor(investment.category);
    final Color returnColor = isPositive ? app.income : app.expense;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => _showInvestmentDetails(investment),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: categoryColor.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      _getIconData(investment.icon),
                      color: categoryColor,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          investment.investmentName,
                          style: tt.titleMedium,
                        ),
                        Text(
                          investment.institution,
                          style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remover investimento',
                    icon: const Icon(Icons.delete_outline, size: 20),
                    color: cs.error,
                    onPressed: () => _confirmRemoveInvestment(investment),
                  ),
                ],
              ),
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Investido',
                        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                      Text(
                        _moneyFormat.format(investment.amount),
                        style: AppTypography.money(tt.titleSmall),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Valor Atual',
                        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                      Text(
                        _moneyFormat.format(currentValue),
                        style: AppTypography.money(tt.titleSmall),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Retorno',
                        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                      Row(
                        children: [
                          Icon(
                            isPositive ? Icons.arrow_upward : Icons.arrow_downward,
                            color: returnColor,
                            size: 14,
                          ),
                          Text(
                            '${profitPercentage.toStringAsFixed(2)}%',
                            style: AppTypography.money(
                                tt.titleSmall?.copyWith(color: returnColor)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _getIconData(String iconName) {
    switch (iconName) {
      case 'trending_up':
        return Icons.trending_up;
      case 'account_balance':
        return Icons.account_balance;
      case 'pie_chart':
        return Icons.pie_chart;
      case 'show_chart':
        return Icons.show_chart;
      case 'savings':
        return Icons.savings;
      case 'monetization_on':
        return Icons.monetization_on;
      case 'account_balance_wallet':
        return Icons.account_balance_wallet;
      case 'currency_exchange':
        return Icons.currency_exchange;
      case 'home':
        return Icons.home;
      default:
        return Icons.trending_up;
    }
  }

  void _showInvestmentDetails(investment) {
    final dateFormat = DateFormat('dd/MM/yyyy');
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(investment.investmentName),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildDetailRow('Instituição', investment.institution),
              _buildDetailRow('Categoria', _getCategoryName(investment.category)),
              _buildDetailRow('Tipo', _getTypeName(investment.type)),
              _buildDetailRow('Risco', _getRiskName(investment.risk)),
              _buildDetailRow('Data do Investimento', dateFormat.format(investment.dateInvested)),
              _buildDetailRow('Valor Investido', _moneyFormat.format(investment.amount)),
              _buildDetailRow('Taxa de Retorno', '${investment.yieldRate.toStringAsFixed(2)}% a.a.'),
              const Divider(height: 20),
              _buildDetailRow('Valor Atual', investment.formattedCurrentValue),
              _buildDetailRow('Lucro', investment.formattedProfit,
                  valueColor: investment.calculateProfit() >= 0
                      ? AppColors.of(context).income
                      : AppColors.of(context).expense),
              _buildDetailRow(
                'Retorno',
                '${investment.calculateProfitPercentage().toStringAsFixed(2)}%',
                valueColor: investment.calculateProfitPercentage() >= 0
                    ? AppColors.of(context).income
                    : AppColors.of(context).expense,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          Text(
            value,
            style: AppTypography.money(
                Theme.of(context).textTheme.titleSmall?.copyWith(color: valueColor)),
          ),
        ],
      ),
    );
  }

  String _getCategoryName(String category) {
    switch (category) {
      case 'conservador':
        return 'Conservador';
      case 'moderado':
        return 'Moderado';
      case 'arrojado':
        return 'Arrojado';
      default:
        return category;
    }
  }

  String _getTypeName(String type) {
    switch (type) {
      case 'renda_fixa':
        return 'Renda Fixa';
      case 'renda_variavel':
        return 'Renda Variável';
      case 'fundos':
        return 'Fundos';
      case 'acoes':
        return 'Ações';
      default:
        return type;
    }
  }

  String _getRiskName(String risk) {
    switch (risk) {
      case 'baixo':
        return 'Baixo';
      case 'medio':
        return 'Médio';
      case 'alto':
        return 'Alto';
      default:
        return risk;
    }
  }

  void _confirmRemoveInvestment(investment) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remover Investimento'),
        content: Text(
          'Deseja remover o investimento "${investment.investmentName}" do seu portfólio?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () async {
              final investmentModel = Provider.of<InvestmentModel>(context, listen: false);
              final transactionModel = Provider.of<TransactionModel>(context, listen: false);
              final messenger = ScaffoldMessenger.of(context);
              final snack = appSnackBar(
                context,
                'Investimento removido. ${investment.formattedAmount} voltaram para o saldo.',
                kind: AppFeedback.success,
              );
              Navigator.pop(context);
              await investmentModel.removeUserInvestment(investment.id!);
              // Estorna o valor aplicado: investir lançou uma despesa, então
              // remover sem resgate deixava o saldo negativo para sempre.
              await transactionModel.addTransaction(Transaction(
                title: 'Resgate: ${investment.investmentName}',
                amount: investment.amount,
                date: DateTime.now(),
                category: 'Investimento',
                type: 'income',
                description: 'Valor aplicado devolvido ao remover o investimento',
              ));
              messenger.showSnackBar(snack);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
  }
}
