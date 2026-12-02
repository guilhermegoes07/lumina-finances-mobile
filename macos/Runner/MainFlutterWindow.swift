import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()

    // Sem restauração de estado: sempre abre no tamanho padrão abaixo.
    self.isRestorable = false
    self.title = "Lumina Finances"
    // Mínimo que ainda acomoda o layout de celular sem overflow.
    self.contentMinSize = NSSize(width: 380, height: 600)

    // Janela inicial confortável para desktop, centralizada na tela.
    let target = NSSize(width: 1280, height: 820)
    if let visible = (self.screen ?? NSScreen.main)?.visibleFrame {
      let w = min(target.width, visible.width * 0.9)
      let h = min(target.height, visible.height * 0.9)
      let frame = NSRect(
        x: visible.midX - w / 2, y: visible.midY - h / 2, width: w, height: h)
      self.setFrame(frame, display: true)
    } else {
      self.setContentSize(target)
      self.center()
    }
  }
}
