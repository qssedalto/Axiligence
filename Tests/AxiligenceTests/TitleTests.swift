import SwiftUI
import XCTest
@testable import AxiligenceCore

@MainActor final class TitleTests:XCTestCase {
    static let cases = #"""
为什么 MacBook 风扇一直转？|先检查 CPU 负载。|风扇
请介绍 iPhone 16 的相机|支持多种拍摄模式。|iPhone
怎么把 Safari 的收藏夹导出？|从菜单导出书签。|Safari
如何关闭 iPad 的自动旋转|打开方向锁。|iPad
GitHub 推送失败怎么办|可以检查远端权限。|GitHub
SwiftUI 列表怎么去掉分隔线？|设置列表行分隔线。|SwiftUI
求二阶矩阵的特征值|先求特征多项式。|特征值
怎么理解贝叶斯公式？|用先验更新概率。|贝叶斯
求正态分布的数学期望|期望为均值。|正态
解释条件概率密度的积分|对密度函数积分。|概率
已知 A 是奇异矩阵，能求逆吗？|不能。|矩阵
如何计算样本方差？|先求均值。|方差
for i in range(5): print(i)|这是 Python 的循环。|Python
let values = [1,2].map { $0 * 2 }|Swift 数组映射。|Swift
grep -r error /var/log|Shell 日志搜索。|Shell
为什么 Python 缩进报错？|检查缩进层级。|Python
Swift 的可选值怎样解包？|使用可选绑定。|Swift
解释 Shell 里的管道符|连接命令。|Shell
请翻译这段关于气候变化的文章|Climate change affects ecosystems.|气候
比较 AirPods Pro 和 AirPods 的降噪|主动降噪有所不同。|AirPods
MacBook Air 和 Pro 怎么选？|按用途比较。|MacBook
北京有哪些适合散步的公园？|可以去北海。|北京
查询东京现在的天气|工具调用失败，无法获取天气。|天气
每天早上提醒我浇花|不能设置提醒。|浇花
监控网站证书到期时间|可设置定期检查。|证书
写一首关于夜雨的短诗|夜雨落在窗前。|夜雨
写一个月球探险故事|飞船降落在月球。|月球
开发一个离线笔记应用|先设计数据存储。|笔记
给菜单栏加一个电池图标|可以使用系统符号。|电池
帮我优化侧边栏搜索速度|可以建立索引。|搜索
你好！|Hello there!|问候
嗨|你好。|问候
Hello!|Hi!|Greeting
???|请补充信息|对话
请概述附件内容。|图片中有一座红色灯塔。|灯塔
帮我提取图片里的地址|图片中没有清晰地址。|地址
请概括这份 PDF|文档介绍了海洋污染治理。|海洋
如何修改密码？|抱歉，我不知道。|密码
如何修复 Wi-Fi 断线|I cannot answer that.|Wi-Fi
Explain how Swift actors work|Actors isolate state.|Swift
Compare Python lists and tuples|Tuples are immutable.|Python
How to back up my iPad?|Use a computer.|iPad
Fix a Git merge conflict|Resolve the conflicting files.|Git
Plan a weekend in Paris|Walk by the Seine.|Paris
Rewrite this launch email|Product launch announcement.|launch
我们学校的图书馆本周末闭馆，已经预约的同学可以在下周继续借书。|本周末图书馆暂停开放。|图书馆|rewrite
随着数字技术进入日常生活，人工智能在提高工作效率的同时，也带来了隐私保护方面的新挑战。|人工智能正改变隐私保护的方式。|隐私|polish
城市绿化能缓解热岛效应，植物通过蒸腾作用调节温度，还可以改善空气质量。|城市绿化可以降温并改善空气。|绿化|summarize
写一段描写海边日出的散文|海边日出，金光洒向海面。|日出|creative
赶紧把项目进度报告发给我。|请您方便时发送项目进度报告。|报告|tone
"""#
    func testQuality() {
        XCTAssertTrue(ConversationTitleService.instructions.contains("你是 Axiligence"))
        let c = TitleContext("帮我求条件概率密度","")
        for bad in ["","标题：概率","**概率**","概率\n密度","条件概率😊","\\frac{1}{2}","let x = 3","<tool_call>","新对话","Probability","概率 27.0","Mac 电池"] {
            XCTAssertNotNil(TitleQualityValidator.issue(bad,c),bad)
        }
        for good in ["条件概率密度推导","条件概率密度求解"] {
            XCTAssertNil(TitleQualityValidator.issue(good,c))
        }
        for line in Self.cases.split(separator:"\n") {
            let a = line.components(separatedBy:"|")
            let c = TitleContext(a[0],a[1],feature:a.count == 4 ? WritingFeature(rawValue:a[3]) : nil)
            XCTAssertEqual(ConversationTitleService.examplesFor(c).count,3)
            XCTAssertFalse(c.fallback.isEmpty)
            XCTAssertFalse(c.fallback.contains("{"))
        }
    }

    func testModelBenchmark() async throws {
        guard ProcessInfo.processInfo.environment["TITLE_BENCH"] != nil else { throw XCTSkip("Optional 50-case local benchmark") }
        for line in Self.cases.split(separator:"\n") {
            let a = line.components(separatedBy:"|")
            let c = TitleContext(a[0],a[1],feature:a.count == 4 ? WritingFeature(rawValue:a[3]) : nil)
            let start = Date()
            let name = await ConversationTitleService.generate(c)
            var usage = rusage()
            getrusage(RUSAGE_SELF,&usage)
            print("BENCH|\(name)|\(Date().timeIntervalSince(start))|\(usage.ru_maxrss)")
            XCTAssertFalse(name.isEmpty)
        }
    }
}

extension TitleTests {
    func testCancellationAndSwitching() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model = ChatViewModel(archive:Archive(root:root),defaults:UserDefaults(suiteName:UUID().uuidString)!)
        func queued() -> Conversation {
            model.newChat()
            let chat = model.current!
            chat.record.titleLocked = false
            chat.record.messages = [.init(role:.user,text:"你好"),.init(role:.assistant,text:"您好！")]
            model.scheduleTitle(chat)
            XCTAssertEqual(chat.record.title,"日常问候")
            chat.record.messages += [.init(role:.user,text:"如何给 Mac 截图？"),.init(role:.assistant,text:"使用截图快捷键。")]
            model.scheduleTitle(chat)
            return chat
        }
        let named = queued()
        named.rename("保留这个名字")
        XCTAssertTrue(named.titleTask?.isCancelled == true)
        let deleted = queued()
        model.remove(deleted)
        XCTAssertTrue(deleted.titleTask?.isCancelled == true)
        let active = queued()
        model.newChat()
        await active.titleTask?.value
        XCTAssertEqual(named.record.title,"保留这个名字")
        XCTAssertFalse(model.chats.contains { $0.id == deleted.id })
        XCTAssertEqual(active.record.titleLocked,true)
        XCTAssertEqual(model.current?.record.title,"")
        XCTAssertNotEqual(active.record.title,"日常问候")
    }
    func testWorkspaces() async throws {
        guard let directory = ProcessInfo.processInfo.environment["TITLE_QA"] else { throw XCTSkip("Optional local writing run") }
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
        window.appearance = NSAppearance(named:.darkAqua)
        for line in Self.cases.split(separator:"\n").suffix(5) {
            let row = line.components(separatedBy:"|")
            let feature = try XCTUnwrap(WritingFeature(rawValue:row[3]))
            model.openWriting(feature)
            let chat = try XCTUnwrap(model.current)
            chat.draft = row[0]
            model.write(chat)
            await chat.task?.value
            await chat.titleTask?.value
            XCTAssertNil(chat.error)
            XCTAssertEqual(chat.record.titleLocked,true)
            XCTAssertFalse(chat.record.title.isEmpty)
            XCTAssertNotEqual(chat.record.title,chat.draft)
            print("TITLEQA",feature,chat.record.title,chat.error ?? "")
        }
        try await capture("五项写作标题")
        let saved = ChatViewModel(archive:Archive(root:root),defaults:UserDefaults(suiteName:UUID().uuidString)!)
        XCTAssertEqual(saved.chats.filter { $0.record.titleLocked == true }.count,5)
        XCTAssertTrue(saved.chats.allSatisfy { $0.titleTask == nil })
    }
}
