import AppKit
import WebKit

extension App {
  func setupMenu() {
    let bar = NSMenu()
    func menu(_ title: String) -> NSMenu {
      let item = NSMenuItem()
      let sub = NSMenu(title: title)
      item.submenu = sub
      bar.addItem(item)
      return sub
    }
    @discardableResult
    func add(
      _ menu: NSMenu, _ title: String, _ action: String, _ key: String = "",
      _ flags: NSEvent.ModifierFlags = .command
    ) -> NSMenuItem {
      let item = menu.addItem(withTitle: title, action: #selector(command(_:)), keyEquivalent: key)
      item.target = self
      item.representedObject = action
      item.keyEquivalentModifierMask = flags
      return item
    }
    let application = menu("Riff")
    application.addItem(
      withTitle: "About Riff", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
      keyEquivalent: "")
    application.addItem(.separator())
    application.addItem(
      withTitle: "Hide Riff", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    application.addItem(
      withTitle: "Quit Riff", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    let edit = menu("Edit")
    for (name, sel, k) in [
      ("Undo", "undo:", "z"), ("Redo", "redo:", "Z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"),
      ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a"),
    ] {
      edit.addItem(withTitle: name, action: NSSelectorFromString(sel), keyEquivalent: k)
    }
    let view = menu("View")
    add(view, "Search", "search", "k")
    add(view, "Home", "home", "1")
    add(view, "Explore", "explore", "2")
    add(view, "Library", "library", "3")
    add(view, "Favorites", "favorites", "4")
    add(view, "Recently Played", "recent", "5")
    add(view, "Queue", "queue", "6")
    view.addItem(.separator())
    add(view, "Back", "back", "[")
    add(view, "Forward", "forward", "]")
    add(view, "Reload", "reload", "r")
    menuLayout = add(view, "Use YouTube Music Layout", "layout", "y", [.command, .shift])
    add(view, "Open in Browser", "browser", "o", [.command, .shift])
    let controls = menu("Playback")
    let left = String(UnicodeScalar(NSLeftArrowFunctionKey)!)
    let right = String(UnicodeScalar(NSRightArrowFunctionKey)!)
    add(controls, "Play or Pause", "play", "p")
    add(controls, "Previous", "previous", left)
    add(controls, "Next", "next", right)
    add(controls, "Back 10 Seconds", "rewind", left, [.command, .option])
    add(controls, "Forward 10 Seconds", "skip", right, [.command, .option])
    controls.addItem(.separator())
    add(controls, "Mute or Unmute", "mute", "m", [.command, .option])
    add(controls, "Toggle Favorite", "favorite", "l")
    let win = menu("Window")
    add(win, "Show Riff", "show", "0")
    menuMini = add(win, "Show Mini Player", "mini", "m", [.command, .shift])
    win.addItem(
      withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
    win.addItem(
      withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    NSApp.windowsMenu = win
    NSApp.mainMenu = bar
    #if !TEST
      let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
      item.button?.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "Riff")
      let quick = NSMenu()
      menuSong = add(quick, "Riff", "show")
      quick.addItem(.separator())
      menuPlay = add(quick, "Play", "play")
      add(quick, "Next", "next")
      add(quick, "Previous", "previous")
      add(quick, "Toggle Favorite", "favorite")
      quick.addItem(.separator())
      add(quick, "Show Riff", "show")
      add(quick, "Toggle Mini Player", "mini")
      quick.addItem(
        withTitle: "Quit Riff", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
      item.menu = quick
      status = item
    #endif
  }
  @objc func command(_ item: NSMenuItem) {
    guard let action = item.representedObject as? String else { return }
    switch action {
    case "show": show()
    case "mini":
      show()
      setCompact(!compact)
    case "reload": reload()
    case "browser":
      if let url = web.url, url.host == home.host {
        NSWorkspace.shared.open(url)
      } else {
        NSWorkspace.shared.open(home)
      }
    case "back": if !isMusic || !hasPlayer { web.goBack() } else { send(action) }
    case "forward": web.goForward()
    case "home" where !hasPlayer: web.load(URLRequest(url: home))
    case "search", "home", "explore", "library", "favorites", "recent", "queue", "layout":
      show()
      setCompact(false)
      send(action)
    default: send(action)
    }
  }
}
