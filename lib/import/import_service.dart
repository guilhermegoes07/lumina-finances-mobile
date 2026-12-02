import 'dart:convert';
import 'dart:io';

import '../finance/import_history.dart';
import '../models/transaction.dart';
import '../screens/import/review_screen.dart';
import 'category_suggester.dart';
import 'csv_parser.dart';
import 'fingerprint.dart';
import 'installments.dart';
import 'ofx_parser.dart';
import 'reconciliation.dart';
import 'statement_model.dart';
import 'statement_parse_exception.dart';
import 'bank_profiles.dart';

/// Extração de texto com posição (PDF com texto / OCR no aparelho).
typedef FragmentSource = Future<List<TextFragment>> Function(String path,
    {String? password});

/// Tipo de arquivo pelo nome.
enum ImportFileKind { ofx, csv, pdf, image, unknown }

ImportFileKind importKindOf(String path) {
  final ext = path.toLowerCase().split('.').last;
  return switch (ext) {
    'ofx' || 'qfx' => ImportFileKind.ofx,
    'csv' || 'tsv' || 'txt' => ImportFileKind.csv,
    'pdf' => ImportFileKind.pdf,
    'jpg' || 'jpeg' || 'png' || 'heic' || 'heif' || 'webp' => ImportFileKind.image,
    _ => ImportFileKind.unknown,
  };
}

/// Texto de CSV: UTF-8 (com ou sem BOM), senão Latin-1 (planilhas do Excel).
String decodeCsvBytes(List<int> bytes) {
  var b = bytes;
  if (b.length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF) {
    b = b.sublist(3);
  }
  try {
    return utf8.decode(b);
  } on FormatException {
    return latin1.decode(b);
  }
}

/// Chave do mapeamento de colunas guardado: o cabeçalho normalizado.
String csvHeaderKey(String text) {
  final rows = CsvParser.parseRows(text);
  if (rows.isEmpty) return '';
  return rows.first.map((c) => c.trim().toLowerCase()).join('|');
}

/// Liga os leitores ao app: lê o arquivo, guarda o que foi aprendido.
class ImportService {
  ImportService({this.pdfText, this.imageText});

  final FragmentSource? pdfText;
  final FragmentSource? imageText;

  static const csvMappingsName = 'csvMappings';
  static const categoryRulesName = 'categoryRules';

  /// Lê o arquivo. CSV sem colunas reconhecidas lança
  /// [StatementParseException]; a tela pede as colunas e chama [parseCsv].
  Future<ParsedStatement> parseFile(String path, {String? password}) async {
    switch (importKindOf(path)) {
      case ImportFileKind.ofx:
        return OfxParser.parse(decodeOfxBytes(await File(path).readAsBytes()));
      case ImportFileKind.csv:
        final text = decodeCsvBytes(await File(path).readAsBytes());
        return parseCsv(text, mapping: await savedCsvMapping(text));
      case ImportFileKind.pdf:
        final src = pdfText;
        if (src == null) {
          throw const StatementParseException(
              'Leitura de PDF não disponível neste aparelho.');
        }
        final frags = await src(path, password: password);
        final ocr = frags.any((f) => f.confidence < 1.0);
        return _fromText(frags, ocr ? StatementSource.ocr : StatementSource.pdfText);
      case ImportFileKind.image:
        final src = imageText;
        if (src == null) {
          throw const StatementParseException(
              'Leitura de imagem não disponível neste aparelho.');
        }
        return _fromText(await src(path), StatementSource.ocr);
      case ImportFileKind.unknown:
        throw const StatementParseException(
            'Formato não suportado. Use OFX, CSV, PDF ou uma foto do extrato.');
    }
  }

  ParsedStatement _fromText(List<TextFragment> frags, StatementSource source) {
    if (frags.isEmpty) {
      throw const StatementParseException(
          'Não encontrei texto no arquivo. Tente uma foto mais nítida.');
    }
    final s = parseStatementText(frags, source: source);
    if (s.entries.isEmpty) {
      throw const StatementParseException(
          'Li o arquivo, mas não achei movimentos com data e valor.');
    }
    return s;
  }

  ParsedStatement parseCsv(String text, {CsvColumnMapping? mapping}) =>
      CsvParser.parse(text, mapping: mapping);

  static Future<CsvColumnMapping?> savedCsvMapping(String text) async {
    final all = await UserPrefsJson.read(csvMappingsName);
    if (all is! Map) return null;
    final m = all[csvHeaderKey(text)];
    if (m is! Map) return null;
    try {
      return CsvColumnMapping.fromJson(Map<String, Object?>.from(m));
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveCsvMapping(String text, CsvColumnMapping m) async {
    final raw = await UserPrefsJson.read(csvMappingsName);
    final all = raw is Map ? Map<String, Object?>.from(raw) : <String, Object?>{};
    all[csvHeaderKey(text)] = m.toJson();
    await UserPrefsJson.write(csvMappingsName, all);
  }

  static Future<CategorySuggester> loadSuggester() async {
    final raw = await UserPrefsJson.read(categoryRulesName);
    if (raw is Map) {
      try {
        return CategorySuggester.fromJson(Map<String, Object?>.from(raw));
      } catch (_) {}
    }
    return CategorySuggester();
  }

  /// O usuário corrigiu a categoria de um lançamento importado: as próximas
  /// importações com a mesma descrição já vêm nessa categoria.
  static Future<void> learnCategory(String description, String category) async {
    if (description.trim().isEmpty) return;
    final s = await loadSuggester();
    s.learn(description, category);
    await UserPrefsJson.write(categoryRulesName, s.toJson());
  }

  /// Ganchos da tela de revisão com os leitores de verdade.
  static Future<ReviewHooks> reviewHooks() async {
    final suggester = await loadSuggester();
    return ReviewHooks(
      suggestCategory: suggester.suggest,
      isDuplicate: (e, t) => isLikelyDuplicate(
          e,
          ParsedEntry(
            date: t.date,
            description: t.title.isEmpty ? t.description : t.title,
            amount: t.signedAmount,
          )),
      futureInstallments: futureInstallments,
      reconcile: (s) {
        final r = reconcile(s);
        return r.checked ? r.difference : null;
      },
      learn: (desc, cat) async {
        suggester.learn(desc, cat);
        await UserPrefsJson.write(categoryRulesName, suggester.toJson());
      },
    );
  }
}

/// Converte o que o usuário digitou na tela de revisão em lançamento.
Transaction transactionFromEntry(ParsedEntry e,
        {required String category, String source = 'import', String? accountId}) =>
    Transaction(
      title: e.description,
      amount: e.amount.abs(),
      date: DateTime(e.date.year, e.date.month, e.date.day),
      category: category,
      type: e.isIncome ? 'income' : 'expense',
      source: source,
      externalId: e.externalId,
      accountId: accountId,
    );

/// Serviço usado pelo app. A extração de PDF/foto é ligada em [appImportService].
ImportService Function() appImportService = () => ImportService();
