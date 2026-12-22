import AppKit
import WebKit

extension App {
  func configureTest() {
    library =
      #"{"favorites":[{"id":"00000000001","title":"Saved","artist":"Artist","img":""}],"recent":[]}"#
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
  func startTests() {
    Task { @MainActor in
      if CommandLine.arguments.contains("--benchmark") {
        benchmark()
        return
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
      for bad in ["riffmusic://controls/next?x=1", "riffmusic://controls/delete",
                  "https://controls/next", "riffmusic://controls/next/extra"] {
        guard WidgetAction(url: URL(string: bad)!) == nil else { stopTest("invalid widget URL") }
      }
      application(NSApp, open: [WidgetAction.toggle.url])
      await wait("widget pause") { self.statusValue?.playing == false }
      application(NSApp, open: [WidgetAction.toggle.url])
      await wait("widget resume") { self.statusValue?.playing == true }
      click(ui.player.play)
      await wait("pause") { self.statusValue?.playing == false }
      click(ui.player.heart)
      guard favoriteIDs.contains(item.id) && favoriteIDs.contains("00000000001") else {
        stopTest("favorites migration")
      }
      application(NSApp, open: [WidgetAction.queue.url])
      guard route == .queue else { stopTest("widget queue") }
      await wait("queue") { self.queue.count > 1 }
      snapshot("queue")
      let next = queue[1]
      application(NSApp, open: [WidgetAction.next.url])
      await wait("widget skip") { self.playing && self.current?.id == next.id }
      application(NSApp, open: [WidgetAction.previous.url])
      await wait("widget previous") { self.playing && self.current?.id == item.id }
      pick(next)
      await wait("next song") { self.playing && self.current?.id == next.id }
      send("skip")
      await wait("seek") { (self.statusValue?.time ?? 0) > 8 }
      send("playing")
      await delay(0.7)
      snapshot("now")
      application(NSApp, open: [WidgetAction.mini.url])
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
