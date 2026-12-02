import 'dart:io';
import 'dart:convert';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import '../models/transaction.dart';

class ExportImportService {
  static final _dateFormat = DateFormat('yyyy-MM-dd');

  /// Exporta as transações para um arquivo JSON
  static Future<File> exportTransactions({
    required List<Transaction> transactions,
    String? fileName,
  }) async {
    try {
      // Obter o diretório apropriado
      Directory? directory;
      
      if (Platform.isAndroid) {
        // Para Android, tentar primeiro o diretório externo de downloads
        try {
          // Tentar a pasta pública de Downloads
          final possiblePaths = [
            '/storage/emulated/0/Download',
            '/storage/emulated/0/Downloads',
          ];
          
          for (var path in possiblePaths) {
            final dir = Directory(path);
            if (await dir.exists()) {
              directory = dir;
              break;
            }
          }
          
          // Se não encontrou, usar o diretório de documentos externos
          if (directory == null) {
            directory = await getExternalStorageDirectory();
            if (directory != null) {
              // Criar subpasta "Lumina" dentro do diretório do app
              directory = Directory('${directory.path}/Extratos');
              if (!await directory.exists()) {
                await directory.create(recursive: true);
              }
            }
          }
        } catch (e) {
          // Fallback para diretório de documentos do app
          directory = await getApplicationDocumentsDirectory();
        }
      } else if (Platform.isIOS) {
        // Para iOS, usar o diretório de documentos
        directory = await getApplicationDocumentsDirectory();
      } else {
        // Para outras plataformas, usar documentos
        directory = await getApplicationDocumentsDirectory();
      }
      
      if (directory == null) {
        throw Exception('Não foi possível acessar o diretório de armazenamento');
      }
      
      // Criar nome do arquivo se não fornecido
      final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final defaultFileName = 'extrato_lumina_$timestamp.json';
      final actualFileName = fileName ?? defaultFileName;
      
      // Criar o arquivo
      final file = File('${directory.path}/$actualFileName');
      
      // Preparar dados para exportação
      final exportData = {
        'app': 'Lumina Finances',
        'version': '1.0.0',
        'export_date': DateTime.now().toIso8601String(),
        'total_transactions': transactions.length,
        'transactions': transactions.map((transaction) => {
          'id': transaction.id,
          'title': transaction.title,
          'amount': transaction.amount,
          'date': _dateFormat.format(transaction.date),
          'category': transaction.category,
          'type': transaction.type,
          'is_recurring': transaction.isRecurring,
          'recurrence_frequency': transaction.recurrenceFrequency,
          'description': transaction.description,
        }).toList(),
      };
      
      // Escrever o JSON no arquivo
      final jsonString = JsonEncoder.withIndent('  ').convert(exportData);
      await file.writeAsString(jsonString);
      
      return file;
    } catch (e) {
      throw Exception('Erro ao exportar transações: $e');
    }
  }

  /// Importa transações de um arquivo JSON exportado pelo app.
  static Future<ImportResult> importTransactions(File file) async {
    if (!await file.exists()) {
      throw const FormatException('Arquivo não encontrado');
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

  /// Valida se um arquivo JSON é um extrato válido
  static Future<bool> validateImportFile(File file) async {
    try {
      if (!await file.exists()) {
        return false;
      }
      
      final jsonString = await file.readAsString();
      final Map<String, dynamic> data = jsonDecode(jsonString);
      
      // Verificações básicas
      if (data['app'] != 'Lumina Finances') {
        return false;
      }
      
      if (data['transactions'] == null || data['transactions'] is! List) {
        return false;
      }
      
      // Verificar se pelo menos uma transação tem os campos obrigatórios
      final List<dynamic> transactions = data['transactions'];
      if (transactions.isNotEmpty) {
        final firstTransaction = transactions.first;
        if (firstTransaction['title'] == null ||
            firstTransaction['amount'] == null ||
            firstTransaction['date'] == null ||
            firstTransaction['type'] == null) {
          return false;
        }
      }
      
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Obter estatísticas do arquivo de importação
  static Future<Map<String, dynamic>> getImportStatistics(File file) async {
    try {
      if (!await file.exists()) {
        throw Exception('Arquivo não encontrado');
      }
      
      final jsonString = await file.readAsString();
      final Map<String, dynamic> data = jsonDecode(jsonString);
      
      final List<dynamic> transactions = data['transactions'] ?? [];
      
      double totalIncome = 0.0;
      double totalExpense = 0.0;
      int incomeCount = 0;
      int expenseCount = 0;
      
      for (var transaction in transactions) {
        final amount = (transaction['amount'] ?? 0.0).toDouble();
        final type = transaction['type'] ?? 'expense';
        
        if (type == 'income') {
          totalIncome += amount;
          incomeCount++;
        } else {
          totalExpense += amount;
          expenseCount++;
        }
      }
      
      return {
        'total_transactions': transactions.length,
        'total_income': totalIncome,
        'total_expense': totalExpense,
        'income_count': incomeCount,
        'expense_count': expenseCount,
        'export_date': data['export_date'],
        'app_version': data['version'],
      };
    } catch (e) {
      throw Exception('Erro ao obter estatísticas: $e');
    }
  }
}

/// Resultado de uma importação: transações válidas e quantas foram ignoradas.
class ImportResult {
  final List<Transaction> transactions;
  final int skipped;
  const ImportResult(this.transactions, this.skipped);
}
