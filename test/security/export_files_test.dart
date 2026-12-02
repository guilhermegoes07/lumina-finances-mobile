import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:lumina_finances/models/transaction.dart';
import 'package:lumina_finances/services/export_import_service.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('lumina_export_'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('importação recusa arquivo acima de 10 MB sem ler o conteúdo', () async {
    final f = File('${dir.path}/grande.json');
    final raf = f.openSync(mode: FileMode.write);
    raf.truncateSync(ExportImportService.maxImportBytes + 1);
    raf.closeSync();
    await expectLater(
        ExportImportService.importTransactions(f), throwsFormatException);

    final ok = File('${dir.path}/ok.json')
      ..writeAsStringSync(ExportImportService.buildExportJson([
        Transaction(
            title: 'Mercado',
            amount: 10,
            date: DateTime(2026, 11, 1),
            category: 'Alimentação',
            type: 'expense'),
      ]));
    final r = await ExportImportService.importTransactions(ok);
    expect(r.transactions.single.title, 'Mercado');
  });

  test('limpeza apaga extratos e PDFs antigos do app e mais nada', () async {
    for (final n in [
      'extrato_lumina_20261101_101010.json',
      'lumina_finances_20261101_101010.pdf',
      'lumina_finances_metas_20261101_101010.pdf',
      'outro.json',
      'notas.pdf',
    ]) {
      File('${dir.path}/$n').writeAsStringSync('x');
    }
    await ExportImportService.cleanupOldExports(dirs: [dir]);
    expect(dir.listSync().map((e) => e.uri.pathSegments.last).toSet(),
        {'outro.json', 'notas.pdf'});
  });

  test('arquivo temporário para compartilhar fica no diretório temporário e '
      'é apagado depois', () async {
    File? seen;
    await ExportImportService.withTempExport(
      [],
      tempDir: dir,
      use: (f) async {
        seen = f;
        expect(f.existsSync(), isTrue);
        expect(f.path.startsWith(dir.path), isTrue);
      },
    );
    expect(seen!.existsSync(), isFalse);

    // apaga mesmo se o compartilhamento falhar
    await expectLater(
      ExportImportService.withTempExport([], tempDir: dir, use: (f) async {
        seen = f;
        throw StateError('share falhou');
      }),
      throwsStateError,
    );
    expect(seen!.existsSync(), isFalse);
  });
}
