import 'package:flutter/material.dart';

import '../widgets/responsive.dart';
import 'dashboard_screen.dart';
import 'investments_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';
import 'transaction_screen.dart';

/// Abas principais do app.
enum HomeTab { inicio, investimentos, relatorios, configuracoes }

/// Estrutura de navegação: abas de verdade (o item ativo muda e o estado de
/// cada aba é preservado). Barra inferior no celular, rail lateral em
/// janelas largas. "Adicionar" é uma ação, não uma aba.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.initialTab = HomeTab.inicio});

  final HomeTab initialTab;

  /// Estado do shell mais próximo, para trocar de aba de dentro de uma tela.
  static HomeShellState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<HomeShellState>();

  @override
  State<HomeShell> createState() => HomeShellState();
}

class HomeShellState extends State<HomeShell> {
  late HomeTab _tab = widget.initialTab;

  // Posições na barra: 0 Início, 1 Investimentos, 2 Adicionar, 3 Relatórios,
  // 4 Configurações.
  static const _addSlot = 2;

  void select(HomeTab tab) => setState(() => _tab = tab);

  int get _navIndex => switch (_tab) {
        HomeTab.inicio => 0,
        HomeTab.investimentos => 1,
        HomeTab.relatorios => 3,
        HomeTab.configuracoes => 4,
      };

  void _onDestination(int i) {
    if (i == _addSlot) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const TransactionScreen()),
      );
      return;
    }
    select(switch (i) {
      0 => HomeTab.inicio,
      1 => HomeTab.investimentos,
      3 => HomeTab.relatorios,
      _ => HomeTab.configuracoes,
    });
  }

  // (ícone, ícone selecionado, rótulo completo, rótulo curto da barra inferior)
  static const _items = <(IconData, IconData, String, String)>[
    (Icons.home_outlined, Icons.home, 'Início', 'Início'),
    (Icons.trending_up_outlined, Icons.trending_up, 'Investimentos', 'Investir'),
    (Icons.add_circle_outline, Icons.add_circle, 'Adicionar', 'Adicionar'),
    (Icons.insert_chart_outlined, Icons.insert_chart, 'Relatórios', 'Relatórios'),
    (Icons.settings_outlined, Icons.settings, 'Configurações', 'Ajustes'),
  ];

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= Breakpoints.medium;

    final pages = IndexedStack(
      index: _tab.index,
      children: const [
        DashboardScreen(),
        InvestmentsScreen(),
        ReportsScreen(),
        SettingsScreen(),
      ],
    );

    if (isWide) {
      final extended = width >= Breakpoints.expanded;
      return Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              NavigationRail(
                selectedIndex: _navIndex,
                extended: extended,
                labelType: extended
                    ? NavigationRailLabelType.none
                    : NavigationRailLabelType.all,
                onDestinationSelected: _onDestination,
                destinations: [
                  for (final (icon, selected, label, _) in _items)
                    NavigationRailDestination(
                      icon: Icon(icon),
                      selectedIcon: Icon(selected),
                      label: Text(label),
                    ),
                ],
              ),
              const VerticalDivider(width: 1, thickness: 1),
              Expanded(child: pages),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: pages,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _navIndex,
        onDestinationSelected: _onDestination,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
          for (final (icon, selected, label, short) in _items)
            NavigationDestination(
              icon: Icon(icon),
              selectedIcon: Icon(selected),
              label: short,
              tooltip: label,
            ),
        ],
      ),
    );
  }
}
