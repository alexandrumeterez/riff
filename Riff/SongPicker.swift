import AppKit

private final class SongChoice: Button {
  let art = Art(6), name = text("", 15, .semibold), artist = text("", 13, .regular, muted)
  let time = text("", 12, .medium, muted), play = NSImageView()

  init() {
    super.init()
    add(art, name, artist, time, play)
    layer?.cornerRadius = 11
    play.image = symbol("play.fill", 13, .bold)
    play.contentTintColor = coal
    play.fill(accent, 14)
    time.alignment = .right
    time.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
  }
  required init?(coder: NSCoder) { fatalError() }

  func configure(_ song: Item) {
    art.load(song.img, 140)
    name.stringValue = song.title
    artist.stringValue = song.artist
    time.stringValue = song.duration ?? ""
    describe("Play " + song.title + " — " + song.artist)
  }

  func selectRow(_ selected: Bool) {
    normal = selected ? color(0x483233) : .clear
    hover = selected ? color(0x513638) : color(0xffffff, 0.06)
    play.isHidden = !selected
    setAccessibilitySelected(selected)
    paint()
  }

  override func layout() {
    super.layout()
    let w = bounds.width
    art.place(10, 7, 42, 42)
    name.place(64, 8, w - 188, 21)
    artist.place(64, 30, w - 188, 18)
    time.place(w - 118, 20, 54, 17)
    play.place(w - 44, 14, 28, 28)
  }
}

// A short-lived search independent of the current page, queue and navigation history.
final class SongPicker: NSPanel, NSTextFieldDelegate {
  private unowned let app: App
  private let root = Pane(color(0x1e1e22))
  let field = NSTextField()
  private let message = text("", 14, .medium, muted)
  private let hint = text("", 12, .medium, muted)
  private let closeButton = Button("", "Close  Esc")
  private let divider = Pane(color(0xffffff, 0.09))
  private let choices = (0..<6).map { _ in SongChoice() }
  private var queryTask: URLSessionDataTask?
  private var revision = 0
  private var dismissing = false
  private var needsFocus = false
  private var restoreFocus = false
  private var top: CGFloat = 0
  private(set) var songs: [Item] = []
  private(set) var selected = 0
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }

  init(_ app: App) {
    self.app = app
    super.init(
      contentRect: NSRect(x: 0, y: 0, width: 628, height: 170),
      styleMask: [.borderless], backing: .buffered, defer: false)
    title = "Play in Riff"
    isReleasedWhenClosed = false
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    hidesOnDeactivate = false
    level = .floating
    collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
    contentView = root
    root.layer?.cornerRadius = 21
    root.layer?.cornerCurve = .continuous
    root.layer?.borderWidth = 1
    root.layer?.borderColor = color(0xffffff, 0.16).cgColor
    root.layer?.masksToBounds = true

    let glass = NSImageView()
    let mark = NSImageView()
    let logo = text("Riff", 15, .bold)
    glass.image = symbol("magnifyingglass", 23, .medium)
    glass.contentTintColor = muted
    mark.image = symbol("waveform", 17, .bold)
    mark.contentTintColor = accent
    field.isBordered = false
    field.drawsBackground = false
    field.focusRingType = .none
    field.font = .systemFont(ofSize: 23, weight: .regular)
    field.textColor = ink
    field.placeholderString = "Search songs or artists"
    field.cell?.usesSingleLineMode = true
    field.cell?.isScrollable = true
    field.setAccessibilityLabel("Search songs or artists")
    field.delegate = self
    message.alignment = .center
    let line = Pane(color(0xffffff, 0.09))
    closeButton.caption("esc", muted, 12, .medium)
    closeButton.normal = color(0xffffff, 0.07)
    closeButton.handler = { [weak self] in self?.dismiss() }
    root.add(glass, field, mark, logo, line, message, divider, hint, closeButton)
    glass.place(20, 18, 27, 28)
    field.place(58, 17, 459, 32)
    mark.place(535, 22, 23, 21)
    logo.place(563, 23, 45, 21)
    line.place(0, 63, 628, 1)
    message.place(18, 88, 592, 21)
    for (i, choice) in choices.enumerated() {
      choice.handler = { [weak self] in self?.choose(i) }
      root.addSubview(choice)
      choice.place(9, CGFloat(72 + 58 * i), 610, 56)
    }
  }

  func present(_ query: String) {
    if !isVisible {
      restoreFocus = !app.widgetFocus.alreadyActive || !app.window.isVisible
      let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
      let area =
        (screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
      top = min(area.maxY - 12, max(area.maxY - area.height * 0.235, area.minY + 478))
      setFrameTopLeftPoint(NSPoint(x: area.midX - frame.width / 2, y: top))
    }
    app.widgetFocus.cancel()
    field.stringValue = query
    search(immediately: true)
    // When Launch Services activates an existing player it can restore the old
    // key window after delivering the URL. Focus the field after that transition.
    needsFocus = true
    NSApp.activate()
    if app.window.isVisible {
      orderFront(nil)
    } else {
      focusField()
    }
    finishPresentation()
  }

  func finishPresentation() {
    guard needsFocus else { return }
    DispatchQueue.main.async { [weak self] in
      guard let self, self.needsFocus, self.isVisible, NSApp.isActive else { return }
      self.focusField()
      self.needsFocus = false
    }
  }

  private func focusField() {
    makeKeyAndOrderFront(nil)
    makeFirstResponder(field)
    field.currentEditor()?.selectedRange = NSRange(
      location: field.stringValue.utf16.count, length: 0)
  }

  private func invalidateSearch() {
    revision += 1
    queryTask?.cancel()
    queryTask = nil
  }

  override func becomeKey() {
    super.becomeKey()
    level = .floating
  }

  override func resignKey() {
    super.resignKey()
    guard isVisible, !dismissing else { return }
    // A handoff through Spotlight can briefly reactivate its previous app.
    // Keep the search, but don't leave a floating panel above someone else's work.
    level = .normal
    DispatchQueue.main.async { [weak self] in
      guard let self, self.isVisible, !self.needsFocus, !self.isKeyWindow,
        self.app.window.isKeyWindow
      else { return }
      self.dismiss(returnFocus: false)
    }
  }

  func dismiss(returnFocus: Bool = true) {
    guard isVisible, !dismissing else { return }
    needsFocus = false
    dismissing = true
    defer { dismissing = false }
    invalidateSearch()
    orderOut(nil)
    if restoreFocus && returnFocus { app.widgetFocus.playback(app.window, afterPicker: true) }
    songs.removeAll()
    field.stringValue = ""
  }

  private func render(_ matches: [Item], _ status: String) {
    songs = matches
    selected = 0
    for (i, choice) in choices.enumerated() {
      choice.isHidden = i >= songs.count
      if !choice.isHidden {
        choice.configure(songs[i])
        choice.selectRow(i == 0)
      }
    }
    message.stringValue = status
    message.isHidden = !songs.isEmpty
    hint.stringValue =
      songs.isEmpty ? "YouTube Music" : "↑ ↓   Choose      ↵   Play      ⌘↵   Show all in Riff"
    let y = CGFloat(78 + 58 * max(1, songs.count))
    divider.place(0, y, 628, 1)
    hint.place(21, y + 13, 513, 18)
    closeButton.place(570, y + 9, 39, 24)
    let h = y + 43
    setFrame(NSRect(x: frame.minX, y: top - h, width: 628, height: h), display: true)
  }

  func controlTextDidChange(_ obj: Notification) { search(immediately: false) }

  func search(immediately: Bool) {
    invalidateSearch()
    let term = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    if term.isEmpty {
      render(
        Array(app.recent.prefix(choices.count)),
        "Type a song title or artist to search YouTube Music.")
      return
    }
    guard term.count <= 256 else {
      render([], "Try a shorter search.")
      return
    }
    render([], "Searching YouTube Music…")
    let ticket = revision
    let run = { [weak self] in
      guard let self, self.revision == ticket else { return }
      self.fetch(term, ticket, songsOnly: true)
    }
    if immediately {
      run()
    } else {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: run)
    }
  }

  private func fetch(_ term: String, _ ticket: Int, songsOnly: Bool) {
    // Use the same Songs filter as the website, with a fallback for video-only releases.
    let params = songsOnly ? "EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D" : ""
    let route = Route("search", term, params)
    queryTask = Catalog.fetch(route, version: app.version) { [weak self] page in
      guard let self, self.revision == ticket else { return }
      self.queryTask = nil
      guard let page else {
        self.render([], "Couldn’t reach YouTube Music. Press Return to retry.")
        return
      }
      var seen = Set<String>()
      let matches = page.tracks.filter {
        seen.insert([$0.title, $0.artist, $0.duration ?? ""].joined(separator: "\n")).inserted
      }
      if matches.isEmpty && songsOnly {
        self.fetch(term, ticket, songsOnly: false)
        return
      }
      self.render(
        Array(matches.prefix(self.choices.count)),
        "No songs found. Try a different title or artist.")
    }
  }

  func move(_ step: Int) {
    guard !songs.isEmpty else { return }
    choices[selected].selectRow(false)
    selected = (selected + step + songs.count) % songs.count
    choices[selected].selectRow(true)
    NSAccessibility.post(element: choices[selected], notification: .focusedUIElementChanged)
  }

  func choose(_ index: Int) {
    guard songs.indices.contains(index) else { return }
    let song = songs[index]
    if app.advert {
      hint.stringValue = "An ad is playing. Try again when it ends."
      return
    }
    if app.current?.id == song.id && app.hasPlayer {
      if !app.playing { app.send("play") }
    } else {
      app.playTrack(song)
    }
    dismiss()
  }

  func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
    switch command {
    case #selector(NSResponder.moveDown(_:)): move(1)
    case #selector(NSResponder.moveUp(_:)): move(-1)
    case #selector(NSResponder.cancelOperation(_:)): dismiss()
    case #selector(NSResponder.insertNewline(_:)):
      if songs.isEmpty {
        if queryTask == nil { search(immediately: true) }
      } else {
        choose(selected)
      }
    default: return false
    }
    return true
  }

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if event.keyCode == 36 && event.modifierFlags.contains(.command) {
      let q = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
      dismiss(returnFocus: false)
      app.show()
      if !q.isEmpty { app.go(Route("search", q)) } else { app.send("search") }
      return true
    }
    return super.performKeyEquivalent(with: event)
  }
}
