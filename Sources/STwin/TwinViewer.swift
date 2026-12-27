import Foundation
import WebKit

@MainActor
public final class TwinViewer: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
  public enum Failure: Error { case disconnected, invalidPayload, missingRenderer }
  public enum Command {
    case demo(String)
    case snapshot(warehouse: String, level: String, json: Data, list: [String: String]? = nil)
    case occupancy(Data)
    /// Draws the way to a target over the open plan (the answer of GET /api/v1/twin/sites/{id}/guidance); nil clears it.
    case guide(Data?, focus: Bool = false)
    /// Opens a yard from its plan (GET /api/v1/yard/{id}/plan, its data).
    case yard(Data)
    /// The state of every place at once, by place key.
    case yardStates(Data, animate: Bool = false)
    /// Any of night, roofs, stays, flows, alerts, select and focus.
    case yardShow(Data)
    /// Opens a floor with its sorting areas (GET /api/v1/driver/routes/{id}/pickup/map, a row of floors).
    case sorting(Data)
    /// The whole state of the floor: places, way, returns, wrong and each.
    case sortingState(Data)
    /// Any of motion, view (angle or top) and walk.
    case sortingShow(Data)
    case play, pause
    case seek(Double)
    case home, clear
  }
  public struct Event {
    public let name: String
    public let id: Int
    public let detail: Any?
  }
  private static let origin = URL(string: "https://stwin.invalid/")!
  private static let limit = 4 * 1024 * 1024
  private static let version = "stwin-bridge/1"
  private let browser: WKWebView
  #if os(macOS)
    public var view: NSView { browser }
  #else
    public var view: UIView { browser }
  #endif
  private var session: String?
  private var sequence = 0
  private var started = false
  private var closed = false
  public var onEvent: ((Event) -> Void)?

  private final class Forwarder: NSObject, WKScriptMessageHandler {
    weak var owner: TwinViewer?
    func userContentController(
      _ controller: WKUserContentController, didReceive message: WKScriptMessage
    ) {
      owner?.userContentController(controller, didReceive: message)
    }
  }

  public init(frame: CGRect) throws {
    guard let resource = Bundle.module.url(forResource: "renderer", withExtension: "js")
    else { throw Failure.missingRenderer }
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    config.preferences.javaScriptCanOpenWindowsAutomatically = false
    let proxy = Forwarder()
    config.userContentController.add(proxy, name: "stwin")
    config.userContentController.addUserScript(
      WKUserScript(
        source: try String(contentsOf: resource, encoding: .utf8),
        injectionTime: .atDocumentEnd, forMainFrameOnly: true))
    browser = WKWebView(frame: frame, configuration: config)
    super.init()
    proxy.owner = self
    browser.navigationDelegate = self
    browser.loadHTMLString(
      """
      <!doctype html><meta http-equiv="Content-Security-Policy"
       content="default-src 'none'; script-src 'wasm-unsafe-eval'; style-src 'unsafe-inline'; img-src data: blob:; base-uri 'none'; form-action 'none'">
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <style>body{margin:0}stwin-viewer{height:100vh}</style><stwin-viewer></stwin-viewer>
      """, baseURL: Self.origin)
  }

  public func webView(
    _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
    decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
  ) {
    guard !closed, !started, action.targetFrame?.isMainFrame == true,
      action.request.url == Self.origin
    else {
      decisionHandler(.cancel)
      return
    }
    started = true
    decisionHandler(.allow)
  }

  public func userContentController(
    _ controller: WKUserContentController, didReceive message: WKScriptMessage
  ) {
    let origin = message.frameInfo.securityOrigin
    guard !closed, started, message.webView === browser, message.frameInfo.isMainFrame,
      origin.protocol == "https", origin.host == Self.origin.host,
      origin.port == 0 || origin.port == 443,
      let text = message.body as? String, text.utf8.count <= Self.limit,
      let obj = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
      obj["version"] as? String == Self.version, let key = obj["session"] as? String,
      UUID(uuidString: key) != nil, let id = obj["id"] as? Int, let name = obj["event"] as? String
    else { return }
    if name == "waiting", id == 0, session == nil {
      onEvent?(Event(name: name, id: 0, detail: nil))
      return
    }
    if name == "connected", id == 0, session == nil {
      session = key
      sequence = 0
    } else if name == "suspended", id == 0, session == key {
      session = nil
    } else {
      guard session == key, id > 0, id <= sequence,
        ["ready", "ok", "error", "select", "gap"].contains(name)
      else { return }
    }
    onEvent?(Event(name: name, id: id, detail: obj["detail"]))
  }

  @discardableResult
  public func send(_ command: Command) async throws -> Int {
    guard let session, !closed else { throw Failure.disconnected }
    func object(_ data: Data) throws -> [String: Any] {
      guard data.count <= Self.limit,
        let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
      else { throw Failure.invalidPayload }
      return value
    }
    let name: String
    var payload: Any = NSNull()
    switch command {
    case .demo(let scenario):
      name = "demo"
      payload = scenario
    case .snapshot(let warehouse, let level, let data, let list):
      name = "snapshot"
      var request: [String: Any] = [
        "warehouse": warehouse, "level": level, "snapshot": try object(data)
      ]
      if let list { request["list"] = list }
      payload = request
    case .occupancy(let data):
      name = "occupancy"
      payload = try object(data)
    case .guide(let data, let focus):
      name = "guide"
      let walk: Any = try data.map(object) ?? NSNull()
      payload = ["walk": walk, "focus": focus] as [String: Any]
    case .yard(let data):
      name = "yard"
      payload = try object(data)
    case .yardStates(let data, let animate):
      name = "yard_states"
      payload = ["states": try object(data), "animate": animate] as [String: Any]
    case .yardShow(let data):
      name = "yard_show"
      payload = try object(data)
    case .sorting(let data):
      name = "sorting"
      payload = try object(data)
    case .sortingState(let data):
      name = "sorting_state"
      payload = try object(data)
    case .sortingShow(let data):
      name = "sorting_show"
      payload = try object(data)
    case .play: name = "play"
    case .pause: name = "pause"
    case .seek(let time):
      guard (0...60).contains(time) else { throw Failure.invalidPayload }
      name = "seek"
      payload = time
    case .home: name = "home"
    case .clear: name = "clear"
    }
    let id = sequence + 1
    let data = try JSONSerialization.data(
      withJSONObject: [
        "version": Self.version, "session": session, "id": id, "command": name, "data": payload,
      ] as [String: Any])
    guard data.count <= Self.limit else { throw Failure.invalidPayload }
    sequence = id
    _ = try await browser.callAsyncJavaScript(
      "await window.stwinReceive(text); return true",
      arguments: ["text": String(decoding: data, as: UTF8.self)], in: nil, contentWorld: .page)
    guard self.session == session else { throw Failure.disconnected }
    return id
  }

  public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    let callback = onEvent
    dispose()
    callback?(Event(name: "disconnected", id: 0, detail: nil))
  }

  public func dispose() {
    closed = true
    session = nil
    onEvent = nil
    browser.stopLoading()
    browser.configuration.userContentController.removeScriptMessageHandler(forName: "stwin")
    browser.configuration.userContentController.removeAllUserScripts()
    browser.removeFromSuperview()
  }
}
