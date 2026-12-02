import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

import 'package:lumina_finances/import/import_service.dart';
import 'package:lumina_finances/import/statement_model.dart';
import 'package:lumina_finances/import/text_extraction.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('PDF com texto vira extrato com movimentos (pdfrx real + leitor)',
      () async {
    final ex = DeviceTextExtractor(
      channel: const MethodChannel('teste/sem-ocr'),
      initializePdf: () => pdfrxInitialize(tmpPath: Directory.systemTemp.path),
      ocrSupported: false,
    );
    final service = ImportService(
      pdfText: (p, {password}) => ex.fromPdf(p, password: password),
    );
    final s = await service.parseFile('test/import/fixtures/extrato_texto.pdf');
    expect(s.source, StatementSource.pdfText);
    expect(s.entries, isNotEmpty);
    expect(s.entries.map((e) => e.amount), [250.0, -189.9, -342.15]);
    expect(s.entries.first.date, DateTime(2026, 11, 3));
  });

  test('PDF com senha sem a senha pede a senha', () async {
    final ex = DeviceTextExtractor(
      channel: const MethodChannel('teste/sem-ocr'),
      initializePdf: () => pdfrxInitialize(tmpPath: Directory.systemTemp.path),
      ocrSupported: false,
    );
    final service = ImportService(
      pdfText: (p, {password}) => ex.fromPdf(p, password: password),
    );
    await expectLater(
      service.parseFile('test/import/fixtures/extrato_senha.pdf'),
      throwsA(isA<TextExtractionException>()
          .having((e) => e.needsPassword, 'needsPassword', isTrue)),
    );
    final s = await service.parseFile('test/import/fixtures/extrato_senha.pdf',
        password: '1234');
    expect(s.entries, isNotEmpty);
  });
}
