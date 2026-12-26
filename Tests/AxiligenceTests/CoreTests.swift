import XCTest
import SwiftUI
@testable import AxiligenceCore

final class CoreTests: XCTestCase, @unchecked Sendable {
    func testGreetingPoolAllHoursAndDays() {
        var seen = Set<Int>()
        for day in 1...7 {
            for hour in 0...23 {
                let ids = GreetingService.pool(hour:hour,day:day)
                seen.formUnion(ids)
                XCTAssertEqual(ids.contains(29), [1,7].contains(day))
                XCTAssertEqual(ids.contains(31), day == 6)
                XCTAssertEqual(ids.contains(32), day == 1)
                XCTAssertTrue(ids.contains(30))
                XCTAssertEqual(ids.filter { (15...28).contains($0) },
                               hour < 5 ? [27,28] : hour < 11 ? [15,16,17,18] :
                                hour < 14 ? [] : hour < 18 ? [19,20,21,22] : [23,24,25,26])
                for id in ids { XCTAssertFalse(GreetingService.pool(hour:hour,day:day,previous:id).contains(id)) }
            }
        }
        XCTAssertEqual(seen,Set(1...32))
        XCTAssertEqual(GreetingService.pool(hour:18,day:6,time:false,week:false),Array(1...13))
    }
    func testTimeAndLocalization() {
        let expected = ["夜深了，{name}。","早上好，{name}！","中午好，{name}！","下午好，{name}！","晚上好，{name}！"]
        for (h,i) in [(0,0),(4,0),(5,1),(10,1),(11,2),(13,2),(14,3),(17,3),(18,4),(23,4)] {
            XCTAssertEqual(GreetingService.Template(id:14).format(zh:true,hour:h),expected[i])
            XCTAssertEqual(GreetingService.period(h),i)
        }
        for item in GreetingService.templates {
            XCTAssertNotEqual(item.format(zh:false,hour:8),item.format(zh:true,hour:8))
        }
        let g = GreetingService(previous:0)
        XCTAssertEqual(g.render(zh:true,name:"  ",custom:"{name}"),"朋友")
        XCTAssertEqual(g.render(zh:false,name:"",custom:"{name}"),"there")
        XCTAssertEqual(g.render(zh:true,name:" {weekday} ",custom:"{name}"),"{weekday}")
    }
    @MainActor func testWaitingAndIsolation() async throws {
        for zh in [true,false] {
            let words = GenerationStatusService.words(zh:zh)
            XCTAssertEqual(Set(words).count,18)
            XCTAssertTrue(words.allSatisfy { $0.hasSuffix("…") })
        }
        let a = GenerationStatusService(), b = GenerationStatusService()
        for status in [a,b] { status.start(zh:false,dynamic:true,custom:"") }
        for _ in 0..<80 {
            let previous = a.word
            a.pick()
            XCTAssertNotEqual(previous,a.word)
        }
        let first = try XCTUnwrap(a.timer)
        a.tool("calculator",finished:false)
        XCTAssertTrue(first.isCancelled)
        XCTAssertNil(a.timer)
        a.tool("calculator",finished:true)
        let next = try XCTUnwrap(a.timer)
        a.stop()
        XCTAssertNil(a.timer)
        XCTAssertTrue(next.isCancelled)
        XCTAssertTrue(b.waiting)
        XCTAssertFalse(b.timer!.isCancelled)
        b.stop()
    }
    @MainActor func testRedrawHistoryAndMigration() throws {
        let name = UUID().uuidString
        let defaults = UserDefaults(suiteName:name)!
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let old = root.appendingPathComponent("Seldon")
        defer { try? FileManager.default.removeItem(at:root); defaults.removePersistentDomain(forName:name) }
        try FileManager.default.createDirectory(at:old,withIntermediateDirectories:true)
        let archive = Archive(root:root)
        let record = Record(title:"旧对话",messages:[.init(role:.user,text:"Hi")])
        let source = old.appendingPathComponent("conversations.json")
        try archive.save([record],to:source)
        let model = ChatViewModel(archive:archive,defaults:defaults)
        XCTAssertEqual(model.current?.record,record)
        model.newChat()
        let chat = try XCTUnwrap(model.current)
        let greeting = chat.greeting.id
        for theme in ["dark","light","system"] {
            model.preferences.theme = theme
            chat.draft += "hello"
            let host = NSHostingView(rootView:ChatPane(model:model,chat:chat).preferredColorScheme(model.preferences.scheme))
            host.frame = CGRect(x:0,y:0,width:680,height:470)
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(chat.greeting.id,greeting)
        }
        chat.record.messages.append(.init(role:.user,text:"Saved"))
        model.save()
        let reopen = ChatViewModel(archive:archive,defaults:defaults)
        XCTAssertEqual(reopen.current?.record,chat.record)
        XCTAssertEqual(try archive.read([Record].self,source),[record])
        for f in ["md","txt","json"] { XCTAssertFalse(try record.export(f,zh:true).isEmpty) }
        reopen.clear()
        try archive.migrate()
        XCTAssertFalse(FileManager.default.fileExists(atPath:archive.history.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath:source.path))
    }
    func testCLI() {
        let o = CLIOptions.parse(arguments:["--cli","--temperature=0.3","--tools","demo.yaml","--system","local"])
        XCTAssertTrue(o.interactive)
        XCTAssertEqual(o.systemPrompt,"local")
        XCTAssertEqual(o.temperature,0.3)
        XCTAssertEqual(o.toolsPath,"demo.yaml")
        XCTAssertEqual(CLIOptions.parse(arguments:["--prompt=Hello"]).prompt,"Hello")
        XCTAssertNotNil(CLIOptions.parse(arguments:["--temperature","9"]).parseError)
    }
    func testModelErrors() {
        XCTAssertTrue(ConversationEngine.Failure.unavailable("test").message(true).contains("不可用"))
        XCTAssertTrue(ConversationEngine.Failure.context.message(false).contains("Context"))
    }
    func testPythonTool() async throws {
        let root = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let list = try ToolsConfigLoader.load(from:root.appendingPathComponent("tools.example.yaml").path)
        XCTAssertEqual(Set(list.definitions.map(\.name)),["calculator","fetch_url","web_search"])
        let tool = try XCTUnwrap(list.definitions.first { $0.name == "calculator" })
        let text = try await ExternalToolExecutor.execute(tool:tool,arguments:["expression":"6*7"],directory:root)
        XCTAssertEqual(text,"42")
        do {
            _ = try await ExternalToolExecutor.execute(tool:tool,arguments:["expression":"1/0"],directory:root)
            XCTFail("Division by zero should fail")
        } catch { XCTAssertTrue(error.localizedDescription.contains("failed")) }
        XCTAssertThrowsError(try PlaceholderRenderer.render("{{missing}}",with:[:]))
    }
}

extension CoreTests {
    func testModelControl() {
        var p = Preferences()
        XCTAssertEqual(p.level,2)
        for (index,value) in Preferences.levels.enumerated() {
            p.temperature = value
            XCTAssertEqual(p.level,index)
        }
    }
    @MainActor func testTemporaryChatDoesNotOverwriteHistory() throws {
        let name = UUID().uuidString
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let defaults = UserDefaults(suiteName:name)!
        defer { try? FileManager.default.removeItem(at:root); defaults.removePersistentDomain(forName:name) }
        let archive = Archive(root:root)
        let model = ChatViewModel(archive:archive,defaults:defaults)
        let chat = try XCTUnwrap(model.current)
        chat.record.messages.append(.init(role:.user,text:"preserve"))
        model.save()
        model.preferences.persist = false
        let next = ChatViewModel(archive:archive,defaults:defaults)
        XCTAssertTrue(next.current?.temporary == true)
        next.current?.record.messages.append(.init(role:.user,text:"not saved"))
        next.preferences.persist = true
        XCTAssertEqual(try archive.read([Record].self,archive.history),[chat.record])
    }
}
