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
  private var channel: FlutterMethodChannel?
  private var tabs: [[String: String]] = []
  private var inset: CGFloat = 0
  private let topBar = TopBar()
  private let dialogs = Dialogs()

  override func viewDidLoad() {
    super.viewDidLoad()
    topBar.install(in: view, messenger: binaryMessenger)
    dialogs.install(in: self, messenger: binaryMessenger)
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
    // Pinned to the bottom edge, the bar grows to cover the home indicator.
    NSLayoutConstraint.activate([
      tabBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      tabBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      tabBar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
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
    tabBar.dim((args["scrim"] as? Int ?? 0) != 0, ms: args["scrimMs"] as? Int ?? 0)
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
/// A blur that fades out over its bottom [fade] points into the content
/// under it, as iOS 26's own bars do, instead of ending in a hard edge.
private final class FadingBlur: UIVisualEffectView {
  static let fade: CGFloat = 24

  private final class Gradient: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
  }

  private let gradient = Gradient()

  init() {
    super.init(effect: nil)
    // Content shows through the faded strip and takes its taps.
    isUserInteractionEnabled = false
    (gradient.layer as? CAGradientLayer)?.colors = [UIColor.black.cgColor, UIColor.clear.cgColor]
    mask = gradient
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func layoutSubviews() {
    super.layoutSubviews()
    gradient.frame = bounds
    let solid = bounds.height > Self.fade ? 1 - Self.fade / bounds.height : 0
    (gradient.layer as? CAGradientLayer)?.locations = [NSNumber(value: Double(solid)), 1]
  }
}

class TopBar: NSObject, UINavigationBarDelegate {
  // Also the menus' icons (see Dialogs).
  fileprivate static let symbols = [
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
    "study": "graduationcap",
    "history": "clock.arrow.circlepath",
    "decks": "square.stack",
    "suspend": "pause.circle",
    "bury": "eye.slash",
    "move": "folder",
    "tag": "tag",
  ]

  private let bar = Bar()
  // The bar's background, from the top of the screen: blurred while content
  // is under the bar. Our own view, as iOS 26 bars draw none of their own
  // and a scroll view's edge effect would draw it, which Flutter has not.
  private let backdrop = FadingBlur()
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
      backdrop.bottomAnchor.constraint(equalTo: bar.bottomAnchor, constant: FadingBlur.fade),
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
      bar.dim((args["color"] as? Int ?? 0) != 0, ms: args["ms"] as? Int ?? 0)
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

/// The system alerts, action sheets and menus Flutter asks for on the
/// "memuki/dialogs" channel (see NativeDialogs in
/// lib/presentation/shell/native_dialogs.dart). "alert" answers with the
/// button tapped and the field's text; "menu" answers at once and sends
/// "picked" with its token and the entry tapped; "progress" shows or
/// updates an alert without buttons until "dismiss".
class Dialogs: NSObject {
  private weak var host: UIViewController?
  private var channel: FlutterMethodChannel?
  private var progress: UIAlertController?
  // Placed over the Flutter control a menu opens from, only while it is open.
  private let menuButton = MenuButton()

  func install(in host: UIViewController, messenger: FlutterBinaryMessenger) {
    self.host = host
    menuButton.showsMenuAsPrimaryAction = true
    menuButton.onEnd = { [weak self] in self?.menuButton.frame = .zero }
    host.view.addSubview(menuButton)
    let channel = FlutterMethodChannel(name: "memuki/dialogs", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      let args = call.arguments as? [String: Any] ?? [:]
      switch call.method {
      case "alert": self.alert(args, result)
      case "menu":
        self.menu(args)
        result(nil)
      case "progress":
        self.showProgress(args)
        result(nil)
      default:
        self.progress?.dismiss(animated: true)
        self.progress = nil
        result(nil)
      }
    }
    self.channel = channel
  }

  /// The controller to present from: the top one.
  private var top: UIViewController? {
    var top = host
    while let next = top?.presentedViewController { top = next }
    return top
  }

  private func style(_ controller: UIViewController, _ args: [String: Any]) {
    controller.overrideUserInterfaceStyle = args["dark"] as? Bool == true ? .dark : .light
    if let accent = args["accent"] as? Int { controller.view.tintColor = UIColor(argb: accent) }
  }

  private func alert(_ args: [String: Any], _ result: @escaping FlutterResult) {
    let sheet = args["sheet"] as? Bool == true
    let alert = UIAlertController(
      title: args["title"] as? String, message: args["message"] as? String,
      preferredStyle: sheet ? .actionSheet : .alert)
    style(alert, args)
    let field = args["field"] as? [String: Any]
    var waiting: UIAlertAction?
    for (i, action) in (args["actions"] as? [[String: Any]] ?? []).enumerated() {
      let kind = action["style"] as? String
      let button = UIAlertAction(
        title: action["label"] as? String,
        style: kind == "cancel" ? .cancel : kind == "destructive" ? .destructive : .default
      ) { [weak alert] _ in
        result(["action": i, "text": alert?.textFields?.first?.text ?? ""])
      }
      button.isEnabled = action["enabled"] as? Bool ?? true
      alert.addAction(button)
      if kind == "preferred" {
        alert.preferredAction = button
        if field != nil { waiting = button }
      }
    }
    if let field {
      let text = field["text"] as? String ?? ""
      waiting?.isEnabled = !text.trimmingCharacters(in: .whitespaces).isEmpty
      alert.addTextField { [weak waiting] input in
        input.placeholder = field["label"] as? String
        input.text = text
        input.autocapitalizationType = .sentences
        input.clearButtonMode = .whileEditing
        // The main button waits for a name, as on the desktop.
        input.addAction(
          UIAction { _ in
            waiting?.isEnabled = !(input.text ?? "").trimmingCharacters(in: .whitespaces).isEmpty
          }, for: .editingChanged)
      }
    }
    if let popover = alert.popoverPresentationController, let view = host?.view {
      popover.sourceView = view
      popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
    }
    top?.present(alert, animated: true) { alert.textFields?.first?.selectAll(nil) }
  }

  private func menu(_ args: [String: Any]) {
    let token = args["token"] as? Int ?? 0
    let r = (args["rect"] as? [Double] ?? [0, 0, 0, 0]).map { CGFloat($0) }
    let rect = CGRect(x: r[0], y: r[1], width: r[2], height: r[3])
    let items = args["items"] as? [[String: Any]] ?? []
    let pick: (Int) -> Void = { [weak self] id in
      self?.channel?.invokeMethod("picked", arguments: [token, id])
    }
    if #available(iOS 17.4, *) {
      // A pull-down menu from the control, as a menu button opens one.
      menuButton.menu = Self.menu(items, pick)
      menuButton.frame = rect
      menuButton.superview?.bringSubviewToFront(menuButton)
      menuButton.performPrimaryAction()
      return
    }
    // Before 17.4 a menu cannot be opened from code: an action sheet instead.
    let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
    style(sheet, args)
    for item in items {
      guard let id = item["id"] as? Int else { continue }
      let action = UIAlertAction(
        title: item["label"] as? String,
        style: item["destructive"] as? Bool == true ? .destructive : .default
      ) { _ in pick(id) }
      action.isEnabled = item["enabled"] as? Bool ?? true
      sheet.addAction(action)
    }
    sheet.addAction(UIAlertAction(title: NSLocalizedString("Cancel", comment: ""), style: .cancel))
    if let popover = sheet.popoverPresentationController {
      popover.sourceView = host?.view
      popover.sourceRect = rect
    }
    top?.present(sheet, animated: true)
  }

  /// The entries, in groups between separators and under headings.
  private static func menu(_ items: [[String: Any]], _ pick: @escaping (Int) -> Void) -> UIMenu {
    var groups: [(String, [UIMenuElement])] = [("", [])]
    for item in items {
      if item["separator"] as? Bool == true {
        groups.append(("", []))
        continue
      }
      if let heading = item["heading"] as? String {
        groups.append((heading, []))
        continue
      }
      let id = item["id"] as? Int ?? 0
      let action = UIAction(
        title: item["label"] as? String ?? "",
        subtitle: item["description"] as? String,
        image: (item["icon"] as? String).flatMap { TopBar.symbols[$0] }
          .flatMap { UIImage(systemName: $0) }
      ) { _ in pick(id) }
      if item["destructive"] as? Bool == true { action.attributes.insert(.destructive) }
      if item["enabled"] as? Bool == false { action.attributes.insert(.disabled) }
      if item["selected"] as? Bool == true { action.state = .on }
      groups[groups.count - 1].1.append(action)
    }
    return UIMenu(children: groups.filter { !$0.1.isEmpty }.map {
      UIMenu(title: $0.0, options: .displayInline, children: $0.1)
    })
  }

  private func showProgress(_ args: [String: Any]) {
    // shortcut: steps as text without a bar (an alert has no place for one); add a custom view if long steps feel stuck.
    if let progress {
      progress.title = args["title"] as? String
      progress.message = args["message"] as? String
      return
    }
    let alert = UIAlertController(
      title: args["title"] as? String, message: args["message"] as? String, preferredStyle: .alert)
    style(alert, args)
    progress = alert
    top?.present(alert, animated: true)
  }
}

/// A button that says when its menu closes, so it can get out of the way.
private final class MenuButton: UIButton {
  var onEnd: (() -> Void)?

  override func contextMenuInteraction(
    _ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration,
    animator: UIContextMenuInteractionAnimating?
  ) {
    super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
    onEnd?()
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
  /// Greys the accent colour behind a Flutter dialog, as UIKit does behind
  /// its own, over [ms] with the dialog's barrier, and leaves taps to the
  /// dialog. No dark layer: the glass bars already show the dimmed page.
  fileprivate func dim(_ dimmed: Bool, ms: Int) {
    isUserInteractionEnabled = !dimmed
    let mode: UIView.TintAdjustmentMode = dimmed ? .dimmed : .automatic
    guard tintAdjustmentMode != mode else { return }
    UIView.transition(with: self, duration: Double(ms) / 1000, options: .transitionCrossDissolve) {
      self.tintAdjustmentMode = mode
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
