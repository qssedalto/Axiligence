import SwiftUI
import XCTest
@testable import AxiligenceCore

@MainActor final class HelpTests:XCTestCase {
    func testBothLanguagesAndModes() throws {
        let library = try HelpLibrary()
        XCTAssertEqual(Set(library.topics.map(\.id)).count,20)
        for topic in library.topics {
            let cn = try library.read(topic.id,zh:true), en = try library.read(topic.id,zh:false)
            XCTAssertEqual(cn.map(\.id),en.map(\.id),topic.id)
            XCTAssertEqual(cn.first?.heading,topic.zh)
            XCTAssertEqual(en.first?.heading,topic.en)
            XCTAssertNotNil(NSImage(systemSymbolName:topic.icon,accessibilityDescription:nil))
        }
        for zh in [true,false] {
            for feature in WritingFeature.allCases {
                let id = feature == .creative ? "creative-writing" : feature.id
                let text = try library.read(id,zh:zh).map(\.text).joined()
                for mode in feature.info.modes { XCTAssertTrue(text.contains(mode.name(zh)),mode.id) }
            }
            let cli = try library.read("cli",zh:zh).map(\.text).joined(separator:" ")
            for word in cli.split(whereSeparator:\.isWhitespace) where word.hasPrefix("--") {
                XCTAssertTrue(CLIRunner.usage.contains(word),String(word))
            }
            XCTAssertTrue(try library.read("shortcuts",zh:zh).map(\.text).joined().contains("⌘⇧/"))
        }
        XCTAssertEqual(Set(AppShortcut.allCases.map(\.display)).count,AppShortcut.allCases.count)
    }
    func testSearchHistoryAndRelease() {
        let reader = HelpReader()
        reader.load(zh:true)
        reader.query = "temperature"
        reader.search()
        XCTAssertTrue(reader.matches.contains { $0.topic.id == "models" })
        reader.visit("models",4)
        reader.load(zh:false)
        XCTAssertEqual(reader.sections[reader.location.section].heading,"Temperature")
        reader.visit("cli",2)
        reader.goBack()
        XCTAssertEqual(reader.location,HelpLocation(page:"models",section:4))
        reader.goForward()
        XCTAssertEqual(reader.location.page,"cli")
        reader.query = "nonexistent-search-10328"
        reader.search()
        XCTAssertTrue(reader.matches.isEmpty)
        reader.release()
        XCTAssertNil(reader.library)
        XCTAssertTrue(reader.sections.isEmpty)
    }

    func testOfflineWindow() async throws {
        guard let directory = ProcessInfo.processInfo.environment["HELP_QA"] else { throw XCTSkip("Optional native screenshot run") }
        _ = NSApplication.shared
        var p = Preferences()
        p.language = "zh"
        p.offline = true
        let route = HelpRoute()
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:900,height:640),styleMask:[.titled,.resizable,.closable,.fullSizeContentView],backing:.buffered,defer:false)
        window.isReleasedWhenClosed = false
        window.toolbarStyle = .unified
        let reader = HelpReader()
        if let app = ProcessInfo.processInfo.environment["HELP_APP"] {
            NSApp.applicationIconImage = NSWorkspace.shared.icon(forFile:app)
            let bundle = try XCTUnwrap(Bundle(url:URL(fileURLWithPath:app).appendingPathComponent("Contents/Resources/Axiligence_AxiligenceCore.bundle")))
            XCTAssertEqual(try HelpLibrary(bundle:bundle).index(zh:false).count,try HelpLibrary().index(zh:false).count)
        }
        let host = NSHostingView(rootView:HelpCenter(p:p,route:route,reader:reader))
        window.contentView = host
        window.center()
        window.appearance = NSAppearance(named:.darkAqua)
        window.orderFront(nil)
        defer { window.close() }
        func capture(_ name:String) async throws {
            try await Task.sleep(for:.milliseconds(600))
            let capture = Process()
            capture.executableURL = URL(fileURLWithPath:"/usr/sbin/screencapture")
            capture.arguments = ["-x","-o","-l",String(window.windowNumber),URL(fileURLWithPath:directory).appendingPathComponent(name+".png").path]
            try capture.run()
            capture.waitUntilExit()
            XCTAssertEqual(capture.terminationStatus,0)
        }
        try await capture("zh")
        route.page = "models"
        route.request += 1
        try await capture("models")
        reader.query = "Temperature"
        reader.visit("models",4)
        try await capture("search")
        reader.query = ""
        reader.goBack()
        try await Task.sleep(for:.milliseconds(250))
        p.language = "en"
        host.rootView = HelpCenter(p:p,route:route,reader:reader)
        window.appearance = NSAppearance(named:.aqua)
        window.setContentSize(.init(width:720,height:500))
        try await capture("en")
        route.page = "cli"
        route.request += 1
        try await capture("cli")
    }
}
