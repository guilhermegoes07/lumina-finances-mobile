import 'package:intl/intl.dart';

/// Formatação padrão de moeda do app.
final NumberFormat brl = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');

final _milharComVirgula = RegExp(r'^\d{1,3}(\.\d{3})+(,\d{1,2})?$'); // 1.234,56
final _soVirgula = RegExp(r'^\d+(,\d{1,2})?$'); // 1234,56
final _pontoDecimal = RegExp(r'^\d+\.\d{1,2}$'); // 1234.56 / 1.5

/// Converte texto digitado pelo usuário (pt-BR) em valor positivo.
///
/// Aceita "1.234,56", "R$ 1.234,56", "1234,56", "1234.56" e "150".
/// Um ponto seguido de exatamente 3 dígitos é separador de milhar ("1.234").
/// Retorna null para texto inválido, notação científica ou valor negativo.
double? parseMoney(String? input) {
  if (input == null) return null;
  var s = input.replaceAll(RegExp(r'R\$|\s| '), '');
  if (s.isEmpty) return null;

  if (_milharComVirgula.hasMatch(s)) {
    s = s.replaceAll('.', '').replaceAll(',', '.');
  } else if (_soVirgula.hasMatch(s)) {
    s = s.replaceAll(',', '.');
  } else if (_pontoDecimal.hasMatch(s)) {
    // já está no formato do Dart
  } else {
    return null;
  }
  return double.tryParse(s);
}

/// Validador para TextFormField de valor monetário.
String? validateMoney(String? input, {bool allowZero = false}) {
  if (input == null || input.trim().isEmpty) return 'Informe um valor';
  final v = parseMoney(input);
  if (v == null) return 'Valor inválido. Use o formato 1.234,56';
  if (!allowZero && v <= 0) return 'O valor deve ser maior que zero';
  return null;
}
