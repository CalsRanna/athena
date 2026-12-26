import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    // 让界面延伸到标题栏下方，由应用自己绘制统一顶栏（对齐 Kettu 的无边框窗口观感）。
    self.styleMask.insert(.fullSizeContentView)
    self.titlebarAppearsTransparent = true
    self.titleVisibility = .hidden
    if #available(macOS 11.0, *) {
      self.titlebarSeparatorStyle = .none
    }
    self.isMovableByWindowBackground = false
    self.backgroundColor = NSColor.windowBackgroundColor
    self.minSize = NSSize(width: 860, height: 560)

    // 应用顶栏空白处按下时交给系统拖动窗口。
    let windowChannel = FlutterMethodChannel(
      name: "athena/window",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    windowChannel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterMethodNotImplemented)
        return
      }
      switch call.method {
      case "startDragging":
        if let event = NSApp.currentEvent {
          self.performDrag(with: event)
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
