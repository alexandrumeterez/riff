import Foundation

// Only these exact widget URLs can control playback. Never interpret external text as
// a JavaScript command, track ID, file path or navigation destination.
enum WidgetAction: String, CaseIterable {
  case open, previous, toggle, next, queue, mini

  static let kind = "local.riff.music.controls"

  #if TEST
    static let scheme = "riffmusictest"
  #else
    static let scheme = "riffmusic"
  #endif
  var url: URL { URL(string: Self.scheme + "://controls/" + rawValue)! }

  init?(url: URL) {
    guard let value = Self.allCases.first(where: { $0.url.absoluteString == url.absoluteString })
    else { return nil }
    self = value
  }
}
