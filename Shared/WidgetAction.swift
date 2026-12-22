import Foundation

// Only these exact URLs can reach the player. Never interpret external text as
// a JavaScript command, track ID, file path or navigation destination.
enum WidgetAction: String, CaseIterable {
  case open, previous, toggle, next, queue, mini

  var url: URL { URL(string: "riffmusic://controls/" + rawValue)! }

  init?(url: URL) {
    guard let value = Self.allCases.first(where: { $0.url.absoluteString == url.absoluteString })
    else { return nil }
    self = value
  }
}
