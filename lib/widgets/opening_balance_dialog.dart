import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../finance/ledger.dart';
import '../models/transaction.dart';
import '../screens/transaction_screen.dart' show firstAllowedDate;
import '../theme/app_theme.dart';
import '../utils/money.dart';

/// Texto do saldo inicial para listas ("R$ 1.200,00 em 01/11/2026").
String openingBalanceSummary(OpeningBalance? o) {
  if (o == null) return 'Não informado';
  if (o.date.year <= 1970) return '${brl.format(o.amount)} (sem data)';
  return '${brl.format(o.amount)} em ${DateFormat('dd/MM/yyyy').format(o.date)}';
}

/// Edita "eu tinha R$ X no começo do dia D". Lançamentos anteriores a D
/// ficam no histórico mas não entram no saldo.
Future<void> showOpeningBalanceDialog(BuildContext context) async {
  final model = Provider.of<TransactionModel>(context, listen: false);
  final atual = model.openingBalance;
  final valor = TextEditingController(
      text: atual == null
          ? ''
          : NumberFormat('#,##0.00', 'pt_BR').format(atual.amount.abs()));
  var negativo = (atual?.amount ?? 0) < 0;
  var data = atual == null || atual.date.year <= 1970
      ? dateOnly(DateTime.now())
      : atual.date;
  final formKey = GlobalKey<FormState>();

  final salvar = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final tt = Theme.of(ctx).textTheme;
        return AlertDialog(
          title: const Text('Saldo inicial'),
          content: SizedBox(
           width: 420,
           child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Quanto você tinha no começo do dia escolhido. Lançamentos '
                    'anteriores a essa data ficam no histórico e nos '
                    'relatórios, mas não entram de novo no saldo.',
                    style: tt.bodyMedium,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextFormField(
                    controller: valor,
                    autofocus: true,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                        labelText: 'Valor', prefixText: r'R$ '),
                    validator: (v) => validateMoney(v, allowZero: true),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: negativo,
                    onChanged: (v) => setState(() => negativo = v ?? false),
                    title: const Text('Estava no negativo'),
                  ),
                  InkWell(
                    onTap: () async {
                      final d = await showDatePicker(
                        context: ctx,
                        initialDate: data,
                        firstDate: firstAllowedDate,
                        lastDate: dateOnly(DateTime.now()),
                      );
                      if (d != null) setState(() => data = dateOnly(d));
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                          labelText: 'No começo do dia',
                          suffixIcon: Icon(Icons.calendar_today)),
                      child: Text(DateFormat('dd/MM/yyyy').format(data)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          ),
          actions: [
            if (atual != null)
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'remover'),
                child: const Text('Remover'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(ctx, 'salvar');
                }
              },
              child: const Text('Salvar'),
            ),
          ],
        );
      },
    ),
  );
  if (salvar == 'remover') {
    await model.setOpeningBalance(null);
  } else if (salvar == 'salvar') {
    final v = parseMoney(valor.text) ?? 0;
    await model.setOpeningBalance(
        OpeningBalance(amount: negativo ? -v : v, date: data));
  }
}
