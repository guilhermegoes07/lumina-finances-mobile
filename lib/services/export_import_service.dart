import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import '../models/transaction.dart';

class ExportImportService {
  static final _dateFormat = DateFormat('yyyy-MM-dd');

  static const exportPrefix = 'extrato_lumina_';
  static final _pdfPattern = RegExp(r'^lumina_finances_.*\.pdf$');
  static final _jsonPattern = RegExp(r'^extrato_lumina_.*\.json$');

  /// Tamanho máximo do arquivo importado.
  static const maxImportBytes = 10 * 1024 * 1024;

  static String exportFileName() =>
      '$exportPrefix${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.json';

  /// Conteúdo do extrato (JSON legível). O arquivo NÃO é criptografado.
  static String buildExportJson(List<Transaction> transactions) {
    final exportData = {
      'app': 'Lumina Finances',
      'version': '1.0.0',
      'export_date': DateTime.now().toIso8601String(),
      'total_transactions': transactions.length,
      'transactions': transactions
          .map((transaction) => {
                'id': transaction.id,
                'title': transaction.title,
                'amount': transaction.amount,
                'date': _dateFormat.format(transaction.date),
                'category': transaction.category,
                'type': transaction.type,
                'is_recurring': transaction.isRecurring,
                'recurrence_frequency': transaction.recurrenceFrequency,
                'description': transaction.description,
              })
          .toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(exportData);
  }

  /// "Salvar": diálogo do sistema para o usuário escolher onde gravar.
  /// Android/iOS gravam os bytes direto no destino escolhido (sem permissão de
  /// armazenamento); desktop devolve o caminho e o app grava. Retorna onde
  /// salvou ou null se o usuário cancelou.
  static Future<String?> saveWithDialog(List<Transaction> transactions) async {
    final bytes = Uint8List.fromList(utf8.encode(buildExportJson(transactions)));
    final name = exportFileName();
    if (Platform.isAndroid || Platform.isIOS) {
      return FilePicker.platform.saveFile(
        dialogTitle: 'Salvar extrato',
        fileName: name,
        type: FileType.custom,
        allowedExtensions: ['json'],
        bytes: bytes,
      );
    }
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Salvar extrato',
      fileName: name,
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (path == null) return null;
    await File(path).writeAsBytes(bytes, flush: true);
    return path;
  }

  /// "Compartilhar": grava num arquivo temporário, entrega para [use] e apaga
  /// o arquivo no fim, mesmo se der erro.
  static Future<void> withTempExport(
    List<Transaction> transactions, {
    required Future<void> Function(File file) use,
    Directory? tempDir,
  }) async {
    final dir = tempDir ?? await getTemporaryDirectory();
    final file = File('${dir.path}/${exportFileName()}');
    try {
      await file.writeAsString(buildExportJson(transactions), flush: true);
      await use(file);
    } finally {
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
  }

  /// Apaga extratos JSON e PDFs que versões anteriores deixavam em Documentos
  /// (e restos no temporário). Nunca falha.
  static Future<void> cleanupOldExports({List<Directory>? dirs}) async {
    final targets = dirs ?? await _appDirs();
    for (final dir in targets) {
      try {
        if (!await dir.exists()) continue;
        await for (final e in dir.list(followLinks: false)) {
          if (e is! File) continue;
          final name = e.uri.pathSegments.last;
          if (_jsonPattern.hasMatch(name) || _pdfPattern.hasMatch(name)) {
            try {
              await e.delete();
            } catch (_) {}
          }
        }
      } catch (_) {}
    }
  }

  static Future<List<Directory>> _appDirs() async {
    final out = <Directory>[];
    Future<void> add(Future<Directory?> Function() f) async {
      try {
        final d = await f();
        if (d != null) out.add(d);
      } catch (_) {}
    }

    await add(getApplicationDocumentsDirectory);
    await add(getTemporaryDirectory);
    if (Platform.isAndroid) {
      await add(() async {
        final ext = await getExternalStorageDirectory();
        return ext == null ? null : Directory('${ext.path}/Extratos');
      });
    }
    return out;
  }

  /// Importa transações de um arquivo JSON exportado pelo app.
  static Future<ImportResult> importTransactions(File file) async {
    if (!await file.exists()) {
      throw const FormatException('Arquivo não encontrado');
    }
    if (await file.length() > maxImportBytes) {
      throw const FormatException('Arquivo grande demais (máximo de 10 MB)');
    }
    return parseTransactionsJson(await file.readAsString());
  }

  /// Limite de itens por arquivo, para não travar o app com arquivo gigante.
  static const maxImportItems = 50000;

  /// Valida e converte o conteúdo de um extrato. Itens inválidos (valor não
  /// positivo, tipo desconhecido, data ilegível) são ignorados e contados.
  static ImportResult parseTransactionsJson(String jsonString) {
    final dynamic data;
    try {
      data = jsonDecode(jsonString);
    } catch (_) {
      throw const FormatException('Arquivo não é um JSON válido');
    }
    if (data is! Map || data['app'] != 'Lumina Finances') {
      throw const FormatException(
          'Arquivo não é um extrato válido do Lumina Finances');
    }
    final raw = data['transactions'];
    if (raw is! List) {
      throw const FormatException('Extrato sem lista de transações');
    }
    if (raw.length > maxImportItems) {
      throw FormatException(
          'Extrato grande demais (máximo de $maxImportItems transações)');
    }

    final result = <Transaction>[];
    var skipped = 0;
    for (final item in raw) {
      final t = _parseItem(item);
      if (t == null) {
        skipped++;
      } else {
        result.add(t);
      }
    }
    return ImportResult(result, skipped);
  }

  static Transaction? _parseItem(dynamic item) {
    if (item is! Map) return null;
    final amount = item['amount'];
    final type = item['type'];
    final date = _parseDateStrict(item['date']);
    if (amount is! num || !amount.isFinite || amount <= 0) return null;
    if (type != 'income' && type != 'expense') return null;
    if (date == null) return null;
    String str(dynamic v, String fallback, [int max = 200]) {
      final s = v is String ? v.trim() : fallback;
      return s.length > max ? s.substring(0, max) : s;
    }

    return Transaction(
      title: str(item['title'], ''),
      amount: amount.toDouble(),
      date: date,
      category: str(item['category'], 'Outros', 60),
      type: type as String,
      isRecurring: item['is_recurring'] == true,
      recurrenceFrequency: str(item['recurrence_frequency'], 'monthly', 20),
      description: str(item['description'], '', 1000),
    );
  }

  /// Data no formato yyyy-MM-dd, rejeitando datas inexistentes (2026-13-45).
  static DateTime? _parseDateStrict(dynamic value) {
    if (value is! String) return null;
    try {
      final d = _dateFormat.parseStrict(value);
      if (d.year < 1900 || d.year > 2200) return null;
      return d;
    } catch (_) {
      return null;
    }
  }
}

/// Resultado de uma importação: transações válidas e quantas foram ignoradas.
class ImportResult {
  final List<Transaction> transactions;
  final int skipped;
  const ImportResult(this.transactions, this.skipped);
}
