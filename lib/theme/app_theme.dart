// lib/theme/app_theme.dart
//
// Design system do Lumina Finances (Material 3, light/dark).
//
// Uso no main.dart:
//   MaterialApp(
//     theme: AppTheme.light(),
//     darkTheme: AppTheme.dark(),
//     themeMode: ...,
//   )
//
// Nas telas:
//   final cs = Theme.of(context).colorScheme;      // cores estruturais
//   final app = AppColors.of(context);              // cores de domínio
//   final tt = Theme.of(context).textTheme;         // tipografia
//   ou, com a extensão de BuildContext: context.colors, context.appColors,
//   context.textStyles.
//
// Regra: nenhuma tela usa Colors.* nem testa brightness/isDarkMode para
// escolher cor. Tudo sai do ColorScheme ou do AppColors.

import 'package:flutter/material.dart';

// ---------------------------------------------------------------------------
// Primitivos: espaçamento, raio, duração
// ---------------------------------------------------------------------------

/// Escala de espaçamento (múltiplos de 4).
abstract final class AppSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;

  /// Padding interno padrão de card.
  static const EdgeInsets card = EdgeInsets.all(lg);

  /// Espaço vertical entre seções de uma tela.
  static const double section = xl;

  /// Alvo mínimo de toque (Material/WCAG 2.5.5 recomendado).
  static const double minTouchTarget = 48;
}

/// Escala de raios.
abstract final class AppRadius {
  static const double xs = 4;
  static const double sm = 8; // chips de status, tags
  static const double md = 12; // botões, inputs, list tiles
  static const double lg = 16; // cards
  static const double xl = 28; // dialogs, bottom sheets
  static const double full = 999; // pílulas

  static const BorderRadius smAll = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius mdAll = BorderRadius.all(Radius.circular(md));
  static const BorderRadius lgAll = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius xlAll = BorderRadius.all(Radius.circular(xl));
}

/// Durações de animação (respeitar MediaQuery.disableAnimations nas telas).
abstract final class AppDurations {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 400);
}

/// Elevação. O app usa elevação tonal (cor de superfície) + borda, não sombra:
/// sombra some no modo escuro. Os níveis abaixo existem para FAB/menus.
abstract final class AppElevation {
  static const double none = 0;
  static const double level1 = 1;
  static const double level2 = 3;
  static const double level3 = 6;
}

// ---------------------------------------------------------------------------
// Tipografia
// ---------------------------------------------------------------------------

abstract final class AppTypography {
  /// Algarismos tabulares: valores monetários alinham em listas e não
  /// "pulam" quando o número muda.
  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];

  /// Aplica algarismos tabulares a um estilo (use em todo valor em R$).
  static TextStyle money(TextStyle? base) =>
      (base ?? const TextStyle()).copyWith(fontFeatures: tabular);

  /// TextTheme do app. Fonte da plataforma (Roboto no Android, SF no
  /// iOS/macOS); só pesos e alturas de linha são ajustados.
  static TextTheme textTheme(TextTheme base, ColorScheme cs) {
    return base
        .copyWith(
          // Saldo principal do dashboard.
          displaySmall: base.displaySmall?.copyWith(
            fontSize: 36,
            height: 44 / 36,
            fontWeight: FontWeight.w700,
            fontFeatures: tabular,
          ),
          // Valores de destaque (saldo de conta, total de carteira).
          headlineMedium: base.headlineMedium?.copyWith(
            fontSize: 28,
            height: 36 / 28,
            fontWeight: FontWeight.w700,
            fontFeatures: tabular,
          ),
          // Título de estado vazio / título de tela grande.
          headlineSmall: base.headlineSmall?.copyWith(
            fontSize: 24,
            height: 32 / 24,
            fontWeight: FontWeight.w600,
          ),
          // Título de AppBar.
          titleLarge: base.titleLarge?.copyWith(
            fontSize: 22,
            height: 28 / 22,
            fontWeight: FontWeight.w600,
          ),
          // Título de seção ("Metas Financeiras", "Últimas Transações")
          // e título de card.
          titleMedium: base.titleMedium?.copyWith(
            fontSize: 16,
            height: 24 / 16,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
          // Nome de item em lista, rótulo de campo de formulário.
          titleSmall: base.titleSmall?.copyWith(
            fontSize: 14,
            height: 20 / 14,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
          bodyLarge: base.bodyLarge?.copyWith(
            fontSize: 16,
            height: 24 / 16,
            fontWeight: FontWeight.w400,
          ),
          bodyMedium: base.bodyMedium?.copyWith(
            fontSize: 14,
            height: 20 / 14,
            fontWeight: FontWeight.w400,
          ),
          // Menor texto de leitura permitido (metadados, helper text).
          bodySmall: base.bodySmall?.copyWith(
            fontSize: 12,
            height: 16 / 12,
            fontWeight: FontWeight.w400,
          ),
          // Botões.
          labelLarge: base.labelLarge?.copyWith(
            fontSize: 14,
            height: 20 / 14,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
          // Chips, tags, rótulos da NavigationBar.
          labelMedium: base.labelMedium?.copyWith(
            fontSize: 12,
            height: 16 / 12,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.3,
          ),
          // Só eixos de gráfico. Nunca para texto de leitura.
          labelSmall: base.labelSmall?.copyWith(
            fontSize: 11,
            height: 16 / 11,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.4,
          ),
        )
        .apply(bodyColor: cs.onSurface, displayColor: cs.onSurface);
  }
}

// ---------------------------------------------------------------------------
// Tokens semânticos de domínio
// ---------------------------------------------------------------------------

/// Cores de domínio que o ColorScheme não cobre (entrada, saída, alerta,
/// gráfico) + aliases de superfície para as telas não precisarem saber qual
/// papel do ColorScheme usar em card/borda/texto secundário.
///
/// Todos os pares texto/fundo abaixo têm contraste >= 4.5:1 (WCAG AA) nos
/// dois temas; validado em test/app_theme_contrast_test.dart.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.income,
    required this.onIncome,
    required this.incomeContainer,
    required this.onIncomeContainer,
    required this.expense,
    required this.onExpense,
    required this.expenseContainer,
    required this.onExpenseContainer,
    required this.warning,
    required this.onWarning,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.info,
    required this.infoContainer,
    required this.onInfoContainer,
    required this.cardSurface,
    required this.cardBorder,
    required this.cardShadow,
    required this.mutedText,
    required this.divider,
    required this.skeleton,
    required this.chartGrid,
    required this.chartPalette,
  });

  /// Valor de entrada/receita, saldo positivo, meta concluída, risco baixo.
  final Color income;
  final Color onIncome;
  final Color incomeContainer;
  final Color onIncomeContainer;

  /// Valor de saída/despesa, saldo negativo, limite estourado.
  final Color expense;
  final Color onExpense;
  final Color expenseContainer;
  final Color onExpenseContainer;

  /// Alerta: limite > 70%, prazo de meta < 30 dias, risco médio.
  final Color warning;
  final Color onWarning;
  final Color warningContainer;
  final Color onWarningContainer;

  /// Informação neutra (tags "Liquidez", dicas).
  final Color info;
  final Color infoContainer;
  final Color onInfoContainer;

  /// Fundo de card e de containers "card-like" (BoxDecoration).
  final Color cardSurface;

  /// Borda 1px de card/separadores sutis.
  final Color cardBorder;

  /// Sombra para BoxShadow legado (transparente no escuro).
  final Color cardShadow;

  /// Texto secundário (metadados, subtítulos, legendas).
  final Color mutedText;

  final Color divider;

  /// Placeholder de carregamento (skeleton).
  final Color skeleton;

  /// Linhas de grade de gráfico.
  final Color chartGrid;

  /// Paleta categórica de gráficos. 8 cores, todas >= 4.5:1 sobre
  /// [cardSurface], então servem também como cor de texto de legenda.
  final List<Color> chartPalette;

  /// Categorias padrão (DatabaseService) → índice fixo na paleta, para a
  /// mesma categoria ter a mesma cor em todo gráfico/lista.
  static const Map<String, int> _categoryIndex = {
    // despesas
    'Alimentação': 0,
    'Transporte': 1,
    'Moradia': 2,
    'Lazer': 3,
    'Saúde': 4,
    'Educação': 5,
    'Compras': 6,
    'Cartão de crédito': 8,
    'Assinaturas': 9,
    // receitas
    'Salário': 2,
    'Investimentos': 0,
    'Freelance': 3,
    // genérico
    'Outros': 7,
  };

  /// Cor estável de uma categoria. Categorias desconhecidas (personalizadas)
  /// recebem uma cor determinística pelo nome.
  Color categoryColor(String category) {
    final index = _categoryIndex[category] ??
        (category.codeUnits.fold<int>(0, (a, b) => (a * 31 + b) & 0x7fffffff) %
            7); // só as 7 cores genéricas (sem Outros e as fixas)
    return chartPalette[index % chartPalette.length];
  }

  /// Cor de progresso (meta/limite). [higherIsBetter] = true para metas
  /// (mais é melhor); false para limites de gasto (mais é pior).
  Color progressColor(double ratio, {required bool higherIsBetter}) {
    if (higherIsBetter) {
      if (ratio >= 1) return income;
      if (ratio >= 0.4) return info;
      return warning;
    }
    if (ratio >= 0.9) return expense;
    if (ratio >= 0.7) return warning;
    return info;
  }

  /// Cor de valor assinado (saldo, variação).
  Color signed(num value) => value < 0 ? expense : income;

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>() ?? AppColors.light;

  // ------------------------------------------------------------- light
  static const AppColors light = AppColors(
    income: Color(0xFF0F6B35),
    onIncome: Color(0xFFFFFFFF),
    incomeContainer: Color(0xFFE3F4E8),
    onIncomeContainer: Color(0xFF00391A),
    expense: Color(0xFFB3261E),
    onExpense: Color(0xFFFFFFFF),
    expenseContainer: Color(0xFFFCE8E6),
    onExpenseContainer: Color(0xFF410E0B),
    warning: Color(0xFF8A4B00),
    onWarning: Color(0xFFFFFFFF),
    warningContainer: Color(0xFFFFF0DC),
    onWarningContainer: Color(0xFF2D1600),
    info: Color(0xFF1D4FB8),
    infoContainer: Color(0xFFE6EEFF),
    onInfoContainer: Color(0xFF0A1F4D),
    // Superfícies: preenchidas em AppTheme a partir do ColorScheme.
    cardSurface: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFC4C6D0),
    cardShadow: Color(0x0F000000),
    mutedText: Color(0xFF44474F),
    divider: Color(0xFFC4C6D0),
    skeleton: Color(0xFFE2E2E9),
    chartGrid: Color(0xFFC4C6D0),
    chartPalette: [
      Color(0xFF1D4ED8), // azul
      Color(0xFFC2410C), // laranja
      Color(0xFF047857), // esmeralda
      Color(0xFF7E22CE), // roxo
      Color(0xFFBE185D), // rosa
      Color(0xFF0E7490), // ciano
      Color(0xFF4D7C0F), // oliva
      Color(0xFF475569), // ardósia (Outros)
      Color(0xFF4338CA), // índigo (Cartão de crédito)
      Color(0xFF854D0E), // âmbar (Assinaturas)
    ],
  );

  // -------------------------------------------------------------- dark
  static const AppColors dark = AppColors(
    income: Color(0xFF5FD68A),
    onIncome: Color(0xFF00391A),
    incomeContainer: Color(0xFF123B23),
    onIncomeContainer: Color(0xFFB8F1C8),
    expense: Color(0xFFFF8A80),
    onExpense: Color(0xFF4A0A06),
    expenseContainer: Color(0xFF4A1C19),
    onExpenseContainer: Color(0xFFFFDAD6),
    warning: Color(0xFFFFB95C),
    onWarning: Color(0xFF2D1600),
    warningContainer: Color(0xFF3F2A0D),
    onWarningContainer: Color(0xFFFFDDB3),
    info: Color(0xFF9DBBFF),
    infoContainer: Color(0xFF1B2B4D),
    onInfoContainer: Color(0xFFD9E2FF),
    cardSurface: Color(0xFF1D2024),
    cardBorder: Color(0xFF44474F),
    cardShadow: Color(0x00000000),
    mutedText: Color(0xFFC4C6D0),
    divider: Color(0xFF44474F),
    skeleton: Color(0xFF33353A),
    chartGrid: Color(0xFF44474F),
    chartPalette: [
      Color(0xFF93C5FD), // azul
      Color(0xFFFDBA74), // laranja
      Color(0xFF6EE7B7), // esmeralda
      Color(0xFFD8B4FE), // roxo
      Color(0xFFF9A8D4), // rosa
      Color(0xFF67E8F9), // ciano
      Color(0xFFBEF264), // oliva
      Color(0xFF94A3B8), // ardósia (Outros)
      Color(0xFFA5B4FC), // índigo (Cartão de crédito)
      Color(0xFFFDE047), // âmbar (Assinaturas)
    ],
  );

  @override
  AppColors copyWith({
    Color? income,
    Color? onIncome,
    Color? incomeContainer,
    Color? onIncomeContainer,
    Color? expense,
    Color? onExpense,
    Color? expenseContainer,
    Color? onExpenseContainer,
    Color? warning,
    Color? onWarning,
    Color? warningContainer,
    Color? onWarningContainer,
    Color? info,
    Color? infoContainer,
    Color? onInfoContainer,
    Color? cardSurface,
    Color? cardBorder,
    Color? cardShadow,
    Color? mutedText,
    Color? divider,
    Color? skeleton,
    Color? chartGrid,
    List<Color>? chartPalette,
  }) {
    return AppColors(
      income: income ?? this.income,
      onIncome: onIncome ?? this.onIncome,
      incomeContainer: incomeContainer ?? this.incomeContainer,
      onIncomeContainer: onIncomeContainer ?? this.onIncomeContainer,
      expense: expense ?? this.expense,
      onExpense: onExpense ?? this.onExpense,
      expenseContainer: expenseContainer ?? this.expenseContainer,
      onExpenseContainer: onExpenseContainer ?? this.onExpenseContainer,
      warning: warning ?? this.warning,
      onWarning: onWarning ?? this.onWarning,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      info: info ?? this.info,
      infoContainer: infoContainer ?? this.infoContainer,
      onInfoContainer: onInfoContainer ?? this.onInfoContainer,
      cardSurface: cardSurface ?? this.cardSurface,
      cardBorder: cardBorder ?? this.cardBorder,
      cardShadow: cardShadow ?? this.cardShadow,
      mutedText: mutedText ?? this.mutedText,
      divider: divider ?? this.divider,
      skeleton: skeleton ?? this.skeleton,
      chartGrid: chartGrid ?? this.chartGrid,
      chartPalette: chartPalette ?? this.chartPalette,
    );
  }

  @override
  AppColors lerp(covariant ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    final palette = List<Color>.generate(
      chartPalette.length,
      (i) => i < other.chartPalette.length
          ? l(chartPalette[i], other.chartPalette[i])
          : chartPalette[i],
    );
    return AppColors(
      income: l(income, other.income),
      onIncome: l(onIncome, other.onIncome),
      incomeContainer: l(incomeContainer, other.incomeContainer),
      onIncomeContainer: l(onIncomeContainer, other.onIncomeContainer),
      expense: l(expense, other.expense),
      onExpense: l(onExpense, other.onExpense),
      expenseContainer: l(expenseContainer, other.expenseContainer),
      onExpenseContainer: l(onExpenseContainer, other.onExpenseContainer),
      warning: l(warning, other.warning),
      onWarning: l(onWarning, other.onWarning),
      warningContainer: l(warningContainer, other.warningContainer),
      onWarningContainer: l(onWarningContainer, other.onWarningContainer),
      info: l(info, other.info),
      infoContainer: l(infoContainer, other.infoContainer),
      onInfoContainer: l(onInfoContainer, other.onInfoContainer),
      cardSurface: l(cardSurface, other.cardSurface),
      cardBorder: l(cardBorder, other.cardBorder),
      cardShadow: l(cardShadow, other.cardShadow),
      mutedText: l(mutedText, other.mutedText),
      divider: l(divider, other.divider),
      skeleton: l(skeleton, other.skeleton),
      chartGrid: l(chartGrid, other.chartGrid),
      chartPalette: palette,
    );
  }
}

// ---------------------------------------------------------------------------
// ThemeData
// ---------------------------------------------------------------------------

abstract final class AppTheme {
  /// Azul de confiança (marca). O ColorScheme inteiro deriva dele.
  static const Color seed = Color(0xFF1D4ED8);

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ColorScheme scheme(Brightness brightness) => ColorScheme.fromSeed(
        seedColor: seed,
        brightness: brightness,
        // fidelity preserva o azul da marca (primaryContainer = seed);
        // tonalSpot dessaturava para #4E5B92 (lavanda).
        dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      );

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final cs = scheme(brightness);

    // Light: página levemente cinza, card branco com borda.
    // Dark: página = surface, card um degrau acima (surfaceContainer).
    final pageBg = isDark ? cs.surface : cs.surfaceContainerLow;
    final cardBg = isDark ? cs.surfaceContainer : cs.surfaceContainerLowest;

    final app = (isDark ? AppColors.dark : AppColors.light).copyWith(
      cardSurface: cardBg,
      cardBorder: cs.outlineVariant,
      mutedText: cs.onSurfaceVariant,
      divider: cs.outlineVariant,
      skeleton: cs.surfaceContainerHighest,
      chartGrid: cs.outlineVariant,
    );

    final base = ThemeData(colorScheme: cs, brightness: brightness);
    final text = AppTypography.textTheme(base.textTheme, cs);

    const buttonShape = RoundedRectangleBorder(borderRadius: AppRadius.mdAll);
    const buttonMinSize = Size(64, AppSpacing.minTouchTarget);
    const buttonPadding =
        EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.md);

    // Estilo de botão "cheio" (primário). ElevatedButton e FilledButton ficam
    // iguais de propósito: o código atual usa ElevatedButton como CTA
    // principal em ~todas as telas; assim ele já sai com contraste correto
    // sem mexer em cada tela.
    final filledStyle = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(buttonMinSize),
      padding: const WidgetStatePropertyAll(buttonPadding),
      shape: const WidgetStatePropertyAll(buttonShape),
      elevation: const WidgetStatePropertyAll(0),
      textStyle: WidgetStatePropertyAll(text.labelLarge),
      backgroundColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.disabled)) {
          return cs.onSurface.withValues(alpha: 0.12);
        }
        return cs.primary;
      }),
      foregroundColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.disabled)) {
          return cs.onSurface.withValues(alpha: 0.38);
        }
        return cs.onPrimary;
      }),
      iconColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.disabled)) {
          return cs.onSurface.withValues(alpha: 0.38);
        }
        return cs.onPrimary;
      }),
      overlayColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.pressed)) {
          return cs.onPrimary.withValues(alpha: 0.10);
        }
        if (s.contains(WidgetState.hovered)) {
          return cs.onPrimary.withValues(alpha: 0.08);
        }
        if (s.contains(WidgetState.focused)) {
          return cs.onPrimary.withValues(alpha: 0.10);
        }
        return null;
      }),
    );

    final inputBorder = OutlineInputBorder(
      borderRadius: AppRadius.mdAll,
      borderSide: BorderSide(color: cs.outline),
    );

    return base.copyWith(
      colorScheme: cs,
      textTheme: text,
      // Rede de segurança: 18 usos de Theme.of(context).primaryColor no app.
      // Em M3 escuro o padrão é colorScheme.surface (por isso a aba "Saída"
      // e o botão "Adicionar Transação" somem). Aqui passa a ser primary.
      primaryColor: cs.primary,
      scaffoldBackgroundColor: pageBg,
      canvasColor: pageBg,
      cardColor: cardBg,
      dividerColor: cs.outlineVariant,
      hintColor: cs.onSurfaceVariant,
      disabledColor: cs.onSurface.withValues(alpha: 0.38),
      visualDensity: VisualDensity.adaptivePlatformDensity,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      extensions: <ThemeExtension<dynamic>>[app],

      appBarTheme: AppBarTheme(
        backgroundColor: pageBg,
        foregroundColor: cs.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 2,
        shadowColor: cs.shadow.withValues(alpha: 0.25),
        titleTextStyle: text.titleLarge,
        iconTheme: IconThemeData(color: cs.onSurface),
        actionsIconTheme: IconThemeData(color: cs.onSurfaceVariant),
      ),

      cardTheme: CardThemeData(
        color: cardBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        // margin fica no padrão (4): várias telas dependem dele para os
        // cards não encostarem; espaçamento novo deve usar AppSpacing.
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.lgAll,
          side: BorderSide(color: cs.outlineVariant),
        ),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(style: filledStyle),
      filledButtonTheme: FilledButtonThemeData(style: filledStyle),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonMinSize,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: text.labelLarge,
          foregroundColor: cs.primary,
          side: BorderSide(color: cs.outline),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, AppSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          shape: buttonShape,
          textStyle: text.labelLarge,
          foregroundColor: cs.primary,
        ),
      ),

      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size.square(AppSpacing.minTouchTarget),
          foregroundColor: cs.onSurfaceVariant,
        ),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: cs.primaryContainer,
        foregroundColor: cs.onPrimaryContainer,
        elevation: AppElevation.level2,
        focusElevation: AppElevation.level2,
        hoverElevation: AppElevation.level3,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.lgAll),
      ),

      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(buttonMinSize),
          textStyle: WidgetStatePropertyAll(text.labelLarge),
          side: WidgetStatePropertyAll(BorderSide(color: cs.outline)),
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? cs.secondaryContainer
                : Colors.transparent,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? cs.onSecondaryContainer
                : cs.onSurface,
          ),
        ),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardBg,
        isDense: false,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md + 2,
        ),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: cs.primary, width: 2),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: cs.error),
        ),
        focusedErrorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: cs.error, width: 2),
        ),
        disabledBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: cs.onSurface.withValues(alpha: 0.12)),
        ),
        labelStyle: text.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
        floatingLabelStyle: text.bodyMedium?.copyWith(color: cs.primary),
        hintStyle: text.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
        helperStyle: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        errorStyle: text.bodySmall?.copyWith(color: cs.error),
        prefixStyle: text.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
        suffixStyle: text.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
        prefixIconColor: cs.onSurfaceVariant,
        suffixIconColor: cs.onSurfaceVariant,
        errorMaxLines: 2,
      ),

      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: text.bodyLarge,
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(cs.surfaceContainer),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
          ),
        ),
      ),

      chipTheme: ChipThemeData(
        backgroundColor: cardBg,
        selectedColor: cs.secondaryContainer,
        disabledColor: cs.onSurface.withValues(alpha: 0.12),
        labelStyle: text.labelLarge?.copyWith(color: cs.onSurfaceVariant),
        secondaryLabelStyle:
            text.labelLarge?.copyWith(color: cs.onSecondaryContainer),
        side: BorderSide(color: cs.outlineVariant),
        shape: const StadiumBorder(),
        showCheckmark: false,
        checkmarkColor: cs.onSecondaryContainer,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        labelPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        iconTheme: IconThemeData(color: cs.onSurfaceVariant, size: 18),
      ),

      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cs.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        indicatorColor: cs.secondaryContainer,
        elevation: 0,
        height: 72,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((s) {
          final selected = s.contains(WidgetState.selected);
          return text.labelMedium?.copyWith(
            color: selected ? cs.onSurface : cs.onSurfaceVariant,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((s) {
          final selected = s.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: selected ? cs.onSecondaryContainer : cs.onSurfaceVariant,
          );
        }),
      ),

      // Mantido enquanto dashboard_screen usar BottomNavigationBar.
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: cs.surfaceContainer,
        selectedItemColor: cs.primary,
        unselectedItemColor: cs.onSurfaceVariant,
        selectedLabelStyle: text.labelMedium?.copyWith(fontWeight: FontWeight.w700),
        unselectedLabelStyle: text.labelMedium,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),

      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: pageBg,
        indicatorColor: cs.secondaryContainer,
        elevation: 0,
        useIndicator: true,
        selectedIconTheme: IconThemeData(color: cs.onSecondaryContainer),
        unselectedIconTheme: IconThemeData(color: cs.onSurfaceVariant),
        selectedLabelTextStyle: text.labelLarge?.copyWith(color: cs.onSurface),
        unselectedLabelTextStyle:
            text.labelLarge?.copyWith(color: cs.onSurfaceVariant),
        minWidth: 80,
        minExtendedWidth: 240,
      ),

      tabBarTheme: TabBarThemeData(
        labelColor: cs.primary,
        unselectedLabelColor: cs.onSurfaceVariant,
        indicatorColor: cs.primary,
        dividerColor: cs.outlineVariant,
        labelStyle: text.titleSmall,
        unselectedLabelStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w500),
        indicatorSize: TabBarIndicatorSize.tab,
      ),

      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        minVerticalPadding: AppSpacing.sm,
        minTileHeight: 56,
        iconColor: cs.onSurfaceVariant,
        textColor: cs.onSurface,
        titleTextStyle: text.bodyLarge,
        subtitleTextStyle: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
        leadingAndTrailingTextStyle:
            AppTypography.money(text.titleSmall).copyWith(color: cs.onSurface),
        selectedColor: cs.onSecondaryContainer,
        selectedTileColor: cs.secondaryContainer,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
      ),

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.disabled)) {
            return cs.onSurface.withValues(alpha: 0.38);
          }
          return s.contains(WidgetState.selected) ? cs.onPrimary : cs.outline;
        }),
        trackColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.disabled)) {
            return cs.onSurface.withValues(alpha: 0.12);
          }
          return s.contains(WidgetState.selected)
              ? cs.primary
              : cs.surfaceContainerHighest;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.transparent : cs.outline,
        ),
      ),

      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.disabled)) {
            return s.contains(WidgetState.selected)
                ? cs.onSurface.withValues(alpha: 0.38)
                : Colors.transparent;
          }
          return s.contains(WidgetState.selected) ? cs.primary : Colors.transparent;
        }),
        checkColor: WidgetStatePropertyAll(cs.onPrimary),
        side: WidgetStateBorderSide.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? BorderSide.none
              : BorderSide(color: cs.onSurfaceVariant, width: 2),
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.xs)),
        ),
      ),

      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: cs.primary,
        linearTrackColor: cs.surfaceContainerHighest,
        circularTrackColor: Colors.transparent,
        linearMinHeight: 8,
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.full)),
      ),

      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: cs.inverseSurface,
        contentTextStyle: text.bodyMedium?.copyWith(color: cs.onInverseSurface),
        actionTextColor: cs.inversePrimary,
        closeIconColor: cs.onInverseSurface,
        showCloseIcon: false,
        elevation: AppElevation.level3,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
        insetPadding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: cs.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: AppElevation.level3,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.xlAll),
        titleTextStyle: text.headlineSmall?.copyWith(color: cs.onSurface),
        contentTextStyle: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
        insetPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.xl,
        ),
      ),

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cs.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: cs.surfaceContainerLow,
        showDragHandle: true,
        dragHandleColor: cs.onSurfaceVariant.withValues(alpha: 0.4),
        constraints: const BoxConstraints(maxWidth: 640),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
      ),

      popupMenuTheme: PopupMenuThemeData(
        color: cs.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
        textStyle: text.bodyLarge,
      ),

      datePickerTheme: DatePickerThemeData(
        backgroundColor: cs.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.xlAll),
        headerBackgroundColor: cs.surfaceContainerHigh,
        headerForegroundColor: cs.onSurface,
      ),

      dividerTheme: DividerThemeData(
        color: cs.outlineVariant,
        thickness: 1,
        space: 1,
      ),

      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        textStyle: text.bodySmall?.copyWith(color: cs.onInverseSurface),
        decoration: BoxDecoration(
          color: cs.inverseSurface,
          borderRadius: AppRadius.smAll,
        ),
      ),

      textSelectionTheme: TextSelectionThemeData(
        cursorColor: cs.primary,
        selectionColor: cs.primary.withValues(alpha: 0.30),
        selectionHandleColor: cs.primary,
      ),

      iconTheme: IconThemeData(color: cs.onSurfaceVariant, size: 24),
    );
  }
}

// ---------------------------------------------------------------------------
// Atalhos para as telas
// ---------------------------------------------------------------------------

extension AppThemeContext on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  AppColors get appColors => AppColors.of(this);
  TextTheme get textStyles => Theme.of(this).textTheme;
}

/// Tipo de feedback para SnackBar.
enum AppFeedback { info, success, warning, error }

/// SnackBar padronizado. Substitui `SnackBar(backgroundColor: Colors.red|
/// green|orange, ...)`. Usa os containers do AppColors (contraste AA nos dois
/// temas) e mantém o ícone, para não depender só de cor.
SnackBar appSnackBar(
  BuildContext context,
  String message, {
  AppFeedback kind = AppFeedback.info,
  SnackBarAction? action,
  Duration duration = const Duration(seconds: 4),
}) {
  final cs = Theme.of(context).colorScheme;
  final app = AppColors.of(context);
  final (Color bg, Color fg, IconData icon) = switch (kind) {
    AppFeedback.info => (cs.inverseSurface, cs.onInverseSurface, Icons.info_outline),
    AppFeedback.success =>
      (app.incomeContainer, app.onIncomeContainer, Icons.check_circle_outline),
    AppFeedback.warning =>
      (app.warningContainer, app.onWarningContainer, Icons.warning_amber_rounded),
    AppFeedback.error => (cs.errorContainer, cs.onErrorContainer, Icons.error_outline),
  };
  return SnackBar(
    backgroundColor: bg,
    duration: duration,
    // Recria a ação com a cor do conteúdo: actionTextColor do tema
    // (inversePrimary) não tem contraste sobre os containers claros.
    action: action == null
        ? null
        : SnackBarAction(
            label: action.label,
            onPressed: action.onPressed,
            textColor: fg,
          ),
    content: Row(
      children: [
        Icon(icon, color: fg, size: 20),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            message,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: fg),
          ),
        ),
      ],
    ),
  );
}
