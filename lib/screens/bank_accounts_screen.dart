import 'package:flutter/material.dart';
import '../models/bank_account.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/bank_account_model.dart';
import '../models/transaction.dart';
import '../widgets/responsive.dart';
import '../utils/money.dart';
import '../widgets/keyboard_aware_sheet.dart';
import '../theme/app_theme.dart';

class BankAccountsScreen extends StatefulWidget {
  const BankAccountsScreen({Key? key}) : super(key: key);

  @override
  State<BankAccountsScreen> createState() => _BankAccountsScreenState();
}

class _BankAccountsScreenState extends State<BankAccountsScreen> {
  List<BankAccount> _accounts = [];
  bool _isLoading = true;
  
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _bankNameController = TextEditingController();
  String _selectedAccountType = 'Conta Corrente';
  final _balanceController = TextEditingController();
  
  final List<String> _accountTypes = [
    'Conta Corrente',
    'Conta Poupança',
    'Conta Salário',
    'Investimentos',
    'Dinheiro',
    'Outros',
  ];
  
  @override
  void initState() {
    super.initState();
    _loadAccounts();
  }
  
  @override
  void dispose() {
    _nameController.dispose();
    _bankNameController.dispose();
    _balanceController.dispose();
    super.dispose();
  }
  
  late final BankAccountModel _model =
      Provider.of<BankAccountModel?>(context, listen: false) ??
          BankAccountModel();

  List<Transaction> get _txs =>
      Provider.of<TransactionModel?>(context, listen: false)?.transactions ??
      const [];

  /// Saldo de hoje da conta: informado + lançamentos ligados a ela.
  double _saldo(BankAccount a) => BankAccountModel.balanceOf(a, _txs);

  Future<void> _loadAccounts() async {
    setState(() => _isLoading = true);
    try {
      await _model.load();
      _accounts = List.of(_model.accounts);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(appSnackBar(
            context, 'Não foi possível carregar as contas.',
            kind: AppFeedback.error));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveAccounts() async {
    try {
      await _model.replaceAll(_accounts);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(appSnackBar(
            context, 'Não foi possível salvar as contas.',
            kind: AppFeedback.error));
      }
    }
  }

  double get _totalBalance =>
      _accounts.fold(0.0, (sum, account) => sum + _saldo(account));

  void _showAccountForm({BankAccount? account}) {
    final isEditing = account != null;
    
    // Resetar o formulário
    _nameController.text = isEditing ? account.name : '';
    _bankNameController.text = isEditing ? account.bankName : '';
    _selectedAccountType = isEditing ? account.accountType : 'Conta Corrente';
    _balanceController.text = isEditing
        ? NumberFormat('#,##0.00', 'pt_BR').format(_saldo(account))
        : '0,00';
    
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
                  isEditing ? 'Editar Conta' : 'Nova Conta',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Nome da conta',
                    prefixIcon: Icon(Icons.account_balance_wallet),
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
                  controller: _bankNameController,
                  decoration: const InputDecoration(
                    labelText: 'Nome do banco/instituição',
                    prefixIcon: Icon(Icons.account_balance),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Por favor, informe o nome do banco';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                
                // Tipo de conta (dropdown)
                DropdownButtonFormField<String>(
                  value: _selectedAccountType,
                  decoration: const InputDecoration(
                    labelText: 'Tipo de conta',
                    prefixIcon: Icon(Icons.category),
                  ),
                  items: _accountTypes.map((type) {
                    return DropdownMenuItem<String>(
                      value: type,
                      child: Text(type),
                    );
                  }).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setModalState(() {
                        _selectedAccountType = value;
                      });
                    }
                  },
                ),
                const SizedBox(height: 12),
                
                TextFormField(
                  controller: _balanceController,
                  decoration: const InputDecoration(
                    labelText: 'Saldo inicial (R\$)',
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
                    
                    if (amount < 0) {
                      return 'O valor não pode ser negativo';
                    }
                    
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          if (_formKey.currentState!.validate()) {
                            final name = _nameController.text;
                            final bankName = _bankNameController.text;
                            final accountType = _selectedAccountType;
                            final balance = parseMoney(_balanceController.text)!;
                            
                            if (isEditing) {
                              // O valor digitado é o saldo de hoje; a base
                              // guardada desconta os lançamentos ligados.
                              final updatedAccount = account.copyWith(
                                name: name,
                                bankName: bankName,
                                accountType: accountType,
                                balance: BankAccountModel.baseFor(
                                    account, _txs, balance),
                              );
                              
                              setState(() {
                                final index = _accounts.indexWhere((a) => a.id == account.id);
                                if (index != -1) {
                                  _accounts[index] = updatedAccount;
                                }
                              });
                            } else {
                              final newAccount = BankAccount(
                                name: name,
                                bankName: bankName,
                                accountType: accountType,
                                balance: balance,
                                iconName: _getIconNameForType(accountType),
                              );
                              
                              setState(() {
                                _accounts.add(newAccount);
                              });
                            }
                            
                            _saveAccounts();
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
                          _showDeleteConfirmation(account);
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
  
  void _showDeleteConfirmation(BankAccount account) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir Conta'),
        content: Text('Tem certeza que deseja excluir a conta "${account.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              setState(() {
                _accounts.removeWhere((a) => a.id == account.id);
              });
              _saveAccounts();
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
  
  void _showTransactionDialog(BankAccount account, bool isDeposit) {
    final amountController = TextEditingController();
    final String title = isDeposit ? 'Depositar' : 'Sacar';
    final String action = isDeposit ? 'Depositar' : 'Sacar';
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Conta: ${account.name}'),
            const SizedBox(height: 8),
            Text(
              'Saldo atual: ${brl.format(_saldo(account))}',
              style: AppTypography.money(TextStyle(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary,
              )),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: amountController,
              decoration: InputDecoration(
                labelText: isDeposit ? 'Valor a depositar (R\$)' : 'Valor a sacar (R\$)',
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
              final value = amountController.text;
              final amount = parseMoney(value);
              
              if (amount != null && amount > 0) {
                final index = _accounts.indexWhere((a) => a.id == account.id);
                if (index == -1) return;
                final currentAccount = _accounts[index];
                // Checa o saldo ANTES de fechar e alterar: antes o "return"
                // saía só do setState e o aviso de sucesso aparecia mesmo assim.
                if (!isDeposit && amount > _saldo(currentAccount)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    appSnackBar(context, 'Saldo insuficiente para esta operação',
                        kind: AppFeedback.error),
                  );
                  return;
                }
                Navigator.pop(context);
                setState(() {
                  // Ajuste direto no saldo informado da conta.
                  currentAccount.balance += isDeposit ? amount : -amount;
                });
                _saveAccounts();

                ScaffoldMessenger.of(context).showSnackBar(
                  appSnackBar(
                    context,
                    '${isDeposit ? "Depósito" : "Saque"} de ${brl.format(amount)} realizado!',
                    kind: AppFeedback.success,
                  ),
                );
              }
            },
            child: Text(action),
          ),
        ],
      ),
    );
  }
  
  void _showTransferDialog(BankAccount sourceAccount) {
    final amountController = TextEditingController();
    BankAccount? destinationAccount;
    
    // Filtrar contas para excluir a conta de origem
    final otherAccounts = _accounts.where((a) => a.id != sourceAccount.id).toList();
    
    if (otherAccounts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        appSnackBar(
          context,
          'Você precisa ter pelo menos duas contas para fazer uma transferência',
          kind: AppFeedback.warning,
        ),
      );
      return;
    }
    
    // Definir a conta de destino inicial
    destinationAccount = otherAccounts.first;
    
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Transferir'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('De: ${sourceAccount.name} (${brl.format(_saldo(sourceAccount))})'),
              const SizedBox(height: 16),
              
              // Dropdown para selecionar a conta de destino
              DropdownButtonFormField<BankAccount>(
                value: destinationAccount,
                decoration: const InputDecoration(
                  labelText: 'Para',
                ),
                items: otherAccounts.map((account) {
                  return DropdownMenuItem<BankAccount>(
                    value: account,
                    child: Text('${account.name} (${account.bankName})'),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() {
                      destinationAccount = value;
                    });
                  }
                },
              ),
              const SizedBox(height: 16),
              
              TextField(
                controller: amountController,
                decoration: const InputDecoration(
                  labelText: 'Valor a transferir (R\$)',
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
                final value = amountController.text;
                final amount = parseMoney(value);
                
                if (amount != null && amount > 0 && destinationAccount != null) {
                  // Verificar se há saldo suficiente
                  if (amount > _saldo(sourceAccount)) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      appSnackBar(context, 'Saldo insuficiente para esta transferência',
                          kind: AppFeedback.error),
                    );
                    return;
                  }
                  
                  Navigator.pop(context);
                  
                  setState(() {
                    final sourceIndex = _accounts.indexWhere((a) => a.id == sourceAccount.id);
                    final destIndex = _accounts.indexWhere((a) => a.id == destinationAccount!.id);
                    
                    if (sourceIndex != -1 && destIndex != -1) {
                      _accounts[sourceIndex].balance -= amount;
                      _accounts[destIndex].balance += amount;
                      _saveAccounts();
                    }
                  });
                  
                  ScaffoldMessenger.of(context).showSnackBar(
                    appSnackBar(
                      context,
                      'Transferência de ${brl.format(amount)} realizada!',
                      kind: AppFeedback.success,
                    ),
                  );
                }
              },
              child: const Text('Transferir'),
            ),
          ],
        ),
      ),
    );
  }
  
  String _getIconNameForType(String accountType) {
    switch (accountType) {
      case 'Conta Corrente': return 'account_balance';
      case 'Conta Poupança': return 'savings';
      case 'Conta Salário': return 'work';
      case 'Investimentos': return 'trending_up';
      case 'Dinheiro': return 'payments';
      default: return 'account_balance_wallet';
    }
  }
  
  IconData _getIconData(String iconName) {
    switch (iconName) {
      case 'account_balance': return Icons.account_balance;
      case 'savings': return Icons.savings;
      case 'work': return Icons.work;
      case 'trending_up': return Icons.trending_up;
      case 'payments': return Icons.payments;
      default: return Icons.account_balance_wallet;
    }
  }
  
  @override
  Widget build(BuildContext context) {
    // Saldo das contas depende dos lançamentos ligados.
    Provider.of<TransactionModel?>(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Contas Bancárias'),
      ),
      body: ResponsiveCenter(maxWidth: 720, child: _isLoading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : Column(
              children: [
                // Card com saldo total
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Card(
                    color: cs.primaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        children: [
                          Text(
                            'Saldo Total',
                            style: tt.titleMedium
                                ?.copyWith(color: cs.onPrimaryContainer),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            brl.format(_totalBalance),
                            style: tt.headlineMedium
                                ?.copyWith(color: cs.onPrimaryContainer),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${_accounts.length} ${_accounts.length == 1 ? 'conta' : 'contas'}',
                            style: tt.bodyMedium
                                ?.copyWith(color: cs.onPrimaryContainer),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                
                // Lista de contas
                Expanded(
                  child: _accounts.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.account_balance_wallet_outlined,
                                size: 80,
                                color: cs.outline,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Nenhuma conta cadastrada',
                                style: tt.titleMedium,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Adicione suas contas para gerenciar',
                                style: tt.bodyMedium
                                    ?.copyWith(color: cs.onSurfaceVariant),
                              ),
                              const SizedBox(height: 24),
                              ElevatedButton.icon(
                                onPressed: () => _showAccountForm(),
                                icon: const Icon(Icons.add),
                                label: const Text('Adicionar Conta'),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: _accounts.length,
                          itemBuilder: (context, index) => _buildAccountCard(_accounts[index]),
                        ),
                ),
              ],
            )),
      floatingActionButton: _accounts.isNotEmpty
          ? FloatingActionButton(
              tooltip: 'Nova conta',
              onPressed: () => _showAccountForm(),
              child: const Icon(Icons.add),
            )
          : null,
    );
  }
  
  Widget _buildAccountCard(BankAccount account) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final app = AppColors.of(context);
    
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        onTap: () => _showAccountForm(account: account),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    _getIconData(account.iconName),
                    size: 32,
                    color: cs.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account.name,
                          style: tt.titleMedium,
                        ),
                        Text(
                          '${account.bankName} - ${account.accountType}',
                          style: tt.bodyMedium
                              ?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    brl.format(_saldo(account)),
                    style: AppTypography.money(tt.titleMedium?.copyWith(
                      color: _saldo(account) >= 0 ? cs.onSurface : app.expense,
                    )),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildActionButton(
                    icon: Icons.south_west,
                    label: 'Depositar',
                    onPressed: () => _showTransactionDialog(account, true),
                  ),
                  _buildActionButton(
                    icon: Icons.north_east,
                    label: 'Sacar',
                    onPressed: () => _showTransactionDialog(account, false),
                  ),
                  _buildActionButton(
                    icon: Icons.swap_horiz,
                    label: 'Transferir',
                    onPressed: () => _showTransferDialog(account),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
  
  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
        child: Column(
          children: [
            Icon(icon, size: 20),
            const SizedBox(height: 4),
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
} 