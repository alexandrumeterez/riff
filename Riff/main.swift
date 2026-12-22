import AppKit
import WebKit

final class App: NSObject, NSApplicationDelegate, NSWindowDelegate, WKNavigationDelegate,
  WKUIDelegate, WKScriptMessageHandlerWithReply
{
  let home = URL(string: "https://music.youtube.com/")!
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 1240, height: 800),
    styleMask: [.titled, .resizable, .closable, .miniaturizable],
    backing: .buffered, defer: false)
  let config = WKWebViewConfiguration()
  lazy var web = WKWebView(frame: window.contentView!.bounds, configuration: config)
  let world = WKContentWorld.defaultClient
  let overlay = NSView()
  let message = NSTextField(labelWithString: "")
  let spinner = NSProgressIndicator()
  let retry = NSButton()
  var compact = false
  var regularFrame = NSRect.zero
  var isMusic = false
  var hasPlayer = false
  var nowPlaying = ""
  var playing = false
  var status: NSStatusItem?
  var menuSong: NSMenuItem?
  var menuPlay: NSMenuItem?
  var menuMini: NSMenuItem?
  var menuLayout: NSMenuItem?
  var standard = false
  var reloadAttempt: Date?
  var urlObserver: NSKeyValueObservation?
  var library: String {
    get { UserDefaults.standard.string(forKey: "collection") ?? "{}" }
    set { UserDefaults.standard.set(newValue, forKey: "collection") }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.appearance = NSAppearance(named: .darkAqua)
    window.title = "Riff"
    window.titlebarAppearsTransparent = true
    window.titlebarSeparatorStyle = .none
    window.backgroundColor = NSColor(srgbRed: 0.056, green: 0.056, blue: 0.065, alpha: 1)
    window.minSize = NSSize(width: 930, height: 590)
    window.isReleasedWhenClosed = false
    window.delegate = self
    window.center()
    if let saved = UserDefaults.standard.string(forKey: "normalFrame") {
      window.setFrame(from: saved)
    }
    // Music rejects the bare AppleWebKit identifier. Keep WebKit's own engine and OS information.
    let major = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
    config.applicationNameForUserAgent =
      "Version/\(major >= 26 ? major : major + 3).0 Safari/605.1.15"
    config.mediaTypesRequiringUserActionForPlayback = []
    config.preferences.inactiveSchedulingPolicy = .throttle
    #if TEST
      config.websiteDataStore = .nonPersistent()
      library = "{}"
    #endif
    let controller = config.userContentController
    controller.addScriptMessageHandler(self, contentWorld: world, name: "riff")
    func resource(_ file: String) -> String {
      try! String(
        contentsOf: Bundle.main.url(forResource: file, withExtension: nil)!, encoding: .utf8)
    }
    let css = String(data: try! JSONEncoder().encode(resource("player.css")), encoding: .utf8)!
    let source =
      "if (location.origin === 'https://music.youtube.com') { const riffCSS = " + css + ";\n"
      + resource("player.js") + "\n}"
    controller.addUserScript(
      WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: world)
    )
    web.navigationDelegate = self
    web.uiDelegate = self
    urlObserver = web.observe(\.url, options: [.new]) { [weak self] _, _ in
      DispatchQueue.main.async { self?.send("navigate") }
    }
    web.autoresizingMask = [.width, .height]
    web.allowsBackForwardNavigationGestures = true
    web.underPageBackgroundColor = window.backgroundColor!
    window.contentView!.addSubview(web)
    setupOverlay()
    setupMenu()
    #if TEST
      configureTest()
    #else
      show()
    #endif
    loading()
    web.load(URLRequest(url: home))
  }

  func setupOverlay() {
    let view = window.contentView!
    overlay.frame = view.bounds
    overlay.autoresizingMask = [.width, .height]
    overlay.wantsLayer = true
    overlay.layer?.backgroundColor = window.backgroundColor!.cgColor
    view.addSubview(overlay)
    let icon = NSImageView(image: NSApp.applicationIconImage)
    icon.widthAnchor.constraint(equalToConstant: 94).isActive = true
    icon.heightAnchor.constraint(equalToConstant: 94).isActive = true
    icon.imageScaling = .scaleProportionallyUpOrDown
    message.font = .systemFont(ofSize: 16, weight: .medium)
    message.textColor = .secondaryLabelColor
    spinner.style = .spinning
    spinner.controlSize = .small
    retry.title = "Try Again"
    retry.bezelStyle = .rounded
    retry.target = self
    retry.action = #selector(reload)
    let row = NSStackView(views: [icon, message, spinner, retry])
    row.orientation = .vertical
    row.alignment = .centerX
    row.spacing = 14
    row.translatesAutoresizingMaskIntoConstraints = false
    overlay.addSubview(row)
    row.centerXAnchor.constraint(equalTo: overlay.centerXAnchor).isActive = true
    row.centerYAnchor.constraint(equalTo: overlay.centerYAnchor).isActive = true
  }
  func loading() {
    overlay.isHidden = false
    message.stringValue = "Opening YouTube Music…"
    retry.isHidden = true
    spinner.isHidden = false
    spinner.startAnimation(nil)
  }
  func finishLoading() {
    guard !overlay.isHidden, !spinner.isHidden else { return }
    spinner.stopAnimation(nil)
    overlay.isHidden = true
  }
  func failed(_ error: String) {
    setCompact(false)
    spinner.stopAnimation(nil)
    spinner.isHidden = true
    overlay.isHidden = false
    retry.isHidden = false
    message.stringValue = error
  }
  @objc func reload() {
    setCompact(false)
    loading()
    if web.url?.host == "music.youtube.com" {
      web.reload()
    } else {
      web.load(URLRequest(url: home))
    }
  }
  @objc func show() {
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
    window.makeFirstResponder(web)
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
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
    if value && (!isMusic || standard || !hasPlayer) { return }
    compact = value
    if compact {
      // Keep the Music site in desktop mode. Resizing its viewport to 434 pt
      // switches the site to a mobile navigation layout during playback.
      web.autoresizingMask = []
      window.contentView?.clipsToBounds = true
      regularFrame = window.frame
      UserDefaults.standard.set(window.frameDescriptor, forKey: "normalFrame")
      window.minSize = NSSize(width: 390, height: 142)
      let area = (window.screen ?? NSScreen.main)!.visibleFrame
      var frame = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: 434, height: 126))
      frame.origin = NSPoint(x: area.maxX - frame.width - 20, y: area.minY + 20)
      window.level = .floating
      window.styleMask.remove(.resizable)
      window.setFrame(frame, display: true)
      web.setFrameOrigin(.zero)
    } else {
      window.level = .normal
      window.styleMask.insert(.resizable)
      window.minSize = NSSize(width: 930, height: 590)
      window.setFrame(regularFrame, display: true)
      web.frame = window.contentView!.bounds
      web.autoresizingMask = [.width, .height]
    }
    menuMini?.title = value ? "Show Full Player" : "Show Mini Player"
    send(value ? "compact" : "expand")
  }
  func send(_ action: String) {
    guard isMusic else { return }
    web.callAsyncJavaScript(
      "return window.riff?.(action)", arguments: ["action": action], in: nil, in: world,
      completionHandler: nil)
  }
  func updateTitle() {
    let name = nowPlaying.isEmpty ? "Riff" : nowPlaying
    window.title = isMusic ? name : (web.url?.host ?? "Riff")
    menuSong?.title = String(name.prefix(66))
    menuPlay?.title = playing ? "Pause" : "Play"
    status?.button?.toolTip = name
  }
  func userContentController(
    _ userContentController: WKUserContentController, didReceive msg: WKScriptMessage,
    replyHandler: @escaping (Any?, String?) -> Void
  ) {
    let origin = msg.frameInfo.securityOrigin
    guard msg.frameInfo.isMainFrame, origin.protocol == "https", origin.host == "music.youtube.com",
      let body = msg.body as? [String: Any], let op = body["op"] as? String
    else {
      replyHandler(nil, "Unknown source")
      return
    }
    switch op {
    case "load":
      replyHandler(["collection": library, "compact": compact, "standard": standard], nil)
      return
    case "store":
      if let data = body["value"] as? String, data.utf8.count <= 4_000_000 { library = data }
    case "mediaID":
      // On a browse page the address no longer identifies the playing song.
      // Read only the current video's public identifier from the site player.
      let script = """
        (() => {
            if (location.origin !== 'https://music.youtube.com') return '';
            const player = document.getElementById('movie_player');
            return player?.getVideoData?.()?.video_id || '';
        })()
        """
      web.evaluateJavaScript(script) { result, _ in
        replyHandler(result as? String ?? "", nil)
      }
      return
    case "track":
      nowPlaying = String((body["name"] as? String ?? "").prefix(180))
      playing = body["playing"] as? Bool ?? false
      updateTitle()
    case "ready":
      hasPlayer = true
      finishLoading()
    case "mini": setCompact(!compact)
    case "standard":
      setCompact(false)
      standard = body["value"] as? Bool ?? false
      menuLayout?.title = standard ? "Use Riff Layout" : "Use YouTube Music Layout"
    case "back": web.goBack()
    case "forward": web.goForward()
    default: break
    }
    replyHandler(true, nil)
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
    hasPlayer = false
    isMusic = webView.url?.host == "music.youtube.com"
    if !isMusic { setCompact(false) }
    nowPlaying = ""
    playing = false
    updateTitle()
    if !isMusic { finishLoading() }
    DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
      self?.finishLoading()
    }
  }
  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    finishLoading()
    #if TEST
      testLoaded()
    #endif
  }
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
