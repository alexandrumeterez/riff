import AppKit
import WebKit

struct Playback: Decodable {
  let playing: Bool, ad: Bool, time: Double, total: Double, volume: Double, muted: Bool
  let item: Item?
  let shuffle: Bool?
  let repeatMode: String?
  enum CodingKeys: String, CodingKey {
    case playing, ad, time, total, volume, muted, item, shuffle
    case repeatMode = "repeat"
  }
}
struct Stop {
  let route: Route
  let offset: CGFloat
  let shelves: [Int: Int]
}
final class App: NSObject, NSApplicationDelegate, NSWindowDelegate, WKNavigationDelegate,
  WKUIDelegate, NSSearchFieldDelegate
{
  let home = URL(string: "https://music.youtube.com/")!
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 1240, height: 800),
    styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
  let config = WKWebViewConfiguration()
  lazy var web = WKWebView(frame: window.contentView!.bounds, configuration: config)
  lazy var ui = Interface(self)
  let scroll = NSScrollView(), table = ListTable()
  let webBar = Pane(coal), returnButton = Button(),
    webLabel = text("YouTube Music", 13, .medium, muted)
  let script = try! String(
    contentsOf: Bundle.main.url(forResource: "player", withExtension: "js")!, encoding: .utf8)
  var compact = false, standard = false, isMusic = false, signedIn = false, hasPlayer = false,
    advert = false
  let widgetFocus = WidgetFocus()
  var readyForLinks = false
  var initialLink: RiffLink?
  var pendingLaunchWindow = true
  private(set) var existingPicker: SongPicker?
  var songPicker: SongPicker {
    if let existingPicker { return existingPicker }
    let picker = SongPicker(self)
    existingPicker = picker
    return picker
  }
  var signingIn = false, forceWeb = false
  var regularFrame = NSRect.zero
  var nowPlaying = "", playing = false
  var status: NSStatusItem?
  var menuSong: NSMenuItem?, menuPlay: NSMenuItem?, menuMini: NSMenuItem?, menuLayout: NSMenuItem?
  var reloadAttempt: Date?
  var route = Route.home, page = Page(title: "Home"), past = [Stop](), future = [Stop]()
  var rows = [Row](), offsets = [Int: Int](), notice: (String, String)?
  var pages = [Route: Page](), age = [Route](), loadingMore = false
  var accountPages = Set<Route>(), request: URLSessionDataTask?, generation = 0
  var version = "1.20251201.01.00"
  var favorites = [Item](), recent = [Item](), favoriteIDs = Set<String>(), playlists = [Item](),
    queue = [Item]()
  var current: Item?, pending: Item?, statusValue: Playback?
  var lastRecent = "", polling = false, loadNumber = 0, sessionNumber = 0
  var timer: Timer?, keys: Any?, refreshWork: DispatchWorkItem?
  let toast = text("", 13, .semibold)
  var toastWork: DispatchWorkItem?
  var library: String {
    get { UserDefaults.standard.string(forKey: "collection") ?? "{}" }
    set { UserDefaults.standard.set(newValue, forKey: "collection") }
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.appearance = NSAppearance(named: .darkAqua)
    window.title = "Riff"
    window.titlebarAppearsTransparent = true
    window.titlebarSeparatorStyle = .none
    window.backgroundColor = coal
    window.minSize = NSSize(width: 930, height: 625)
    window.isReleasedWhenClosed = false
    window.delegate = self
    window.center()
    if let saved = UserDefaults.standard.string(forKey: "normalFrame") {
      window.setFrame(from: saved)
    }
    let major = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
    config.applicationNameForUserAgent = "Version/\(major >= 26 ? major:major+3).0 Safari/605.1.15"
    config.mediaTypesRequiringUserActionForPlayback = []
    config.preferences.inactiveSchedulingPolicy = .throttle
    #if TEST
      config.websiteDataStore = .nonPersistent()
      configureTest()
    #endif
    if let saved = try? JSONDecoder().decode(CollectionData.self, from: Data(library.utf8)) {
      recent = saved.recent ?? []
      favorites = saved.favorites ?? []
      favoriteIDs = Set(favorites.map(\.id))
    }
    web.navigationDelegate = self
    web.uiDelegate = self
    web.underPageBackgroundColor = coal
    let root = window.contentView!
    root.wantsLayer = true
    root.clipsToBounds = true
    setupTable()
    root.add(web, webBar, ui)
    ui.frame = root.bounds
    ui.autoresizingMask = [.width, .height]
    returnButton.caption("‹    Back to Riff")
    returnButton.normal = color(0xffffff, 0.10)
    returnButton.handler = { [weak self] in self?.send("layout") }
    webBar.add(returnButton, webLabel)
    toast.alignment = .center
    toast.fill(color(0x39393f), 12)
    toast.isHidden = true
    ui.addSubview(toast)
    setupMenu()
    ui.refreshLinks()
    keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
      guard let self, self.window.isKeyWindow, !self.standard,
        !(self.window.firstResponder is NSTextView),
        event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
      else { return event }
      if event.keyCode == 49 {
        if !event.isARepeat { self.send("play") }
        return nil
      }
      if event.keyCode == 53 {
        if self.compact { self.setCompact(false) } else { self.send("back") }
        return nil
      }
      return event
    }
    displayWeb(false)
    #if TEST
      if CommandLine.arguments.contains("--benchmark") {
        startTests()
        return
      }
    #endif
    ui.layoutSubtreeIfNeeded()
    load()
    web.load(URLRequest(url: home))
    readyForLinks = true
    if let action = initialLink {
      initialLink = nil
      handleLink(action)
    } else {
      // A URL may arrive just after launch, once the app is active. Start the
      // catalog and WebKit immediately, but let that URL choose the first window.
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
        guard let self, self.pendingLaunchWindow else { return }
        self.pendingLaunchWindow = false
        #if TEST
          if CommandLine.arguments.contains("--front") {
            self.window.orderFrontRegardless()
          } else {
            self.window.orderBack(nil)
          }
        #else
          self.show()
        #endif
      }
    }
    #if TEST
      startTests()
    #endif
  }
  func tell(_ s: String) {
    toastWork?.cancel()
    toast.stringValue = s
    let width = min(ui.bounds.width - 32, toast.intrinsicContentSize.width + 38)
    toast.place((ui.bounds.width - width) / 2, max(4, ui.bounds.height - 148), width, 38)
    toast.isHidden = false
    let work = DispatchWorkItem { [weak self] in self?.toast.isHidden = true }
    toastWork = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 2.3, execute: work)
  }
  func displayWeb(_ value: Bool) {
    if value { setCompact(false) }
    standard = value
    ui.isHidden = value
    webBar.isHidden = !value
    web.setAccessibilityHidden(!value)
    web.isHidden = !value && hasPlayer
    sizeWeb()
    window.makeFirstResponder(value ? web : table)
    menuLayout?.title = value ? "Use Riff Layout" : "Use YouTube Music Layout"
    webLabel.stringValue =
      advert ? "Advertisement" : (isMusic ? "YouTube Music" : web.url?.host ?? "YouTube Music")
    returnButton.isEnabled = !advert
  }
  func sizeWeb() {
    guard !compact, let root = window.contentView else { return }
    let w = root.bounds.width
    let h = root.bounds.height
    web.place(0, 0, w, h - 44)
    webBar.place(0, h - 44, w, 44)
    returnButton.place(14, 7, 128, 30)
    webLabel.place(160, 13, w - 180, 20)
  }
  func windowDidResize(_ notification: Notification) {
    if window.contentView?.subviews.isEmpty == false { sizeWeb() }
  }
  @objc func show() {
    widgetFocus.cancel()
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    // Give any accompanying open-URL event a chance to arrive first.
    DispatchQueue.main.async { [weak self] in
      guard let self, !self.pendingLaunchWindow, !self.widgetFocus.handlingPlayback,
        self.initialLink == nil,
        self.existingPicker?.isVisible != true
      else { return }
      self.show()
    }
    return false
  }
  func applicationWillTerminate(_ notification: Notification) {
    if !compact && !window.styleMask.contains(.fullScreen) {
      UserDefaults.standard.set(window.frameDescriptor, forKey: "normalFrame")
    }
  }
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    sender.orderOut(nil)
    return false
  }
  func setCompact(_ value: Bool) {
    guard compact != value, !window.styleMask.contains(.fullScreen) else { return }
    if value && standard { return }
    compact = value
    if value {
      regularFrame = window.frame
      UserDefaults.standard.set(window.frameDescriptor, forKey: "normalFrame")
      window.minSize = NSSize(width: 390, height: 142)
      let area = (window.screen ?? NSScreen.main)!.visibleFrame
      var frame = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: 434, height: 126))
      frame.origin = NSPoint(x: area.maxX - frame.width - 20, y: area.minY + 20)
      window.level = .floating
      window.styleMask.remove(.resizable)
      window.setFrame(frame, display: true)
    } else {
      window.level = .normal
      window.styleMask.insert(.resizable)
      window.minSize = NSSize(width: 930, height: 625)
      window.setFrame(regularFrame, display: true)
      sizeWeb()
    }
    ui.needsLayout = true
    ui.player.refresh()
    menuMini?.title = value ? "Show Full Player" : "Show Mini Player"
  }
  func updateTitle() {
    let name = nowPlaying.isEmpty ? "Riff" : nowPlaying
    window.title = standard && !isMusic ? (web.url?.host ?? "Riff") : name
    menuSong?.title = String(name.prefix(66))
    menuPlay?.title = playing ? "Pause" : "Play"
    status?.button?.toolTip = name
  }
  func failed(_ message: String) {
    if standard { displayWeb(false) }
    signingIn = false
    hasPlayer = false
    tell(message)
  }
  func inside(_ url: URL) -> Bool {
    guard url.scheme == "https", let host = url.host else { return false }
    switch host {
    case "music.youtube.com", "consent.youtube.com", "accounts.google.com", "consent.google.com",
      "accounts.youtube.com", "myaccount.google.com":
      return true
    case "www.youtube.com", "youtube.com":
      return ["/signin", "/login", "/logout", "/o/oauth", "/account", "/verify", "/checkcookie"]
        .contains { url.path.hasPrefix($0) }
    default: return false
    }
  }
  func webView(
    _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
    decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
  ) {
    guard action.targetFrame?.isMainFrame != false, let url = action.request.url else {
      decisionHandler(.allow)
      return
    }
    if inside(url) {
      if action.targetFrame == nil {
        decisionHandler(.cancel)
        webView.load(action.request)
      } else {
        decisionHandler(.allow)
      }
    } else {
      decisionHandler(.cancel)
      if (action.navigationType == .linkActivated || action.targetFrame == nil)
        && ["https", "http"].contains(url.scheme)
      {
        NSWorkspace.shared.open(url)
      } else if webView.url?.host != "music.youtube.com" {
        failed("This page can’t open in Riff. Return to YouTube Music to continue.")
      }
    }
  }
  func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
    sessionNumber += 1
    hasPlayer = false
    isMusic = web.url?.host == "music.youtube.com"
    if !isMusic { displayWeb(true) } else if !forceWeb { displayWeb(false) }
    updateTitle()
  }
  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    #if TEST
      if web.url?.host == "consent.youtube.com" {
        web.evaluateJavaScript(
          "Array.from(document.querySelectorAll('button')).find(b=>/reject all/i.test(b.innerText))?.click()"
        )
      }
    #endif
    if isMusic { connect(sessionNumber) }
  }
  func reload() { web.load(URLRequest(url: home)) }

  func webView(
    _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
    withError error: Error
  ) {
    if (error as NSError).code != NSURLErrorCancelled { failed(error.localizedDescription) }
  }
  func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
    if (error as NSError).code != NSURLErrorCancelled { failed(error.localizedDescription) }
  }
  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    if let last = reloadAttempt, Date().timeIntervalSince(last) < 45 {
      failed("YouTube Music stopped responding.")
      return
    }
    reloadAttempt = Date()
    reload()
  }
}
let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
