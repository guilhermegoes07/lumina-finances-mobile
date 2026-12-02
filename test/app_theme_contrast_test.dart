import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/theme/app_theme.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

String hex(Color c) =>
    '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

void main() {
  for (final entry in {
    'light': AppTheme.light(),
    'dark': AppTheme.dark(),
  }.entries) {
    final name = entry.key;
    final theme = entry.value;
    final cs = theme.colorScheme;
    final app = theme.extension<AppColors>()!;
    final page = theme.scaffoldBackgroundColor;
    final card = app.cardSurface;

    group(name, () {
      test('dump', () {
        // ignore: avoid_print
        print('[$name] primary=${hex(cs.primary)} onPrimary=${hex(cs.onPrimary)} '
            'primaryContainer=${hex(cs.primaryContainer)} secondaryContainer=${hex(cs.secondaryContainer)} '
            'surface=${hex(cs.surface)} page=${hex(page)} card=${hex(card)} '
            'onSurfaceVariant=${hex(cs.onSurfaceVariant)} outline=${hex(cs.outline)} '
            'outlineVariant=${hex(cs.outlineVariant)} error=${hex(cs.error)}');
      });

      final textPairs = <String, (Color, Color)>{
        'primary/page': (cs.primary, page),
        'primary/card': (cs.primary, card),
        'onPrimary/primary': (cs.onPrimary, cs.primary),
        'onSurface/page': (cs.onSurface, page),
        'muted/page': (app.mutedText, page),
        'muted/card': (app.mutedText, card),
        'income/page': (app.income, page),
        'income/card': (app.income, card),
        'income/incomeContainer': (app.income, app.incomeContainer),
        'onIncome/income': (app.onIncome, app.income),
        'onIncomeContainer/incomeContainer': (app.onIncomeContainer, app.incomeContainer),
        'expense/page': (app.expense, page),
        'expense/card': (app.expense, card),
        'expense/expenseContainer': (app.expense, app.expenseContainer),
        'onExpense/expense': (app.onExpense, app.expense),
        'onExpenseContainer/expenseContainer': (app.onExpenseContainer, app.expenseContainer),
        'warning/page': (app.warning, page),
        'warning/card': (app.warning, card),
        'warning/warningContainer': (app.warning, app.warningContainer),
        'onWarning/warning': (app.onWarning, app.warning),
        'onWarningContainer/warningContainer': (app.onWarningContainer, app.warningContainer),
        'info/page': (app.info, page),
        'info/card': (app.info, card),
        'info/infoContainer': (app.info, app.infoContainer),
        'onInfoContainer/infoContainer': (app.onInfoContainer, app.infoContainer),
        'onErrorContainer/errorContainer': (cs.onErrorContainer, cs.errorContainer),
        'onError/error': (cs.onError, cs.error),
        'onInverseSurface/inverseSurface': (cs.onInverseSurface, cs.inverseSurface),
        'onSecondaryContainer/secondaryContainer': (cs.onSecondaryContainer, cs.secondaryContainer),
        'onPrimaryContainer/primaryContainer': (cs.onPrimaryContainer, cs.primaryContainer),
        'muted/surfaceContainer(navbar)': (cs.onSurfaceVariant, cs.surfaceContainer),
        'onSurface/surfaceContainerHigh(dialog)': (cs.onSurface, cs.surfaceContainerHigh),
      };
      for (final p in textPairs.entries) {
        test('AA texto ${p.key} >= 4.5', () {
          final r = contrast(p.value.$1, p.value.$2);
          // ignore: avoid_print
          print('[$name] ${p.key}: ${r.toStringAsFixed(2)} '
              '(${hex(p.value.$1)} on ${hex(p.value.$2)})');
          expect(r, greaterThanOrEqualTo(4.5));
        });
      }

      test('paleta de gráfico >= 4.5 sobre card e página', () {
        for (var i = 0; i < app.chartPalette.length; i++) {
          final c = app.chartPalette[i];
          final rc = contrast(c, card);
          final rp = contrast(c, page);
          // ignore: avoid_print
          print('[$name] chart[$i] ${hex(c)} card=${rc.toStringAsFixed(2)} page=${rp.toStringAsFixed(2)}');
          expect(rc, greaterThanOrEqualTo(4.5));
          expect(rp, greaterThanOrEqualTo(4.5));
        }
      });

      test('bordas de input/controle >= 3:1 (WCAG 1.4.11)', () {
        final r1 = contrast(cs.outline, card);
        final r2 = contrast(cs.outline, page);
        // ignore: avoid_print
        print('[$name] outline/card ${r1.toStringAsFixed(2)} outline/page ${r2.toStringAsFixed(2)}');
        expect(r1, greaterThanOrEqualTo(3));
        expect(r2, greaterThanOrEqualTo(3));
      });

      test('primaryColor legado == colorScheme.primary (fix aba Saída/botão)', () {
        expect(theme.primaryColor, cs.primary);
        expect(contrast(theme.primaryColor, page), greaterThanOrEqualTo(4.5));
      });

      test('lerp light->dark não quebra', () {
        final l = AppTheme.light().extension<AppColors>()!;
        final d = AppTheme.dark().extension<AppColors>()!;
        final mid = l.lerp(d, 0.5);
        expect(mid.chartPalette.length, 10);
        expect(l.categoryColor('Alimentação'), l.chartPalette[0]);
        expect(l.categoryColor('Categoria Nova'), isA<Color>());
      });

      testWidgets('ElevatedButton e texto com primaryColor visíveis no tema $name',
          (tester) async {
        late BuildContext ctx;
        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Builder(builder: (c) {
              ctx = c;
              return Column(children: [
                ElevatedButton(onPressed: () {}, child: const Text('Adicionar Transação')),
                FilledButton(onPressed: () {}, child: const Text('Salvar')),
                // Reproduz _buildTypeTab: texto com Theme.of(context).primaryColor
                Text('Saída', style: TextStyle(color: Theme.of(c).primaryColor)),
                NavigationBar(destinations: [
                  NavigationDestination(icon: Icon(Icons.home), label: 'Início'),
                  NavigationDestination(icon: Icon(Icons.settings), label: 'Config'),
                ]),
                const Card(child: ListTile(title: Text('x'))),
                const TextField(decoration: InputDecoration(labelText: 'Valor')),
                const Chip(label: Text('1M')),
              ]);
            }),
          ),
        ));
        final material = tester.widget<Material>(find.descendant(
          of: find.byType(ElevatedButton),
          matching: find.byType(Material),
        ).first);
        final bg = material.color!;
        final scaffoldBg = Theme.of(ctx).scaffoldBackgroundColor;
        // ignore: avoid_print
        print('[$name] ElevatedButton bg=${hex(bg)} vs page=${hex(scaffoldBg)} '
            'contraste fundo-página=${contrast(bg, scaffoldBg).toStringAsFixed(2)}');
        expect(bg, Theme.of(ctx).colorScheme.primary);
        expect(contrast(bg, scaffoldBg), greaterThanOrEqualTo(3));
        final label = tester.widget<Text>(find.text('Saída'));
        expect(contrast(label.style!.color!, scaffoldBg), greaterThanOrEqualTo(4.5));
        expect(tester.takeException(), isNull);
      });
    });
  }
}
