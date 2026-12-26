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
    self.minSize = NSSize(width: 760, height: 520)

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

    // 首次启动的默认 800×600 窗口略小，等窗口加载完成后放大到更接近 Kettu 的工作台尺寸并居中。
    let initialFrame = self.frame
    if abs(initialFrame.width - 800) < 1 && abs(initialFrame.height - 600) < 1 {
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        let visible = NSScreen.main?.visibleFrame ?? initialFrame
        let width = min(1240, visible.width * 0.9)
        let height = min(800, visible.height * 0.9)
        self.setContentSize(NSSize(width: width, height: height))
        self.center()
      }
    }
  }
}
