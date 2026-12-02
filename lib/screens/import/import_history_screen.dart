import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../finance/import_history.dart';
import '../../finance/ledger.dart';
import '../../models/bank_account_model.dart';
import '../../models/transaction.dart';
import '../../theme/app_theme.dart';
import '../../widgets/responsive.dart';

/// Importações e lançamentos em lote, com "Desfazer" apagando o lote inteiro.
class ImportHistoryScreen extends StatefulWidget {
  const ImportHistoryScreen({super.key});

  @override
  State<ImportHistoryScreen> createState() => _ImportHistoryScreenState();
}

class _ImportHistoryScreenState extends State<ImportHistoryScreen> {
  List<ImportBatch>? _lotes;

  static const _origem = {
    'ofx': 'Arquivo OFX',
    'csv': 'Planilha CSV',
    'pdf': 'Extrato em PDF',
    'ocr': 'Foto do extrato',
    'lote': 'Lançamento em lote',
  };

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final l = await ImportHistory.load();
    if (mounted) setState(() => _lotes = l);
  }

  Future<void> _desfazer(ImportBatch b) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Desfazer importação?'),
        content: Text(
            'Os lançamentos desta importação serão apagados (${b.count}). '
            'Lançamentos que você editou depois também saem.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
                foregroundColor: Theme.of(ctx).colorScheme.onError),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Desfazer'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final model = Provider.of<TransactionModel>(context, listen: false);
    final contas = Provider.of<BankAccountModel?>(context, listen: false);
    final n = await model.deleteBatch(b.id);
    // Volta também o que a importação ajustou.
    if (b.openingChanged) {
      await model.setOpeningBalance(OpeningBalance.fromJson(b.openingBefore));
    }
    final conta = contas?.byId(b.adjustedAccountId);
    if (conta != null && b.accountDelta != 0) {
      await contas!.update(
          conta.copyWith(balance: conta.balance - b.accountDelta));
    }
    await ImportHistory.remove(b.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(appSnackBar(
        context, n == 1 ? '1 lançamento removido' : '$n lançamentos removidos',
        kind: AppFeedback.info));
    _carregar();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final contas = Provider.of<BankAccountModel?>(context);
    final f = DateFormat('dd/MM/yyyy');
    final lotes = _lotes;

    return Scaffold(
      appBar: AppBar(title: const Text('Importações')),
      body: ResponsiveCenter(
        maxWidth: 720,
        child: lotes == null
            ? const Center(child: CircularProgressIndicator())
            : lotes.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: Text(
                        'Nenhuma importação ainda. Importe um extrato ou lance '
                        'vários de uma vez em Configurações.',
                        textAlign: TextAlign.center,
                        style: tt.bodyMedium
                            ?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    itemCount: lotes.length,
                    itemBuilder: (context, i) {
                      final b = lotes[i];
                      final conta = contas?.byId(b.accountId);
                      final periodo = b.firstDate == null
                          ? ''
                          : b.firstDate == b.lastDate || b.lastDate == null
                              ? ' · ${f.format(b.firstDate!)}'
                              : ' · ${f.format(b.firstDate!)} a ${f.format(b.lastDate!)}';
                      return Card(
                        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: ListTile(
                          title: Text(b.label.isEmpty
                              ? (_origem[b.source] ?? b.source)
                              : b.label),
                          subtitle: Text(
                            '${_origem[b.source] ?? b.source} · '
                            '${b.count} ${b.count == 1 ? 'lançamento' : 'lançamentos'}'
                            '$periodo'
                            '${conta == null ? '' : ' · ${conta.name}'}\n'
                            'Importado em ${f.format(b.createdAt)}',
                          ),
                          isThreeLine: true,
                          trailing: TextButton(
                            onPressed: () => _desfazer(b),
                            child: const Text('Desfazer'),
                          ),
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
