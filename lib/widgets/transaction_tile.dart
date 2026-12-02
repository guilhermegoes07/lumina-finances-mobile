import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/transaction.dart';
import '../screens/transaction_screen.dart';
import '../utils/money.dart';

/// Título exibido: título, senão descrição, senão categoria (transações
/// antigas foram salvas sem título).
String displayTitle(Transaction t) {
  if (t.title.trim().isNotEmpty) return t.title.trim();
  if (t.description.trim().isNotEmpty) return t.description.trim();
  return t.category;
}

/// Item de transação usado no dashboard e na lista completa.
class TransactionTile extends StatelessWidget {
  const TransactionTile({super.key, required this.transaction});

  final Transaction transaction;

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    final scheme = Theme.of(context).colorScheme;
    final isExpense = t.type == 'expense';
    final color = isExpense ? Colors.red : Colors.green;
    final date = DateFormat.yMMMd('pt_BR').format(t.date);
    final sinal = isExpense ? '-' : '+';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        onTap: () => showTransactionDetails(context, t),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            isExpense ? Icons.arrow_upward : Icons.arrow_downward,
            color: color,
            semanticLabel: isExpense ? 'Saída' : 'Entrada',
          ),
        ),
        title: Text(
          displayTitle(t),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          '${t.category} • $date',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        ),
        trailing: Text(
          '$sinal${brl.format(t.amount)}',
          style: TextStyle(fontWeight: FontWeight.bold, color: color),
        ),
      ),
    );
  }
}

/// Folha de detalhes com Editar e Excluir (com confirmação e desfazer).
Future<void> showTransactionDetails(BuildContext context, Transaction t) {
  final isExpense = t.type == 'expense';
  final color = isExpense ? Colors.red : Colors.green;
  final date = DateFormat.yMMMMd('pt_BR').format(t.date);

  return showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(isExpense ? Icons.arrow_upward : Icons.arrow_downward,
                      color: color, size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      displayTitle(t),
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text('${t.category} • $date',
                  style: TextStyle(
                      fontSize: 14,
                      color: Theme.of(sheetContext)
                          .colorScheme
                          .onSurfaceVariant)),
              const SizedBox(height: 8),
              Text(
                'Valor: ${isExpense ? '-' : '+'}${brl.format(t.amount)}',
                style: TextStyle(
                    fontSize: 16, color: color, fontWeight: FontWeight.bold),
              ),
              if (t.isRecurring) ...[
                const SizedBox(height: 8),
                const Text('Transação recorrente'),
              ],
              if (t.description.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text('Descrição:',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                Text(t.description),
              ],
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Excluir'),
                      style: OutlinedButton.styleFrom(
                          foregroundColor:
                              Theme.of(sheetContext).colorScheme.error),
                      onPressed: () async {
                        Navigator.pop(sheetContext);
                        await confirmAndDeleteTransaction(context, t);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Editar'),
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => TransactionScreen(transaction: t),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Pede confirmação, exclui e oferece "Desfazer".
Future<void> confirmAndDeleteTransaction(
    BuildContext context, Transaction t) async {
  final model = Provider.of<TransactionModel>(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Excluir esta transação?'),
      content: Text('"${displayTitle(t)}" será removida do seu histórico.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Excluir'),
        ),
      ],
    ),
  );
  if (ok != true || t.id == null) return;
  await model.deleteTransaction(t.id!);
  messenger.showSnackBar(
    SnackBar(
      content: const Text('Transação excluída'),
      action: SnackBarAction(
        label: 'Desfazer',
        onPressed: () => model.addTransaction(t),
      ),
    ),
  );
}
