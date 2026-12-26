import SwiftUI
import WebKit

struct RichText: View {
    let text: String
    let size: Double
    let zh: Bool
    let streaming: Bool
    @Environment(\.colorScheme) private var scheme
    @State private var height: CGFloat = 40
    @State private var failed = false
    static func needsRendering(_ text: String) -> Bool {
        text.rangeOfCharacter(from:CharacterSet(charactersIn:"#*_$|>~\\[-`")) != nil ||
            text.range(of:#"(?m)^\d+\. "#,options:.regularExpression) != nil
    }
    var body: some View {
        if failed { Text(text).textSelection(.enabled) }
        else {
            RenderView(payload:.init(text:text,size:size,zh:zh,dark:scheme == .dark,streaming:streaming),height:$height,failed:$failed)
                .frame(height:height)
        }
    }
}

// Let the transcript handle vertical gestures even over WebKit subviews.
private final class TranscriptWebView: WKWebView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        if let event = NSApp.currentEvent, event.type == .scrollWheel,
           abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX) { return nil }
        return super.hitTest(point)
    }
}

private struct RenderView: NSViewRepresentable {
    struct Payload: Equatable {
        let text: String
        let size: Double
        let zh: Bool
        let dark: Bool
        let streaming: Bool
    }
    let payload: Payload
    @Binding var height: CGFloat
    @Binding var failed: Bool
    final class Handler: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var owner: RenderView
        var ready = false
        var last: Payload?
        var rendering = false
        var pending: Task<Void,Never>?
        init(_ owner:RenderView) { self.owner = owner }
        func userContentController(_ userContentController:WKUserContentController,didReceive message:WKScriptMessage) {
            guard message.frameInfo.isMainFrame else { return }
            if message.name == "height", let h = message.body as? NSNumber { owner.height = max(1,h.doubleValue) }
            if message.name == "copy", let text = message.body as? String { copyText(text) }
        }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            ready = true
            update(webView)
        }
        func webView(_ webView:WKWebView, decidePolicyFor action:WKNavigationAction,
                     decisionHandler:@escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            if action.navigationType == .linkActivated,let url = action.request.url, ["http","https"].contains(url.scheme) {
                NSWorkspace.shared.open(url)
            }
            decisionHandler(!ready && action.request.url?.isFileURL == true ? .allow : .cancel)
        }
        func update(_ web: WKWebView) {
            let p = owner.payload
            guard ready, !rendering, p != last else { return }
            if p.streaming && last != nil {
                guard pending == nil else { return }
                pending = Task { @MainActor [weak self, weak web] in
                    do { try await Task.sleep(for:.milliseconds(60)) } catch { return }
                    guard let self, let web else { return }
                    self.pending = nil
                    self.render(web)
                }
            } else {
                pending?.cancel()
                pending = nil
                render(web)
            }
        }
        private func render(_ web: WKWebView) {
            let p = owner.payload
            rendering = true
            last = p
            web.callAsyncJavaScript("render(source, size, dark, zh, streaming)", arguments:["source":p.text,"size":p.size,"dark":p.dark,"zh":p.zh,"streaming":p.streaming],in:nil,in:.page) { result in
                self.rendering = false
                guard self.ready else { return }
                if case .failure = result { self.owner.failed = true; return }
                self.update(web)
            }
        }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { owner.failed = true }
        func webView(_ webView:WKWebView,didFail navigation:WKNavigation!,withError error:Error) { owner.failed = true }
    }
    static func dismantleNSView(_ web:WKWebView, coordinator:Handler) {
        coordinator.ready = false
        coordinator.pending?.cancel()
        web.navigationDelegate = nil
        web.configuration.userContentController.removeAllScriptMessageHandlers()
    }
    func makeCoordinator() -> Handler { Handler(self) }
    func makeNSView(context:Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        for key in ["height","copy"] { config.userContentController.add(context.coordinator,name:key) }
        let web = TranscriptWebView(frame:.zero,configuration:config)
        web.setValue(false,forKey:"drawsBackground")
        web.navigationDelegate = context.coordinator
        if let folder = Resources.bundle.resourceURL?.appendingPathComponent("Renderer") {
            web.loadFileURL(folder.appendingPathComponent("index.html"),allowingReadAccessTo:folder)
        }
        return web
    }
    func updateNSView(_ web:WKWebView, context:Context) {
        context.coordinator.owner = self
        context.coordinator.update(web)
    }
}
