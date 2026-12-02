import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../models/investment.dart';
import '../models/transaction.dart';
import 'portfolio_screen.dart';
import '../widgets/responsive.dart';
import '../utils/money.dart';
import '../theme/app_theme.dart';

class InvestmentsScreen extends StatefulWidget {
  const InvestmentsScreen({super.key});

  @override
  State<InvestmentsScreen> createState() => _InvestmentsScreenState();
}

class _InvestmentsScreenState extends State<InvestmentsScreen> {
  final _moneyFormat = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
  String _selectedCategory = 'conservador';
  final _amountController = TextEditingController();
  bool _isLoading = false;

  final Map<String, Map<String, dynamic>> _categories = {
    'conservador': {
      'title': 'Investimentos Conservadores',
      'subtitle': '8% - 10% ao ano',
      'description': 'Baixo risco, alta liquidez',
      'icon': Icons.shield,
    },
    'moderado': {
      'title': 'Investimentos Moderados',
      'subtitle': '10% - 12% ao ano',
      'description': 'Risco médio, boa diversificação',
      'icon': Icons.balance,
    },
    'arrojado': {
      'title': 'Investimentos Arrojados',
      'subtitle': '12% - 14% ao ano',
      'description': 'Alto risco, alto retorno',
      'icon': Icons.trending_up,
    },
  };

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _investInProduct(Investment investment) async {
    // Guarda síncrona: o diálogo não reconstrói com o setState da tela, então
    // um segundo toque rápido criaria investimento e despesa em dobro.
    if (_isLoading) return;
    final transactionModel = Provider.of<TransactionModel>(context, listen: false);
    final investmentModel = Provider.of<InvestmentModel>(context, listen: false);
    
    final amount = parseMoney(_amountController.text);
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        appSnackBar(context, 'Valor inválido. Use o formato 1.234,56',
            kind: AppFeedback.error),
      );
      return;
    }

    if (amount < investment.minAmount || amount > investment.maxAmount) {
      ScaffoldMessenger.of(context).showSnackBar(
        appSnackBar(
          context,
          'Para ${investment.name}, o valor deve ficar entre ${_moneyFormat.format(investment.minAmount)} e ${_moneyFormat.format(investment.maxAmount)}.',
          kind: AppFeedback.error,
        ),
      );
      return;
    }

    // Verificar se o usuário tem saldo suficiente
    if (transactionModel.balance < amount) {
      ScaffoldMessenger.of(context).showSnackBar(
        appSnackBar(context, 'Saldo insuficiente para este investimento',
            kind: AppFeedback.error),
      );
      return;
    }

    _isLoading = true;
    setState(() {});

    try {
      // Criar transação de investimento (despesa)
      final investmentTransaction = Transaction(
        title: 'Investimento: ${investment.name}',
        amount: amount,
        date: DateTime.now(),
        category: 'Investimento',
        type: 'expense',
        description: 'Investimento em ${investment.name} - ${investment.yieldRange} ao ano',
      );

      // Adicionar a transação
      await transactionModel.addTransaction(investmentTransaction);
      
      // Adicionar ao portfólio de investimentos do usuário
      await investmentModel.addUserInvestment(investment, amount);

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          appSnackBar(
            context,
            'Investimento de ${_moneyFormat.format(amount)} realizado com sucesso!',
            kind: AppFeedback.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          appSnackBar(
            context,
            'Não foi possível realizar o investimento. Tente de novo.',
            kind: AppFeedback.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _showInvestmentDialog(Investment investment) {
    final transactionModel = Provider.of<TransactionModel>(context, listen: false);
    _amountController.clear();
    final riskColor = _getRiskColor(investment.risk);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(
              investment.iconData,
              color: riskColor,
              size: 24,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                investment.name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              investment.description,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            _buildInfoRow('Rentabilidade', investment.yieldRange, AppColors.of(context).income),
            _buildInfoRow('Valor mínimo', _moneyFormat.format(investment.minAmount), Theme.of(context).colorScheme.primary),
            _buildInfoRow('Valor máximo', _moneyFormat.format(investment.maxAmount), Theme.of(context).colorScheme.primary),
            _buildInfoRow('Risco', _getRiskText(investment.risk), riskColor),
            _buildInfoRow('Liquidez', _getLiquidityText(investment.liquidity), AppColors.of(context).info),
            _buildInfoRow('Instituição', investment.institution, Theme.of(context).colorScheme.onSurface),
            const SizedBox(height: 16),
            Text(
              'Valor a investir:',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                hintText: '0,00',
                prefixText: 'R\$ ',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Saldo disponível: ${_moneyFormat.format(transactionModel.balance)}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: _isLoading ? null : () => _investInProduct(investment),
            child: _isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Investir'),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(fontWeight: FontWeight.bold, color: color),
            ),
          ),
        ],
      ),
    );
  }

  String _getRiskText(String risk) {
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

  Color _getRiskColor(String risk) {
    final app = AppColors.of(context);
    switch (risk) {
      case 'baixo':
        return app.income;
      case 'medio':
        return app.warning;
      case 'alto':
        return app.expense;
      default:
        return Theme.of(context).colorScheme.onSurfaceVariant;
    }
  }

  /// Cor de risco por categoria do produto (conservador/moderado/arrojado).
  Color _getCategoryColor(String category) {
    final app = AppColors.of(context);
    switch (category) {
      case 'conservador':
        return app.income;
      case 'moderado':
        return app.warning;
      default:
        return app.expense;
    }
  }

  /// Fundo e texto de tag de risco.
  (Color, Color) _getRiskTag(String risk) {
    final app = AppColors.of(context);
    switch (risk) {
      case 'baixo':
        return (app.incomeContainer, app.onIncomeContainer);
      case 'medio':
        return (app.warningContainer, app.onWarningContainer);
      case 'alto':
        return (app.expenseContainer, app.onExpenseContainer);
      default:
        return (
          Theme.of(context).colorScheme.surfaceContainerHighest,
          Theme.of(context).colorScheme.onSurfaceVariant
        );
    }
  }

  String _getLiquidityText(String liquidity) {
    switch (liquidity) {
      case 'alta':
        return 'Alta';
      case 'media':
        return 'Média';
      case 'baixa':
        return 'Baixa';
      default:
        return liquidity;
    }
  }

  Widget _buildInvestmentCard(Investment investment) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final app = AppColors.of(context);
    final accent = _getCategoryColor(investment.category);
    final (riskBg, riskFg) = _getRiskTag(investment.risk);
    
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => _showInvestmentDialog(investment),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      investment.iconData,
                      color: accent,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          investment.name,
                          style: tt.titleMedium,
                        ),
                        Text(
                          investment.institution,
                          style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: app.incomeContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      investment.yieldRange,
                      style: tt.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: app.onIncomeContainer,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                investment.description,
                style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _buildChip('Risco: ${_getRiskText(investment.risk)}', riskBg, riskFg),
                  const SizedBox(width: 8),
                  _buildChip('Liquidez: ${_getLiquidityText(investment.liquidity)}',
                      app.infoContainer, app.onInfoContainer),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Min: ${_moneyFormat.format(investment.minAmount)}',
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => _showInvestmentDialog(investment),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Investir'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChip(String label, Color background, Color foreground) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: foreground,
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final investmentModel = Provider.of<InvestmentModel>(context);
    final transactionModel = Provider.of<TransactionModel>(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    
    final investments = investmentModel.getInvestmentsByCategory(_selectedCategory);
    final categoryInfo = _categories[_selectedCategory]!;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sugestões de Investimentos'),
        actions: [
          IconButton(
            tooltip: 'Minha carteira',
            icon: const Icon(Icons.account_balance_wallet),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const PortfolioScreen()),
              );
            },
          ),
        ],
      ),
      body: ResponsiveCenter(maxWidth: 1100, child: Column(
        children: [
          // Header com saldo
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cs.primaryContainer,
              border: Border(
                bottom: BorderSide(
                  color: cs.outlineVariant,
                  width: 1,
                ),
              ),
            ),
            child: Column(
              children: [
                Text(
                  'Saldo Disponível',
                  style: tt.bodyMedium?.copyWith(color: cs.onPrimaryContainer),
                ),
                const SizedBox(height: 4),
                Text(
                  _moneyFormat.format(transactionModel.balance),
                  style: AppTypography.money(tt.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: cs.onPrimaryContainer,
                  )),
                ),
              ],
            ),
          ),

          // Seletor de categoria
          Container(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: _categories.keys.map((category) {
                final isSelected = _selectedCategory == category;
                final info = _categories[category]!;
                final color = _getCategoryColor(category);
                
                return Expanded(
                  child: Semantics(
                    button: true,
                    selected: isSelected,
                    label: '${info['title']}, ${info['subtitle']}',
                    excludeSemantics: true,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Material(
                        color: isSelected
                            ? color.withValues(alpha: 0.1)
                            : cs.surfaceContainerHighest,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: isSelected
                              ? BorderSide(color: color, width: 2)
                              : BorderSide.none,
                        ),
                        child: InkWell(
                          customBorder: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          onTap: () {
                            setState(() {
                              _selectedCategory = category;
                            });
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              children: [
                                Icon(
                                  info['icon'],
                                  color: isSelected ? color : cs.onSurfaceVariant,
                                  size: 20,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  info['subtitle'],
                                  style: tt.labelMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: isSelected ? color : cs.onSurfaceVariant,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          // Informações da categoria
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  categoryInfo['title'],
                  style: tt.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  categoryInfo['description'],
                  style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),

          // Lista de investimentos
          Expanded(
            child: investments.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.search_off,
                          size: 64,
                          color: cs.outline,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Nenhum investimento encontrado',
                          style: tt.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: investments.length,
                    itemBuilder: (context, index) {
                      return _buildInvestmentCard(investments[index]);
                    },
                  ),
          ),
        ],
      )),
    );
  }
} 