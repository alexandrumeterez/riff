import AppKit
import WebKit

// Compiled only by test.sh. No access to the release app's session or preferences.
var started = false
var stepIndex = 0
let steps: [(String, String, Double)] = [
  ("home", "", 3.5),
  (
    "top", "window.scrollTo(0,0);document.querySelector('#content.ytmusic-app').scrollTop=0;void 0",
    1.3
  ),
  ("small", "", 1),
  (
    "playlist",
    "document.querySelector('ytmusic-two-row-item-renderer a[href*=playlist]')?.click()", 2.5
  ),
  (
    "playing",
    "Array.from(document.querySelectorAll('ytmusic-responsive-list-item-renderer a[href*=watch]')).find(e=>e.getBoundingClientRect().height>0)?.click()",
    5
  ),
  ("paused", "window.riff?.('play')", 1),
  ("saved", "window.riff?.('favorite'); window.riff?.('favorites')", 1),
  ("queue", "window.riff?.('queue')", 1),
  ("choose", "document.querySelectorAll('.rf-entry')[1]?.click()", 3.2),
  ("seek", "window.riff?.('skip')", 1.3),
  ("skip", "window.riff?.('next')", 3.3),
  ("resume", "if(document.querySelector('video')?.paused)window.riff?.('play')", 1.7),
  ("mini", "window.riff?.('mini')", 2),
  ("back", "window.riff?.('mini')", 1),
  ("browse", "window.riff?.('explore')", 2.5),
  ("more", "window.riff?.('next')", 3),
  ("recent", "window.riff?.('recent')", 0.5),
  ("returnHome", "window.riff?.('home')", 2.5),
  (
    "search",
    "window.riff?.('search'); const field=document.querySelector('ytmusic-search-box input');field.value='clair de lune';field.dispatchEvent(new Event('input',{bubbles:true}));void 0",
    1.3
  ),
  ("results", "", 3.5),
  ("plain", "window.riff?.('layout')", 0.5),
]
extension App {
  func configureTest() {
    if CommandLine.arguments.contains("--benchmark") {
      let tracks = (0..<80).map {
        [
          "title": "Track " + String($0), "artist": "Artist", "id": String(format: "%011d", $0),
          "img": "",
        ]
      }
      library = String(decoding: try! JSONEncoder().encode(["recent": tracks]), as: UTF8.self)
    }
    window.setContentSize(NSSize(width: 1240, height: 780))
    if CommandLine.arguments.contains("--front") {
      window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
      window.orderFrontRegardless()
      window.level = .floating
    } else {
      window.orderBack(nil)
    }
    web.configuration.userContentController.addUserScript(
      WKUserScript(
        source: """
          for (const type of ['play','canplay','loadstart','playing']) document.addEventListener(type,e=>{ e.target.muted = true }, true);
          """, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    DispatchQueue.main.asyncAfter(deadline: .now() + 135) { exit(2) }
  }
  func testLoaded() {
    if web.url?.host == "consent.youtube.com" {
      web.evaluateJavaScript(
        "Array.from(document.querySelectorAll('button')).find(b=>/reject all/i.test(b.innerText))?.click()"
      )
    } else if isMusic && !started {
      started = true
      if CommandLine.arguments.contains("--benchmark") {
        let path = Bundle.main.url(forResource: "Benchmark", withExtension: "js")!
        let js = try! String(contentsOf: path, encoding: .utf8)
        web.callAsyncJavaScript(js, arguments: [:], in: nil, in: world) { result in
          switch result {
          case .success(let value):
            print(value)
            exit(0)
          case .failure(let error):
            print(error)
            exit(1)
          }
        }
        return
      }
      step()
    }
  }
  func step() {
    if stepIndex == steps.count { exit(0) }
    if CommandLine.arguments.contains("--quick")
      && [
        "top", "small", "paused", "saved", "queue", "choose", "skip", "resume", "seek", "more",
        "recent", "returnHome", "plain",
      ].contains(steps[stepIndex].0)
    {
      stepIndex += 1
      step()
      return
    }
    let (name, action, delay) = steps[stepIndex]
    if name == "small" { window.setContentSize(NSSize(width: 955, height: 660)) }
    if name == "playlist" { window.setContentSize(NSSize(width: 1240, height: 780)) }
    if name == "results" {
      let key = NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
        context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false,
        keyCode: 36)!
      web.keyDown(with: key)
    }
    web.evaluateJavaScript(action, in: nil, in: world) { res in
      if case .failure(let e) = res { print(e) }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
      let inspect = """
        (()=> {
          const query=s=>document.querySelector(s)
          const media=query('video,audio')
          const box=s=>{let e=query(s);if(!e)return;let r=e.getBoundingClientRect();return [r.x,r.y,r.width,r.height].map(Math.round)}
          return JSON.stringify([location.pathname,document.documentElement.className,window.riffError,document.title,
           query('#riff-title')?.textContent,query('#riff-artist')?.textContent,media?.currentTime,media?.paused,
           query('ytmusic-app-layout')?.getAttribute('player-ui-state'),box('#riff-player'),box('ytmusic-nav-bar'),box('ytmusic-search-box'),box('ytmusic-two-row-item-renderer'),box('ytmusic-player-page'),document.querySelectorAll('ytmusic-player-queue-item').length,query('ytmusic-miniplayer')?.innerText,document.activeElement?.id,query('ytmusic-nav-bar')?.outerHTML.slice(0,200),query('ytmusic-search-box input')?.value])
        })()
        """
      self.web.evaluateJavaScript(inspect, in: nil, in: self.world) { res in
        print(name, res)
        if name == "recent" { print(self.library.prefix(900)) }
        fflush(stdout)
        if name == "playing" {
          self.web.evaluateJavaScript("document.querySelector('ytmusic-miniplayer')?.outerHTML") {
            value, _ in
            try? (value as? String)?.write(
              toFile: "alternate.txt", atomically: true, encoding: .utf8)
          }
        }
        let cfg = WKSnapshotConfiguration()
        cfg.snapshotWidth = NSNumber(value: self.web.frame.width / 2)
        if self.compact {
          cfg.rect = NSRect(x: 0, y: self.web.frame.height - 126, width: 434, height: 126)
          cfg.snapshotWidth = 217
          print(
            "Bounds", self.web.frame, self.window.contentView!.bounds,
            self.web.convert(self.window.contentView!.bounds, from: self.window.contentView!))
        }
        self.web.takeSnapshot(with: cfg) { image, err in
          if let data = image?.tiffRepresentation {
            try! NSBitmapImageRep(data: data)!.representation(using: .png, properties: [:])!.write(
              to: URL(fileURLWithPath: name + ".png"))
          }
          stepIndex += 1
          self.step()
        }
      }
    }
  }
}
