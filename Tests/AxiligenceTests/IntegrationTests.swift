import XCTest
import SwiftUI
import WebKit
@testable import AxiligenceCore

@MainActor final class IntegrationTests: XCTestCase {
    func testWelcomeHeightAcrossGreetings() {
        let greetings = ["随时可以开始。","天国，有什么新想法？","接下来想做些什么，天国？",
                         "天国，今天过得怎么样？","天国，今天过得怎么样？\n接下来想做些什么？",
                         "Welcome back. What would you like to work on together today?"]
        for width in [350.0,462.0,842.0] {
            let heights = greetings.map { greeting in
                NSHostingView(rootView:HomeHeroView(greeting:greeting).frame(width:width)).fittingSize.height
            }
            XCTAssertEqual(Set(heights).count,1)
            XCTAssertGreaterThan(heights[0],140)
        }
    }

    func testPreeditPlaceholder() {
        let input = InputText(frame:NSRect(x:0,y:0,width:320,height:30))
        input.placeholder = "询问 Axiligence"
        XCTAssertTrue(input.showsPlaceholder)
        input.setMarkedText("ni",selectedRange:NSRange(location:2,length:0),replacementRange:NSRange(location:NSNotFound,length:0))
        XCTAssertTrue(input.hasMarkedText())
        XCTAssertFalse(input.showsPlaceholder)
        input.insertText("你",replacementRange:input.markedRange())
        XCTAssertFalse(input.showsPlaceholder)
        input.string = ""
        XCTAssertTrue(input.showsPlaceholder)
    }

    func testSliderFollowsPointer() {
        XCTAssertEqual(ModelPopover.position(at:-5,span:200),0)
        XCTAssertEqual(ModelPopover.position(at:75.5,span:200),1.25)
        XCTAssertEqual(ModelPopover.position(at:225,span:200),4)
    }

    func testLocalRendering() async throws {
        let folder = try XCTUnwrap(Resources.bundle.resourceURL?.appendingPathComponent("Renderer"))
        let web = WKWebView(frame:CGRect(x:0,y:0,width:600,height:500))
        web.loadFileURL(folder.appendingPathComponent("index.html"),allowingReadAccessTo:folder)
        for _ in 0..<200 {
            if !web.isLoading { break }
            try await Task.sleep(for:.milliseconds(50))
        }
        let source = "Inline $x^2$ and \\(y^3\\)\n\n$$\\frac{a}{b}$$\n\n|A|B|\n|---|---|\n|1|2|\n\n~~~swift\nprint(42)\n~~~\n\n<script>window.injected=true</script>"
        let result: [Int] = try await withCheckedThrowingContinuation { continuation in
            web.callAsyncJavaScript("""
        window.webkit = {messageHandlers:{height:{postMessage:()=>{}}}}
        render(source,15,false,true)
        return ['.katex','.katex-display','table','pre button','pre .hljs','main script'].map(s=>document.querySelectorAll(s).length)
        """,arguments:["source":source],in:nil,in:.page) { response in
                continuation.resume(with:response.map { $0 as? [Int] ?? [] })
            }
        }
        XCTAssertEqual(result,[3,1,1,1,1,0])
        let checks = try await web.evaluateJavaScript(#"""
        (() => {
          const short = '$$p(x \\mid y) = \\frac{3x^2}{y^3},\\quad 0<x<y<1$$'
          render(short,16,true,true,true)
          const block = document.querySelector('.math')
          const ok = [!!block.querySelector('.katex-display'), !block.classList.contains('wide'),
                      getComputedStyle(block).overflowY === 'visible']
          render(short + '\n\n$$\\frac{a}{',16,true,true,true)
          ok.push(document.querySelector('.math') === block, main.innerText.endsWith('…'))
          render('$$' + 'x+'.repeat(100) + '1$$',16,true,true,true)
          const wide = document.querySelector('.wide')
          ok.push(!!wide && wide.scrollWidth > wide.clientWidth,
                  !!wide && getComputedStyle(wide).overflowY === 'hidden')
          wide.scrollLeft = 55
          render('$$' + 'x+'.repeat(100) + '1$$\n\n继续生成',16,true,true,true)
          ok.push(document.querySelector('.wide') === wide, wide.scrollLeft === 55)
          render('**实时**\n\n~~~swift\nlet n = 1',16,true,true,true)
          ok.push(!!main.querySelector('strong'), !!main.querySelector('pre .hljs'))
          return ok
        })()
        """#)
        XCTAssertEqual(checks as? [Bool],Array(repeating:true,count:11))
    }
    func testSymbolAndModes() throws {
        XCTAssertNotNil(NSImage(systemSymbolName:"apple.intelligence",accessibilityDescription:nil))
        let view = NSHostingView(rootView: IntelligenceSymbol())
        XCTAssertGreaterThan(view.fittingSize.height,40)
        var p = Preferences()
        p.theme = "light"
        XCTAssertEqual(p.scheme,.light)
        p.theme = "dark"
        XCTAssertEqual(p.scheme,.dark)
        p.offline = true
        p.search = true
        p.fetch = true
        p.calculator = false
        XCTAssertNil(try p.tools())
    }
    func testLocalTranscript() async throws {
        guard ConversationEngine.problem(cloud:false) == nil else { throw XCTSkip("Apple Intelligence unavailable") }
        var settings = Preferences()
        settings.calculator = false
        settings.offline = true
        settings.instructions = "Keep the answer short."
        let history: [ChatMessage] = [.init(role:.user,text:"Remember the number 17."),.init(role:.assistant,text:"17")]
        let collector = Collector()
        try await ConversationEngine.stream(history:history,prompt:"Repeat that number.",settings:settings,report:{_,_ in }) {
            await collector.record($0)
        }
        let answer = await collector.answer
        XCTAssertFalse(answer.isEmpty)
        print("Local transcript response",answer.prefix(60))
    }
}
private actor Collector {
    var answer = ""
    func record(_ text:String) { answer = text }
}

extension IntegrationTests {
    func testUnsignedCloudBlockedBeforeStreaming() async throws {
        guard !CloudAccess.authorized else { throw XCTSkip("Requires an unentitled process") }
        XCTAssertEqual(CloudAccess.block(offline:false), .permission)
        XCTAssertTrue(CloudAccess.Block.permission.message(true).contains("需要 Apple 开发者专用授权"))
        XCTAssertFalse(Preferences().cloud)
        for offline in [true,false] {
            var p = Preferences()
            p.cloud = true
            p.offline = offline
            p.config = "/nonexistent/should-not-be-loaded"
            do {
                try await ConversationEngine.stream(history:[],prompt:"",settings:p,
                    report:{ _,_ in XCTFail("Unexpected tool execution") },
                    snapshot:{ _ in XCTFail("Unexpected generation") })
                XCTFail("Blocked request succeeded")
            } catch ConversationEngine.Failure.cloudBlocked(.permission) {}
        }
    }
    func testOfflineNeverChangesProviderOrTruncatesRetry() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model = ChatViewModel(archive:Archive(root:root),defaults:UserDefaults(suiteName:UUID().uuidString)!)
        let chat = try XCTUnwrap(model.current)
        chat.record.messages = [.init(role:.user,text:"first"),.init(role:.assistant,text:"result")]
        chat.draft = "unsent"
        let original = chat.record
        model.preferences.cloud = true
        model.preferences.offline = true
        XCTAssertTrue(model.preferences.cloud)
        model.retry(chat)
        model.send(chat)
        XCTAssertEqual(chat.record, original)
        XCTAssertEqual(chat.draft, "unsent")
        XCTAssertFalse(chat.busy)
        XCTAssertNotNil(chat.error)
    }
}
