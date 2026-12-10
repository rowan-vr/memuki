import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {

}

/// The app's screen: Flutter, with the system tab bar over its bottom edge
/// when Flutter asks for one on the "memuki/tabs" channel (see
/// NativeTabBar in lib/presentation/shell/native_tab_bar.dart).
class MainViewController: FlutterViewController, UITabBarDelegate {
  // Our icon names to SF Symbols; selected tabs use the ".fill" one if there is one.
  private static let symbols = [
    "home": "house",
    "decks": "square.stack",
    "browse": "magnifyingglass",
    "stats": "chart.bar",
    "settings": "gearshape",
    "developer": "chevron.left.forwardslash.chevron.right",
  ]

  private let tabBar = UITabBar()
  // Over the bar while a Flutter dialog is open: dims it, and takes its taps.
  private let scrim = UIView()
  private var channel: FlutterMethodChannel?
  private var tabs: [[String: String]] = []
  private var inset: CGFloat = 0

  override func viewDidLoad() {
    super.viewDidLoad()
    tabBar.delegate = self
    tabBar.isHidden = true
    tabBar.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(tabBar)
    scrim.isHidden = true
    scrim.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(scrim)
    // Pinned to the bottom edge, the bar grows to cover the home indicator.
    NSLayoutConstraint.activate([
      tabBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      tabBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      tabBar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
      scrim.leadingAnchor.constraint(equalTo: tabBar.leadingAnchor),
      scrim.trailingAnchor.constraint(equalTo: tabBar.trailingAnchor),
      scrim.topAnchor.constraint(equalTo: tabBar.topAnchor),
      scrim.bottomAnchor.constraint(equalTo: tabBar.bottomAnchor),
    ])
    let channel = FlutterMethodChannel(name: "memuki/tabs", binaryMessenger: binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call)
      result(nil)
    }
    self.channel = channel
  }

  private func handle(_ call: FlutterMethodCall) {
    guard call.method == "show", let args = call.arguments as? [String: Any] else {
      tabBar.isHidden = true
      scrim.isHidden = true
      view.setNeedsLayout()
      return
    }
    if let accent = args["accent"] as? Int { tabBar.tintColor = UIColor(argb: accent) }
    let tabs = args["tabs"] as? [[String: String]] ?? []
    if tabs != self.tabs {
      self.tabs = tabs
      tabBar.items = tabs.enumerated().map { i, tab in
        let symbol = Self.symbols[tab["icon"] ?? ""] ?? "circle"
        let image = UIImage(systemName: symbol)
        let item = UITabBarItem(
          title: tab["label"], image: image,
          selectedImage: UIImage(systemName: symbol + ".fill") ?? image)
          .tagged(i)
        // "" is a dot in the accent colour, "!" a problem in red.
        item.badgeValue = tab["badge"]
        item.badgeColor = tab["badge"] == "!" ? .systemRed : tabBar.tintColor
        return item
      }
    }
    let selected = args["selected"] as? Int ?? 0
    tabBar.selectedItem = tabBar.items?.indices.contains(selected) == true ? tabBar.items?[selected] : nil
    tabBar.overrideUserInterfaceStyle = args["dark"] as? Bool == true ? .dark : .light
    let dim = args["scrim"] as? Int ?? 0
    scrim.isHidden = dim == 0
    if dim != 0 { scrim.backgroundColor = UIColor(argb: dim) }
    tabBar.isHidden = false
    view.setNeedsLayout()
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    let height = tabBar.isHidden ? 0 : tabBar.frame.height
    if height != inset {
      inset = height
      channel?.invokeMethod("inset", arguments: Double(height))
    }
  }

  func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
    channel?.invokeMethod("select", arguments: item.tag)
  }
}

extension UITabBarItem {
  fileprivate func tagged(_ tag: Int) -> UITabBarItem {
    self.tag = tag
    return self
  }
}

extension UIColor {
  fileprivate convenience init(argb: Int) {
    self.init(
      red: CGFloat((argb >> 16) & 0xFF) / 255, green: CGFloat((argb >> 8) & 0xFF) / 255,
      blue: CGFloat(argb & 0xFF) / 255, alpha: CGFloat((argb >> 24) & 0xFF) / 255)
  }
}
