// Gera arquivos de extrato FICTÍCIO para testar a leitura de texto/OCR.
//
//   swift tool/ocr_fixtures.swift <pasta-de-saída>
//
// Saída:
//   extrato.png            imagem (print) com texto, orientação normal
//   extrato_girado.jpg     mesma imagem gravada deitada + EXIF orientation 6
//                          (como a câmera do celular grava em retrato)
//   extrato_texto.pdf      PDF com camada de texto
//   extrato_escaneado.pdf  PDF só com imagem (sem texto) -> cai no OCR
//   extrato_senha.pdf      PDF com texto protegido pela senha "1234"
//
// Todos os dados são inventados.

import AppKit
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let lines: [(String, String, String)] = [
  ("BANCO EXEMPLO S.A. - EXTRATO DE CONTA CORRENTE", "", ""),
  ("Agencia 0001  Conta 12345-6", "", ""),
  ("DATA", "DESCRICAO", "VALOR (R$)"),
  ("01/11/2026", "SALDO ANTERIOR", "1.500,00"),
  ("03/11/2026", "PIX RECEBIDO MARIA SILVA", "250,00"),
  ("05/11/2026", "PAGTO BOLETO ENERGIA", "-189,90"),
  ("10/11/2026", "COMPRA CARTAO MERCADO BOM", "-342,15"),
  ("30/11/2026", "SALDO FINAL", "1.217,95"),
]

/// Desenha o extrato num contexto CG de `w`x`h` (origem embaixo-esquerda).
func drawStatement(_ ctx: CGContext, width w: CGFloat, height h: CGFloat, scale s: CGFloat) {
  ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
  ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
  let font = CTFontCreateWithName("Helvetica" as CFString, 11 * s, nil)
  func draw(_ text: String, x: CGFloat, yFromTop: CGFloat) {
    let attr = NSAttributedString(
      string: text,
      attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(
          red: 0, green: 0, blue: 0, alpha: 1),
      ])
    let line = CTLineCreateWithAttributedString(attr)
    ctx.textPosition = CGPoint(x: x * s, y: h - yFromTop * s)
    CTLineDraw(line, ctx)
  }
  var y: CGFloat = 60
  for (a, b, c) in lines {
    draw(a, x: 40, yFromTop: y)
    if !b.isEmpty { draw(b, x: 140, yFromTop: y) }
    if !c.isEmpty { draw(c, x: 460, yFromTop: y) }
    y += 24
  }
}

func bitmap(scale: CGFloat) -> CGImage {
  let w = Int(595 * scale), h = Int(420 * scale)
  let ctx = CGContext(
    data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  drawStatement(ctx, width: CGFloat(w), height: CGFloat(h), scale: scale)
  return ctx.makeImage()!
}

func write(_ image: CGImage, _ name: String, type: UTType, orientation: Int? = nil) {
  let url = outDir.appendingPathComponent(name)
  let dest = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)!
  var props: [CFString: Any] = [:]
  if let o = orientation {
    props[kCGImagePropertyOrientation] = NSNumber(value: o)
    props[kCGImagePropertyTIFFDictionary] = [kCGImagePropertyTIFFOrientation: NSNumber(value: o)]
  }
  CGImageDestinationAddImage(dest, image, props as CFDictionary)
  precondition(CGImageDestinationFinalize(dest))
  print(url.path)
}

/// Gira a imagem 90° no sentido anti-horário (pixels "deitados"); com EXIF 6
/// o leitor deve girar 90° horário para endireitar.
func rotatedCCW(_ img: CGImage) -> CGImage {
  let w = img.width, h = img.height
  let ctx = CGContext(
    data: nil, width: h, height: w, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  ctx.translateBy(x: CGFloat(h), y: 0)
  ctx.rotate(by: .pi / 2)
  ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
  return ctx.makeImage()!
}

func pdf(_ name: String, password: String? = nil, imageOnly: CGImage? = nil) {
  let url = outDir.appendingPathComponent(name)
  var box = CGRect(x: 0, y: 0, width: 595, height: 842)
  var aux: [CFString: Any] = [kCGPDFContextTitle: "Extrato ficticio"]
  if let p = password {
    aux[kCGPDFContextUserPassword] = p
    aux[kCGPDFContextOwnerPassword] = p + "-dono"
  }
  let ctx = CGContext(url as CFURL, mediaBox: &box, aux as CFDictionary)!
  ctx.beginPDFPage(nil)
  if let img = imageOnly {
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.fill(box)
    ctx.draw(img, in: CGRect(x: 0, y: 842 - 420, width: 595, height: 420))
  } else {
    // Mesmo desenho do PNG, no topo da página A4.
    ctx.saveGState()
    ctx.translateBy(x: 0, y: 842 - 420)
    drawStatement(ctx, width: 595, height: 420, scale: 1)
    ctx.restoreGState()
  }
  ctx.endPDFPage()
  ctx.closePDF()
  print(url.path)
}

let img = bitmap(scale: 2.5)
write(img, "extrato.png", type: .png)
write(rotatedCCW(img), "extrato_girado.jpg", type: .jpeg, orientation: 6)
pdf("extrato_texto.pdf")
pdf("extrato_escaneado.pdf", imageOnly: img)
pdf("extrato_senha.pdf", password: "1234")
