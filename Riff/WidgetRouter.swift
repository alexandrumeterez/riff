import AppKit

extension App {
  func application(_ application: NSApplication, open urls: [URL]) {
    guard urls.count == 1, let action = WidgetAction(url: urls[0]) else { return }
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
        send("play")
      } else if let last = recent.first {
        playTrack(last)
      } else {
        show()
        send("search")
      }
    case .previous, .next:
      guard current != nil else {
        show()
        return
      }
      send(action == .previous ? "previous" : "next")
    }
  }
}
