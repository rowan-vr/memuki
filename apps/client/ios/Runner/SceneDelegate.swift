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
  private let topBar = TopBar()

  override func viewDidLoad() {
    super.viewDidLoad()
    topBar.install(in: view, messenger: binaryMessenger)
    tabBar.delegate = self
    let tabAppearance = UITabBarAppearance()
    tabAppearance.configureWithDefaultBackground()
    let label = AppFonts.body(10, weight: 500)
    for layout in [
      tabAppearance.stackedLayoutAppearance, tabAppearance.inlineLayoutAppearance,
      tabAppearance.compactInlineLayoutAppearance,
    ] {
      layout.normal.titleTextAttributes = [.font: label]
      layout.selected.titleTextAttributes = [.font: label]
    }
    tabBar.standardAppearance = tabAppearance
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
    scrim.fade(to: args["scrim"] as? Int ?? 0, ms: args["scrimMs"] as? Int ?? 0)
    tabBar.isHidden = false
    view.setNeedsLayout()
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    topBar.laidOut()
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

/// The system navigation bar along the top, when Flutter asks for one on
/// the "memuki/topbar" channel (see NativeTopBar in
/// lib/presentation/shell/native_top_bar.dart). Each page has an id: one
/// that was under the shown page pops back to it, a new one with a back
/// button pushes, anything else replaces the bar's pages.
class TopBar: NSObject, UINavigationBarDelegate {
  private static let symbols = [
    "add": "plus",
    "delete": "trash",
    "edit": "pencil",
    "more": "ellipsis.circle",
    "close": "xmark",
    "search": "magnifyingglass",
    "burned": "flame",
    "settings": "gearshape",
    "stats": "chart.bar",
    "undo": "arrow.uturn.backward",
  ]

  private let bar = Bar()
  // The bar's background, from the top of the screen: blurred while content
  // is under the bar. Our own view, as iOS 26 bars draw none of their own
  // and a scroll view's edge effect would draw it, which Flutter has not.
  private let backdrop = UIVisualEffectView(effect: nil)
  // Over the bar and the status bar while a Flutter dialog is open.
  private let scrim = UIView()
  private var channel: FlutterMethodChannel?
  private var ids: [Int] = []
  private var inset: CGFloat = 0
  // Set while the bar pops a page Flutter already left.
  private var popping = false
  // Whether the page shown has a large title.
  private var large = false

  func install(in view: UIView, messenger: FlutterBinaryMessenger) {
    bar.delegate = self
    // Its height changes as large titles come and go: tell Flutter each time.
    bar.onLayout = { [weak self] in self?.laidOut() }
    bar.prefersLargeTitles = true
    let appearance = UINavigationBarAppearance()
    appearance.configureWithDefaultBackground()
    appearance.titleTextAttributes = [.font: AppFonts.heading(17, .headline)]
    appearance.largeTitleTextAttributes = [.font: AppFonts.heading(34, .largeTitle)]
    let buttons = UIBarButtonItemAppearance()
    buttons.normal.titleTextAttributes = [.font: AppFonts.body(17, weight: 400, .body)]
    appearance.buttonAppearance = buttons
    appearance.backButtonAppearance = buttons
    let done = UIBarButtonItemAppearance()
    done.normal.titleTextAttributes = [.font: AppFonts.body(17, weight: 600, .body)]
    appearance.doneButtonAppearance = done
    // Clear: the backdrop is its background. Only the background cleared,
    // as configureWith… could reset the fonts.
    appearance.backgroundEffect = nil
    appearance.backgroundColor = .clear
    appearance.shadowColor = .clear
    bar.standardAppearance = appearance
    bar.scrollEdgeAppearance = appearance
    bar.compactAppearance = appearance
    bar.isHidden = true
    bar.translatesAutoresizingMaskIntoConstraints = false
    backdrop.isHidden = true
    backdrop.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(backdrop)
    view.addSubview(bar)
    NSLayoutConstraint.activate([
      bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      bar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
      backdrop.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      backdrop.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      backdrop.topAnchor.constraint(equalTo: view.topAnchor),
      backdrop.bottomAnchor.constraint(equalTo: bar.bottomAnchor),
    ])
    scrim.isHidden = true
    scrim.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(scrim)
    NSLayoutConstraint.activate([
      scrim.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      scrim.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      scrim.topAnchor.constraint(equalTo: view.topAnchor),
      scrim.bottomAnchor.constraint(equalTo: bar.bottomAnchor),
    ])
    let channel = FlutterMethodChannel(name: "memuki/topbar", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call)
      result(nil)
    }
    self.channel = channel
  }

  /// Tells Flutter the bar's height, from the top of the screen.
  func laidOut() {
    let height = bar.isHidden ? 0 : bar.frame.maxY
    if height != inset {
      inset = height
      channel?.invokeMethod("inset", arguments: Double(height))
    }
  }

  // Its background reaches up under the status bar.
  func position(for bar: UIBarPositioning) -> UIBarPosition { .topAttached }

  func navigationBar(_ navigationBar: UINavigationBar, shouldPop item: UINavigationItem) -> Bool {
    if popping { return true }
    // The back button: Flutter goes back, then shows the page under.
    channel?.invokeMethod("back", arguments: nil)
    return false
  }

  private func handle(_ call: FlutterMethodCall) {
    if call.method == "scrim" {
      let args = call.arguments as? [String: Any] ?? [:]
      scrim.fade(to: args["color"] as? Int ?? 0, ms: args["ms"] as? Int ?? 0)
      return
    }
    if call.method == "scrolled" {
      let scrolled = call.arguments as? Bool == true
      // Blurred with content under the bar, clear at the top of the page.
      UIView.animate(withDuration: 0.2) {
        self.backdrop.effect = scrolled ? UIBlurEffect(style: .systemChromeMaterial) : nil
      }
      // A large title shrinks into the bar, as when a scroll view drives it.
      guard let item = bar.topItem, large else { return }
      item.largeTitleDisplayMode = scrolled ? .never : .always
      UIView.animate(withDuration: 0.25) { self.bar.superview?.layoutIfNeeded() }
      return
    }
    guard call.method == "show", let args = call.arguments as? [String: Any],
      let id = args["id"] as? Int
    else {
      bar.isHidden = true
      backdrop.isHidden = true
      bar.setItems([], animated: false)
      ids = []
      bar.superview?.setNeedsLayout()
      return
    }
    bar.overrideUserInterfaceStyle = args["dark"] as? Bool == true ? .dark : .light
    if let accent = args["accent"] as? Int { bar.tintColor = UIColor(argb: accent) }
    let back = args["back"] as? Bool ?? false
    let close = args["close"] as? Bool ?? false
    if ids.count >= 2, ids[ids.count - 2] == id {
      popping = true
      bar.popItem(animated: true)
      popping = false
      ids.removeLast()
    } else if ids.last != id {
      let item = UINavigationItem()
      if back, !close, !ids.isEmpty {
        bar.pushItem(item, animated: !bar.isHidden)
        ids.append(id)
      } else {
        bar.setItems([item], animated: false)
        ids = [id]
      }
    }
    if let item = bar.topItem { fill(item, args, back: back, close: close) }
    bar.isHidden = false
    backdrop.isHidden = false
    bar.superview?.setNeedsLayout()
  }

  private func fill(_ item: UINavigationItem, _ args: [String: Any], back: Bool, close: Bool) {
    item.title = args["title"] as? String
    large = args["large"] as? Bool == true
    item.largeTitleDisplayMode = large ? .always : .never
    item.titleView = (args["subtitle"] as? String).map { titleView(item.title ?? "", $0) }
    // The system back button needs a page under it in the bar; else ours.
    let ownBack = back && (close || ids.count < 2)
    item.hidesBackButton = ownBack
    item.leftBarButtonItem =
      !ownBack
      ? nil
      : UIBarButtonItem(
        image: UIImage(systemName: close ? "xmark" : "chevron.backward"),
        primaryAction: UIAction { [weak self] _ in
          self?.channel?.invokeMethod("back", arguments: nil)
        })
    let actions = args["actions"] as? [[String: Any]] ?? []
    // Right to left, as the bar lays them out.
    item.rightBarButtonItems = actions.reversed().map(button)
  }

  /// The title with a smaller line under it.
  // shortcut: hand-made title view (iOS 26's UINavigationItem.subtitle needs Xcode 26), switch once CI builds with it.
  private func titleView(_ title: String, _ subtitle: String) -> UIView {
    let top = UILabel()
    top.text = title
    top.font = AppFonts.heading(17, .headline)
    top.adjustsFontForContentSizeCategory = true
    let bottom = UILabel()
    bottom.text = subtitle
    bottom.font = AppFonts.body(12, weight: 500, .caption1)
    bottom.adjustsFontForContentSizeCategory = true
    bottom.textColor = .secondaryLabel
    let stack = UIStackView(arrangedSubviews: [top, bottom])
    stack.axis = .vertical
    stack.alignment = .center
    stack.isAccessibilityElement = true
    stack.accessibilityLabel = "\(title), \(subtitle)"
    stack.accessibilityTraits = .header
    return stack
  }

  private func button(_ action: [String: Any]) -> UIBarButtonItem {
    let id = action["id"] as? Int ?? 0
    let label = action["label"] as? String ?? ""
    let image = (action["icon"] as? String).flatMap { Self.symbols[$0] }
      .flatMap { UIImage(systemName: $0) }
    let item: UIBarButtonItem
    if let entries = action["menu"] as? [[String: Any]] {
      item = UIBarButtonItem(image: image, menu: menu(entries, action: id))
    } else {
      // Prominent ones, and those without an icon, show their label.
      let prominent = action["prominent"] as? Bool == true
      let icon = prominent ? nil : image
      let tap = UIAction(title: icon == nil ? label : "", image: icon) { [weak self] _ in
        self?.channel?.invokeMethod("action", arguments: id)
      }
      item = UIBarButtonItem(primaryAction: tap)
      if prominent { item.style = .done }
    }
    item.accessibilityLabel = label
    item.isEnabled = action["enabled"] as? Bool ?? true
    return item
  }

  /// The entries, in groups between separators.
  private func menu(_ entries: [[String: Any]], action: Int) -> UIMenu {
    var groups: [[UIMenuElement]] = [[]]
    for entry in entries {
      if entry["separator"] as? Bool == true {
        groups.append([])
        continue
      }
      let index = entry["id"] as? Int ?? 0
      let element = UIAction(
        title: entry["label"] as? String ?? "",
        image: (entry["icon"] as? String).flatMap { Self.symbols[$0] }
          .flatMap { UIImage(systemName: $0) }
      ) { [weak self] _ in
        self?.channel?.invokeMethod("menu", arguments: [action, index])
      }
      if entry["destructive"] as? Bool == true { element.attributes.insert(.destructive) }
      if entry["enabled"] as? Bool == false { element.attributes.insert(.disabled) }
      groups[groups.count - 1].append(element)
    }
    return UIMenu(children: groups.filter { !$0.isEmpty }.map {
      UIMenu(options: .displayInline, children: $0)
    })
  }
}

/// A navigation bar that says when it lays itself out: its height changes
/// with large titles without the screen around it laying out again.
private final class Bar: UINavigationBar {
  var onLayout: (() -> Void)?

  override func layoutSubviews() {
    super.layoutSubviews()
    onLayout?()
  }
}

/// The app's own fonts (see pubspec.yaml and memuki_type.dart), read from
/// Flutter's assets, so the native bars match the pages: headings in Zen
/// Maru Gothic, everything else in Noto Sans JP. Menus keep the system's.
enum AppFonts {
  private static let registered: Void = {
    for asset in [
      "assets/fonts/NotoSansJP/NotoSansJP-Variable.ttf",
      "assets/fonts/ZenMaruGothic/ZenMaruGothic-Bold.ttf",
    ] {
      let key = FlutterDartProject.lookupKey(forAsset: asset)
      if let url = Bundle.main.url(forResource: key, withExtension: nil) {
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
      }
    }
  }()

  /// Zen Maru Gothic Bold, following the text size setting like [style].
  static func heading(_ size: CGFloat, _ style: UIFont.TextStyle) -> UIFont {
    _ = registered
    let font = UIFont(name: "ZenMaruGothic-Bold", size: size) ?? .systemFont(ofSize: size, weight: .bold)
    return UIFontMetrics(forTextStyle: style).scaledFont(for: font)
  }

  /// Noto Sans JP at [weight] (100–900), following the text size setting
  /// like [style] when given.
  static func body(_ size: CGFloat, weight: CGFloat, _ style: UIFont.TextStyle? = nil) -> UIFont {
    _ = registered
    let wght = 0x7767_6874  // the 'wght' axis
    let descriptor = UIFontDescriptor(fontAttributes: [
      .name: "NotoSansJP-Thin",
      UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [wght: weight],
    ])
    let font = UIFont(descriptor: descriptor, size: size)
    return style.map { UIFontMetrics(forTextStyle: $0).scaledFont(for: font) } ?? font
  }
}

extension UIView {
  /// Fades to the colour [argb] (0 for none) over [ms], with Flutter's
  /// dialog barrier, taking taps while dimmed.
  fileprivate func fade(to argb: Int, ms: Int) {
    isHidden = false
    isUserInteractionEnabled = argb != 0
    UIView.animate(withDuration: Double(ms) / 1000) {
      self.backgroundColor = argb == 0 ? .clear : UIColor(argb: argb)
    }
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
