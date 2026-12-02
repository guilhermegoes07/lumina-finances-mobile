import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../finance/ledger.dart';
import '../models/transaction.dart';
import '../import/import_service.dart';
import '../services/database_service.dart';
import '../screens/transaction_screen.dart';
import '../theme/app_theme.dart';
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
    final tt = Theme.of(context).textTheme;
    final app = AppColors.of(context);
    final isExpense = t.type == 'expense';
    final color = isExpense ? app.expense : app.income;
    final bg = isExpense ? app.expenseContainer : app.incomeContainer;
    final date = DateFormat.yMMMd('pt_BR').format(t.date);
    final sinal = isExpense ? '-' : '+';
    final projecao = t.source == 'projection';
    final futuro = dateOnly(t.date).isAfter(dateOnly(DateTime.now()));

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        onTap: projecao
            ? () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text(
                    'Lançamento recorrente previsto. Ele é criado sozinho na data.')))
            : () => showTransactionDetails(context, t),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: AppRadius.smAll,
          ),
          child: Icon(
            isExpense ? Icons.north_east : Icons.south_west,
            color: color,
            semanticLabel: isExpense ? 'Saída' : 'Entrada',
          ),
        ),
        title: Text(
          displayTitle(t),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: tt.titleSmall,
        ),
        subtitle: Row(
          children: [
            if (futuro) ...[
              ScheduledBadge(projection: projecao),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                '${t.category} • $date',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tt.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
        trailing: Text(
          '$sinal${brl.format(t.amount)}',
          style: AppTypography.money(tt.titleSmall).copyWith(color: color),
        ),
      ),
    );
  }
}

/// Etiqueta de lançamento futuro: "Agendado" (gravado, conta sozinho na
/// data) ou "Previsto" (ocorrência recorrente calculada).
class ScheduledBadge extends StatelessWidget {
  const ScheduledBadge({super.key, this.projection = false});

  final bool projection;

  @override
  Widget build(BuildContext context) {
    final app = AppColors.of(context);
    final tt = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: app.infoContainer,
        borderRadius: AppRadius.smAll,
      ),
      child: Text(
        projection ? 'Previsto' : 'Agendado',
        style: tt.labelSmall?.copyWith(color: app.onInfoContainer),
      ),
    );
  }
}

/// Folha de detalhes com Editar e Excluir (com confirmação e desfazer).
Future<void> showTransactionDetails(BuildContext context, Transaction t) {
  final isExpense = t.type == 'expense';
  final date = DateFormat.yMMMMd('pt_BR').format(t.date);

  return showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final tt = Theme.of(sheetContext).textTheme;
      final color = isExpense
          ? AppColors.of(sheetContext).expense
          : AppColors.of(sheetContext).income;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(isExpense ? Icons.north_east : Icons.south_west,
                      color: color, size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      displayTitle(t),
                      style: tt.titleLarge,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ActionChip(
                    avatar: CircleAvatar(
                      backgroundColor:
                          AppColors.of(sheetContext).categoryColor(t.category),
                      radius: 6,
                    ),
                    label: Text(t.category),
                    tooltip: 'Trocar categoria',
                    onPressed: t.source == 'projection'
                        ? null
                        : () {
                            Navigator.pop(sheetContext);
                            changeTransactionCategory(context, t);
                          },
                  ),
                  Text(date,
                      style: tt.bodyMedium?.copyWith(
                          color: Theme.of(sheetContext)
                              .colorScheme
                              .onSurfaceVariant)),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Valor: ${isExpense ? '-' : '+'}${brl.format(t.amount)}',
                style:
                    AppTypography.money(tt.titleMedium).copyWith(color: color),
              ),
              if (dateOnly(t.date).isAfter(dateOnly(DateTime.now()))) ...[
                const SizedBox(height: 8),
                Text('Agendado: entra no saldo em '
                    '${DateFormat('dd/MM/yyyy').format(t.date)}.'),
              ],
              if (t.isRecurring) ...[
                const SizedBox(height: 8),
                const Text('Transação recorrente'),
              ],
              if (t.description.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('Descrição:', style: tt.titleSmall),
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
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError),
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

/// Troca só a categoria de um lançamento já gravado (com Desfazer). Em
/// lançamento importado, o leitor de extrato aprende a nova categoria.
Future<void> changeTransactionCategory(
    BuildContext context, Transaction t) async {
  final model = Provider.of<TransactionModel>(context, listen: false);
  final messenger = ScaffoldMessenger.maybeOf(context);
  List<String> categorias;
  try {
    categorias = (await DatabaseService.getCategories(t.type))
        .map((c) => c['name'] as String)
        .toList();
  } catch (_) {
    categorias = const ['Outros'];
  }
  if (!categorias.contains(t.category)) categorias = [...categorias, t.category];
  if (!context.mounted) return;

  final nova = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      final app = AppColors.of(ctx);
      return SafeArea(
        child: ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text('Categoria de "${displayTitle(t)}"',
                    style: Theme.of(ctx).textTheme.titleMedium),
              ),
              for (final c in categorias)
                ListTile(
                  leading: CircleAvatar(
                      backgroundColor: app.categoryColor(c), radius: 8),
                  title: Text(c),
                  trailing: c == t.category ? const Icon(Icons.check) : null,
                  selected: c == t.category,
                  onTap: () => Navigator.pop(ctx, c),
                ),
            ],
          ),
        ),
      );
    },
  );
  if (nova == null || nova == t.category) return;

  await model.updateTransaction(t.copyWith(category: nova));
  if (t.source == 'import' || t.source == 'installment') {
    await ImportService.learnCategory(t.title, nova);
  }
  messenger?.showSnackBar(SnackBar(
    content: Text('Categoria alterada para $nova'),
    action: SnackBarAction(
      label: 'Desfazer',
      onPressed: () => model.updateTransaction(t),
    ),
  ));
}
