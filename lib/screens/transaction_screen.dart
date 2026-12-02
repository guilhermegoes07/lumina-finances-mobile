import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../models/transaction.dart';
import '../models/bank_account_model.dart';
import '../finance/ledger.dart';
import '../services/database_service.dart';
import '../widgets/responsive.dart';
import '../utils/money.dart';
import '../theme/app_theme.dart';

class TransactionScreen extends StatefulWidget {
  final Transaction? transaction;

  /// Tipo pré-selecionado ao criar ('income' ou 'expense'). Ignorado na edição.
  final String? initialType;

  /// Categoria pré-selecionada ao criar, se existir na lista.
  final String? initialCategory;

  /// Modo primeiro uso: textos do onboarding e opção "Fazer isso depois".
  final bool onboarding;

  const TransactionScreen({
    super.key,
    this.transaction,
    this.initialType,
    this.initialCategory,
    this.onboarding = false,
  });

  @override
  State<TransactionScreen> createState() => _TransactionScreenState();
}

class _TransactionScreenState extends State<TransactionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  DateTime _selectedDate = dateOnly(DateTime.now());
  String? _accountId;
  String _selectedCategory = '';
  String _transactionType = 'expense'; // 'income' ou 'expense'
  bool _isRecurring = false;
  String _recurrenceFrequency = 'monthly';
  bool _isLoading = false;
  
  List<String> _expenseCategories = [];
  List<String> _incomeCategories = [];

  @override
  void initState() {
    super.initState();
    _loadCategories();
    
    if (widget.transaction == null && widget.initialType != null) {
      _transactionType = widget.initialType!;
    }
    if (widget.transaction != null) {
      _titleController.text = widget.transaction!.title;
      _amountController.text =
          NumberFormat('#,##0.00', 'pt_BR').format(widget.transaction!.amount);
      _descriptionController.text = widget.transaction!.description;
      _selectedDate = dateOnly(widget.transaction!.date);
      _accountId = widget.transaction!.accountId;
      _selectedCategory = widget.transaction!.category;
      _transactionType = widget.transaction!.type;
      _isRecurring = widget.transaction!.isRecurring;
      _recurrenceFrequency = widget.transaction!.recurrenceFrequency;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final expenseCategoriesMap = await DatabaseService.getCategories('expense');
      final incomeCategoriesMap = await DatabaseService.getCategories('income');

      setState(() {
        _expenseCategories = expenseCategoriesMap.map((c) => c['name'] as String).toList();
        _incomeCategories = incomeCategoriesMap.map((c) => c['name'] as String).toList();
        
        final daLista = _transactionType == 'expense'
            ? _expenseCategories
            : _incomeCategories;
        if (_selectedCategory.isEmpty &&
            widget.initialCategory != null &&
            daLista.contains(widget.initialCategory)) {
          _selectedCategory = widget.initialCategory!;
        }
        if (_selectedCategory.isEmpty) {
          _selectedCategory = _transactionType == 'expense' 
              ? (_expenseCategories.isNotEmpty ? _expenseCategories.first : '')
              : (_incomeCategories.isNotEmpty ? _incomeCategories.first : '');
        }
      });
    } catch (e) {
      // Tratar erro
    }
  }

  void _submitForm() async {
    if (!_formKey.currentState!.validate() || _selectedCategory.isEmpty) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final transactionModel = Provider.of<TransactionModel>(context, listen: false);
      
      final amount = parseMoney(_amountController.text)!;
      
      // Na edição, parte do original para manter origem, lote de
      // importação e identificador do banco.
      final base = widget.transaction;
      final transaction = base == null
          ? Transaction(
              title: _titleController.text.trim(),
              amount: amount,
              date: _selectedDate,
              category: _selectedCategory,
              type: _transactionType,
              isRecurring: _isRecurring,
              recurrenceFrequency: _recurrenceFrequency,
              description: _descriptionController.text,
              accountId: _accountId,
            )
          : base.copyWith(
              title: _titleController.text.trim(),
              amount: amount,
              date: _selectedDate,
              category: _selectedCategory,
              type: _transactionType,
              isRecurring: _isRecurring,
              recurrenceFrequency: _recurrenceFrequency,
              description: _descriptionController.text,
              accountId: _accountId,
            );
      
      if (widget.transaction?.id != null) {
        await transactionModel.updateTransaction(transaction);
      } else {
        await transactionModel.addTransaction(transaction);
      }
      
      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Não foi possível salvar a transação.')),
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

  @override
  Widget build(BuildContext context) {
    final categories = _transactionType == 'expense' ? _expenseCategories : _incomeCategories;
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final dateLabel = DateFormat('dd MMM, yyyy', 'pt_BR').format(_selectedDate);
    final accounts =
        Provider.of<BankAccountModel?>(context)?.accounts ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.onboarding
            ? 'Qual foi seu último gasto?'
            : (widget.transaction?.id != null
                ? 'Editar Transação'
                : 'Adicionar Transação')),
        actions: [
          if (widget.onboarding)
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Fazer isso depois'),
            ),
        ],
      ),
      body: ResponsiveCenter(maxWidth: 720, child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.onboarding) ...[
                const Text('Pode ser o café de hoje. Leva 10 segundos.'),
                const SizedBox(height: AppSpacing.lg),
              ],
              // Tipo da transação.
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'income',
                      label: Text('Entrada'),
                      icon: Icon(Icons.south_west),
                    ),
                    ButtonSegment(
                      value: 'expense',
                      label: Text('Saída'),
                      icon: Icon(Icons.north_east),
                    ),
                  ],
                  selected: {_transactionType},
                  showSelectedIcon: false,
                  onSelectionChanged: (sel) => _selectType(sel.first),
                ),
              ),

              const SizedBox(height: AppSpacing.xl),

              // Título
              TextFormField(
                controller: _titleController,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: 'Título',
                  hintText: 'Ex.: Mercado, Uber, Aluguel',
                  counterText: '',
                ),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Dê um nome para a transação'
                    : null,
              ),

              const SizedBox(height: AppSpacing.lg),

              // Valor
              TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: AppTypography.money(tt.bodyLarge),
                decoration: const InputDecoration(
                  labelText: 'Valor',
                  hintText: '0,00',
                  prefixText: 'R\$ ',
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Por favor, informe um valor';
                  }
                  final numValue = parseMoney(value);
                  if (numValue == null) {
                    return 'Valor inválido. Use o formato 1.234,56';
                  }
                  if (numValue <= 0) {
                    return 'O valor deve ser maior que zero';
                  }
                  if (numValue > 999999999) {
                    return 'Valor muito alto';
                  }
                  return null;
                },
              ),

              const SizedBox(height: AppSpacing.lg),

              // Categoria
              DropdownButtonFormField<String>(
                value: categories.contains(_selectedCategory) ? _selectedCategory : (categories.isNotEmpty ? categories.first : null),
                decoration: const InputDecoration(labelText: 'Categoria'),
                items: categories.map((category) {
                  return DropdownMenuItem(
                    value: category,
                    child: Text(category),
                  );
                }).toList(),
                onChanged: (value) {
                  setState(() {
                    _selectedCategory = value!;
                  });
                },
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Por favor, selecione uma categoria';
                  }
                  return null;
                },
              ),

              const SizedBox(height: AppSpacing.lg),

              // Data
              Semantics(
                button: true,
                label: 'Data da transação: $dateLabel. Toque para alterar',
                excludeSemantics: true,
                child: InkWell(
                  borderRadius: AppRadius.mdAll,
                  onTap: () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate: _selectedDate,
                      firstDate: firstAllowedDate,
                      lastDate: lastAllowedDate(),
                    );
                    if (date != null) {
                      setState(() {
                        _selectedDate = dateOnly(date);
                      });
                    }
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Data',
                      suffixIcon: Icon(Icons.calendar_today),
                    ),
                    child: Text(dateLabel, style: tt.bodyLarge),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  for (final (rotulo, dias) in const [('Hoje', 0), ('Ontem', 1)])
                    ChoiceChip(
                      label: Text(rotulo),
                      selected: _selectedDate ==
                          dateOnly(DateTime.now())
                              .subtract(Duration(days: dias)),
                      onSelected: (_) => setState(() => _selectedDate =
                          dateOnly(DateTime.now())
                              .subtract(Duration(days: dias))),
                    ),
                ],
              ),
              if (_selectedDate.isAfter(dateOnly(DateTime.now()))) ...[
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Icon(Icons.schedule, size: 18, color: cs.primary),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Agendado: não mexe no saldo de hoje. Entra sozinho em '
                        '${DateFormat('dd/MM/yyyy').format(_selectedDate)}.',
                        style: tt.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ],

              if (accounts.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                DropdownButtonFormField<String?>(
                  value: accounts.any((a) => a.id == _accountId)
                      ? _accountId
                      : null,
                  decoration:
                      const InputDecoration(labelText: 'Conta (opcional)'),
                  items: [
                    const DropdownMenuItem<String?>(
                        value: null, child: Text('Nenhuma')),
                    for (final a in accounts)
                      DropdownMenuItem<String?>(
                          value: a.id,
                          child: Text('${a.name} · ${a.bankName}')),
                  ],
                  onChanged: (v) => setState(() => _accountId = v),
                ),
              ],

              const SizedBox(height: AppSpacing.lg),

              // Descrição
              TextFormField(
                controller: _descriptionController,
                decoration: const InputDecoration(
                  labelText: 'Descrição (opcional)',
                  hintText: 'Algum detalhe para lembrar depois',
                ),
                maxLines: 3,
              ),

              const SizedBox(height: AppSpacing.lg),

              // Transação recorrente
              Row(
                children: [
                  Expanded(
                    child: CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text('Transação recorrente'),
                      value: _isRecurring,
                      onChanged: (value) {
                        setState(() {
                          _isRecurring = value!;
                        });
                      },
                    ),
                  ),
                  IconButton(
                    tooltip: 'O que é recorrência',
                    icon: const Icon(Icons.info_outline, size: 20),
                    onPressed: () {
                      // Mostrar informações sobre transações recorrentes
                    },
                  ),
                ],
              ),

              if (_isRecurring) ...[
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  value: _recurrenceFrequency,
                  decoration: const InputDecoration(labelText: 'Frequência'),
                  items: const [
                    DropdownMenuItem(value: 'daily', child: Text('Diária')),
                    DropdownMenuItem(value: 'weekly', child: Text('Semanal')),
                    DropdownMenuItem(value: 'monthly', child: Text('Mensal')),
                    DropdownMenuItem(value: 'yearly', child: Text('Anual')),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _recurrenceFrequency = value!;
                    });
                  },
                ),
              ],

              const SizedBox(height: AppSpacing.xl),

              // Botão de salvar
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _submitForm,
                  child: _isLoading
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: cs.onSurface.withValues(alpha: 0.38),
                          ),
                        )
                      : Text(
                          widget.onboarding
                              ? 'Registrar'
                              : (widget.transaction?.id != null
                                  ? 'Salvar alterações'
                                  : 'Adicionar Transação'),
                        ),
                ),
              ),
            ],
          ),
        ),
      )),
    );
  }

  void _selectType(String type) {
    setState(() {
      _transactionType = type;
      // Atualizar categoria para a primeira do novo tipo
      if (type == 'expense' && _expenseCategories.isNotEmpty) {
        _selectedCategory = _expenseCategories.first;
      } else if (type == 'income' && _incomeCategories.isNotEmpty) {
        _selectedCategory = _incomeCategories.first;
      }
    });
  }
}

/// Primeira data aceita em lançamentos (histórico antigo).
final firstAllowedDate = DateTime(1970);

/// Última data aceita: 5 anos à frente (lançamentos agendados).
DateTime lastAllowedDate() {
  final h = dateOnly(DateTime.now());
  return DateTime(h.year + 5, h.month, h.day);
}
