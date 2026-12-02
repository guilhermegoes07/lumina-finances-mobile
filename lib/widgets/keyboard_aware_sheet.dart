import 'package:flutter/material.dart';

/// Conteúdo de bottom sheet com formulário: sobe junto com o teclado (lê o
/// recuo do teclado a cada frame, no contexto do próprio sheet) e rola quando
/// não cabe. Usar com `showModalBottomSheet(isScrollControlled: true, ...)`.
class KeyboardAwareSheet extends StatelessWidget {
  const KeyboardAwareSheet({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final teclado = MediaQuery.viewInsetsOf(context).bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: teclado),
      child: SingleChildScrollView(child: child),
    );
  }
}
