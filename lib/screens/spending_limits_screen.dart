import 'package:flutter/material.dart';
import '../security/user_data_repository.dart';
import 'dart:convert';
import '../widgets/responsive.dart';
import '../utils/money.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/transaction.dart';
import '../widgets/keyboard_aware_sheet.dart';
import '../theme/app_theme.dart';

class SpendingLimit {
  final String category;
  final double amount;
  final double spent;

  SpendingLimit({
    required this.category,
    required this.amount,
    this.spent = 0.0,
  });

  double get progress => amount <= 0 ? 0 : spent / amount;

  /// Cópia com o gasto do mês calculado a partir das transações.
  SpendingLimit withSpent(double value) =>
      SpendingLimit(category: category, amount: amount, spent: value);

  Map<String, dynamic> toJson() {
    return {
      'category': category,
      'amount': amount,
      'spent': spent,
    };
  }

  factory SpendingLimit.fromJson(Map<String, dynamic> json) {
    return SpendingLimit(
      category: json['category'] as String,
      amount: (json['amount'] as num).toDouble(),
      spent: (json['spent'] as num? ?? 0).toDouble(),
    );
  }
}

class SpendingLimitsScreen extends StatefulWidget {
  const SpendingLimitsScreen({Key? key}) : super(key: key);

  @override
  State<SpendingLimitsScreen> createState() => _SpendingLimitsScreenState();
}

class _SpendingLimitsScreenState extends State<SpendingLimitsScreen> {
  List<SpendingLimit> _limits = [];
  final _formKey = GlobalKey<FormState>();
  final _categoryController = TextEditingController();
  final _amountController = TextEditingController();
  bool _isLoading = true;

  /// Limites gravados ilegíveis: salvar apagaria os que existem.
  bool _readFailed = false;

  Future<String?> _getUserKey() =>
      UserDataRepository.instance.userKey('spendingLimits');

  @override
  void initState() {
    super.initState();
    _loadLimits();
  }

  @override
  void dispose() {
    _categoryController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _loadLimits() async {
    setState(() {
      _isLoading = true;
    });
    try {
      final key = await _getUserKey();
      if (key == null) {
        setState(() {
          _limits = [];
          _isLoading = false;
        });
        return;
      }
      final limitsJson =
          await UserDataRepository.instance.readList(key) ?? [];
      _limits = limitsJson.map((json) => SpendingLimit.fromJson(jsonDecode(json))).toList();
      _readFailed = false;
    } catch (e) {
      _readFailed = true;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          appSnackBar(context, 'Não foi possível carregar os limites.',
              kind: AppFeedback.error),
        );
      }
      _limits = [];
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _saveLimits() async {
    try {
      if (_readFailed) throw StateError('limites ilegíveis');
      final key = await _getUserKey();
      if (key == null) return;
      final limitsJson = _limits
          .map((limit) => jsonEncode(limit.toJson()))
          .toList();
      await UserDataRepository.instance.writeList(key, limitsJson);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          appSnackBar(context, 'Não foi possível salvar os limites.',
              kind: AppFeedback.error),
        );
      }
    }
  }

  void _addLimit() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => KeyboardAwareSheet(
        child: Padding(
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
                'Adicionar Novo Limite',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _categoryController,
                decoration: const InputDecoration(
                  labelText: 'Categoria',
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Por favor, informe uma categoria';
                  }
                  
                  // Verificar se a categoria já existe
                  final categoryExists = _limits.any(
                    (limit) => limit.category.toLowerCase() == value.toLowerCase(),
                  );
                  
                  if (categoryExists) {
                    return 'Esta categoria já existe';
                  }
                  
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amountController,
                decoration: const InputDecoration(
                  labelText: 'Valor Limite (R\$)',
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
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  if (_formKey.currentState!.validate()) {
                    final category = _categoryController.text;
                    final amount = parseMoney(_amountController.text)!;
                    
                    final newLimit = SpendingLimit(
                      category: category,
                      amount: amount,
                    );
                    
                    setState(() {
                      _limits.add(newLimit);
                    });
                    
                    _saveLimits();
                    
                    // Limpar campos
                    _categoryController.clear();
                    _amountController.clear();
                    
                    Navigator.pop(context);
                  }
                },
                child: const Text('Adicionar'),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
      ),
    );
  }

  void _editLimit(int index) {
    final limit = _limits[index];
    _categoryController.text = limit.category;
    _amountController.text = NumberFormat('#,##0.00', 'pt_BR').format(limit.amount);
    
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => KeyboardAwareSheet(
        child: Padding(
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
                'Editar Limite',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _categoryController,
                decoration: const InputDecoration(
                  labelText: 'Categoria',
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Por favor, informe uma categoria';
                  }
                  
                  // Verificar se a categoria já existe (exceto a categoria atual)
                  final categoryExists = _limits.any(
                    (l) => l.category.toLowerCase() == value.toLowerCase() && 
                           l.category != limit.category,
                  );
                  
                  if (categoryExists) {
                    return 'Esta categoria já existe';
                  }
                  
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amountController,
                decoration: const InputDecoration(
                  labelText: 'Valor Limite (R\$)',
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
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        if (_formKey.currentState!.validate()) {
                          final category = _categoryController.text;
                          final amount = parseMoney(_amountController.text)!;
                          
                          setState(() {
                            _limits[index] = SpendingLimit(
                              category: category,
                              amount: amount,
                              spent: limit.spent,
                            );
                          });
                          
                          _saveLimits();
                          
                          // Limpar campos
                          _categoryController.clear();
                          _amountController.clear();
                          
                          Navigator.pop(context);
                        }
                      },
                      child: const Text('Salvar'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('Remover Limite'),
                          content: Text(
                            'Tem certeza que deseja remover o limite para ${limit.category}?'
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Cancelar'),
                            ),
                            TextButton(
                              onPressed: () {
                                Navigator.pop(context); // Fechar o diálogo
                                Navigator.pop(context); // Fechar o modal
                                
                                setState(() {
                                  _limits.removeAt(index);
                                });
                                
                                _saveLimits();
                                
                                // Limpar campos
                                _categoryController.clear();
                                _amountController.clear();
                              },
                              style: TextButton.styleFrom(
                                foregroundColor:
                                    Theme.of(context).colorScheme.error,
                              ),
                              child: const Text('Remover'),
                            ),
                          ],
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.error,
                      foregroundColor: Theme.of(context).colorScheme.onError,
                    ),
                    child: const Text('Remover'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final app = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Limites de Gastos'),
      ),
      body: ResponsiveCenter(maxWidth: 720, child: _isLoading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : ListView(
              padding: const EdgeInsets.all(16.0),
              children: [
                // Explicação
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              color: cs.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Controle seus gastos',
                              style: tt.titleMedium,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Defina um teto de gasto por categoria. O gasto é calculado com as saídas do mês atual.',
                          style: tt.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ),
                
                const SizedBox(height: 16),
                
                if (_limits.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Column(
                      children: [
                        Icon(Icons.speed_outlined, size: 64, color: cs.outline),
                        const SizedBox(height: 16),
                        Text('Nenhum limite ainda', style: tt.titleMedium),
                        const SizedBox(height: 8),
                        Text(
                          'Crie um limite para acompanhar seus gastos por categoria',
                          textAlign: TextAlign.center,
                          style: tt.bodyMedium
                              ?.copyWith(color: cs.onSurfaceVariant),
                        ),
                        const SizedBox(height: 24),
                        ElevatedButton.icon(
                          onPressed: _addLimit,
                          icon: const Icon(Icons.add),
                          label: const Text('Criar limite'),
                        ),
                      ],
                    ),
                  ),
                
                // Lista de limites
                ..._limits.asMap().entries.map((entry) {
                  final index = entry.key;
                  // Gasto real do mês, calculado das transações (antes ficava sempre 0).
                  final limit = entry.value.withSpent(
                      Provider.of<TransactionModel>(context)
                          .expensesByCategoryInMonth(
                              entry.value.category, DateTime.now()));
                  
                  final progressColor =
                      app.progressColor(limit.progress, higherIsBetter: false);
                  final percentText =
                      '${(limit.progress * 100).toStringAsFixed(1)}%';
                  
                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: InkWell(
                      onTap: () => _editLimit(index),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    limit.category,
                                    style: tt.titleMedium,
                                  ),
                                ),
                                Text(
                                  brl.format(limit.amount),
                                  style: AppTypography.money(
                                    tt.titleMedium?.copyWith(color: cs.primary),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Semantics(
                              label:
                                  'Uso do limite de ${limit.category}: $percentText',
                              excludeSemantics: true,
                              child: LinearProgressIndicator(
                                value: limit.progress.clamp(0.0, 1.0),
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(progressColor),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Gasto no mês: ${brl.format(limit.spent)}',
                                  style: AppTypography.money(
                                    tt.bodyMedium
                                        ?.copyWith(color: cs.onSurfaceVariant),
                                  ),
                                ),
                                Text(
                                  percentText,
                                  style: tt.bodyMedium?.copyWith(
                                    color: limit.progress > 0.7
                                        ? progressColor
                                        : cs.onSurfaceVariant,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
                
                const SizedBox(height: 16),
              ],
            )),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Novo limite',
        onPressed: _addLimit,
        child: const Icon(Icons.add),
      ),
    );
  }
} 