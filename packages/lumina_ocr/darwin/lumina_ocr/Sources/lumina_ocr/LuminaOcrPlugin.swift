// OCR no aparelho com Apple Vision (iOS e macOS, mesmo arquivo).
//
// Canal `lumina/ocr`, método `recognize` com `{path}`. Devolve uma lista de
// mapas `{text, left, top, right, bottom, confidence}`, coordenadas
// normalizadas 0..1 com origem no canto SUPERIOR esquerdo da imagem já na
// orientação EXIF. Nada sai do aparelho: Vision roda local.
//
// Granularidade: PALAVRAS. O Vision reconhece linhas (VNRecognizedTextObservation,
// topCandidates(1)); cada linha é quebrada em palavras por espaço e cada palavra
// ganha a caixa de `boundingBox(for: range)`. Palavras soltas deixam o parser
// detectar colunas (data | descrição | valor) pelo x, igual ao PDF com texto e ao
// ML Kit no Android, que também devolvem palavras. A confiança da palavra é a da
// linha (o Vision não dá confiança por palavra).

import Foundation
import ImageIO
import Vision

#if os(macOS)
  import FlutterMacOS
#else
  import Flutter
#endif

public final class LuminaOcrPlugin: NSObject, FlutterPlugin {
  static let channelName = "lumina/ocr"

  /// Fila própria: o reconhecimento `.accurate` leva de centenas de ms a
  /// segundos e não pode travar a thread principal (UI).
  private let queue = DispatchQueue(label: "br.com.lumina.ocr", qos: .userInitiated)

  public static func register(with registrar: FlutterPluginRegistrar) {
    #if os(macOS)
      let messenger = registrar.messenger
    #else
      let messenger = registrar.messenger()
    #endif
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    registrar.addMethodCallDelegate(LuminaOcrPlugin(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "recognize" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard let args = call.arguments as? [String: Any], let path = args["path"] as? String,
      !path.isEmpty
    else {
      result(FlutterError(code: "bad_args", message: "Parâmetro 'path' ausente.", details: nil))
      return
    }
    queue.async {
      let reply: Any
      do {
        reply = try LuminaOcr.recognize(path: path)
      } catch let error as LuminaOcrError {
        reply = FlutterError(code: error.code, message: error.message, details: nil)
      } catch {
        reply = FlutterError(
          code: "ocr_failed", message: error.localizedDescription, details: nil)
      }
      DispatchQueue.main.async { result(reply) }
    }
  }
}

struct LuminaOcrError: Error {
  let code: String
  let message: String
}

enum LuminaOcr {
  static func recognize(path: String) throws -> [[String: Any]] {
    let url = URL(fileURLWithPath: path)
    guard FileManager.default.isReadableFile(atPath: path) else {
      throw LuminaOcrError(code: "not_found", message: "Arquivo não encontrado ou sem permissão.")
    }
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      CGImageSourceGetCount(source) > 0,
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else {
      throw LuminaOcrError(code: "unreadable_image", message: "Formato de imagem não suportado.")
    }

    // Orientação EXIF (foto de celular deitada). O Vision aplica a orientação
    // e devolve as caixas no espaço da imagem já endireitada.
    var orientation = CGImagePropertyOrientation.up
    if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let raw = props[kCGImagePropertyOrientation] as? UInt32,
      let parsed = CGImagePropertyOrientation(rawValue: raw)
    {
      orientation = parsed
    }

    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    // Nomes próprios e descrições de extrato não são "palavras" de dicionário;
    // a correção de idioma troca "PIX TED" por palavras parecidas.
    request.usesLanguageCorrection = false
    let wanted = ["pt-BR", "en-US"]
    if let supported = try? request.supportedRecognitionLanguages() {
      let langs = wanted.filter { supported.contains($0) }
      request.recognitionLanguages = langs.isEmpty ? ["en-US"] : langs
    } else {
      request.recognitionLanguages = wanted
    }

    let handler = VNImageRequestHandler(cgImage: image, orientation: orientation, options: [:])
    do {
      try handler.perform([request])
    } catch {
      throw LuminaOcrError(code: "ocr_failed", message: error.localizedDescription)
    }

    var out: [[String: Any]] = []
    for observation in request.results ?? [] {
      guard let candidate = observation.topCandidates(1).first else { continue }
      let line = candidate.string
      let lineBox = observation.boundingBox
      let confidence = Double(candidate.confidence)
      let words = wordRanges(in: line)
      if words.count <= 1 {
        if let r = words.first {
          out.append(fragment(String(line[r]), lineBox, confidence))
        }
        continue
      }
      let total = Double(line.count)
      for r in words {
        let text = String(line[r])
        var box = (try? candidate.boundingBox(for: r))?.boundingBox
        // Em algumas revisões o Vision devolve a caixa da linha inteira para um
        // pedaço dela. Nesse caso estima pela posição do caractere na linha.
        if let b = box, b.width >= lineBox.width * 0.95, text.count < line.count {
          box = nil
        }
        if box == nil {
          let start = Double(line.distance(from: line.startIndex, to: r.lowerBound))
          let end = Double(line.distance(from: line.startIndex, to: r.upperBound))
          box = CGRect(
            x: lineBox.minX + lineBox.width * CGFloat(start / total),
            y: lineBox.minY,
            width: lineBox.width * CGFloat((end - start) / total),
            height: lineBox.height)
        }
        out.append(fragment(text, box!, confidence))
      }
    }
    return out
  }

  /// Faixas das palavras (sequências sem espaço) da linha.
  static func wordRanges(in line: String) -> [Range<String.Index>] {
    var ranges: [Range<String.Index>] = []
    var start: String.Index? = nil
    var i = line.startIndex
    while i < line.endIndex {
      if line[i].isWhitespace {
        if let s = start {
          ranges.append(s..<i)
          start = nil
        }
      } else if start == nil {
        start = i
      }
      i = line.index(after: i)
    }
    if let s = start { ranges.append(s..<line.endIndex) }
    return ranges
  }

  /// Vision: normalizado 0..1, origem EMBAIXO-esquerda. Contrato: origem em
  /// CIMA-esquerda, então y vira 1 - y.
  static func fragment(_ text: String, _ box: CGRect, _ confidence: Double) -> [String: Any] {
    func clamp(_ v: CGFloat) -> Double { Double(min(max(v, 0), 1)) }
    return [
      "text": text,
      "left": clamp(box.minX),
      "top": clamp(1 - box.maxY),
      "right": clamp(box.maxX),
      "bottom": clamp(1 - box.minY),
      "confidence": min(max(confidence, 0), 1),
    ]
  }
}
