import XCTest
@testable import AxiligenceCore

private actor Answer {
    var text = ""
    func update(_ value:String) { text = value }
}

final class ReplyLanguageTests: XCTestCase {
    func testLanguageSelection() throws {
        var settings = Preferences()
        settings.language = "en"
        settings.instructions = "Keep it short."
        let rules = ConversationEngine.replyInstructions("解释一下 SwiftUI",settings:settings,hasFiles:true)
        XCTAssertTrue(rules.contains("中文回答"))
        XCTAssertTrue(rules.contains(settings.instructions))
        XCTAssertFalse(ConversationEngine.chineseRequest("この問題を説明してください"))
        XCTAssertFalse(ConversationEngine.chineseRequest("Please debug:\n```swift\nprint(\"中文\")\n```"))
        XCTAssertTrue(ConversationEngine.chineseRequest("？",fallback:true))
        XCTAssertTrue(ConversationEngine.chineseRequest("继续"))
    }

    @MainActor func testLocalLanguages() async throws {
        guard ProcessInfo.processInfo.environment["LANGUAGE_QA"] == "1" else { throw XCTSkip("Requires Apple Intelligence") }
        let prior = [ChatMessage(role:.user,text:"What is Swift?"),ChatMessage(role:.assistant,text:"Swift is a programming language created by Apple.")]
        let file = ChatAttachment(id:UUID(),name:"Guide.txt",text:"Swift is a programming language developed by Apple for its platforms.",image:nil,visual:false)
        var settings = Preferences()
        settings.temperature = 0
        func check(_ prompt:String, _ history:[ChatMessage] = [], _ files:[ChatAttachment] = [], chinese:Bool = true) async throws {
            let answer = Answer()
            try await ConversationEngine.stream(history:history,prompt:prompt,attachments:files,settings:settings,report:{ _,_ in }) {
                await answer.update($0)
            }
            let text = await answer.text
            print("LANG",prompt,text.prefix(90))
            XCTAssertEqual(text.range(of:"\\p{Han}",options:.regularExpression) != nil,chinese,prompt)
        }
        try await check("你好")
        try await check("为什么会这样？\nTraceback (most recent call last):\n  File \"main.py\", line 1, in <module>\n    import numpy\nModuleNotFoundError: No module named 'numpy'")
        try await check("展开说说",prior)
        try await check("总结",prior,[file])
        try await check("这个呢？",prior,[file])
        try await check("一句话解释 SwiftUI 和 AppKit 的区别。")
        try await check("继续，说一个优点。",prior)
        try await check("简单概括一下",[],[file])
        try await check("用英文回答，苹果是什么颜色？",chinese:false)
        try await check("What is the capital of France?",chinese:false)
    }
}
