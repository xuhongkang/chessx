import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    // Keep standard desktop chrome and allow free resizing.
    styleMask.insert([.titled, .closable, .miniaturizable, .resizable])
    collectionBehavior.insert(.fullScreenPrimary)

    // Comfortable default for the board-first layout; still freely resizable.
    let initial = NSSize(width: 1440, height: 920)
    let minimum = NSSize(width: 1024, height: 720)
    contentMinSize = minimum
    minSize = frameRect(forContentRect: NSRect(origin: .zero, size: minimum)).size
    // Clear any accidental max-size lock.
    contentMaxSize = NSSize(width: CGFloat.greatestFiniteMagnitude,
                            height: CGFloat.greatestFiniteMagnitude)
    maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude,
                     height: CGFloat.greatestFiniteMagnitude)

    setContentSize(initial)
    center()

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
