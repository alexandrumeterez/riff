import AppKit
import WebKit

func decode<T: Decodable>(_ type: T.Type, from raw: Any?) -> T? {
  guard let raw, JSONSerialization.isValidJSONObject(raw),
    let data = try? JSONSerialization.data(withJSONObject: raw)
  else { return nil }
  return try? JSONDecoder().decode(type, from: data)
}
extension App {
  func invoke(_ op: String, _ args: [String: Any] = [:], _ done: ((Any?) -> Void)? = nil) {
    guard isMusic, web.url?.host == "music.youtube.com" else {
      done?(nil)
      return
    }
    web.callAsyncJavaScript(script, arguments: ["op": op, "args": args], in: nil, in: .page) {
      res in
      switch res {
      case .success(let value): done?(value)
      case .failure(let err):
        #if TEST
          print("WebKit", op, err.localizedDescription)
        #endif
        done?(nil)
      }
    }
  }
  func connect(_ session: Int, _ attempt: Int = 0) {
    guard isMusic, session == sessionNumber else { return }
    invoke("session") { [weak self] value in
      guard let self, session == self.sessionNumber else { return }
      guard let info = value as? [String: Any] else {
        if attempt < 32 {
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            self.connect(session, attempt + 1)
          }
        } else {
          self.displayWeb(true)
        }
        return
      }
      self.hasPlayer = true
      self.web.isHidden = !self.standard
      if let v = info["version"] as? String, v.hasPrefix("1."), v.count < 40 { self.version = v }
      let signed = info["signedIn"] as? Bool ?? false
      let wasSignedIn = self.signedIn
      if signed || wasSignedIn {
        self.pages.removeAll()
        self.age.removeAll()
        self.accountPages.removeAll()
      }
      self.signedIn = signed
      self.playlists = decode([Item].self, from: info["links"]) ?? []
      self.accountPages.formUnion(self.playlists.map(\.route))
      self.ui.refreshLinks()
      self.ui.refresh()
      if self.route.account || (wasSignedIn && !signed && !self.route.local) { self.load() }
      if let home = info["home"] as? String, !home.isEmpty && signed {
        if self.route == .home {
          self.request?.cancel()
          self.generation += 1
        }
        self.readAccountPage(home, .home, self.generation, self.position.offset)
      }
      if self.signingIn {
        self.signingIn = false
        if signed {
          self.displayWeb(false)
        } else {
          self.displayWeb(true)
          self.invoke("signin")
        }
      }
      if let item = self.pending {
        self.pending = nil
        self.playTrack(item)
      }
      self.poll()
      self.timer?.invalidate()
      let t = Timer(timeInterval: 0.65, repeats: true) { [weak self] _ in
        guard let self,
          self.playing || self.current != nil || self.pending != nil || self.standard || self.advert
        else { return }
        self.poll()
      }
      t.tolerance = 0.1
      self.timer = t
      RunLoop.main.add(t, forMode: .common)
    }
  }
  func playTrack(_ item: Item, fromQueue: Bool = false) {
    guard item.playable, !advert else { return }
    pending = item
    if !hasPlayer {
      tell("Connecting to YouTube Music…")
      if !web.isLoading && !isMusic { displayWeb(true) }
      return
    }
    loadNumber += 1
    let n = loadNumber
    ui.player.name.stringValue = item.title
    ui.player.artist.stringValue = item.artist
    ui.player.cover.load(item.img, 180)
    let args = ["id": item.id, "list": item.list ?? ""]
    invoke(fromQueue ? "choose" : "watch", args) { [weak self] response in
      guard let self, n == self.loadNumber else { return }
      if fromQueue && response as? Bool != true { self.invoke("watch", args) }
      self.refreshSoon()
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
      guard let self, n == self.loadNumber, self.pending?.id == item.id, !self.advert else {
        return
      }
      self.pending = nil
      self.ui.player.refresh()
      self.tell("Check playback in YouTube Music  ⇧⌘Y")
      self.displayWeb(true)
    }
  }
  func refreshSoon() {
    refreshWork?.cancel()
    let w = DispatchWorkItem { [weak self] in self?.poll() }
    refreshWork = w
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.075, execute: w)
  }
  func poll() {
    if polling || !hasPlayer { return }
    polling = true
    invoke("status") { [weak self] value in
      guard let self else { return }
      self.polling = false
      guard let state = decode(Playback.self, from: value) else { return }
      self.accept(state)
    }
  }
  func accept(_ s: Playback) {
    if advert != s.ad {
      advert = s.ad
      if advert {
        forceWeb = standard
        displayWeb(true)
      } else {
        displayWeb(forceWeb)
      }
    }
    ui.player.update(s)
    let changed = playing != s.playing || statusValue?.playing != s.playing
    statusValue = s
    playing = s.playing
    if s.ad { return }
    if let waiting = pending, waiting.id != s.item?.id { return }
    var trackChanged = false
    if var item = s.item {
      if item.img.isEmpty {
        item.img = pending?.img ?? "https://i.ytimg.com/vi/" + item.id + "/hqdefault.jpg"
      }
      if item.artist.isEmpty { item.artist = pending?.artist ?? "" }
      pending = nil
      trackChanged = current?.id != item.id
      if item != current {
        current = item
        nowPlaying = [item.title, item.artist].filter { !$0.isEmpty }.joined(separator: " — ")
        ui.player.refresh()
        updateTitle()
      }
      if playing && s.time > 0.45 && lastRecent != item.id {
        lastRecent = item.id
        recent.removeAll { $0.id == item.id }
        recent.insert(item, at: 0)
        recent = Array(recent.prefix(80))
        save()
        if playlists.isEmpty { ui.refreshLinks() }
        if route == .recent { rebuildLocal(restore: position.offset) }
      }
    }
    if changed || trackChanged {
      ui.player.refresh()
      updateTitle()
      if trackChanged { readQueue() }
      if route == .playing {
        rebuildLocal(restore: position.offset)
      } else if !page.image.isEmpty || !page.shelves.allSatisfy(\.cards) {
        refreshVisible()
      }
    }
  }
  func readQueue() {
    guard hasPlayer else { return }
    let id = current?.id
    invoke("queue") { [weak self] result in
      guard let self, self.current?.id == id, let list = decode([Item].self, from: result),
        self.queue != list
      else { return }
      self.queue = list
      if self.route == .queue || self.route == .playing {
        self.rebuildLocal(restore: self.position.offset)
      }
    }
  }
}
