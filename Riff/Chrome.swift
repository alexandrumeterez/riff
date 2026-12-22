import AppKit

final class Player: Pane {
  weak var owner: App?
  let info = Button("", "Now Playing"), cover = Art(6)
  let name = text("Nothing playing", 14, .semibold),
    artist = text("Search for a song", 12, .medium, muted)
  let heart = Button("heart", "Add to Favorites  ⌘L", 16),
    shuffle = Button("shuffle", "Shuffle", 15)
  let previous = Button("backward.end.fill", "Previous  ⌘←", 17),
    play = Button("play.fill", "Play  ⌘P", 17)
  let next = Button("forward.end.fill", "Next  ⌘→", 17), loop = Button("repeat", "Repeat", 15)
  let time = text("0:00", 11, .medium, muted), total = text("0:00", 11, .medium, muted)
  let seek = NSSlider(value: 0, minValue: 0, maxValue: 1, target: nil, action: nil)
  let queue = Button("list.bullet", "Queue  ⌘6", 17),
    mute = Button("speaker.wave.2.fill", "Mute  ⌥⌘M", 14)
  let volume = NSSlider(value: 1, minValue: 0, maxValue: 1, target: nil, action: nil)
  let mini = Button("pip.enter", "Mini player  ⇧⌘M", 17)
  let hair = Pane(color(0xffffff, 0.08))
  init() {
    super.init(coal)
    add(
      hair, info, heart, shuffle, previous, play, next, loop, time, seek, total, queue, mute,
      volume, mini)
    info.add(cover, name, artist)
    play.normal = ink
    play.hover = accent
    play.contentTintColor = coal
    play.layer?.cornerRadius = 18
    time.alignment = .right
    for field in [time, total] {
      field.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
    }
    for slider in [seek, volume] {
      slider.controlSize = .small
      slider.isContinuous = false
      slider.target = self
      slider.action = #selector(moved(_:))
      slider.trackFillColor = ink
    }
    seek.setAccessibilityLabel("Playback position")
    volume.setAccessibilityLabel("Volume")
    for (b, key) in [
      (info, "playing"), (heart, "favorite"), (shuffle, "shuffle"), (previous, "previous"),
      (play, "play"), (next, "next"), (loop, "repeat"), (queue, "queue"), (mute, "mute"),
      (mini, "mini"),
    ] {
      b.handler = { [weak self] in self?.owner?.send(key) }
    }
    seek.isEnabled = false
    heart.isEnabled = false
  }
  @objc func moved(_ slider: NSSlider) {
    owner?.invoke(slider === seek ? "seek" : "volume", ["value": slider.doubleValue])
    owner?.refreshSoon()
  }
  func refresh() {
    guard let a = owner else { return }
    if let track = a.current {
      name.stringValue = track.title
      artist.stringValue = track.artist
      cover.load(track.img, 180)
      info.describe(track.title + " — " + track.artist)
    }
    let loved = a.favoriteIDs.contains(a.current?.id ?? "")
    heart.isEnabled = a.current != nil
    heart.setIcon(loved ? "heart.fill" : "heart", 16)
    heart.contentTintColor = loved ? accent : muted
    heart.describe(loved ? "Remove from Favorites  ⌘L" : "Add to Favorites  ⌘L")
    play.setIcon(a.playing ? "pause.fill" : "play.fill", 16)
    play.describe(a.playing ? "Pause  ⌘P" : "Play  ⌘P")
    queue.contentTintColor = a.route == .queue ? accent : ink
    mini.setIcon(a.compact ? "pip.exit" : "pip.enter")
    mini.describe(a.compact ? "Full player  ⇧⌘M" : "Mini player  ⇧⌘M")
    needsLayout = true
  }
  func update(_ s: Playback) {
    if !(seek.cell?.isHighlighted ?? false) {
      if seek.maxValue != s.total { seek.maxValue = max(1, s.total) }
      seek.doubleValue = s.time
      seek.isEnabled = s.total > 0 && !s.ad
      let t = timestamp(s.time)
      let d = timestamp(s.total)
      if time.stringValue != t { time.stringValue = t }
      if total.stringValue != d { total.stringValue = d }
    }
    if !(volume.cell?.isHighlighted ?? false) { volume.doubleValue = s.muted ? 0 : s.volume }
    if s.muted != owner?.statusValue?.muted {
      mute.setIcon(s.muted ? "speaker.slash.fill" : "speaker.wave.2.fill", 14)
      mute.describe(s.muted ? "Unmute" : "Mute")
    }
    if s.shuffle != owner?.statusValue?.shuffle {
      shuffle.contentTintColor = s.shuffle == true ? accent : muted
    }
    if s.repeatMode != owner?.statusValue?.repeatMode {
      loop.setIcon(s.repeatMode == "ONE" ? "repeat.1" : "repeat", 15)
      loop.contentTintColor = s.repeatMode == nil || s.repeatMode == "NONE" ? muted : accent
    }
  }
  override func layout() {
    super.layout()
    let w = bounds.width
    let small = owner?.compact == true
    let cx = w / 2
    let cy: CGFloat = small ? 73 : 30
    hair.place(0, 0, w, 1)
    for v in [queue, mute, volume, shuffle, loop] as [NSView] { v.isHidden = small }
    let left = small ? w - 110 : min(w * 0.28, 400)
    info.place(14, small ? 8 : 12, left, small ? 50 : 66)
    let size: CGFloat = small ? 46 : 56
    cover.place(5, small ? 2 : 5, size, size)
    name.place(size + 19, small ? 6 : 13, left - size - 26, 20)
    artist.place(size + 19, small ? 27 : 35, left - size - 26, 18)
    heart.place(small ? w - 90 : left + 14, small ? 16 : 29, 32, 32)
    for (i, b) in [shuffle, previous, play, next, loop].enumerated() {
      b.place(cx + CGFloat(i - 2) * 46 - 18, cy - 18, 36, 36)
    }
    let width = small ? w - 22 : min(680, w * 0.385)
    let start = (w - width) / 2
    let sy: CGFloat = small ? 94 : 55
    time.place(start, sy + 3, 45, 17)
    total.place(start + width - 45, sy + 3, 45, 17)
    seek.place(start + 51, sy, width - 102, 22)
    let volWidth = min(110, w * 0.085)
    queue.place(w - 137 - volWidth, 28, 34, 34)
    mute.place(w - 98 - volWidth, 28, 32, 34)
    volume.place(w - 64 - volWidth, 34, volWidth, 22)
    mini.place(w - 49, small ? 16 : 28, 34, 34)
  }
  required init?(coder: NSCoder) { fatalError() }
}
final class Interface: Pane {
  weak var owner: App?
  let side = Pane(color(0x101012)), main = Gradient(), top = Pane(color(0x141416)),
    player = Player()
  let brand = Button(), wave = NSImageView(), word = text("Riff", 25, .bold)
  let back = Button("chevron.left", "Back  ⌘[", 15),
    forward = Button("chevron.right", "Forward  ⌘]", 15)
  let field = NSSearchField(), searchBox = Pane(), key = text("⌘ K", 11, .medium, muted)
  let account = Button(), source = Navigation("play.circle", "YouTube Music")
  let localLabel = text("ON THIS MAC", 10, .bold, muted), jump = text("", 10, .bold, muted)
  let divider = Pane(color(0xffffff, 0.09)), divider2 = Pane(color(0xffffff, 0.09))
  var nav = [Route: Navigation]()
  let links = NSScrollView(), linkStack = Pane()
  var rail: CGFloat = 210
  var lastWidth: CGFloat = 0
  var buttons: [(Route, String)] {
    [
      (.home, "house.fill"), (.explore, "safari"), (.library, "books.vertical"),
      (.favorites, "heart"), (.recent, "clock.arrow.circlepath"), (.queue, "list.bullet"),
    ]
  }
  init(_ a: App) {
    super.init(coal)
    owner = a
    player.owner = a
    add(main, side, top, player)
    main.addSubview(a.scroll)
    top.add(back, forward, searchBox, account)
    searchBox.add(field, key)
    side.add(brand, localLabel, jump, divider, divider2, source, links)
    links.documentView = linkStack
    links.drawsBackground = false
    links.hasVerticalScroller = false
    brand.add(wave, word)
    wave.image = symbol("waveform", 27, .bold)
    wave.contentTintColor = accent
    brand.describe("Riff Home")
    brand.handler = { [weak a] in a?.send("home") }
    for (route, icon) in buttons {
      let b = Navigation(icon, route.title) { [weak a] in a?.go(route) }
      nav[route] = b
      side.addSubview(b)
    }
    source.iconView.contentTintColor = color(0xff455c)
    source.handler = { [weak a] in a?.send("layout") }
    back.handler = { [weak a] in a?.send("back") }
    forward.handler = { [weak a] in a?.send("forward") }
    back.normal = color(0x252528)
    forward.normal = back.normal
    back.layer?.cornerRadius = 16
    forward.layer?.cornerRadius = 16
    account.layer?.cornerRadius = 17
    account.handler = { [weak a] in a?.send(a?.signedIn == true ? "layout" : "signin") }
    searchBox.fill(color(0x29292c), 20)
    field.isBordered = false
    field.isBezeled = false
    field.drawsBackground = false
    field.focusRingType = .none
    field.font = .systemFont(ofSize: 15)
    field.placeholderString = "Search songs, artists, albums and playlists"
    field.sendsWholeSearchString = true
    field.sendsSearchStringImmediately = false
    field.target = a
    field.action = #selector(App.submit(_:))
    field.delegate = a
    key.alignment = .center
    key.fill(color(0x38383c), 4)
    refresh()
  }
  func refresh() {
    guard let a = owner else { return }
    for (r, b) in nav { b.selected = r.key == a.route.key }
    for (b, enabled) in [(back, !a.past.isEmpty), (forward, !a.future.isEmpty)] {
      b.isEnabled = enabled
      b.alphaValue = enabled ? 1 : 0.45
    }
    account.caption(a.signedIn ? "Account" : "Sign in", a.signedIn ? ink : coal)
    account.normal = a.signedIn ? color(0x28282d) : ink
    account.hover = a.signedIn ? color(0x434347) : color(0xffd9cf)
    key.isHidden = !field.stringValue.isEmpty
    player.queue.contentTintColor = a.route == .queue ? accent : ink
  }
  func refreshLinks() {
    guard let a = owner else { return }
    let playlists = !a.playlists.isEmpty
    let items = playlists ? a.playlists : Array(a.recent.prefix(12))
    jump.stringValue = playlists ? "PLAYLISTS" : "JUMP BACK IN"
    jump.isHidden = items.isEmpty
    divider2.isHidden = items.isEmpty
    linkStack.subviews = []
    for item in items {
      let b = Navigation("music.note.list", item.title) { [weak a] in a?.pick(item) }
      b.label.font = .systemFont(ofSize: 13, weight: .medium)
      if !item.img.isEmpty {
        b.iconView.isHidden = true
        let art = Art(4)
        art.load(item.img, 72)
        art.place(7, 4, 30, 30)
        b.addSubview(art)
      }
      linkStack.addSubview(b)
    }
    needsLayout = true
  }
  override func layout() {
    super.layout()
    guard let a = owner else { return }
    let small = a.compact
    let w = bounds.width
    let h = bounds.height
    for v in [side, top, main] as [NSView] { v.isHidden = small }
    player.place(0, small ? 0 : h - 90, w, small ? h : 90)
    if small { return }
    rail = min(245, max(198, round(0.176 * w)))
    side.place(0, 0, rail, h - 90)
    top.place(rail, 0, w - rail, 68)
    main.place(rail, 68, w - rail, h - 158)
    a.scroll.frame = main.bounds
    brand.place(13, 10, 120, 47)
    wave.place(10, 8, 36, 30)
    word.place(53, 6, 63, 34)
    for (i, pair) in buttons.enumerated() {
      nav[pair.0]?.place(12, 70 + CGFloat(i) * 42 + (i >= 3 ? 53 : 0), rail - 24, 40)
    }
    divider.place(23, 211, rail - 46, 1)
    localLabel.place(25, 231, rail - 46, 17)
    divider2.place(23, 390, rail - 46, 1)
    jump.place(25, 409, rail - 45, 17)
    links.place(12, 432, rail - 24, h - 588)
    linkStack.place(0, 0, rail - 24, CGFloat(linkStack.subviews.count) * 39)
    for (i, b) in linkStack.subviews.enumerated() { b.place(0, CGFloat(i) * 39, rail - 24, 38) }
    source.place(12, h - 142, rail - 24, 42)
    back.place(25, 18, 32, 32)
    forward.place(66, 18, 32, 32)
    let width = min(515, w - rail - 255)
    searchBox.place(117, 14, width, 40)
    field.place(13, 9, width - 75, 24)
    key.place(width - 51, 10, 36, 20)
    account.place(w - rail - 114, 17, 89, 34)
    if lastWidth != main.bounds.width {
      lastWidth = main.bounds.width
      let colWidth = a.scroll.contentSize.width
      a.table.tableColumns.first?.width = colWidth
      a.table.setFrameSize(NSSize(width: colWidth, height: a.table.frame.height))
      a.render(keep: true)
    }
  }
  required init?(coder: NSCoder) { fatalError() }
}
