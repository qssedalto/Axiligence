import SwiftUI
import PDFKit
import XCTest
@testable import AxiligenceCore

@MainActor final class AttachmentTests:XCTestCase {
    func fixture() -> NSImage {
        let image = NSImage(size:NSSize(width:650,height:180))
        image.lockFocus()
        NSColor.white.setFill()
        NSRect(x:0,y:0,width:650,height:180).fill()
        NSColor.red.setFill()
        NSBezierPath(ovalIn:NSRect(x:30,y:50,width:80,height:80)).fill()
        ("SUMMER 2026" as NSString).draw(at:NSPoint(x:140,y:60),withAttributes:[.font:NSFont.systemFont(ofSize:56),.foregroundColor:NSColor.black])
        image.unlockFocus()
        return image
    }
    func testImport() async throws {
        _ = NSApplication.shared
        let pdf = PDFDocument()
        pdf.insert(try XCTUnwrap(PDFPage(image:fixture())),at:0)
        let scan = try await AttachmentLoader.shared.load(.bytes("scan.pdf",try XCTUnwrap(pdf.dataRepresentation())),zh:true)
        XCTAssertTrue(scan.text.contains("2026"),scan.text)
        XCTAssertEqual(scan.scanned,1)
        let chat = Conversation(greeting:GreetingService(previous:0,random:false))
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.setData(fixture().tiffRepresentation,forType:.tiff)
        XCTAssertTrue(chat.pasteFiles(board,zh:true))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".md")
        try Data("Hello".utf8).write(to:url)
        defer { try? FileManager.default.removeItem(at:url) }
        XCTAssertTrue(chat.drop([try XCTUnwrap(NSItemProvider(contentsOf:url))],zh:true))
        try await waitForFiles(chat)
        XCTAssertEqual(chat.files.count,2,chat.fileIssue ?? "")
        XCTAssertTrue(chat.files.contains { $0.text == "Hello" })
        var photo = try XCTUnwrap(chat.files.first { $0.image != nil })
        XCTAssertTrue(photo.text.contains("2026"))
        photo.visual = false
        XCTAssertNil(photo.archived.image)
        let input = try ConversationEngine.input("read",[photo.archived])
        XCTAssertTrue(input.0.contains("2026"))
        XCTAssertTrue(input.1.isEmpty)
        let legacy = ChatMessage(role:.user,text:"old")
        XCTAssertNil(try JSONDecoder().decode(ChatMessage.self,from:JSONEncoder().encode(legacy)).attachments)
    }
    func waitForFiles(_ chat:Conversation) async throws {
        for _ in 0..<500 where chat.importing > 0 { try await Task.sleep(for:.milliseconds(40)) }
        XCTAssertEqual(chat.importing,0)
    }
    func testDevice() async throws {
        guard let directory = ProcessInfo.processInfo.environment["FILES_QA"] else { throw XCTSkip("Requires a local vision model and display") }
        _ = NSApplication.shared
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model = ChatViewModel(archive:Archive(root:root),defaults:UserDefaults(suiteName:UUID().uuidString)!)
        model.preferences.language = "zh"
        model.preferences.name = ""
        let chat = try XCTUnwrap(model.current)
        chat.addFiles([.bytes("海报.tiff",try XCTUnwrap(fixture().tiffRepresentation)),.bytes("活动.md",Data("夏日露营活动".utf8))],zh:true)
        try await waitForFiles(chat)
        XCTAssertTrue(chat.files.first?.visual == true,chat.fileIssue ?? "")
        let question = "请用一句话说明海报左侧图形的颜色和形状。"
        chat.draft = question
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:1080,height:720),styleMask:[.titled,.resizable,.closable],backing:.buffered,defer:false)
        window.isReleasedWhenClosed = false
        window.toolbarStyle = .unified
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
        window.appearance = NSAppearance(named:.darkAqua)
        try await capture("发送前")
        model.send(chat)
        await chat.task?.value
        await chat.titleTask?.value
        print("RESULT",chat.error ?? "-",chat.record.title,chat.record.messages.last?.text.prefix(140) ?? "")
        XCTAssertNil(chat.error)
        XCTAssertNotEqual(chat.record.title,question)
        XCTAssertTrue(chat.record.titleLocked == true)
        XCTAssertEqual(try model.archive.read([Record].self,model.archive.history)?.first,chat.record)
        try await capture("首轮标题")
        chat.rename("自定义")
        chat.draft = "海报中是哪一年？"
        model.send(chat)
        await chat.task?.value
        XCTAssertNil(chat.error)
        XCTAssertEqual(chat.record.title,"自定义")
        print("FOLLOWUP",chat.record.messages.last?.text.prefix(100) ?? "")
        model.newChat()
        let simple = try XCTUnwrap(model.current)
        simple.draft = "简要介绍一下北京的春天。"
        model.send(simple)
        await simple.task?.value
        await simple.titleTask?.value
        XCTAssertTrue(simple.record.titleLocked == true)
        print("TEXT TITLE",simple.record.title)
    }
}
