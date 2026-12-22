import AppKit
import WebKit

extension App {
  var position: Stop {
    Stop(route: route, offset: scroll.contentView.bounds.minY, shelves: offsets)
  }
  func go(_ dest: Route, restore: Stop? = nil) {
    if advert { return }
    if standard {
      forceWeb = false
      displayWeb(false)
    }
    if compact { setCompact(false) }
    if restore == nil && route != dest {
      past.append(position)
      if past.count > 80 { past.removeFirst() }
      future = []
    }
    let same = route == dest
    route = dest
    offsets = restore?.shelves ?? [:]
    ui.field.stringValue = route.search ? route.title : ""
    window.makeFirstResponder(table)
    ui.refresh()
    if same && restore == nil && !route.local && page.first != nil && notice == nil {
      render()
      return
    }
    load(restore?.offset)
  }
  func filter(_ entry: Item) {
    if route.search {
      go(Route("search", route.title, entry.params == route.params ? "" : entry.params ?? ""))
    } else if route.key == Route.home.key && entry.browse == route.key
      && entry.params == route.params
    {
      go(.home)
    } else {
      pick(entry)
    }
  }
  func pick(_ item: Item) {
    if item.playable {
      if current?.id == item.id {
        send("play")
        return
      }
      playTrack(item, fromQueue: route == .queue || route == .playing)
    } else if item.browse != nil {
      go(item.route)
    }
  }
  func store(_ result: Page, for destination: Route) {
    pages[destination] = result
    age.removeAll { $0 == destination }
    age.append(destination)
    if age.count > 22 { pages.removeValue(forKey: age.removeFirst()) }
  }
  func publish(_ result: Page, _ dest: Route, _ y: CGFloat? = nil) {
    if result.first != nil && !dest.local { store(result, for: dest) }
    guard route == dest else { return }
    page = result
    notice = nil
    if result.first == nil && result.filters.isEmpty {
      notice =
        dest.search
        ? ("No results for this search.", "search")
        : ("This page isn’t available in Riff yet.", "webpage")
    }
    render(restore: y)
  }
  func load(_ y: CGFloat? = nil, force: Bool = false) {
    generation += 1
    let g = generation
    let dest = route
    request?.cancel()
    request = nil
    loadingMore = false
    notice = nil
    page = Page(title: route.title)
    if dest.local {
      rebuildLocal(restore: y)
      if dest == .queue || dest == .playing { readQueue() }
      return
    }
    if !force, let cached = pages[dest] {
      publish(cached, dest, y)
      return
    }
    if dest.account && !signedIn {
      notice =
        hasPlayer
        ? ("Sign in to see your YouTube Music library.", "signin")
        : ("Connecting to your library…", "")
      render()
      return
    }
    notice = (dest.search ? "Searching…" : "Loading…", "")
    render()
    if signedIn && (dest.account || accountPages.contains(dest) || dest.key == Route.home.key) {
      loadAccount(dest, g, y)
      return
    }
    request = Catalog.fetch(dest, version: version) { [weak self] result in
      guard let self, self.generation == g else { return }
      if let result, result.first != nil || !result.filters.isEmpty || dest.search {
        self.publish(result, dest, y)
      } else if self.signedIn && !dest.search {
        self.loadAccount(dest, g, y)
      } else if let result {
        self.publish(result, dest, y)
      } else {
        self.notice = ("Couldn’t load this page. Check your connection.", "reload")
        self.render()
      }
    }
  }
  func loadAccount(_ dest: Route, _ g: Int, _ y: CGFloat? = nil) {
    invoke("accountPage", ["key": dest.key, "params": dest.params]) { [weak self] raw in
      guard let self, self.generation == g else { return }
      self.readAccountPage(raw as? String ?? "", dest, g, y)
    }
  }
  func readAccountPage(_ string: String, _ dest: Route, _ g: Int, _ y: CGFloat? = nil) {
    let session = sessionNumber
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let raw = try? JSONSerialization.jsonObject(with: Data(string.utf8))
      // Account continuations belong to the authenticated site session.
      // Never replay them through the signed-out catalog client.
      var parsed = Catalog.parse(Field(raw), route: dest)
      parsed.next = nil
      let result = parsed
      DispatchQueue.main.async { [weak self] in
        guard let self, self.sessionNumber == session, self.signedIn else { return }
        if result.first != nil {
          self.store(result, for: dest)
          if dest.account {
            self.accountPages.formUnion(
              result.shelves.flatMap(\.items).filter { $0.browse != nil }.map(\.route))
          }
        }
        if self.generation == g && self.route == dest {
          if result.first == nil && self.page.first != nil { return }
          self.publish(result, dest, y)
        }
      }
    }
  }
  func loadMore() {
    guard let token = page.next, !loadingMore else { return }
    let g = generation
    loadingMore = true
    render(keep: true)
    request = Catalog.fetch(route, version: version, token: token) { [weak self] result in
      guard let self, self.generation == g else { return }
      self.loadingMore = false
      if let result, result.first != nil {
        for s in result.shelves {
          if let last = self.page.shelves.last, !s.cards && !last.cards && s.title.isEmpty {
            let n = self.page.shelves.count - 1
            self.page.shelves[n].items += s.items
          } else {
            self.page.shelves.append(s)
          }
        }
        self.page.next = result.next == token ? nil : result.next
        self.store(self.page, for: self.route)
      } else if result != nil {
        self.page.next = nil
        self.store(self.page, for: self.route)
      } else {
        self.tell("Couldn’t load more music. Try again.")
      }
      self.render(keep: true)
    }
  }
  func rebuildLocal(restore y: CGFloat? = nil) {
    guard route.local else { return }
    page = Page(title: route.title)
    notice = nil
    let list = route == .recent ? recent : route == .favorites ? favorites : queue
    if !list.isEmpty {
      page.shelves = [Shelf(title: route == .playing ? "Play queue" : "", items: list)]
    } else {
      let label =
        route == .recent
        ? "Songs you play will appear here."
        : route == .favorites
          ? "Click the heart beside a song to save it here." : "Play a song to start a queue."
      notice = (label, "search")
    }
    render(restore: y)
  }
  func save() {
    guard
      let data = try? JSONEncoder().encode(CollectionData(recent: recent, favorites: favorites)),
      data.count <= 4_000_000
    else {
      tell("Couldn’t save your collection.")
      return
    }
    library = String(decoding: data, as: UTF8.self)
  }
  func favorite(_ item: Item) {
    if favoriteIDs.remove(item.id) != nil {
      favorites.removeAll { $0.id == item.id }
    } else {
      favorites.insert(item, at: 0)
      favoriteIDs.insert(item.id)
    }
    save()
    ui.player.refresh()
    if route == .favorites { rebuildLocal(restore: position.offset) } else { refreshVisible() }
  }
  func refreshVisible() {
    let range = table.rows(in: table.visibleRect)
    guard range.length > 0, range.location != NSNotFound, range.location < rows.count else {
      return
    }
    let indices = IndexSet(
      integersIn: range.location..<min(rows.count, range.location + range.length))
    table.reloadData(forRowIndexes: indices, columnIndexes: IndexSet(integer: 0))
  }
  func clearHistory() {
    let alert = NSAlert()
    alert.messageText = "Clear Recently Played?"
    alert.informativeText = "This removes the songs from Riff’s history on this Mac."
    alert.addButton(withTitle: "Clear history")
    alert.addButton(withTitle: "Cancel")
    alert.beginSheetModal(for: window) { [weak self] response in
      guard let self, response == .alertFirstButtonReturn else { return }
      self.recent = []
      self.save()
      self.ui.refreshLinks()
      self.rebuildLocal()
    }
  }
  @objc func submit(_ sender: NSSearchField) {
    let s = sender.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.isEmpty {
      if route.search { go(.home) }
      return
    }
    go(Route("search", s))
  }
  func controlTextDidChange(_ obj: Notification) { ui.key.isHidden = !ui.field.stringValue.isEmpty }
  func send(_ action: String) {
    if advert && !["play", "mute", "browser"].contains(action) { return }
    switch action {
    case "home": go(.home)
    case "library": go(.library)
    case "explore": go(.explore)
    case "favorites": go(.favorites)
    case "recent": go(.recent)
    case "queue", "playing":
      let target: Route = action == "queue" ? .queue : .playing
      if compact {
        setCompact(false)
      } else if target == route {
        if past.isEmpty { go(.home) } else { send("back") }
      } else if current == nil && target == .playing {
        send("search")
      } else {
        go(target)
      }
    case "search":
      if standard {
        forceWeb = false
        displayWeb(false)
      }
      setCompact(false)
      window.makeFirstResponder(ui.field)
      ui.field.selectText(nil)
    case "favorite":
      if let item = current { favorite(item) } else { tell("Play a song to save it here.") }
    case "mini": setCompact(!compact)
    case "back":
      if standard {
        web.goBack()
      } else if let last = past.popLast() {
        future.append(position)
        go(last.route, restore: last)
      }
    case "forward":
      if standard {
        web.goForward()
      } else if let next = future.popLast() {
        past.append(position)
        go(next.route, restore: next)
      }
    case "layout":
      forceWeb = !standard
      displayWeb(forceWeb)
      if !standard && !isMusic {
        signingIn = false
        reload()
      } else if !standard {
        connect(sessionNumber)
      }
    case "video":
      forceWeb = true
      displayWeb(true)
      invoke("video")
    case "webpage":
      forceWeb = true
      displayWeb(true)
      if !route.local {
        invoke(
          "openPage",
          ["key": route.key, "params": route.params, "query": route.search ? route.title : ""])
      }
    case "signin":
      signingIn = true
      forceWeb = false
      displayWeb(true)
      if hasPlayer { invoke("signin") } else if !web.isLoading { reload() }
    case "browser":
      let url =
        (standard || route.local) && web.url?.host == home.host ? web.url ?? home : route.link
      NSWorkspace.shared.open(url)
    case "reload":
      if standard {
        web.reload()
      } else {
        load(force: true)
        if !hasPlayer { reload() }
      }
    case "skip", "rewind":
      invoke("seek", ["value": (statusValue?.time ?? 0) + (action == "skip" ? 10.0 : -10.0)])
      refreshSoon()
    case "play", "previous", "next", "mute", "shuffle", "repeat":
      if current == nil && !standard && action != "mute" {
        if let first = page.tracks.first { pick(first) } else { send("search") }
        return
      }
      if action == "play" {
        playing.toggle()
        ui.player.refresh()
        updateTitle()
      }
      invoke(action) { [weak self] response in
        if response as? Bool == false { self?.tell("This control isn’t available for this track.") }
        self?.refreshSoon()
      }
    default: break
    }
  }
}
