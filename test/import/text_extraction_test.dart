import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/import/statement_model.dart';
import 'package:lumina_finances/import/text_extraction.dart';
import 'package:pdf/pdf.dart' as pdfgen;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';

// Fixtures (dados fictícios) geradas por tool/ocr_fixtures.swift:
// extrato_texto.pdf (A4, texto embutido) e extrato_senha.pdf (senha "1234").
const _fixtures = 'test/import/fixtures';

const _channel = MethodChannel(ocrChannelName);

DeviceTextExtractor _extractor({bool ocr = true}) => DeviceTextExtractor(
      channel: _channel,
      // Versão Dart pura do init: a do Flutter pede path_provider (plugin).
      initializePdf: () => pdfrxInitialize(tmpPath: Directory.systemTemp.path),
      ocrSupported: ocr,
    );

TextFragment _word(List<TextFragment> fs, String text) =>
    fs.firstWhere((f) => f.text == text, orElse: () => fail('sem "$text" em $fs'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(_channel, null));

  group('pdfRectToNormalized (PDF → contrato)', () {
    // Página A4 retrato: 595 x 842 pt, origem do PDF embaixo-esquerda.
    test('sem rotação: inverte o eixo y e normaliza', () {
      final n = pdfRectToNormalized(
        left: 59.5,
        top: 842 - 84.2, // 10% abaixo do topo
        right: 119,
        bottom: 842 - 168.4, // 20% abaixo do topo
        pageWidth: 595,
        pageHeight: 842,
      );
      expect(n.left, closeTo(0.1, 1e-9));
      expect(n.right, closeTo(0.2, 1e-9));
      expect(n.top, closeTo(0.1, 1e-9));
      expect(n.bottom, closeTo(0.2, 1e-9));
    });

    test('canto superior esquerdo do PDF vira (0,0)', () {
      final n = pdfRectToNormalized(
        left: 0,
        top: 842,
        right: 10,
        bottom: 832,
        pageWidth: 595,
        pageHeight: 842,
      );
      expect(n.left, 0);
      expect(n.top, 0);
    });

    test('página girada 90° (horário): topo-esquerda original vai para a direita',
        () {
      // Página física retrato 595x842 exibida deitada: 842 x 595.
      // Caixa colada no canto superior esquerdo da página sem rotação.
      final n = pdfRectToNormalized(
        left: 0,
        top: 842,
        right: 100,
        bottom: 822,
        pageWidth: 842,
        pageHeight: 595,
        rotationQuarterTurns: 1,
      );
      // Após girar 90° horário, o canto sup. esquerdo vira o sup. direito.
      expect(n.right, closeTo(1.0, 1e-9));
      expect(n.left, closeTo(822 / 842, 1e-9));
      expect(n.top, closeTo(0, 1e-9));
      expect(n.bottom, closeTo(100 / 595, 1e-9));
    });

    test('página girada 180°: vira de cabeça para baixo', () {
      final n = pdfRectToNormalized(
        left: 0,
        top: 842,
        right: 100,
        bottom: 822,
        pageWidth: 595,
        pageHeight: 842,
        rotationQuarterTurns: 2,
      );
      expect(n.left, closeTo((595 - 100) / 595, 1e-9));
      expect(n.right, closeTo(1.0, 1e-9));
      expect(n.top, closeTo(1 - 20 / 842, 1e-9));
      expect(n.bottom, closeTo(1.0, 1e-9));
    });

    test('página girada 270°: topo-esquerda original vai para baixo-esquerda',
        () {
      final n = pdfRectToNormalized(
        left: 0,
        top: 842,
        right: 100,
        bottom: 822,
        pageWidth: 842,
        pageHeight: 595,
        rotationQuarterTurns: 3,
      );
      expect(n.left, closeTo(0, 1e-9));
      expect(n.right, closeTo(20 / 842, 1e-9));
      expect(n.bottom, closeTo(1.0, 1e-9));
      expect(n.top, closeTo(1 - 100 / 595, 1e-9));
    });

    test('caixa fora da página é cortada em 0..1', () {
      final n = pdfRectToNormalized(
        left: -10,
        top: 900,
        right: 700,
        bottom: -5,
        pageWidth: 595,
        pageHeight: 842,
      );
      expect([n.left, n.top, n.right, n.bottom], [0, 0, 1, 1]);
    });
  });

  group('fragmentsFromPdfWords', () {
    test('ignora palavra vazia, põe page e confiança 1.0', () {
      final fs = fragmentsFromPdfWords(
        const [
          PdfWord('PIX', 40, 800, 60, 790),
          PdfWord('  ', 60, 800, 64, 790),
        ],
        page: 3,
        pageWidth: 595,
        pageHeight: 842,
      );
      expect(fs, hasLength(1));
      expect(fs.single.page, 3);
      expect(fs.single.confidence, 1.0);
      expect(fs.single.top, closeTo(42 / 842, 1e-9));
    });
  });

  group('fragmentsFromChannel (resposta nativa)', () {
    test('mantém coordenadas, adiciona page, corrige caixa invertida', () {
      final fs = fragmentsFromChannel([
        {
          'text': ' 1.500,00 ',
          'left': 0.7,
          'top': 0.2,
          'right': 0.8,
          'bottom': 0.22,
          'confidence': 0.5,
        },
        {'text': 'X', 'left': 0.5, 'top': 0.6, 'right': 0.4, 'bottom': 0.5},
        {'text': '', 'left': 0, 'top': 0, 'right': 1, 'bottom': 1},
        {'text': 'sem caixa'},
        'lixo',
        null,
      ], page: 2);
      expect(fs, hasLength(2));
      expect(fs[0].text, '1.500,00');
      expect(fs[0].page, 2);
      expect(fs[0].confidence, 0.5);
      expect(fs[0].left, 0.7);
      expect(fs[0].bottom, 0.22);
      expect(fs[1].left, 0.4);
      expect(fs[1].right, 0.5);
      expect(fs[1].top, 0.5);
      expect(fs[1].bottom, 0.6);
      expect(fs[1].confidence, 1.0, reason: 'sem confiança → 1.0');
    });

    test('valores fora de 0..1 são cortados', () {
      final fs = fragmentsFromChannel([
        {'text': 'a', 'left': -0.1, 'top': 0, 'right': 1.3, 'bottom': 2},
      ], page: 1);
      expect(fs.single.left, 0);
      expect(fs.single.right, 1);
      expect(fs.single.bottom, 1);
    });
  });

  group('fromImage (canal mockado)', () {
    late File img;
    setUp(() async {
      final dir = await Directory.systemTemp.createTemp('ocr_test_');
      img = File('${dir.path}/foto.png')..writeAsBytesSync([1, 2, 3]);
      addTearDown(() => dir.delete(recursive: true));
    });

    test('envia path, devolve fragmentos na página 1', () async {
      MethodCall? call;
      messenger.setMockMethodCallHandler(_channel, (c) async {
        call = c;
        return [
          {
            'text': 'SALDO',
            'left': 0.1,
            'top': 0.3,
            'right': 0.2,
            'bottom': 0.32,
            'confidence': 0.9,
          },
        ];
      });
      final fs = await _extractor().fromImage(img.path);
      expect(call!.method, 'recognize');
      expect(call!.arguments, {'path': img.path});
      expect(fs.single.text, 'SALDO');
      expect(fs.single.page, 1);
      expect(fs.single.confidence, 0.9);
    });

    test('sem plugin (MissingPluginException) → ocrUnavailable', () async {
      // Nenhum handler registrado: o canal responde "não implementado".
      await expectLater(
        _extractor().fromImage(img.path),
        throwsA(isA<TextExtractionException>()
            .having((e) => e.kind, 'kind', TextExtractionError.ocrUnavailable)
            .having((e) => e.message, 'message',
                'Leitura de imagem não disponível neste aparelho.')),
      );
    });

    test('plataforma sem OCR nem chama o canal', () async {
      var called = false;
      messenger.setMockMethodCallHandler(_channel, (c) async {
        called = true;
        return [];
      });
      await expectLater(
        _extractor(ocr: false).fromImage(img.path),
        throwsA(isA<TextExtractionException>().having(
            (e) => e.kind, 'kind', TextExtractionError.ocrUnavailable)),
      );
      expect(called, isFalse);
    });

    test('erro nativo vira exceção tipada com mensagem amigável', () async {
      messenger.setMockMethodCallHandler(_channel, (c) async {
        throw PlatformException(code: 'unreadable_image', message: 'CGImage nil');
      });
      await expectLater(
        _extractor().fromImage(img.path),
        throwsA(isA<TextExtractionException>()
            .having((e) => e.kind, 'kind', TextExtractionError.unreadableFile)
            .having((e) => e.toString(), 'toString',
                isNot(contains('CGImage')))),
      );

      messenger.setMockMethodCallHandler(_channel, (c) async {
        throw PlatformException(code: 'ocr_failed', message: 'Vision error 9');
      });
      await expectLater(
        _extractor().fromImage(img.path),
        throwsA(isA<TextExtractionException>()
            .having((e) => e.kind, 'kind', TextExtractionError.ocrFailed)),
      );
    });

    test('arquivo inexistente → fileNotFound', () async {
      await expectLater(
        _extractor().fromImage('/nao/existe.png'),
        throwsA(isA<TextExtractionException>().having(
            (e) => e.kind, 'kind', TextExtractionError.fileNotFound)),
      );
    });
  });

  group('fromPdf (pdfrx de verdade)', () {
    test('PDF com texto: palavras com posição no contrato', () async {
      // Se cair no OCR, o teste falha: canal sem handler.
      final fs = await _extractor().fromPdf('$_fixtures/extrato_texto.pdf');
      expect(fs, isNotEmpty);
      expect(fs.every((f) => f.page == 1 && f.confidence == 1.0), isTrue);

      // tool/ocr_fixtures.swift: colunas em x = 40, 140 e 460 pt de 595;
      // cabeçalho "DATA" com linha de base a 108 pt do topo de 842.
      final data = _word(fs, 'DATA');
      expect(data.left, closeTo(40 / 595, 0.005));
      expect(data.bottom, closeTo(108 / 842, 0.01));
      expect(data.top, lessThan(data.bottom));

      final desc = _word(fs, 'DESCRICAO');
      expect(desc.left, closeTo(140 / 595, 0.005));
      expect(desc.centerY, closeTo(data.centerY, 0.002), reason: 'mesma linha');

      final valor = _word(fs, '-189,90');
      expect(valor.left, closeTo(460 / 595, 0.005));
      final boleto = _word(fs, 'BOLETO');
      expect(valor.centerY, closeTo(boleto.centerY, 0.002));
      // Linhas de cima têm top menor (origem no topo).
      expect(_word(fs, 'ANTERIOR').top, lessThan(boleto.top));

      for (final f in fs) {
        for (final v in [f.left, f.top, f.right, f.bottom]) {
          expect(v, inInclusiveRange(0, 1));
        }
        expect(f.left, lessThanOrEqualTo(f.right));
      }
    });

    test('PDF com senha: sem senha pede a senha', () async {
      await expectLater(
        _extractor().fromPdf('$_fixtures/extrato_senha.pdf'),
        throwsA(isA<TextExtractionException>()
            .having((e) => e.kind, 'kind', TextExtractionError.passwordRequired)
            .having((e) => e.needsPassword, 'needsPassword', isTrue)
            .having((e) => e.message, 'message', contains('senha'))),
      );
    });

    test('PDF com senha: senha errada → wrongPassword (sem laço)', () async {
      await expectLater(
        _extractor().fromPdf('$_fixtures/extrato_senha.pdf', password: '9999'),
        throwsA(isA<TextExtractionException>().having(
            (e) => e.kind, 'kind', TextExtractionError.wrongPassword)),
      );
    });

    test('PDF com senha: senha certa lê o texto', () async {
      final fs = await _extractor()
          .fromPdf('$_fixtures/extrato_senha.pdf', password: '1234');
      expect(fs.map((f) => f.text), containsAll(['SALDO', 'FINAL', '1.217,95']));
    });

    test('arquivo que não é PDF → unreadableFile', () async {
      final dir = await Directory.systemTemp.createTemp('ocr_test_');
      addTearDown(() => dir.delete(recursive: true));
      final f = File('${dir.path}/x.pdf')..writeAsStringSync('não sou pdf');
      await expectLater(
        _extractor().fromPdf(f.path),
        throwsA(isA<TextExtractionException>().having(
            (e) => e.kind, 'kind', TextExtractionError.unreadableFile)),
      );
    });

    group('página escaneada (sem texto)', () {
      late String pdfPath;
      setUp(() async {
        final dir = await Directory.systemTemp.createTemp('ocr_test_');
        addTearDown(() => dir.delete(recursive: true));
        // 2 páginas: 1ª com texto, 2ª só imagem (cinza 8x8).
        final doc = pw.Document();
        doc.addPage(pw.Page(
          pageFormat: pdfgen.PdfPageFormat.a4,
          build: (_) => pw.Text(
              'Extrato de conta corrente - pagina com texto suficiente para nao ir ao OCR'),
        ));
        final pixels = Uint8List(8 * 8 * 4)..fillRange(0, 8 * 8 * 4, 0x80);
        doc.addPage(pw.Page(
          pageFormat: pdfgen.PdfPageFormat.a4,
          build: (_) =>
              pw.Image(pw.RawImage(bytes: pixels, width: 8, height: 8)),
        ));
        pdfPath = '${dir.path}/escaneado.pdf';
        File(pdfPath).writeAsBytesSync(await doc.save());
      });

      test('vai para o OCR com PNG temporário, que é apagado depois', () async {
        String? sentPath;
        var existedDuringCall = false;
        var isPng = false;
        messenger.setMockMethodCallHandler(_channel, (c) async {
          sentPath = (c.arguments as Map)['path'] as String;
          final f = File(sentPath!);
          existedDuringCall = f.existsSync();
          final head = f.readAsBytesSync().take(4).toList();
          isPng = head.length == 4 &&
              head[0] == 0x89 &&
              head[1] == 0x50 &&
              head[2] == 0x4E &&
              head[3] == 0x47;
          return [
            {
              'text': 'ESCANEADO',
              'left': 0.1,
              'top': 0.1,
              'right': 0.3,
              'bottom': 0.12,
              'confidence': 0.8,
            },
          ];
        });
        final fs = await _extractor().fromPdf(pdfPath);
        final p1 = fs.where((f) => f.page == 1).toList();
        final p2 = fs.where((f) => f.page == 2).toList();
        expect(p1.map((f) => f.text), contains('Extrato'));
        expect(p2.single.text, 'ESCANEADO');
        expect(p2.single.confidence, 0.8);
        expect(existedDuringCall, isTrue);
        expect(isPng, isTrue);
        expect(File(sentPath!).existsSync(), isFalse,
            reason: 'imagem da página não pode ficar no disco');
      });

      test('PNG temporário é apagado mesmo se o OCR falhar', () async {
        String? sentPath;
        messenger.setMockMethodCallHandler(_channel, (c) async {
          sentPath = (c.arguments as Map)['path'] as String;
          throw PlatformException(code: 'ocr_failed');
        });
        await expectLater(
          _extractor().fromPdf(pdfPath),
          throwsA(isA<TextExtractionException>().having(
              (e) => e.kind, 'kind', TextExtractionError.ocrFailed)),
        );
        expect(sentPath, isNotNull);
        expect(File(sentPath!).existsSync(), isFalse);
      });

      test('sem OCR na plataforma: erro claro', () async {
        await expectLater(
          _extractor(ocr: false).fromPdf(pdfPath),
          throwsA(isA<TextExtractionException>().having(
              (e) => e.kind, 'kind', TextExtractionError.ocrUnavailable)),
        );
      });
    });
  });
}
