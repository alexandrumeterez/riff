import AppKit
import WidgetKit
import os

private let widgetLog = Logger(subsystem: "local.riff.music", category: "Widget")

enum RiffLink: Equatable {
  case widget(WidgetAction)
  case search(String)

  init?(_ url: URL) {
    if let action = WidgetAction(url: url) {
      self = .widget(action)
      return
    }
    // Shortcut input is only a search term. It cannot select a track or start playback.
    guard url.absoluteString.utf8.count <= 4096,
      let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
      parts.scheme == WidgetAction.scheme, parts.host == "search",
      parts.user == nil, parts.password == nil, parts.port == nil,
      parts.path.isEmpty || parts.path == "/", parts.fragment == nil,
      let items = parts.queryItems, items.count == 1, items[0].name == "q",
      let term = items[0].value, term.count <= 256, !term.contains(where: { $0.isNewline })
    else { return nil }
    self = .search(term.trimmingCharacters(in: .whitespacesAndNewlines))
  }
}

// Launch Services can activate the player on either side of the open-URL event.
// Remember only the most recent foreground app, in memory, to give focus back.
@MainActor
final class WidgetFocus: NSObject {
  private var previous: NSRunningApplication?
  private var activatedAt = -Double.infinity
  private var unhiddenAt = -Double.infinity
  private var returnUntil = -Double.infinity
  private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
  var handlingPlayback: Bool { now < returnUntil }

  override init() {
    super.init()
    remember(NSWorkspace.shared.frontmostApplication)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(activated), name: NSWorkspace.didActivateApplicationNotification,
      object: nil)
  }

  private func remember(_ app: NSRunningApplication?) {
    guard let app, app.activationPolicy == .regular,
      app.processIdentifier != ProcessInfo.processInfo.processIdentifier
    else { return }
    previous = app
  }

  @objc private func activated(_ note: Notification) {
    remember(note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
  }

  func didActivate(_ window: NSWindow) {
    activatedAt = now
    if handlingPlayback { returnFocus(window) }
  }

  func didUnhide(_ window: NSWindow) {
    unhiddenAt = now
    if handlingPlayback { returnFocus(window) }
  }

  var alreadyActive: Bool { NSApp.isActive && now - activatedAt > 0.5 }
  private var justUnhidden: Bool { now - unhiddenAt < 0.5 }

  func playback(_ window: NSWindow, afterPicker: Bool = false) {
    // Don't switch away when the user was already looking at Riff.
    if !afterPicker && alreadyActive && window.isVisible && !window.isMiniaturized {
      return
    }
    returnUntil = now + 0.5
    returnFocus(window)
    // An in-progress unhide animation can ignore the first request to hide.
    let deadline = returnUntil
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
      guard let self, self.returnUntil == deadline, self.justUnhidden else { return }
      self.returnFocus(window)
    }
  }

  func cancel() {
    returnUntil = -Double.infinity
    unhiddenAt = -Double.infinity
  }

  private func returnFocus(_ window: NSWindow) {
    DispatchQueue.main.async { [weak self] in
      guard let self, self.handlingPlayback, !NSApp.isHidden else { return }
      // A link may undo Cmd-H even if another app keeps keyboard focus.
      if self.justUnhidden {
        NSApp.hide(nil)
        return
      }
      guard NSApp.isActive else { return }
      if window.isVisible, !window.isMiniaturized, let app = self.previous,
        !app.isTerminated, !app.isHidden
      {
        NSApp.yieldActivation(to: app)
        if app.activate(from: .current, options: []) { return }
      }
      NSApp.hide(nil)
    }
  }
}

extension App {
  func applicationDidUnhide(_ notification: Notification) {
    widgetFocus.didUnhide(window)
  }

  func applicationDidBecomeActive(_ notification: Notification) {
    widgetFocus.didActivate(window)
    existingPicker?.finishPresentation()
  }

  func application(_ application: NSApplication, open urls: [URL]) {
    guard urls.count == 1, let link = RiffLink(urls[0]) else { return }
    receiveLink(link)
  }

  func application(
    _ application: NSApplication, continue activity: NSUserActivity,
    restorationHandler: @escaping ([NSUserActivityRestoring]?) -> Void
  ) -> Bool {
    guard activity.userInfo?[WidgetCenter.UserInfoKey.kind] as? String == WidgetAction.kind
    else { return false }
    if let url = activity.webpageURL {
      guard let action = WidgetAction(url: url) else { return false }
      receiveLink(.widget(action))
    } else {
      receiveLink(.widget(.toggle))
    }
    return true
  }

  private func receiveLink(_ link: RiffLink) {
    // Launch Services may deliver a link before applicationDidFinishLaunching.
    if !readyForLinks {
      initialLink = link
      return
    }
    handleLink(link)
  }

  func handleLink(_ link: RiffLink) {
    pendingLaunchWindow = false
    switch link {
    case .search(let query): songPicker.present(query)
    case .widget(let action): handleWidget(action)
    }
  }

  private func handleWidget(_ action: WidgetAction) {
    widgetLog.info("Received widget command: \(action.rawValue, privacy: .public)")
    switch action {
    case .open: show()
    case .queue:
      go(.queue)
      show()
    case .mini:
      if standard && isMusic && !advert { send("layout") }
      setCompact(!compact)
      show()
    case .toggle:
      if advert || current != nil {
        widgetFocus.playback(window)
        send("play")
      } else if let last = recent.first {
        widgetFocus.playback(window)
        playTrack(last)
      } else {
        show()
        send("search")
      }
    case .previous, .next:
      widgetFocus.playback(window)
      guard current != nil else { return }
      send(action == .previous ? "previous" : "next")
    }
  }
}
