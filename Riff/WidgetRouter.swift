import AppKit
import WidgetKit
import os

private let widgetLog = Logger(subsystem: "local.riff.music", category: "Widget")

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

  func playback(_ window: NSWindow) {
    // Don't switch away when the user was already looking at Riff.
    if NSApp.isActive && window.isVisible && !window.isMiniaturized && now - activatedAt > 0.5 {
      return
    }
    returnUntil = now + 0.5
    returnFocus(window)
  }

  func cancel() {
    returnUntil = -Double.infinity
    unhiddenAt = -Double.infinity
  }

  private func returnFocus(_ window: NSWindow) {
    DispatchQueue.main.async { [weak self] in
      guard let self, self.handlingPlayback, !NSApp.isHidden else { return }
      // A link may undo Cmd-H even if another app keeps keyboard focus.
      if self.now - self.unhiddenAt < 0.5 {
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
  }

  func application(_ application: NSApplication, open urls: [URL]) {
    guard urls.count == 1, let action = WidgetAction(url: urls[0]) else { return }
    receiveWidget(action)
  }

  func application(
    _ application: NSApplication, continue activity: NSUserActivity,
    restorationHandler: @escaping ([NSUserActivityRestoring]?) -> Void
  ) -> Bool {
    guard activity.userInfo?[WidgetCenter.UserInfoKey.kind] as? String == WidgetAction.kind
    else { return false }
    if let url = activity.webpageURL {
      guard let action = WidgetAction(url: url) else { return false }
      receiveWidget(action)
    } else {
      receiveWidget(.toggle)
    }
    return true
  }

  private func receiveWidget(_ action: WidgetAction) {
    widgetLog.info("Received widget command: \(action.rawValue, privacy: .public)")
    // Launch Services may deliver a link before applicationDidFinishLaunching.
    if !readyForWidget {
      initialWidgetAction = action
      return
    }
    handleWidget(action)
  }

  func handleWidget(_ action: WidgetAction) {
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
