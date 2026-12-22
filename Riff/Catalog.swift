import Foundation

struct Item: Codable, Equatable {
  var id = "", title = "", artist = "", img = ""
  var browse: String?, params: String?, duration: String?, list: String?
  var playable: Bool { id.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil }
  var route: Route { Route(browse ?? "", title, params ?? "") }
}
struct CollectionData: Codable {
  var recent: [Item]? = []
  var favorites: [Item]? = []
}
struct Route: Hashable {
  let key: String, title: String, params: String
  init(_ key: String, _ title: String, _ params: String = "") {
    self.key = key
    self.title = title
    self.params = params
  }
  static let home = Route("FEmusic_home", "Home")
  static let explore = Route("FEmusic_explore", "Explore")
  static let library = Route("FEmusic_library_landing", "Library")
  static let favorites = Route("favorites", "Favorites")
  static let recent = Route("recent", "Recently Played")
  static let queue = Route("queue", "Queue")
  static let playing = Route("playing", "Now Playing")
  var search: Bool { key == "search" }
  var local: Bool { [Self.favorites, .recent, .queue, .playing].contains(self) }
  var account: Bool {
    key.hasPrefix("FEmusic_library") || key.hasPrefix("FEmusic_liked") || key == "VLLM"
      || key == "VLSE"
  }
  var link: URL {
    var c = URLComponents(string: "https://music.youtube.com/")!
    if search {
      c.path = "/search"
      c.queryItems = [URLQueryItem(name: "q", value: title)]
    } else if key == Self.explore.key {
      c.path = "/explore"
    } else if account {
      c.path = "/library"
    } else if key.hasPrefix("VL") {
      c.path = "/playlist"
      c.queryItems = [URLQueryItem(name: "list", value: String(key.dropFirst(2)))]
    } else if !local && key != Self.home.key && !key.isEmpty {
      c.path = "/browse/" + key
    }
    return c.url ?? URL(string: "https://music.youtube.com/")!
  }
}
struct Shelf {
  var title: String
  var items: [Item]
  var cards = false
  var more: Item?
}
struct Page {
  var title = "", subtitle = "", image = ""
  var filters = [Item]()
  var shelves = [Shelf]()
  var next: String?
  var first: Item? { shelves.first?.items.first }
  var tracks: [Item] { shelves.flatMap(\.items).filter(\.playable) }
}

// A missing field in one renderer should never discard the rest of a page.
struct Field {
  var raw: Any?
  init(_ raw: Any?) { self.raw = raw }
  var dict: [String: Any] { raw as? [String: Any] ?? [:] }
  subscript(_ k: String) -> Field { Field(dict[k]) }
  subscript(_ i: Int) -> Field {
    let a = raw as? [Any] ?? []
    return Field(a.indices.contains(i) ? a[i] : nil)
  }
  var array: [Field] { (raw as? [Any] ?? []).map(Field.init) }
  var str: String { raw as? String ?? "" }
  var text: String {
    [str, self["simpleText"].str, self["runs"].array.map { $0["text"].str }.joined()].firstString
  }
  var image: String {
    for base in [self["thumbnailRenderer"], self["thumbnail"], self] {
      for group in [
        base["musicThumbnailRenderer"]["thumbnail"],
        base["croppedSquareThumbnailRenderer"]["thumbnail"], base,
      ] {
        let t = group["thumbnails"].array
        if let x = t.first(where: { ($0["width"].raw as? Int ?? 0) >= 360 }) ?? t.last {
          return x["url"].str
        }
      }
    }
    return ""
  }
  var continuation: String? {
    let c = self["continuations"][0]["nextContinuationData"]["continuation"].str
    return c.isEmpty ? nil : c
  }
  func entry(list: String? = nil) -> Item? {
    let columns = self["flexColumns"].array.map {
      $0["musicResponsiveListItemFlexColumnRenderer"]["text"]
    }
    let titleField = columns.first ?? self["title"]
    let title = [
      titleField.text, self["buttonText"].text, self["text"].text, self["formattedTitle"].text,
    ].firstString
    if title.isEmpty { return nil }
    var artist = [
      columns.count > 1 ? columns[1].text : "", self["subtitle"].text, self["longBylineText"].text,
    ].firstString
    let fixed = self["fixedColumns"][0]["musicResponsiveListItemFixedColumnRenderer"]["text"].text
    var duration = [fixed, self["lengthText"].text].firstString
    var id = [self["playlistItemData"]["videoId"].str, self["videoId"].str].firstString
    var result = Item(id: id, title: title, artist: artist, img: image)
    for endpoint in [
      self["navigationEndpoint"], titleField["runs"][0]["navigationEndpoint"], self["onTap"],
      self["clickCommand"],
    ] {
      let video = endpoint["watchEndpoint"]
      if id.isEmpty { id = video["videoId"].str }
      if !id.isEmpty {
        result.id = id
        let l = video["playlistId"].str
        result.list = list ?? (l.isEmpty ? nil : l)
        if !l.isEmpty || list != nil { break }
      } else if let playlist = endpoint["watchPlaylistEndpoint"]["playlistId"].raw as? String {
        result.browse = "VL" + playlist
        break
      } else if let k = endpoint["browseEndpoint"]["browseId"].raw as? String {
        result.browse = k
        result.params = endpoint["browseEndpoint"]["params"].raw as? String
        break
      } else if let params = endpoint["searchEndpoint"]["params"].raw as? String {
        result.browse = "search"
        result.params = params
        break
      }
    }
    if result.playable {
      var parts = artist.components(separatedBy: " • ")
      if let last = parts.last,
        last.range(of: "^[0-9]+(:[0-9]{2})+$", options: .regularExpression) != nil
      {
        duration = last
        parts.removeLast()
      }
      if parts.count > 1, ["Song", "Video", "Episode"].contains(parts[0]) { parts.removeFirst() }
      artist = parts.first ?? ""
      result.artist = artist
      if !duration.isEmpty { result.duration = duration }
      if result.img.isEmpty { result.img = "https://i.ytimg.com/vi/" + id + "/hqdefault.jpg" }
    }
    return result.playable || result.browse != nil ? result : nil
  }
}
extension Array where Element == String {
  var firstString: String { first(where: { !$0.isEmpty }) ?? "" }
}
enum Catalog {
  static func parse(_ json: Field, route: Route) -> Page {
    var page = Page(title: route.title)
    let contents = json["contents"]
    var parts = [Field]()
    for k in [
      "singleColumnBrowseResultsRenderer", "tabbedSearchResultsRenderer",
      "twoColumnBrowseResultsRenderer",
    ] {
      let c = contents[k]
      let tabs = c["tabs"].array.map { $0["tabRenderer"] }
      if let tab = tabs.first(where: { $0["selected"].raw as? Bool == true }) ?? tabs.first {
        parts.append(tab["content"]["sectionListRenderer"])
      }
      if c["secondaryContents"].raw != nil {
        parts.append(c["secondaryContents"]["sectionListRenderer"])
      }
    }
    func header(_ h: Field) {
      if h["title"].text.isEmpty { return }
      page.title = h["title"].text
      page.subtitle = [h["subtitle"].text, h["secondSubtitle"].text, h["subscriberCountText"].text]
        .filter { !$0.isEmpty }.joined(separator: "   ·   ")
      page.image = h.image
    }
    for h in json["header"].dict.values { header(Field(h)) }
    func append(_ title: String, _ entries: [Item], cards: Bool = false, more: Item? = nil) {
      guard !entries.isEmpty else { return }
      if !cards && title.isEmpty && page.shelves.last?.cards == false
        && page.shelves.last?.title.isEmpty == true
      {
        page.shelves[page.shelves.count - 1].items.append(contentsOf: entries)
      } else {
        page.shelves.append(Shelf(title: title, items: entries, cards: cards, more: more))
      }
    }
    func read(_ field: Field) {
      if let token = field["continuationItemRenderer"]["continuationEndpoint"][
        "continuationCommand"]["token"].raw as? String
      {
        page.next = token
        return
      }
      for (type, raw) in field.dict {
        let s = Field(raw)
        switch type {
        case "musicResponsiveHeaderRenderer", "musicDetailHeaderRenderer": header(s)
        case "itemSectionRenderer", "sectionListRenderer":
          s["contents"].array.forEach(read)
        case "musicCardShelfRenderer":
          if let top = s.entry() { append("Top result", [top]) }
          s["contents"].array.forEach(read)
        case "musicResponsiveListItemRenderer", "musicTwoRowItemRenderer":
          if let item = s.entry() { append("", [item]) }
        case "musicCarouselShelfRenderer", "musicShelfRenderer", "musicPlaylistShelfRenderer",
          "gridRenderer", "musicShelfContinuation", "musicPlaylistShelfContinuation",
          "gridContinuation":
          let heading = s["header"]["musicCarouselShelfBasicHeaderRenderer"]
          let title = [
            heading["title"].text, s["title"].text, s["header"]["gridHeaderRenderer"]["title"].text,
          ].firstString
          let more =
            heading["moreContentButton"]["buttonRenderer"].entry()
            ?? s["bottomEndpoint"]["browseEndpoint"]["browseId"].raw.map {
              Item(title: title, browse: $0 as? String)
            }
          let list =
            s["playlistId"].raw as? String
            ?? (route.key.hasPrefix("VL") ? String(route.key.dropFirst(2)) : nil)
          var entries = [Item]()
          for el in s["contents"].array + s["items"].array {
            if el["continuationItemRenderer"].raw != nil {
              read(el)
              continue
            }
            for k in [
              "musicTwoRowItemRenderer", "musicResponsiveListItemRenderer",
              "musicNavigationButtonRenderer", "musicMultiRowListItemRenderer",
            ] {
              if el[k].raw != nil, var item = el[k].entry(list: list) {
                if item.playable && item.img.isEmpty { item.img = page.image }
                entries.append(item)
                break
              }
            }
          }
          if !entries.isEmpty && entries.allSatisfy({ $0.img.isEmpty && !$0.playable })
            && type == "gridRenderer" && entries.count < 10
          {
            page.filters += entries
          } else {
            append(
              title, entries, cards: type == "musicCarouselShelfRenderer" || type.hasPrefix("grid"),
              more: more)
          }
          if let next = s.continuation { page.next = next }
        default: break
        }
      }
    }
    for part in parts {
      page.filters += part["header"]["chipCloudRenderer"]["chips"].array.compactMap {
        $0["chipCloudChipRenderer"].entry()
      }
      part["contents"].array.forEach(read)
      if page.next == nil && route.key == Route.home.key { page.next = part.continuation }
    }
    let extra = json["continuationContents"]
    read(extra)
    let list = extra["sectionListContinuation"]
    list["contents"].array.forEach(read)
    if let n = list.continuation { page.next = n }
    for c in json["onResponseReceivedActions"].array {
      c["appendContinuationItemsAction"]["continuationItems"].array.forEach(read)
    }
    return page
  }

  static let session: URLSession = {
    let c = URLSessionConfiguration.ephemeral
    c.timeoutIntervalForRequest = 14
    c.httpShouldSetCookies = false
    c.httpCookieStorage = nil
    return URLSession(configuration: c)
  }()
  static func fetch(
    _ route: Route, version: String, token: String? = nil, completion: @escaping (Page?) -> Void
  ) -> URLSessionDataTask {
    let method = route.search ? "search" : "browse"
    let url = URL(string: "https://music.youtube.com/youtubei/v1/" + method + "?prettyPrint=false")!
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    var body: [String: Any] = [
      "context": ["client": ["clientName": "WEB_REMIX", "clientVersion": version, "hl": "en"]]
    ]
    if let t = token {
      body["continuation"] = t
    } else {
      body[route.search ? "query" : "browseId"] = route.search ? route.title : route.key
      if !route.params.isEmpty { body["params"] = route.params }
    }
    request.httpBody = try? JSONSerialization.data(withJSONObject: body)
    let task = session.dataTask(with: request) { data, response, error in
      var page: Page?
      if let data, (response as? HTTPURLResponse)?.statusCode == 200,
        let raw = try? JSONSerialization.jsonObject(with: data)
      {
        page = parse(Field(raw), route: route)
      }
      let result = page
      DispatchQueue.main.async { completion(result) }
    }
    task.resume()
    return task
  }
}
