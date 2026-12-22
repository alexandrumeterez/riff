import AppKit

enum Row {
  case filters([Item])
  case title(String, Int?, Bool)
  case cards([Item], Bool)
  case track(Item, Int)
  case hero(Item, String)
  case note(String, String)
  case more
  var kind: String {
    switch self {
    case .filters: return "filters"
    case .title: return "title"
    case .cards: return "cards"
    case .track: return "track"
    case .hero: return "hero"
    case .note: return "note"
    case .more: return "more"
    }
  }
}

final class MusicCell: NSTableCellView {
  override var isFlipped: Bool { true }
  var tiles = [Tile]()
  var song: Song?
  var heart: Button?
  func prepare(_ row: Row, controller a: App) {
    let w = bounds.width
    let p: CGFloat = 27
    if row.kind != "track" && row.kind != "cards" { subviews = [] }
    switch row {
    case .track(let item, let index):
      let s = song ?? Song()
      let b = heart ?? Button()
      if song == nil {
        song = s
        heart = b
        add(s, b)
      }
      let selected = item.id == a.current?.id && item.playable
      s.configure(item, index, selected, a.playing) { [weak a] in a?.pick(item) }
      s.place(p - 6, 1, w - 2 * p - 24, 58)
      b.isHidden = !item.playable
      if !b.isHidden {
        let on = a.favoriteIDs.contains(item.id)
        b.setIcon(on ? "heart.fill" : "heart", 15)
        b.contentTintColor = on ? accent : muted
        b.describe(on ? "Remove from Favorites" : "Add to Favorites")
        b.handler = { [weak a] in a?.favorite(item) }
        b.place(w - p - 27, 14, 32, 32)
      }
    case .cards(let items, let quick):
      let count = quick ? a.gridColumns : a.columns
      while tiles.count < items.count {
        let card = Tile()
        addSubview(card)
        tiles.append(card)
      }
      let gap: CGFloat = quick ? 12 : 3
      let inset: CGFloat = quick ? p : p - 8
      let width = (w - 2 * inset - gap * CGFloat(count - 1)) / CGFloat(count)
      for (i, tile) in tiles.enumerated() {
        tile.isHidden = i >= items.count
        if tile.isHidden { continue }
        let item = items[i]
        tile.configure(item, quick) { [weak a] in a?.pick(item) }
        tile.place(inset + (gap + width) * CGFloat(i), 0, width, quick ? 62 : width + 48)
      }
    case .title(let title, let section, let main):
      let name = text(title, main ? 28 : 23, .bold)
      let space: CGFloat = section != nil ? 125 : (a.route == .recent ? 150 : 0)
      name.place(p, main ? 17 : 20, w - 2 * p - space, 36)
      addSubview(name)
      if let i = section {
        let shelf = a.page.shelves[i]
        let offset = a.offsets[i] ?? 0
        let limit = a.shelfSize(i)
        for (n, sign) in [-1, 1].enumerated() {
          let b = Button(
            sign < 0 ? "chevron.left" : "chevron.right", sign < 0 ? "Previous items" : "More items",
            13
          ) { [weak a] in a?.turnShelf(i, sign) }
          b.normal = color(0xffffff, 0.07)
          b.layer?.cornerRadius = 15
          b.place(w - p - 69 + CGFloat(n) * 39, 18, 30, 30)
          let ahead = offset + limit < shelf.items.count || shelf.more != nil
          b.isEnabled = sign < 0 ? offset > 0 : ahead
          b.alphaValue = b.isEnabled ? 1 : 0.35
          addSubview(b)
        }
      } else if a.route == .recent && !a.recent.isEmpty {
        let b = Button()
        b.caption("Clear history", muted)
        b.place(w - p - 118, 17, 118, 32)
        b.handler = { [weak a] in a?.clearHistory() }
        addSubview(b)
      }
    case .hero(let item, let label):
      let art = Art(9)
      art.load(item.img, 520)
      art.place(p, 23, 176, 176)
      addSubview(art)
      let eyebrow = text(label.uppercased(), 11, .bold, color(0xffc7ba))
      let title = text(item.title, 32, .bold)
      let artist = text(item.artist, 14, .medium, color(0xdfd7dd))
      let x = p + 203
      let width = w - x - p
      eyebrow.place(x, 39, width, 17)
      title.place(x, 61, width, 43)
      title.toolTip = item.title
      artist.place(x, 109, width, 21)
      let now = a.route == .playing
      let isPlaying = a.playing && (now || a.page.tracks.first?.id == a.current?.id)
      let play = Button()
      play.caption(isPlaying ? "Ⅱ   Pause" : "▶   Play", coal, 14, .bold)
      play.normal = accent
      play.hover = color(0xff927d)
      play.layer?.cornerRadius = 19
      play.handler = { [weak a] in
        guard let a else { return }
        if now || isPlaying {
          a.send("play")
        } else if let first = a.page.tracks.first {
          a.pick(first)
        }
      }
      play.place(x, 147, 109, 38)
      play.isHidden = !now && a.page.tracks.isEmpty
      add(eyebrow, title, artist, play)
      if now {
        let video = Button()
        video.caption("Open video", ink, 13)
        video.place(x + 126, 147, 117, 38)
        video.normal = color(0xffffff, 0.1)
        video.layer?.cornerRadius = 19
        video.handler = { [weak a] in a?.send("video") }
        addSubview(video)
      }
    case .filters(let entries):
      let scroll = NSScrollView()
      scroll.drawsBackground = false
      scroll.hasVerticalScroller = false
      scroll.hasHorizontalScroller = false
      scroll.horizontalScrollElasticity = .allowed
      let menu = Pane()
      var x: CGFloat = 0
      let filter = a.route.params
      for entry in entries {
        let b = Button()
        let selected = !filter.isEmpty && entry.params == filter
        b.caption(entry.title, selected ? coal : ink, 13, .medium)
        let size = ceil(b.attributedTitle.size().width) + 28
        b.place(x, 6, size, 32)
        b.layer?.cornerRadius = 16
        b.normal = selected ? ink : color(0xffffff, 0.115)
        b.hover = selected ? ink : color(0xffffff, 0.19)
        b.handler = { [weak a] in a?.filter(entry) }
        menu.addSubview(b)
        x += size + 9
      }
      let arrows = x > w - 2 * p
      scroll.place(p, 12, w - 2 * p - (arrows ? 75 : 0), 44)
      menu.place(0, 0, x, 44)
      scroll.documentView = menu
      addSubview(scroll)
      if arrows {
        for (n, sign) in [-1, 1].enumerated() {
          let button = Button(sign < 0 ? "chevron.left" : "chevron.right", "Scroll categories", 12)
          { [weak scroll] in
            guard let scroll, let doc = scroll.documentView else { return }
            let clip = scroll.contentView
            clip.scroll(
              to: NSPoint(
                x: min(
                  max(0, clip.bounds.minX + CGFloat(sign) * clip.bounds.width * 0.75),
                  max(0, doc.bounds.width - clip.bounds.width)), y: 0))
          }
          button.place(w - p - 65 + CGFloat(n) * 35, 19, 30, 30)
          addSubview(button)
        }
      }
    case .note(let title, let command):
      let label = text(title, 16, .medium, muted)
      label.place(p, 21, w - 2 * p, 24)
      addSubview(label)
      if !command.isEmpty {
        let b = Button()
        let label =
          [
            "search": "Search music", "reload": "Try again", "signin": "Sign in",
            "webpage": "Open in YouTube Music", "home": "Go to Home",
          ][command] ?? command
        b.caption(label)
        b.normal = color(0xffffff, 0.11)
        b.place(p, 63, b.attributedTitle.size().width + 34, 36)
        b.layer?.cornerRadius = 18
        b.handler = { [weak a] in a?.send(command) }
        addSubview(b)
      }
    case .more:
      let b = Button()
      b.caption(a.loadingMore ? "Loading…" : "Load more")
      b.normal = color(0xffffff, 0.08)
      b.place(p, 15, 134, 36)
      b.isEnabled = !a.loadingMore
      b.handler = { [weak a] in a?.loadMore() }
      addSubview(b)
    }
  }
}

final class ListTable: NSTableView {
  override func keyDown(with event: NSEvent) {
    if event.keyCode == 36 && selectedRow >= 0 {
      (delegate as? App)?.activateRow(selectedRow)
    } else {
      super.keyDown(with: event)
    }
  }
}
extension App: NSTableViewDataSource, NSTableViewDelegate {
  var columns: Int { max(3, Int((scroll.bounds.width - 35) / 173)) }
  var gridColumns: Int { scroll.bounds.width < 810 ? 2 : 3 }
  func shelfSize(_ n: Int) -> Int {
    route.key == Route.home.key && n == 0 ? gridColumns * 2 : columns
  }
  func turnShelf(_ i: Int, _ sign: Int) {
    guard page.shelves.indices.contains(i) else { return }
    let shelf = page.shelves[i]
    let step = shelfSize(i)
    let next = max(0, (offsets[i] ?? 0) + sign * step)
    if next >= shelf.items.count, let more = shelf.more {
      pick(more)
      return
    }
    offsets[i] = min(next, max(0, shelf.items.count - 1))
    render(keep: true)
  }
  func setupTable() {
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.scrollerStyle = .overlay
    scroll.scrollerKnobStyle = .light
    table.style = .plain
    table.headerView = nil
    table.backgroundColor = .clear
    table.focusRingType = .none
    table.intercellSpacing = NSSize.zero
    table.selectionHighlightStyle = .regular
    table.allowsEmptySelection = true
    table.usesAlternatingRowBackgroundColors = false
    table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
    let col = NSTableColumn(identifier: .init("music"))
    col.resizingMask = .autoresizingMask
    col.minWidth = 100
    table.addTableColumn(col)
    table.delegate = self
    table.dataSource = self
    scroll.documentView = table
    table.autoresizingMask = [.width]
  }
  func render(keep: Bool = false, restore: CGFloat? = nil) {
    let y = restore ?? (keep ? scroll.contentView.bounds.minY : 0)
    rows.removeAll(keepingCapacity: true)
    if !page.filters.isEmpty { rows.append(.filters(page.filters)) }
    if route == .playing, let current {
      rows.append(.hero(current, "Now Playing"))
    } else if !page.image.isEmpty {
      rows.append(
        .hero(Item(title: page.title, artist: page.subtitle, img: page.image), "YouTube Music"))
    } else if route.key != Route.home.key || page.shelves.isEmpty {
      rows.append(
        .title(route.search ? "Results for “" + route.title + "”" : page.title, nil, true))
    }
    var trackIndex = 0
    for (i, s) in page.shelves.enumerated() {
      let quick = route.key == Route.home.key && i == 0 && s.cards
      let count = s.items.count
      let grid = s.cards && (page.shelves.count == 1 && route.key != Route.home.key)
      let size = grid ? count : shelfSize(i)
      let offset = grid ? 0 : min(offsets[i] ?? 0, max(0, count - 1))
      if !s.title.isEmpty {
        rows.append(.title(s.title, s.cards && (count > size || s.more != nil) ? i : nil, quick))
      }
      if s.cards {
        let end = min(count, offset + size)
        let step = quick ? gridColumns : columns
        for n in stride(from: offset, to: end, by: step) {
          rows.append(.cards(Array(s.items[n..<min(n + step, end)]), quick))
        }
      } else {
        for t in s.items {
          trackIndex += 1
          rows.append(.track(t, trackIndex))
        }
      }
    }
    if let message = notice { rows.append(.note(message.0, message.1)) }
    if page.next != nil { rows.append(.more) }
    table.reloadData()
    scroll.contentView.scroll(
      to: NSPoint(x: 0, y: min(y, max(0, table.bounds.height - scroll.contentView.bounds.height))))
    scroll.reflectScrolledClipView(scroll.contentView)
  }
  func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
  func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
    guard rows.indices.contains(row) else { return 60 }
    switch rows[row] {
    case .filters: return 57
    case .title: return 61
    case .track: return 60
    case .hero: return 217
    case .note: return 136
    case .more: return 78
    case .cards(_, let quick):
      return quick ? 73 : ceil((scroll.bounds.width - 38) / CGFloat(columns)) + 56
    }
  }
  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView?
  {
    guard rows.indices.contains(row) else { return nil }
    let data = rows[row]
    let key = NSUserInterfaceItemIdentifier(data.kind)
    let v = tableView.makeView(withIdentifier: key, owner: nil) as? MusicCell ?? MusicCell()
    v.identifier = key
    v.place(
      0, 0, tableColumn?.width ?? tableView.bounds.width,
      self.tableView(tableView, heightOfRow: row))
    v.prepare(data, controller: self)
    return v
  }
  func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
    if case .track = rows[row] { return true }
    return false
  }
  func activateRow(_ n: Int) {
    if rows.indices.contains(n), case .track(let item, _) = rows[n] { pick(item) }
  }
}
