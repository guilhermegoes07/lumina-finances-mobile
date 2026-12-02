/// Arquivo de extrato que não dá para ler. [message] é em pt-BR e pode ser
/// mostrada ao usuário.
class StatementParseException implements Exception {
  final String message;

  const StatementParseException(this.message);

  @override
  String toString() => 'StatementParseException: $message';
}
