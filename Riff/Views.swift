import AppKit
import ImageIO

typealias Action = () -> Void
func color(_ hex: Int, _ alpha: Double = 1) -> NSColor {
  NSColor(
    srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
    blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
let ink = color(0xfaf9fb)
let muted = color(0xaaa9b1)
let accent = color(0xff785f)
let coal = color(0x101012)
let canvas = color(0x18181b)
private var symbolCache = [String: NSImage]()
func symbol(_ name: String, _ size: CGFloat = 17, _ weight: NSFont.Weight = .medium) -> NSImage? {
  let id = name + String(Int(size)) + String(Double(weight.rawValue))
  if let image = symbolCache[id] { return image }
  let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
    .withSymbolConfiguration(.init(pointSize: size, weight: weight))
  symbolCache[id] = image
  return image
}
func text(
  _ title: String = "", _ size: CGFloat = 14, _ weight: NSFont.Weight = .regular,
  _ tone: NSColor = ink
) -> NSTextField {
  let v = NSTextField(labelWithString: title)
  v.font = .systemFont(ofSize: size, weight: weight)
  v.textColor = tone
  v.lineBreakMode = .byTruncatingTail
  v.maximumNumberOfLines = 1
  v.cell?.usesSingleLineMode = true
  v.isSelectable = false
  return v
}
extension NSView {
  func place(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
    let r = NSRect(x: round(x), y: round(y), width: max(0, round(w)), height: max(0, round(h)))
    if frame != r { frame = r }
  }
  func add(_ vs: NSView...) { for v in vs { addSubview(v) } }
  func fill(_ c: NSColor, _ radius: CGFloat = 0) {
    wantsLayer = true
    layer?.backgroundColor = c.cgColor
    layer?.cornerRadius = radius
  }
}
class Pane: NSView {
  override var isFlipped: Bool { true }
  init(_ c: NSColor? = nil) {
    super.init(frame: .zero)
    if let c { fill(c) }
  }
  required init?(coder: NSCoder) { fatalError() }
}
final class Gradient: Pane {
  let wash = CAGradientLayer()
  init() {
    super.init(canvas)
    wash.colors = [color(0x63404a).cgColor, color(0x32242e).cgColor, canvas.cgColor]
    wash.locations = [0, 0.54, 1]
    layer?.addSublayer(wash)
  }
  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    wash.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 420)
    CATransaction.commit()
  }
  required init?(coder: NSCoder) { fatalError() }
}
class Button: NSButton {
  var handler: Action?
  var normal = NSColor.clear { didSet { paint() } }
  var hover = NSColor.white.withAlphaComponent(0.10)
  var over = false
  private var tracking: NSTrackingArea?
  override var isFlipped: Bool { true }
  init(_ icon: String = "", _ label: String = "", _ size: CGFloat = 17, _ action: Action? = nil) {
    super.init(frame: .zero)
    isBordered = false
    title = ""
    setButtonType(.momentaryChange)
    focusRingType = .exterior
    fill(.clear, 7)
    target = self
    self.action = #selector(activate)
    handler = action
    if !label.isEmpty { describe(label) }
    if !icon.isEmpty { setIcon(icon, size) }
    contentTintColor = ink
  }
  func describe(_ s: String) {
    if toolTip != s {
      toolTip = s
      setAccessibilityLabel(s)
    }
  }
  func setIcon(_ name: String, _ size: CGFloat = 17) {
    let next = symbol(name, size)
    if image !== next {
      image = next
      imagePosition = .imageOnly
    }
  }
  func caption(
    _ s: String, _ c: NSColor = ink, _ size: CGFloat = 13, _ weight: NSFont.Weight = .semibold
  ) {
    attributedTitle = NSAttributedString(
      string: s,
      attributes: [.foregroundColor: c, .font: NSFont.systemFont(ofSize: size, weight: weight)])
    setAccessibilityLabel(s)
  }
  override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let t = tracking { removeTrackingArea(t) }
    let t = NSTrackingArea(
      rect: .zero, options: [.activeInKeyWindow, .mouseEnteredAndExited, .inVisibleRect],
      owner: self, userInfo: nil)
    addTrackingArea(t)
    tracking = t
    if over {
      over = false
      paint()
    }
  }
  override func mouseEntered(with event: NSEvent) {
    over = true
    paint()
  }
  override func mouseExited(with event: NSEvent) {
    over = false
    paint()
  }
  override func resetCursorRects() { if isEnabled { addCursorRect(bounds, cursor: .pointingHand) } }
  func paint() { layer?.backgroundColor = (over && isEnabled ? hover : normal).cgColor }
  @objc func activate() { handler?() }
  required init?(coder: NSCoder) { fatalError() }
}
final class Navigation: Button {
  let iconView = NSImageView(), label = text("", 14, .medium)
  var selected = false {
    didSet {
      normal = selected ? color(0x29292c) : .clear
      iconView.contentTintColor = selected ? accent : muted
      label.textColor = selected ? ink : muted
    }
  }
  init(_ icon: String, _ s: String, _ action: Action? = nil) {
    super.init("", s, 17, action)
    label.stringValue = s
    iconView.image = symbol(icon, 17)
    iconView.contentTintColor = muted
    label.textColor = muted
    add(iconView, label)
  }
  override func layout() {
    super.layout()
    iconView.place(12, (bounds.height - 22) / 2, 23, 22)
    label.place(46, (bounds.height - 19) / 2, bounds.width - 53, 19)
  }
  required init?(coder: NSCoder) { fatalError() }
}

// Decode each requested size away from AppKit's event loop. Cells reused during
// fast scrolling only accept a result if it still matches their artwork key.
final class Covers {
  static let shared = Covers()
  let cache = NSCache<NSString, CGImage>()
  let session: URLSession
  let decoder = OperationQueue()
  var waiting = [String: [(CGImage?) -> Void]]()
  init() {
    cache.totalCostLimit = 48 * 1024 * 1024
    cache.countLimit = 400
    let config = URLSessionConfiguration.ephemeral
    config.httpMaximumConnectionsPerHost = 6
    config.urlCache = URLCache(memoryCapacity: 8 * 1024 * 1024, diskCapacity: 0)
    config.httpCookieStorage = nil
    config.timeoutIntervalForRequest = 12
    session = URLSession(configuration: config)
    decoder.maxConcurrentOperationCount = 3
    decoder.qualityOfService = .userInitiated
  }
  func get(_ url: URL, _ key: String, _ pixels: Int, _ done: @escaping (CGImage?) -> Void) {
    if let cached = cache.object(forKey: key as NSString) {
      done(cached)
      return
    }
    if waiting[key] != nil {
      waiting[key]?.append(done)
      return
    }
    waiting[key] = [done]
    session.dataTask(with: url) { data, _, _ in
      self.decoder.addOperation {
        let opts: [CFString: Any] = [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceThumbnailMaxPixelSize: pixels, kCGImageSourceShouldCacheImmediately: true,
          kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        let img: CGImage? = data.flatMap {
          $0.count <= 12_000_000 ? CGImageSourceCreateWithData($0 as CFData, nil) : nil
        }.flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, opts as CFDictionary) }
        if let img {
          self.cache.setObject(img, forKey: key as NSString, cost: img.bytesPerRow * img.height)
        }
        DispatchQueue.main.async { self.waiting.removeValue(forKey: key)?.forEach { $0(img) } }
      }
    }.resume()
  }
}
final class Art: Pane {
  private var key = ""
  private let fallback = NSImageView()
  init(_ radius: CGFloat = 7) {
    super.init(color(0x343338))
    layer?.cornerRadius = radius
    layer?.masksToBounds = true
    fallback.image = symbol("music.note", 22)
    fallback.contentTintColor = muted
    addSubview(fallback)
    layer?.contentsGravity = .resizeAspectFill
  }
  override func layout() {
    super.layout()
    fallback.frame = bounds
  }
  func load(_ source: String, _ size: Int = 144, icon: String = "music.note") {
    let id = "\(size):\(source):\(icon)"
    guard key != id else { return }
    key = id
    layer?.contents = nil
    fallback.isHidden = false
    fallback.image = symbol(icon, size >= 300 ? 34 : 18)
    guard let url = URL(string: source), url.scheme == "https", let host = url.host,
      ["ytimg.com", "googleusercontent.com", "ggpht.com", "youtube.com"].contains(where: {
        host == $0 || host.hasSuffix("." + $0)
      })
    else { return }
    let display: (CGImage?) -> Void = { [weak self] image in
      guard let self, self.key == id, let image else { return }
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      self.fallback.isHidden = true
      self.layer?.contents = image
      CATransaction.commit()
    }
    if let img = Covers.shared.cache.object(forKey: id as NSString) {
      display(img)
      return
    }
    // Skip requests for cells already recycled during a fast scroll.
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { [weak self] in
      guard let self, self.key == id else { return }
      guard self.window != nil else {
        self.key = ""
        return
      }
      Covers.shared.get(url, id, size, display)
    }
  }
  required init?(coder: NSCoder) { fatalError() }
}
final class Tile: Button {
  let cover = Art(), name = text("", 14, .semibold), detail = text("", 13, .regular, muted)
  let badge = NSImageView()
  var quick = false
  func configure(_ item: Item, _ small: Bool, select: @escaping Action) {
    quick = small
    handler = select
    normal = quick ? color(0xffffff, 0.094) : .clear
    hover = quick ? color(0xffffff, 0.17) : color(0xffffff, 0.07)
    layer?.masksToBounds = true
    if cover.superview == nil { add(cover, name, detail, badge) }
    cover.load(
      item.img, small ? 160 : 460, icon: item.browse == nil ? "music.note" : "music.note.list")
    name.stringValue = item.title
    detail.stringValue = item.artist
    detail.isHidden = quick || item.artist.isEmpty
    describe([item.title, item.artist].filter { !$0.isEmpty }.joined(separator: " — "))
    badge.image = symbol(item.playable ? "play.fill" : "chevron.right", 15, .bold)
    badge.contentTintColor = coal
    badge.fill(accent, 17)
    paint()
    needsLayout = true
  }
  override func paint() {
    super.paint()
    badge.isHidden = !over || quick
  }
  override func layout() {
    super.layout()
    let w = bounds.width
    if quick {
      cover.place(0, 0, 62, 62)
      name.place(75, 22, w - 86, 20)
    } else {
      cover.place(8, 8, w - 16, w - 16)
      name.place(8, w + 2, w - 16, 20)
      detail.place(8, w + 23, w - 16, 18)
      badge.place(w - 52, w - 52, 34, 34)
    }
  }
  required init?(coder: NSCoder) { fatalError() }
  init() { super.init() }
}
final class Song: Button {
  let number = text("", 13, .medium, muted), cover = Art(5), name = text("", 14, .medium),
    detail = text("", 13, .regular, muted), length = text("", 13, .regular, muted)
  var chosen = false
  init() {
    super.init()
    add(number, cover, name, detail, length)
    length.alignment = .right
    number.alignment = .center
  }
  func configure(
    _ item: Item, _ index: Int, _ selected: Bool, _ playing: Bool, select: @escaping Action
  ) {
    chosen = selected
    handler = select
    name.stringValue = item.title
    detail.stringValue = item.artist
    length.stringValue = item.duration ?? (item.playable ? "" : "›")
    number.stringValue = chosen ? (playing ? "▮▮" : "▶") : "\(index)"
    number.textColor = chosen ? accent : muted
    name.textColor = chosen ? accent : ink
    cover.load(item.img, 120)
    describe(item.title + " — " + item.artist)
    needsLayout = true
  }
  override func layout() {
    super.layout()
    number.place(4, 20, 34, 18)
    cover.place(44, 7, 44, 44)
    name.place(101, detail.stringValue.isEmpty ? 19 : 9, bounds.width - 182, 20)
    detail.place(101, 31, bounds.width - 182, 18)
    length.place(bounds.width - 78, 20, 66, 19)
  }
  required init?(coder: NSCoder) { fatalError() }
}
func timestamp(_ t: Double) -> String {
  let n = Int(min(8_640_000, max(0, t.isFinite ? t : 0)))
  return (n >= 3600 ? "\(n/3600):" + String(format: "%02d", n / 60 % 60) : "\(n/60)")
    + String(format: ":%02d", n % 60)
}
