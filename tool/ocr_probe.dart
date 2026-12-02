// Sonda manual da extração de texto no aparelho (não entra no app).
//
// Lê os arquivos de uma pasta e imprime os fragmentos. No macOS o app roda em
// sandbox: a pasta precisa estar dentro do container do app, por exemplo
//   ~/Library/Containers/br.com.lumina.luminaFinances/Data/tmp/ocr_probe
// (gere os arquivos com `swift tool/ocr_fixtures.swift <pasta>`).
//
//   flutter run -d macos -t tool/ocr_probe.dart \
//     --dart-define=OCR_DIR=<pasta> --dart-define=OCR_PDF_PASSWORD=1234
//
// Sai sozinho ao terminar.

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:lumina_finances/import/text_extraction.dart';

const _dir = String.fromEnvironment('OCR_DIR');
const _password = String.fromEnvironment('OCR_PDF_PASSWORD');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final extractor = DeviceTextExtractor();
  final files = Directory(_dir.isEmpty ? Directory.systemTemp.path : _dir)
      .listSync()
      .whereType<File>()
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    final name = f.uri.pathSegments.last;
    final isPdf = name.toLowerCase().endsWith('.pdf');
    final sw = Stopwatch()..start();
    try {
      final fs = isPdf
          ? await extractor.fromPdf(f.path)
          : await extractor.fromImage(f.path);
      debugPrint('== $name: ${fs.length} fragmentos em ${sw.elapsedMilliseconds} ms');
      for (final x in fs) {
        debugPrint('  p${x.page} '
            'L${x.left.toStringAsFixed(3)} T${x.top.toStringAsFixed(3)} '
            'R${x.right.toStringAsFixed(3)} B${x.bottom.toStringAsFixed(3)} '
            'c${x.confidence.toStringAsFixed(2)} "${x.text}"');
      }
    } on TextExtractionException catch (e) {
      debugPrint('== $name: ${e.kind.name}: ${e.message}');
      if (e.needsPassword && _password.isNotEmpty) {
        final fs = await extractor.fromPdf(f.path, password: _password);
        debugPrint('   com senha: ${fs.length} fragmentos; '
            '${fs.take(8).map((x) => x.text).join(' ')} ...');
      }
    }
  }
  debugPrint('OCR_PROBE_FIM');
  exit(0);
}
