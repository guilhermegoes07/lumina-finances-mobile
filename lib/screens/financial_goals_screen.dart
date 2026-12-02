import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/financial_goal.dart';
import 'package:provider/provider.dart';
import '../models/transaction.dart';
import '../widgets/responsive.dart';
import '../utils/money.dart';
import '../widgets/keyboard_aware_sheet.dart';
import '../theme/app_theme.dart';

class FinancialGoalsScreen extends StatefulWidget {
  const FinancialGoalsScreen({Key? key}) : super(key: key);

  @override
  State<FinancialGoalsScreen> createState() => _FinancialGoalsScreenState();
}

class _FinancialGoalsScreenState extends State<FinancialGoalsScreen> {
  bool _isLoading = true;
  
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _targetAmountController = TextEditingController();
  final _descriptionController = TextEditingController();
  DateTime? _selectedDeadline;
  
  @override
  void initState() {
    super.initState();
    _loadData();
  }
  
  @override
  void dispose() {
    _nameController.dispose();
    _targetAmountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }
  
  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
    });
    try {
      // Carregar dados via Provider
      final goalModel = Provider.of<FinancialGoalModel>(context, listen: false);
      await goalModel.loadGoals();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          appSnackBar(context, 'Não foi possível carregar suas metas.',
              kind: AppFeedback.error),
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
  
  void _showGoalForm({FinancialGoal? goal}) {
    final isEditing = goal != null;
    
    // Resetar o formulário
    _nameController.text = isEditing ? goal.name : '';
    _targetAmountController.text = isEditing ? goal.targetAmount.toString() : '';
    _descriptionController.text = isEditing ? goal.description : '';
    _selectedDeadline = isEditing ? goal.deadline : null;
    
    
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => KeyboardAwareSheet(
        child: StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.only(
            bottom: 16,
            left: 16,
            right: 16,
            top: 16,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isEditing ? 'Editar meta' : 'Nova meta',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Nome da meta',
                    prefixIcon: Icon(Icons.star_outline),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Por favor, informe um nome';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                
                TextFormField(
                  controller: _targetAmountController,
                  decoration: const InputDecoration(
                    labelText: 'Valor a atingir (R\$)',
                    prefixIcon: Icon(Icons.attach_money),
                  ),
                  keyboardType: TextInputType.number,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Por favor, informe um valor';
                    }
                    
                    final amount = parseMoney(value);
                    if (amount == null) {
                      return 'Valor inválido';
                    }
                    
                    if (amount <= 0) {
                      return 'O valor deve ser maior que zero';
                    }
                    
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                
                // Data limite (opcional)
                InkWell(
                  onTap: () async {
                    final pickedDate = await showDatePicker(
                      context: context,
                      initialDate: _selectedDeadline ?? DateTime.now().add(const Duration(days: 30)),
                      // Meta com prazo já vencido: o calendário precisa
                      // aceitar a data atual dela como inicial.
                      firstDate: (_selectedDeadline != null &&
                              _selectedDeadline!.isBefore(DateTime.now()))
                          ? _selectedDeadline!
                          : DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365 * 10)),
                    );
                    
                    if (pickedDate != null) {
                      setModalState(() {
                        _selectedDeadline = pickedDate;
                      });
                    }
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Data limite (opcional)',
                      prefixIcon: Icon(Icons.calendar_today),
                    ),
                    child: Text(
                      _selectedDeadline != null
                          ? DateFormat('dd/MM/yyyy').format(_selectedDeadline!)
                          : 'Selecione uma data',
                      style: TextStyle(
                        color: _selectedDeadline != null
                            ? Theme.of(context).colorScheme.onSurface
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                
                TextFormField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'Descrição (opcional)',
                    prefixIcon: Icon(Icons.description),
                  ),
                  maxLines: 2,
                ),
                const SizedBox(height: 20),
                
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          if (_formKey.currentState!.validate()) {
                            final name = _nameController.text;
                            final targetAmount = parseMoney(_targetAmountController.text)!;
                            final description = _descriptionController.text;
                            
                            final goalModel = Provider.of<FinancialGoalModel>(context, listen: false);
                            if (isEditing) {
                              final updatedGoal = goal.copyWith(
                                name: name,
                                targetAmount: targetAmount,
                                deadline: _selectedDeadline,
                                description: description,
                              );
                              
                              goalModel.updateGoal(updatedGoal);
                            } else {
                              final newGoal = FinancialGoal(
                                name: name,
                                targetAmount: targetAmount,
                                deadline: _selectedDeadline,
                                description: description,
                              );
                              
                              goalModel.addGoal(newGoal);
                            }
                            
                            Navigator.pop(context);
                          }
                        },
                        child: Text(isEditing ? 'Salvar' : 'Adicionar'),
                      ),
                    ),
                    if (isEditing) ...[
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          _showDeleteConfirmation(goal);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Theme.of(context).colorScheme.error,
                          foregroundColor: Theme.of(context).colorScheme.onError,
                        ),
                        icon: const Icon(Icons.delete),
                        label: const Text('Excluir'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
  
  void _showDeleteConfirmation(FinancialGoal goal) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir meta'),
        content: Text(goal.currentAmount > 0
            ? 'Tem certeza que deseja excluir a meta "${goal.name}"? ${brl.format(goal.currentAmount)} já guardados voltam para o seu saldo.'
            : 'Tem certeza que deseja excluir a meta "${goal.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              final goalModel = Provider.of<FinancialGoalModel>(context, listen: false);
              final transactionModel = Provider.of<TransactionModel>(context, listen: false);
              await goalModel.deleteGoal(goal.id);
              // As contribuições foram lançadas como despesa; ao excluir a
              // meta, o valor guardado volta para o saldo.
              if (goal.currentAmount > 0) {
                await transactionModel.addTransaction(Transaction(
                  title: 'Resgate da meta: ${goal.name}',
                  amount: goal.currentAmount,
                  date: DateTime.now(),
                  category: 'Metas Financeiras',
                  type: 'income',
                  description: 'Valor guardado devolvido ao excluir a meta',
                ));
              }
            },
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
  }
  
  void _showAddContributionDialog(FinancialGoal goal) {
    final contributionController = TextEditingController();
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Adicionar Contribuição'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Meta: ${goal.name}'),
            const SizedBox(height: 8),
            Text(
              'Progresso: ${(goal.progressPercentage * 100).toStringAsFixed(0)}%',
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Falta: ${brl.format(goal.remainingAmount)}',
              style: AppTypography.money(
                  Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      )),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: contributionController,
              decoration: const InputDecoration(
                labelText: 'Valor (R\$)',
              ),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () {
              final value = contributionController.text;
              final amount = parseMoney(value);
              
              if (amount != null && amount > 0) {
                Navigator.pop(context);
                
                final goalModel = Provider.of<FinancialGoalModel>(context, listen: false);
                final transactionModel = Provider.of<TransactionModel>(context, listen: false);
                final messenger = ScaffoldMessenger.of(context);
                () async {
                  // Limita ao que falta para a meta; a despesa registra só o
                  // valor efetivamente aplicado.
                  final aplicado = await goalModel.addContribution(goal.id, amount);
                  if (aplicado <= 0) {
                    messenger.showSnackBar(const SnackBar(
                      content: Text('Esta meta já foi atingida.'),
                    ));
                    return;
                  }
                  await transactionModel.addTransaction(Transaction(
                    title: 'Contribuição: ${goal.name}',
                    amount: aplicado,
                    date: DateTime.now(),
                    category: 'Metas Financeiras',
                    type: 'expense',
                    description: 'Contribuição para meta: ${goal.name}',
                  ));
                  messenger.showSnackBar(SnackBar(
                    content: Text(aplicado < amount
                        ? 'Contribuição de ${brl.format(aplicado)} adicionada (o restante passaria do alvo).'
                        : 'Contribuição de ${brl.format(aplicado)} adicionada! Saldo atualizado.'),
                  ));
                }();
              }
            },
            child: const Text('Adicionar'),
          ),
        ],
      ),
    );
  }
  
  @override
  Widget build(BuildContext context) {
    final goalModel = Provider.of<FinancialGoalModel>(context);
    final goals = goalModel.goals;
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Metas'),
      ),
      body: ResponsiveCenter(maxWidth: 720, child: _isLoading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : goals.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.flag_outlined,
                        size: 80,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Nenhuma meta ainda',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Crie metas para organizar suas economias',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color:
                                  Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton.icon(
                        onPressed: () => _showGoalForm(),
                        icon: const Icon(Icons.add),
                        label: const Text('Criar meta'),
                      ),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // Status
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.flag,
                                      color: Theme.of(context).colorScheme.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Status',
                                      style: Theme.of(context).textTheme.titleMedium,
                                    ),
                                  ],
                                ),
                                ElevatedButton.icon(
                                  onPressed: () => _showGoalForm(),
                                  icon: const Icon(Icons.add, size: 16),
                                  label: const Text('Novo'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                _buildStatusItem(
                                  'Total: ${goals.length}',
                                  Icons.flag_outlined,
                                  Theme.of(context).colorScheme.primary,
                                ),
                                _buildStatusItem(
                                  'Ativos: ${goals.where((g) => !g.isCompleted).length}',
                                  Icons.play_arrow,
                                  AppColors.of(context).warning,
                                ),
                                _buildStatusItem(
                                  'Concluídos: ${goals.where((g) => g.isCompleted).length}',
                                  Icons.check_circle_outline,
                                  AppColors.of(context).income,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    
                    const SizedBox(height: 16),
                    
                    // Metas ativas
                    Row(
                      children: [
                        Icon(
                          Icons.flag,
                          color: Theme.of(context).colorScheme.primary,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Metas Ativas',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                    
                    const SizedBox(height: 8),
                    
                    // Lista de metas ativas
                    ...goals
                        .where((goal) => !goal.isCompleted)
                        .map((goal) => _buildGoalCard(goal))
                        .toList(),
                    
                    const SizedBox(height: 24),
                    
                    // Metas concluídas
                    if (goals.any((goal) => goal.isCompleted)) ...[
                      Row(
                        children: [
                          Icon(
                            Icons.check_circle,
                            color: AppColors.of(context).income,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Metas Concluídas',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                      
                      const SizedBox(height: 8),
                      
                      // Lista de metas concluídas
                      ...goals
                          .where((goal) => goal.isCompleted)
                          .map((goal) => _buildGoalCard(goal))
                          .toList(),
                    ],
                  ],
                )),
      floatingActionButton: !_isLoading
          && goals.isNotEmpty
          ? FloatingActionButton(
              tooltip: 'Nova meta',
              onPressed: () => _showGoalForm(),
              child: const Icon(Icons.add),
            )
          : null,
    );
  }
  
  Widget _buildGoalCard(FinancialGoal goal) {
    final progressPercentage = goal.progressPercentage;
    final progressText = '${(progressPercentage * 100).toStringAsFixed(0)}%';
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final app = AppColors.of(context);
    final progressColor =
        app.progressColor(progressPercentage, higherIsBetter: true);
    final deadlineSoon = goal.deadline != null && (goal.daysLeft ?? 9999) < 30;
    
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        onTap: () => _showGoalForm(goal: goal),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    _getIconData(goal.iconName),
                    size: 32,
                    color: cs.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          goal.name,
                          style: tt.titleMedium,
                        ),
                        if (goal.description.isNotEmpty)
                          Text(
                            goal.description,
                            style: tt.bodyMedium?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        progressText,
                        style: tt.titleLarge?.copyWith(color: progressColor),
                      ),
                      if (goal.deadline != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (deadlineSoon) ...[
                              Icon(Icons.schedule, size: 14, color: app.warning),
                              const SizedBox(width: 4),
                            ],
                            Text(
                              goal.daysLeftText,
                              style: tt.bodySmall?.copyWith(
                                color: deadlineSoon
                                    ? app.warning
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Semantics(
                label: 'Progresso da meta ${goal.name}: $progressText',
                excludeSemantics: true,
                child: LinearProgressIndicator(
                  value: progressPercentage,
                  valueColor: AlwaysStoppedAnimation<Color>(progressColor),
                  minHeight: 8,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Atual: ${brl.format(goal.currentAmount)}',
                        style: AppTypography.money(
                            tt.bodyMedium?.copyWith(fontWeight: FontWeight.bold)),
                      ),
                      Text(
                        'Meta: ${brl.format(goal.targetAmount)}',
                        style: AppTypography.money(
                            tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    onPressed: () => _showAddContributionDialog(goal),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Contribuir'),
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
      case 'savings': return Icons.savings;
      case 'home': return Icons.home;
      case 'directions_car': return Icons.directions_car;
      case 'school': return Icons.school;
      case 'beach_access': return Icons.beach_access;
      case 'trip': return Icons.flight_takeoff;
      case 'health': return Icons.health_and_safety;
      default: return Icons.savings;
    }
  }
  
  Widget _buildStatusItem(String text, IconData icon, Color color) {
    return Column(
      children: [
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            color: color,
            size: 24,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          text,
          style: Theme.of(context)
              .textTheme
              .titleSmall,
        ),
      ],
    );
  }
} 