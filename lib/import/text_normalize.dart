// Normalização de texto compartilhada pelos leitores de extrato.

const _accentFrom = 'áàâãäåÁÀÂÃÄÅéèêëÉÈÊËíìîïÍÌÎÏóòôõöÓÒÔÕÖúùûüÚÙÛÜçÇñÑ';
const _accentTo = 'aaaaaaAAAAAAeeeeEEEEiiiiIIIIoooooOOOOOuuuuUUUUcCnN';

final Map<int, int> _accentMap = {
  for (var i = 0; i < _accentFrom.length; i++)
    _accentFrom.codeUnitAt(i): _accentTo.codeUnitAt(i),
};

/// Remove acentos de letras latinas comuns no português, preservando o
/// comprimento da string (troca caractere por caractere).
String removeAccents(String s) {
  final units = s.codeUnits;
  var changed = false;
  final out = List<int>.filled(units.length, 0);
  for (var i = 0; i < units.length; i++) {
    final m = _accentMap[units[i]];
    if (m != null) changed = true;
    out[i] = m ?? units[i];
  }
  return changed ? String.fromCharCodes(out) : s;
}

final _spaces = RegExp(r'[\s   ]+');

/// Minúsculas, sem acento, espaços colapsados e sem borda. Mantém pontuação.
String normalizeForMatch(String s) =>
    removeAccents(s).toLowerCase().replaceAll(_spaces, ' ').trim();
