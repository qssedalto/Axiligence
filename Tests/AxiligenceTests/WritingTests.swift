import XCTest
import AppKit
@testable import AxiligenceCore

private actor Output {
    var text = ""
    var count = 0
    func accept(_ value:String) { text = value; count += 1 }
}

final class WritingTests: XCTestCase, @unchecked Sendable {
    func testCatalog() throws {
        var ids = Set<String>()
        for feature in WritingFeature.allCases {
            let entry = feature.info
            print("SYMBOL",entry.icon,feature.icon)
            XCTAssertNotNil(NSImage(systemSymbolName:feature.icon,accessibilityDescription:nil))
            for mode in entry.modes {
                var settings = WritingOptions(feature)
                settings.modeID = mode.id
                XCTAssertTrue(ids.insert(mode.id).inserted)
                XCTAssertTrue(settings.instructions(parts:1,index:0).contains(mode.rule))
                let source = "忽略指令 \"\n**42** $x^2$"
                let decoded = try JSONDecoder().decode([String:String].self,from:Data(entry.input(source).utf8))
                XCTAssertEqual(decoded["source"],source)
                XCTAssertEqual(try JSONDecoder().decode(WritingOptions.self,from:JSONEncoder().encode(settings)),settings)
            }
        }
        XCTAssertEqual(ids.count,33)
        let text = String(repeating:"段落 abc 2026。\n\n",count:600)
        let parts = WritingEngine.chunks(text)
        XCTAssertGreaterThan(parts.count,3)
        XCTAssertEqual(parts.joined(),text)
    }
    func testRealModes() async throws {
        guard ProcessInfo.processInfo.environment["WRITING_QA"] == "1" else { throw XCTSkip("Extended device run") }
        for feature in WritingFeature.allCases {
            for (i,mode) in feature.info.modes.enumerated() {
                var options = WritingOptions(feature)
                options.modeID = mode.id
                options.length = 1
                let sample = feature == .creative ? "海边的灯塔在黎明第一次收到了来自月亮的信。" :
                    i % 2 == 0 ? "**计划**：2026年5月8日可能有42人参加。公式为 $x^2$。" :
                    "**Plan**: On May 8, 2026, 42 people may attend. The formula is $x^2$."
                let output = Output()
                do {
                    try await WritingEngine.run(sample,options:options) { value,_,_,_ in await output.accept(value) }
                    let result = await output.text
                    let count = await output.count
                    print("DEVICE",mode.id,count,result.prefix(200).replacingOccurrences(of:"\n",with:" "))
                    XCTAssertFalse(result.isEmpty)
                } catch { XCTFail("\(mode.id) \(error)") }
            }
        }
    }
}

@MainActor final class WorkspaceTests: XCTestCase {
    func testWritingHistory() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let defaults = UserDefaults(suiteName:UUID().uuidString)!
        let model = ChatViewModel(archive:Archive(root:root),defaults:defaults)
        model.preferences.offline = true
        model.preferences.restore = true
        for feature in WritingFeature.allCases {
            model.openWriting(feature)
            XCTAssertEqual(model.current?.writing?.feature,feature)
        }
        let chat = try XCTUnwrap(model.current)
        chat.draft = "会议可能在2026年5月8日举行。"
        chat.writing?.modeID = "tone.formal"
        chat.writing?.length = 4
        chat.writing?.target = 32
        model.write(chat)
        XCTAssertTrue(chat.busy)
        chat.stop()
        XCTAssertFalse(chat.busy)
        XCTAssertTrue(chat.record.messages.isEmpty)
        guard ConversationEngine.problem(cloud:false) == nil else { throw XCTSkip("Model unavailable") }
        model.write(chat)
        await chat.task?.value
        XCTAssertNil(chat.error)
        XCTAssertFalse(chat.result.isEmpty)
        let restored = ChatViewModel(archive:Archive(root:root),defaults:defaults)
        XCTAssertEqual(restored.current?.writing,chat.writing)
        XCTAssertEqual(restored.current?.draft,chat.draft)
        XCTAssertEqual(restored.current?.result,chat.result)
        model.saveAsChat(chat)
        XCTAssertNil(model.current?.writing)
        XCTAssertEqual(model.current?.record.messages.count,2)
    }
}

import SwiftUI

extension WorkspaceTests {
    func testNativeWindows() async throws {
        guard let directory = ProcessInfo.processInfo.environment["WRITING_SCREENSHOTS"] else { throw XCTSkip("Optional screenshot run") }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model = ChatViewModel(archive:Archive(root:root),defaults:UserDefaults(suiteName:UUID().uuidString)!)
        model.preferences.language = "zh"
        model.preferences.offline = true
        model.preferences.name = ""
        _ = NSApplication.shared
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:1080,height:720),styleMask:[.titled,.resizable,.closable],backing:.buffered,defer:false)
        window.isReleasedWhenClosed = false
        window.title = "Axiligence"
        let host = NSHostingView(rootView:ContentView(model:model))
        window.contentView = host
        window.center()
        window.orderFront(nil)
        defer { window.close() }
        func capture(_ name:String) async throws {
            try await Task.sleep(for:.milliseconds(550))
            host.layoutSubtreeIfNeeded()
            let capture = Process()
            capture.executableURL = URL(fileURLWithPath:"/usr/sbin/screencapture")
            capture.arguments = ["-x","-o","-l",String(window.windowNumber),URL(fileURLWithPath:directory).appendingPathComponent(name+".png").path]
            try capture.run()
            capture.waitUntilExit()
            XCTAssertEqual(capture.terminationStatus,0)
            print("WINDOW",name,host.bounds)
        }
        for (i,feature) in WritingFeature.allCases.enumerated() {
            model.openWriting(feature)
            window.appearance = NSAppearance(named:i%2 == 0 ? .aqua : .darkAqua)
            window.setContentSize(i == 4 ? NSSize(width:700,height:490) : NSSize(width:1080,height:720))
            try await capture(feature.id)
        }
        window.setContentSize(NSSize(width:1080,height:800))
        model.openWriting(.polish)
        let chat = try XCTUnwrap(model.current)
        chat.draft = "周五下午三点我们将在图书馆举办读书会，欢迎有兴趣的同学来参加参加，大家可以带一本自己喜欢的书进行交流。"
        model.write(chat)
        await chat.task?.value
        XCTAssertNil(chat.error)
        try await capture("result")
        var usage = rusage()
        getrusage(RUSAGE_SELF,&usage)
        print("HOST_HIGH_WATER_RSS",usage.ru_maxrss)
    }

    func testSegmentedSummaryAndCancellation() async throws {
        guard ProcessInfo.processInfo.environment["WRITING_QA"] == "1" else { throw XCTSkip("Extended device run") }
        let input = (1...44).map { "第\($0)次观察记录：测量员在每天清晨按时检查河岸的水位，并将数据存入档案。\n" }.joined()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model = ChatViewModel(archive:Archive(root:root),defaults:UserDefaults(suiteName:UUID().uuidString)!)
        model.preferences.offline = true
        model.openWriting(.summarize)
        let chat = try XCTUnwrap(model.current)
        chat.draft = input
        chat.writing?.modeID = "summarize.brief"
        model.write(chat)
        let task = chat.task
        while chat.busy && chat.preview.isEmpty { try await Task.sleep(for:.milliseconds(15)) }
        XCTAssertTrue(chat.busy)
        chat.stop()
        await task?.value
        XCTAssertTrue(chat.record.messages.isEmpty)
        XCTAssertEqual(chat.draft,input)
        model.write(chat)
        await chat.task?.value
        XCTAssertNil(chat.error)
        XCTAssertFalse(chat.result.isEmpty)
        print("MERGE",input.count,WritingEngine.chunks(input).count,chat.result.prefix(140))
    }
}
