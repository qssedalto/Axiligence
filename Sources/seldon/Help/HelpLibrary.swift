import SwiftUI

enum AppShortcut: CaseIterable {
    case newChat, search, stop, help, settings, send, newline, close, quit
    var key: KeyboardShortcut {
        switch self {
        case .newChat: KeyboardShortcut("n")
        case .search: KeyboardShortcut("f")
        case .stop: KeyboardShortcut(".")
        case .help: KeyboardShortcut("/",modifiers:[.command,.shift])
        case .settings: KeyboardShortcut(",")
        case .send: KeyboardShortcut(.return,modifiers:[])
        case .newline: KeyboardShortcut(.return,modifiers:.shift)
        case .close: KeyboardShortcut("w")
        case .quit: KeyboardShortcut("q")
        }
    }
    var display: String {
        let k = key
        let label = k.key == .return ? "Return" : String(k.key.character).uppercased()
        return (k.modifiers.contains(.command) ? "⌘" : "") + (k.modifiers.contains(.shift) ? "⇧" : "") + label
    }
    func title(_ zh:Bool) -> String {
        switch self {
        case .newChat: zh ? "新建对话" : "New Chat"
        case .search: zh ? "搜索对话或帮助" : "Search chats or help"
        case .stop: zh ? "停止生成" : "Stop generating"
        case .help: zh ? "Axiligence 帮助" : "Axiligence Help"
        case .settings: zh ? "设置" : "Settings"
        case .send: zh ? "发送聊天消息" : "Send chat message"
        case .newline: zh ? "聊天换行" : "New line in chat"
        case .close: zh ? "关闭窗口" : "Close window"
        case .quit: zh ? "退出应用" : "Quit app"
        }
    }
    static func table(_ zh:Bool) -> String {
        ([zh ? "|操作|快捷键|" : "|Action|Shortcut|","|---|---|"] + allCases.map { "|\($0.title(zh))|\($0.display)|" }).joined(separator:"\n")
    }
}

struct HelpTopic: Decodable, Identifiable {
    let id,zh,en,icon:String
    func title(_ chinese:Bool) -> String { chinese ? zh : en }
}

struct HelpSection: Identifiable {
    let id:Int
    var heading:String
    var blocks:[String] = []
    var text:String { ([heading]+blocks).joined(separator:"\n") }
}

struct HelpLocation: Equatable {
    var page = "index"
    var section = 0
}

struct HelpMatch: Identifiable {
    let topic:HelpTopic
    let section:HelpSection
    func preview(_ query:String) -> String? {
        guard !section.heading.localizedCaseInsensitiveContains(query),
              let block = section.blocks.first(where: { $0.localizedCaseInsensitiveContains(query) }),
              let hit = block.range(of:query,options:.caseInsensitive) else { return nil }
        let start = block.index(hit.lowerBound,offsetBy:-12,limitedBy:block.startIndex) ?? block.startIndex
        return (start == block.startIndex ? "" : "…") + block[start...].prefix(64).replacingOccurrences(of:"\n",with:" ")
    }
    var id:String { "\(topic.id)-\(section.id)" }
}

struct HelpLibrary {
    let root:URL
    let topics:[HelpTopic]
    init(bundle:Bundle = Resources.bundle) throws {
        guard let root = bundle.resourceURL?.appendingPathComponent("Help") else { throw CocoaError(.fileNoSuchFile) }
        self.root = root
        topics = try JSONDecoder().decode([HelpTopic].self,from:Data(contentsOf:root.appendingPathComponent("catalog.json")))
    }
    func read(_ id:String,zh:Bool) throws -> [HelpSection] {
        let file = root.appendingPathComponent(zh ? "zh-Hans" : "en").appendingPathComponent(id+".md")
        let body = try String(contentsOf:file,encoding:.utf8)
            .replacingOccurrences(of:"{{shortcuts}}",with:AppShortcut.table(zh))
        var result = [HelpSection]()
        for raw in body.components(separatedBy:"\n\n") {
            let part = raw.trimmingCharacters(in:.whitespacesAndNewlines)
            if part.hasPrefix("# ") || part.hasPrefix("## ") {
                result.append(HelpSection(id:result.count,heading:String(part.drop(while:{ $0 == "#" || $0 == " " }))))
            } else if !part.isEmpty && !result.isEmpty { result[result.count-1].blocks.append(part) }
        }
        guard !result.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        return result
    }
    func index(zh:Bool) throws -> [HelpMatch] {
        try topics.flatMap { topic in try read(topic.id,zh:zh).map { HelpMatch(topic:topic,section:$0) } }
    }
}

@MainActor @Observable final class HelpReader {
    private(set) var library:HelpLibrary?
    private(set) var sections = [HelpSection]()
    private(set) var matches = [HelpMatch]()
    private(set) var location = HelpLocation()
    private(set) var back = [HelpLocation]()
    private(set) var forward = [HelpLocation]()
    private(set) var revision = 0
    private(set) var problem:String?
    private var index:[HelpMatch]?
    var query = ""
    var keyword:String { query.trimmingCharacters(in:.whitespacesAndNewlines) }
    var zh = true
    func load(zh:Bool) {
        self.zh = zh
        index = nil
        do {
            library = try HelpLibrary()
            show(location)
            search()
        } catch { problem = error.localizedDescription }
    }
    func search() {
        guard !keyword.isEmpty else { matches = []; return }
        do {
            if index == nil { index = try library?.index(zh:zh) }
            matches = (index ?? []).filter { $0.section.text.localizedCaseInsensitiveContains(keyword) }
        } catch { problem = error.localizedDescription }
    }
    private func show(_ target:HelpLocation) {
        do {
            if let library {
                sections = try library.read(target.page,zh:zh)
                problem = nil
            }
            location = target
            revision += 1
        } catch { problem = error.localizedDescription }
    }
    func visit(_ page:String, _ section:Int = 0) {
        let next = HelpLocation(page:page,section:section)
        if next != location { back.append(location); forward.removeAll() }
        show(next)
    }
    func goBack() {
        guard let last = back.popLast() else { return }
        forward.append(location)
        show(last)
    }
    func goForward() {
        guard let next = forward.popLast() else { return }
        back.append(location)
        show(next)
    }
    func track(_ section:Int) { location.section = section }
    func release() {
        library = nil
        sections = []
        index = nil
        matches = []
        query = ""
        back = []
        forward = []
        location = HelpLocation()
    }
}
