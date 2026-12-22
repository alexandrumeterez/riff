import AppKit
import WebKit

extension App {
  func configureTest() {
    library =
      #"{"favorites":[{"id":"00000000001","title":"Saved","artist":"Artist","img":""}],"recent":[]}"#
    if CommandLine.arguments.contains("--cold-widget") {
      library =
        #"{"recent":[{"id":"JGwWNGJdvx8","title":"Test song","artist":"Artist","img":""}]}"#
    }
    config.websiteDataStore = .nonPersistent()
    config.userContentController.addUserScript(
      WKUserScript(
        source: """
          for (const type of ['play','canplay','loadstart','playing']) document.addEventListener(type,e=>{ e.target.muted = true }, true);
          """, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    window.setContentSize(NSSize(width: 1240, height: 800))
    DispatchQueue.main.asyncAfter(deadline: .now() + 130) {
      print("Test timed out")
      exit(2)
    }
  }
  func click(_ b: Button) {
    ui.layoutSubtreeIfNeeded()
    let p = b.convert(NSPoint(x: b.bounds.midX, y: b.bounds.midY), to: window.contentView)
    guard window.contentView?.hitTest(p) === b else { stopTest("click target") }
    b.performClick(nil)
  }
  func snapshot(_ name: String) {
    ui.layoutSubtreeIfNeeded()
    guard let rep = ui.bitmapImageRepForCachingDisplay(in: ui.bounds) else { return }
    ui.cacheDisplay(in: ui.bounds, to: rep)
    try? rep.representation(using: .png, properties: [:])?.write(
      to: URL(fileURLWithPath: name + ".png"))
    print(
      name, route.title, "rows", rows.count, "width", table.bounds.width,
      table.tableColumns[0].width, "playing", playing, "t", Int(statusValue?.time ?? 0), "queue",
      queue.count, "web", standard, "ready", hasPlayer, "signed in", signedIn)
    fflush(stdout)
  }
  // Go through Launch Services, including activation and reopen events.
  @MainActor func widgetLink(_ action: WidgetAction) async {
    let wasVisible = window.isVisible
    let target: URL? = await withCheckedContinuation { continuation in
      NSWorkspace.shared.open(
        [action.url], withApplicationAt: Bundle.main.bundleURL,
        configuration: NSWorkspace.OpenConfiguration()
      ) { app, _ in
        continuation.resume(returning: app?.bundleURL)
      }
    }
    guard target?.standardizedFileURL == Bundle.main.bundleURL.standardizedFileURL else {
      stopTest("widget URL dispatch")
    }
    await delay(0.5)
    print(
      "Link", action.rawValue, "visible", window.isVisible, "active", NSApp.isActive, "playing",
      statusValue?.playing as Any)
    fflush(stdout)
    switch action {
    case .previous, .toggle, .next:
      guard window.isVisible == wasVisible && !NSApp.isActive else { stopTest("widget took focus") }
    case .open, .queue, .mini:
      guard window.isVisible else { stopTest("widget failed to show player") }
    }
  }
  func startTests() {
    Task { @MainActor in
      if CommandLine.arguments.contains("--benchmark") {
        benchmark()
        return
      }
      if CommandLine.arguments.contains("--visible-picker") {
        await wait("main window") { self.hasPlayer && self.window.isVisible }
        print("Ready for search")
        fflush(stdout)
        await wait("picker takes focus") {
          self.songPicker.isKeyWindow && !self.window.isKeyWindow
        }
        await wait("visible search") { self.songPicker.isVisible && !self.songPicker.songs.isEmpty }
        await delay(1.5)
        print(
          "Results visible", self.songPicker.isVisible, "picker key", self.songPicker.isKeyWindow,
          "app active", NSApp.isActive, "main key", self.window.isKeyWindow)
        guard self.window.isVisible, self.songPicker.isVisible, !self.window.isKeyWindow,
          !NSApp.isActive || self.songPicker.isKeyWindow,
          !self.playing, self.songPicker.field.stringValue == "massive attack teardrop",
          let editor = self.songPicker.field.currentEditor() as? NSTextView
        else { stopTest("main window took focus") }
        editor.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
        await delay(0.6)
        guard !self.songPicker.isVisible, self.window.isVisible, self.route == .home else {
          stopTest("main window after Escape")
        }
        print("PASS search and dismissal with main window open")
        exit(0)
      }
      if CommandLine.arguments.contains("--picker") {
        await testPicker()
        return
      }
      if CommandLine.arguments.contains("--cold-widget") {
        await wait("cold widget playback") {
          self.statusValue?.playing == true && self.current?.id == "JGwWNGJdvx8"
            && (self.statusValue?.time ?? 0) > 1
        }
        guard !window.isVisible && !NSApp.isActive else { stopTest("cold widget took focus") }
        print("PASS cold widget playback")
        exit(0)
      }
      await wait("home") { self.page.first != nil && self.hasPlayer }
      await delay(2)
      snapshot("home")
      guard
        let playlist = page.shelves.flatMap(\.items).first(where: {
          $0.browse?.hasPrefix("VL") == true
        })
      else { stopTest("no playlist") }
      if let first = rows.firstIndex(where: {
        if case .cards = $0 { return true }
        return false
      }),
        let cell = table.view(atColumn: 0, row: first, makeIfNecessary: true) as? MusicCell,
        let tile = cell.tiles.first, tile.name.stringValue == playlist.title
      {
        click(tile)
      } else {
        pick(playlist)
      }
      await wait("playlist") { self.page.tracks.count >= 3 }
      snapshot("playlist")
      let item = page.tracks[0]
      guard
        let index = rows.firstIndex(where: {
          if case .track = $0 { return true }
          return false
        }),
        let cell = table.view(atColumn: 0, row: index, makeIfNecessary: true) as? MusicCell,
        let song = cell.song
      else { stopTest("track cell") }
      click(song)
      await wait("play") {
        self.playing && self.current?.id == item.id && (self.statusValue?.time ?? 0) > 1.0
      }
      snapshot("play")
      for action in WidgetAction.allCases {
        guard WidgetAction(url: action.url) == action else { stopTest("widget URL") }
      }
      for bad in [
        "riffmusictest://controls/next?x=1", "riffmusictest://controls/delete",
        "https://controls/next", "riffmusictest://controls/next/extra",
      ] {
        guard WidgetAction(url: URL(string: bad)!) == nil else { stopTest("invalid widget URL") }
      }
      if !NSApp.isActive && window.isVisible {
        await widgetLink(.toggle)
        await wait("background pause") { self.statusValue?.playing == false }
        await widgetLink(.toggle)
        await wait("background resume") { self.statusValue?.playing == true }
      }
      NSApp.hide(nil)
      await delay(0.35)
      await widgetLink(.toggle)
      await wait("hidden pause") { self.statusValue?.playing == false }
      await widgetLink(.toggle)
      await wait("hidden resume") { self.statusValue?.playing == true }
      await widgetLink(.open)
      window.orderOut(nil)
      await widgetLink(.toggle)
      await wait("widget pause") { self.statusValue?.playing == false }
      await widgetLink(.toggle)
      await wait("widget resume") { self.statusValue?.playing == true }
      window.orderBack(nil)
      click(ui.player.play)
      await wait("pause") { self.statusValue?.playing == false }
      click(ui.player.heart)
      guard favoriteIDs.contains(item.id) && favoriteIDs.contains("00000000001") else {
        stopTest("favorites migration")
      }
      await widgetLink(.queue)
      guard route == .queue else { stopTest("widget queue") }
      await wait("queue") { self.queue.count > 1 }
      snapshot("queue")
      let next = queue[1]
      window.orderOut(nil)
      await widgetLink(.next)
      await wait("widget skip") { self.playing && self.current?.id == next.id }
      await widgetLink(.previous)
      await wait("widget previous") { self.playing && self.current?.id == item.id }
      window.orderBack(nil)
      pick(next)
      await wait("next song") { self.playing && self.current?.id == next.id }
      send("skip")
      await wait("seek") { (self.statusValue?.time ?? 0) > 8 }
      send("playing")
      await delay(0.7)
      snapshot("now")
      await widgetLink(.mini)
      guard compact else { stopTest("widget mini") }
      await delay(0.5)
      snapshot("mini")
      send("mini")
      send("explore")
      await wait("explore") { self.page.first != nil }
      await delay(0.6)
      snapshot("explore")
      send("search")
      ui.field.stringValue = "clair de lune"
      submit(ui.field)
      await wait("results") { self.page.tracks.count > 0 }
      await delay(0.6)
      snapshot("search")
      send("back")
      guard route == .explore, page.first != nil else { stopTest("navigation") }
      send("forward")
      guard route.search else { stopTest("forward") }
      send("recent")
      snapshot("recent")
      guard recent.count >= 2 else { stopTest("history") }
      window.setContentSize(NSSize(width: 946, height: 650))
      send("home")
      await delay(0.8)
      snapshot("small")
      send("layout")
      guard standard && ui.isHidden else { stopTest("web layout") }
      send("layout")
      // Exercise the session-backed data path with a public page only.
      let pageJSON: String = await withCheckedContinuation { continuation in
        invoke("accountPage", ["key": Route.explore.key, "params": ""]) { result in
          continuation.resume(returning: result as? String ?? "")
        }
      }
      guard let raw = try? JSONSerialization.jsonObject(with: Data(pageJSON.utf8)),
        Catalog.parse(Field(raw), route: .explore).first != nil
      else { stopTest("session catalog") }
      await delay(0.7)
      guard playing && current?.id == next.id else { stopTest("playback across navigation") }
      print("PASS")
      exit(0)
    }
  }
  func stopTest(_ stage: String) -> Never {
    snapshot("failure")
    print(
      "FAIL", stage, notice?.0 ?? "", web.url?.host ?? "", current?.title ?? "-",
      pending?.title ?? "-")
    exit(1)
  }
  @MainActor func delay(_ seconds: Double) async {
    try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9))
  }
  @MainActor func wait(_ stage: String, until: () -> Bool) async {
    for _ in 0..<100 {
      if until() { return }
      await delay(0.25)
    }
    stopTest(stage)
  }
  func benchmark() {
    ui.layoutSubtreeIfNeeded()
    let list = (0..<650).map {
      Item(id: String(format: "%011d", $0), title: "Test track \($0)", artist: "Test artist")
    }
    recent = Array(list.prefix(80))
    favorites = list
    func measure(_ f: Action) -> Double {
      let start = ProcessInfo.processInfo.systemUptime
      f()
      ui.layoutSubtreeIfNeeded()
      table.layoutSubtreeIfNeeded()
      return (ProcessInfo.processInfo.systemUptime - start) * 1000
    }
    var times = [Double]()
    for _ in 0..<11 {
      times.append(measure { send("recent") })
      send("favorites")
    }
    var scrolls = [Double]()
    for n in 0..<180 {
      let i = n < 90 ? n : 179 - n
      scrolls.append(measure { table.scrollRowToVisible(i * 7) })
    }
    table.scrollRowToVisible(rows.count - 1)
    guard rows.count == 651,
      let cell = table.view(atColumn: 0, row: 650, makeIfNecessary: true) as? MusicCell,
      cell.song?.name.stringValue == "Test track 649"
    else { stopTest("last row") }
    print("Recently Played first / median ms", times[0], times.sorted()[5])
    print(
      "650 items, scroll and layout ms median / p95", scrolls.sorted()[90], scrolls.sorted()[170])
    print("PASS")
    exit(0)
  }
}

extension App {
  @MainActor func testPicker() async {
    let base = WidgetAction.scheme + "://search"
    for input in ["?q=R%26B%20%2B%20%23music", "?q=%E6%9D%B1%E4%BA%AC", "?q="] {
      let url = URL(string: base + input)!
      guard case .search(let value) = RiffLink(url),
        value == String(input.dropFirst(3)).removingPercentEncoding
      else { stopTest("query decoding") }
    }
    for bad in [
      "?q=foo&q=bar", "?action=play", "/next?q=a", "?q=test#next",
      "?q=test%0Aplay", "?q=" + String(repeating: "a", count: 257),
    ] {
      guard RiffLink(URL(string: base + bad)!) == nil else { stopTest("unsafe query") }
    }
    let picker = songPicker
    await wait("Spotlight search focus") { picker.isVisible && picker.isKeyWindow }
    await wait("Spotlight search launch") { picker.isVisible && !picker.songs.isEmpty }
    guard !window.isVisible, !playing,
      picker.songs.first?.artist.lowercased().contains("massive attack") == true,
      let editor = picker.field.currentEditor() as? NSTextView
    else { stopTest("Spotlight selection") }
    await delay(1.3)
    let root = picker.contentView!
    if let rep = root.bitmapImageRepForCachingDisplay(in: root.bounds) {
      root.cacheDisplay(in: root.bounds, to: rep)
      let folder = Bundle.main.bundleURL.deletingLastPathComponent()
      try? rep.representation(using: .png, properties: [:])?.write(
        to: folder.appendingPathComponent("picker.png"))
    }
    editor.doCommand(by: #selector(NSResponder.moveDown(_:)))
    guard picker.selected == 1 else { stopTest("arrow down") }
    editor.doCommand(by: #selector(NSResponder.moveUp(_:)))
    guard picker.selected == 0 else { stopTest("arrow up") }
    let expected = picker.songs[0].id
    editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
    await wait("play chosen song") {
      self.current?.id == expected && self.statusValue?.playing == true
        && (self.statusValue?.time ?? 0) > 0.6
    }
    guard !picker.isVisible, !window.isVisible, !NSApp.isActive else {
      stopTest("focus after playback")
    }
    print("PASS Spotlight launch, arrows, Return, background playback")
    fflush(stdout)
    let url = URL(string: base + "?q=radiohead%20nude")!
    await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
      NSWorkspace.shared.open(
        [url], withApplicationAt: Bundle.main.bundleURL,
        configuration: NSWorkspace.OpenConfiguration()
      ) { _, _ in done.resume() }
    }
    await wait("warm search") { picker.isVisible && picker.field.stringValue == "radiohead nude" }
    picker.field.stringValue = "daft punk one more time"
    picker.search(immediately: false)
    await wait("edit search") {
      picker.songs.first?.artist.lowercased().contains("daft punk") == true
    }
    guard let editor = picker.field.currentEditor() as? NSTextView else { stopTest("no edit") }
    editor.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
    await delay(0.6)
    guard !picker.isVisible, !window.isVisible, playing, current?.id == expected, route == .home
    else { stopTest("cancel search") }
    print("PASS warm search, edit, Escape, unchanged track and page")
    exit(0)
  }
}
