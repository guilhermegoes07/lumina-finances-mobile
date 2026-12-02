// Extração de texto com posição a partir de PDF e imagem, só no aparelho.
//
// - PDF com camada de texto: pdfrx (PDFium embutido), palavra a palavra.
// - Página sem texto (escaneada) e imagem (foto/print): OCR nativo pelo canal
//   `lumina/ocr` (Apple Vision no iOS/macOS, ML Kit embutido no Android).
//
// Nada vai para a rede. A saída segue o contrato de [TextFragment]:
// coordenadas 0..1, origem no canto superior esquerdo da página, uma entrada
// por PALAVRA, na ordem de leitura do motor (o parser agrupa por linha via
// `centerY` e por coluna via `left`).

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';

import 'statement_model.dart';

/// Motivo da falha, para a tela decidir o que fazer (ex.: pedir senha).
enum TextExtractionError {
  /// PDF protegido e nenhuma senha informada.
  passwordRequired,

  /// Senha informada não abre o PDF.
  wrongPassword,

  /// Arquivo não existe ou o app não tem permissão de ler.
  fileNotFound,

  /// PDF corrompido ou imagem em formato que o aparelho não lê.
  unreadableFile,

  /// Plataforma sem OCR (Windows, Linux, web, testes).
  ocrUnavailable,

  /// O OCR rodou e falhou.
  ocrFailed,
}

/// Falha de extração com mensagem pronta para mostrar ao usuário (pt-BR).
///
/// [cause] guarda o erro técnico para log; nunca mostrar ao usuário.
class TextExtractionException implements Exception {
  final TextExtractionError kind;
  final String message;
  final Object? cause;

  const TextExtractionException(this.kind, this.message, {this.cause});

  bool get needsPassword =>
      kind == TextExtractionError.passwordRequired ||
      kind == TextExtractionError.wrongPassword;

  @override
  String toString() => message;
}

abstract class TextExtractor {
  /// Foto ou print (jpg, png, heic). Todos os fragmentos saem com page = 1.
  Future<List<TextFragment>> fromImage(String path);

  /// PDF. Páginas numeradas a partir de 1. Páginas sem texto passam pelo OCR.
  Future<List<TextFragment>> fromPdf(String path, {String? password});
}

/// Nome do canal registrado pelo plugin `packages/lumina_ocr`.
const String ocrChannelName = 'lumina/ocr';

/// Página com menos caracteres visíveis que isso é tratada como escaneada e
/// vai para o OCR. Uma página de extrato real tem centenas; uma página
/// escaneada costuma ter zero ou só um carimbo/rodapé. Errar para o lado do
/// OCR só custa tempo (uma página quase vazia é lida igual).
const int minTextCharsPerPage = 40;

/// Resolução da página renderizada para OCR (~200 dpi).
const double ocrRenderDpi = 200;

/// Teto do maior lado da imagem renderizada, para não estourar memória em
/// páginas grandes (A3, plantas).
const int ocrMaxRenderSide = 3000;

class DeviceTextExtractor implements TextExtractor {
  DeviceTextExtractor({
    MethodChannel? channel,
    Future<void> Function()? initializePdf,
    bool? ocrSupported,
  })  : _channel = channel ?? const MethodChannel(ocrChannelName),
        _initializePdf = initializePdf ?? pdfrxFlutterInitialize,
        _ocrSupported = ocrSupported ?? _platformHasOcr();

  final MethodChannel _channel;
  final Future<void> Function() _initializePdf;
  final bool _ocrSupported;

  static bool _platformHasOcr() =>
      !kIsWeb && (Platform.isIOS || Platform.isMacOS || Platform.isAndroid);

  @override
  Future<List<TextFragment>> fromImage(String path) async {
    if (!File(path).existsSync()) throw _notFound();
    return _recognize(path, page: 1);
  }

  @override
  Future<List<TextFragment>> fromPdf(String path, {String? password}) async {
    if (!File(path).existsSync()) throw _notFound();
    await _initializePdf();

    final PdfDocument doc;
    try {
      // O provider entrega a senha uma única vez: o pdfrx chama de novo a cada
      // senha errada, e devolver a mesma senha prenderia num laço.
      var delivered = false;
      doc = await PdfDocument.openFile(
        path,
        passwordProvider: password == null
            ? null
            : () {
                if (delivered) return null;
                delivered = true;
                return password;
              },
      );
    } on PdfPasswordException catch (e) {
      throw password == null
          ? TextExtractionException(
              TextExtractionError.passwordRequired,
              'Este PDF é protegido por senha. Digite a senha do extrato para '
              'continuar.',
              cause: e,
            )
          : TextExtractionException(
              TextExtractionError.wrongPassword,
              'Senha incorreta. Confira e tente de novo.',
              cause: e,
            );
    } on PdfException catch (e) {
      throw TextExtractionException(
        TextExtractionError.unreadableFile,
        'Não foi possível abrir este PDF. O arquivo pode estar corrompido ou '
        'não ser um PDF.',
        cause: e,
      );
    } on FileSystemException catch (e) {
      throw _notFound(e);
    }

    try {
      final out = <TextFragment>[];
      for (final page in doc.pages) {
        final words = await _pdfWords(page);
        final visible =
            words.fold<int>(0, (n, w) => n + w.text.trim().length);
        if (visible >= minTextCharsPerPage) {
          out.addAll(fragmentsFromPdfWords(
            words,
            page: page.pageNumber,
            pageWidth: page.width,
            pageHeight: page.height,
            rotationQuarterTurns: page.rotation.index,
          ));
        } else {
          out.addAll(await _ocrPage(page));
        }
      }
      return out;
    } finally {
      await doc.dispose();
    }
  }

  /// Palavras da página em coordenadas do PDF (sem rotação, origem embaixo).
  Future<List<PdfWord>> _pdfWords(PdfPage page) async {
    final text = await page.loadStructuredText();
    final words = <PdfWord>[];
    for (final f in text.fragments) {
      final t = f.text;
      // O formatador do pdfrx gera fragmentos de espaço e de quebra de linha
      // entre as palavras; só as palavras interessam.
      if (t.trim().isEmpty) continue;
      final b = f.bounds;
      words.add(PdfWord(t.trim(), b.left, b.top, b.right, b.bottom));
    }
    return words;
  }

  Future<List<TextFragment>> _ocrPage(PdfPage page) async {
    if (!_ocrSupported) throw _ocrUnavailable();
    var scale = ocrRenderDpi / 72;
    final longest = page.width > page.height ? page.width : page.height;
    if (longest * scale > ocrMaxRenderSide) scale = ocrMaxRenderSide / longest;
    final w = (page.width * scale).round();
    final h = (page.height * scale).round();

    Directory? tmp;
    try {
      final rendered = await page.render(
        fullWidth: w.toDouble(),
        fullHeight: h.toDouble(),
        backgroundColor: 0xffffffff,
      );
      if (rendered == null) {
        throw const TextExtractionException(
          TextExtractionError.unreadableFile,
          'Não foi possível ler uma das páginas do PDF.',
        );
      }
      final Uint8List png;
      try {
        final image = await rendered.createImage();
        try {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          png = data!.buffer.asUint8List();
        } finally {
          image.dispose();
        }
      } finally {
        rendered.dispose();
      }
      // A imagem da página é dado financeiro: fica em pasta temporária própria
      // e sai no finally, mesmo se o OCR falhar.
      tmp = await Directory.systemTemp.createTemp('lumina_ocr_');
      final file = File('${tmp.path}/p${page.pageNumber}.png');
      await file.writeAsBytes(png, flush: true);
      return await _recognize(file.path, page: page.pageNumber);
    } finally {
      if (tmp != null) {
        try {
          await tmp.delete(recursive: true);
        } catch (_) {}
      }
    }
  }

  Future<List<TextFragment>> _recognize(String path, {required int page}) async {
    if (!_ocrSupported) throw _ocrUnavailable();
    final List<Object?>? raw;
    try {
      raw = await _channel.invokeListMethod<Object?>('recognize', {'path': path});
    } on MissingPluginException catch (e) {
      throw _ocrUnavailable(e);
    } on PlatformException catch (e) {
      throw switch (e.code) {
        'not_found' => _notFound(e),
        'unreadable_image' => TextExtractionException(
            TextExtractionError.unreadableFile,
            'Não foi possível abrir esta imagem. Use uma foto ou print em JPG, '
            'PNG ou HEIC.',
            cause: e,
          ),
        _ => TextExtractionException(
            TextExtractionError.ocrFailed,
            'Não foi possível ler o texto da imagem. Tente uma foto mais nítida, '
            'com boa luz e o extrato inteiro no quadro.',
            cause: e,
          ),
      };
    }
    return fragmentsFromChannel(raw ?? const [], page: page);
  }

  static TextExtractionException _notFound([Object? cause]) =>
      TextExtractionException(
        TextExtractionError.fileNotFound,
        'Não foi possível acessar o arquivo. Escolha o arquivo de novo.',
        cause: cause,
      );

  static TextExtractionException _ocrUnavailable([Object? cause]) =>
      TextExtractionException(
        TextExtractionError.ocrUnavailable,
        'Leitura de imagem não disponível neste aparelho.',
        cause: cause,
      );
}

/// Palavra do PDF em coordenadas de página do PDF: pontos, origem no canto
/// INFERIOR esquerdo da página SEM rotação, `top > bottom`.
@immutable
class PdfWord {
  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  const PdfWord(this.text, this.left, this.top, this.right, this.bottom);
}

/// Caixa normalizada no contrato: 0..1, origem em cima à esquerda.
typedef NormalizedBox = ({double left, double top, double right, double bottom});

/// Converte um retângulo do PDF para o contrato de [TextFragment].
///
/// [pageWidth]/[pageHeight] são o tamanho da página como é exibida (já
/// rotacionada, igual a `PdfPage.width/height`); o retângulo vem no espaço
/// SEM rotação (como o PDFium entrega). [rotationQuarterTurns] é a rotação da
/// página em quartos de volta no sentido horário (0..3, `/Rotate` / 90).
NormalizedBox pdfRectToNormalized({
  required double left,
  required double top,
  required double right,
  required double bottom,
  required double pageWidth,
  required double pageHeight,
  int rotationQuarterTurns = 0,
}) {
  final r = rotationQuarterTurns & 3;
  // Tamanho da página sem rotação.
  final uw = r.isOdd ? pageHeight : pageWidth;
  final uh = r.isOdd ? pageWidth : pageHeight;
  // Gira o retângulo para o espaço exibido (mesma conta de PdfRect.rotate do
  // pdfrx); continua com origem embaixo e top > bottom.
  final (double l, double t, double rr, double b) = switch (r) {
    0 => (left, top, right, bottom),
    1 => (bottom, uw - left, top, uw - right),
    2 => (uw - right, uh - bottom, uw - left, uh - top),
    _ => (uh - top, right, uh - bottom, left),
  };
  double clamp(double v) => v.isNaN ? 0 : v.clamp(0.0, 1.0);
  return (
    left: clamp(l / pageWidth),
    top: clamp((pageHeight - t) / pageHeight),
    right: clamp(rr / pageWidth),
    bottom: clamp((pageHeight - b) / pageHeight),
  );
}

/// Palavras do PDF → fragmentos do contrato (confiança 1.0: texto embutido).
List<TextFragment> fragmentsFromPdfWords(
  Iterable<PdfWord> words, {
  required int page,
  required double pageWidth,
  required double pageHeight,
  int rotationQuarterTurns = 0,
}) {
  if (pageWidth <= 0 || pageHeight <= 0) return const [];
  final out = <TextFragment>[];
  for (final w in words) {
    final text = w.text.trim();
    if (text.isEmpty) continue;
    final n = pdfRectToNormalized(
      left: w.left,
      top: w.top,
      right: w.right,
      bottom: w.bottom,
      pageWidth: pageWidth,
      pageHeight: pageHeight,
      rotationQuarterTurns: rotationQuarterTurns,
    );
    out.add(TextFragment(
      text: text,
      page: page,
      left: n.left,
      top: n.top,
      right: n.right,
      bottom: n.bottom,
    ));
  }
  return out;
}

/// Resposta do canal nativo → fragmentos. Ignora itens sem texto ou malformados
/// (não derruba a leitura inteira por um item ruim) e corrige caixa invertida.
List<TextFragment> fragmentsFromChannel(List<Object?> raw, {required int page}) {
  double num01(Object? v, double fallback) {
    if (v is! num) return fallback;
    final d = v.toDouble();
    if (d.isNaN) return fallback;
    return d.clamp(0.0, 1.0);
  }

  final out = <TextFragment>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final text = item['text'];
    if (text is! String || text.trim().isEmpty) continue;
    if (item['left'] is! num ||
        item['top'] is! num ||
        item['right'] is! num ||
        item['bottom'] is! num) {
      continue;
    }
    var l = num01(item['left'], 0);
    var r = num01(item['right'], 0);
    var t = num01(item['top'], 0);
    var b = num01(item['bottom'], 0);
    if (l > r) (l, r) = (r, l);
    if (t > b) (t, b) = (b, t);
    out.add(TextFragment(
      text: text.trim(),
      page: page,
      left: l,
      top: t,
      right: r,
      bottom: b,
      confidence: num01(item['confidence'], 1.0),
    ));
  }
  return out;
}
