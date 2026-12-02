import 'package:flutter/material.dart';

/// Breakpoints usados no app inteiro (largura lógica da janela/tela).
class Breakpoints {
  static const double compact = 600; // celular
  static const double medium = 900; // tablet / janela estreita no desktop
  static const double expanded = 1200; // desktop

  static bool isCompact(BuildContext context) =>
      MediaQuery.sizeOf(context).width < compact;
  static bool isMedium(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= compact &&
      MediaQuery.sizeOf(context).width < medium;
  static bool isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= medium;
}

/// Centraliza o conteúdo e limita a largura máxima, para que formulários e
/// listas não fiquem esticados de ponta a ponta em janelas largas.
class ResponsiveCenter extends StatelessWidget {
  const ResponsiveCenter({
    super.key,
    required this.child,
    this.maxWidth = 720,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Padding horizontal que cresce com a largura disponível.
EdgeInsets responsivePadding(BuildContext context, {double vertical = 16}) {
  final w = MediaQuery.sizeOf(context).width;
  final h =
      w >= Breakpoints.medium ? 32.0 : (w >= Breakpoints.compact ? 24.0 : 16.0);
  return EdgeInsets.symmetric(horizontal: h, vertical: vertical);
}
