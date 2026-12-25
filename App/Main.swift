#if os(macOS)
import AppKit

@main
final class AppDelegate: NSObject, NSApplicationDelegate {
  private var window: NSWindow?

  static func main() {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    withExtendedLifetime(delegate) { app.run() }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    let menu = NSMenu()
    let application = NSMenu()
    let item = NSMenuItem()
    item.submenu = application
    menu.addItem(item)
    application.addItem(withTitle: "Quit Powerstage", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    NSApp.mainMenu = menu

    let window = NSWindow(contentViewController: GameViewController())
    window.title = "Powerstage"
    window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
    window.collectionBehavior = .fullScreenPrimary
    window.contentMinSize = NSSize(width: 960, height: 540)
    window.setContentSize(NSSize(width: 1280, height: 720))
    window.center()
    window.makeKeyAndOrderFront(nil)
    self.window = window
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
#else
import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?

  func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
    guard let windowScene = scene as? UIWindowScene else { return }
    let window = UIWindow(windowScene: windowScene)
    window.rootViewController = GameViewController()
    window.makeKeyAndVisible()
    self.window = window
  }
}

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {}
#endif
