import Foundation

struct Preferences: Codable, Sendable, Equatable {
    var language = "system", theme = "system", name = NSFullUserName()
    var restore = true, persist = true, animations = true, random = true, time = true, week = true
    var dynamic = true, elapsed = false, offline = false, cloud = false
    var greeting = "", status = "", instructions = "", config = ""
    var temperature = 0.7, font = 15.0, timeout = 20.0
    var calculator = true, search = false, fetch = false, temporary = false
    var zh: Bool { language == "zh" || (language == "system" && Locale.preferredLanguages.first?.hasPrefix("zh") == true) }
    func l(_ chinese: String, _ english: String) -> String { zh ? chinese : english }

    static var standardConfig: String? {
        if let path = Bundle.main.path(forResource: "tools.example", ofType: "yaml") { return path }
        let root = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()
        return [root, root.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()]
            .map { $0.appendingPathComponent("tools.example.yaml").path }.first { FileManager.default.fileExists(atPath: $0) }
    }
    func tools() throws -> LoadedTools? {
        // A custom file selects schemas only. Commands and argument layouts
        // always come from the bundled manifest, including in offline mode.
        guard calculator || (!offline && (search || fetch)), let path = Self.standardConfig else { return nil }
        let standard = try ToolsConfigLoader.load(from: path)
        let selected = config.isEmpty ? standard : try ToolsConfigLoader.load(from: config)
        let definitions = try selected.definitions.compactMap { def -> ExternalToolDefinition? in
            guard let trusted = standard.definitions.first(where: { $0.name == def.name }),
                  def.command == trusted.command, def.args == trusted.args else {
                throw ToolsConfigError(l("不支持的工具配置 ", "Unsupported tool configuration ") + def.name)
            }
            switch def.name {
            case "calculator" where calculator, "web_search" where search && !offline, "fetch_url" where fetch && !offline:
                return def
            default: return nil
            }
        }
        return LoadedTools(definitions: definitions, sourcePath: path)
    }
}

struct Record: Identifiable, Codable, Equatable {
    var id = UUID()
    var title = ""
    var updated = Date.now
    var titleLocked: Bool?
    var pinned = false
    var writing: WritingOptions?
    var messages = [ChatMessage]()
    func export(_ format: String, zh: Bool) throws -> Data {
        if format == "json" {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            return try encoder.encode(self)
        }
        let md = format == "md"
        let body = messages.map { m in
            let name = m.role == .user ? (zh ? "我" : "You") : "Axiligence"
            let files = (m.attachments ?? []).map { "[" + $0.name + "]\n" + $0.text }
            return (md ? "## " : "") + name + "\n\n" + (m.toolNotices + files + [m.text]).joined(separator: "\n")
        }.joined(separator: "\n\n")
        return Data(((md ? "# " : "") + title + "\n\n" + body).utf8)
    }
}

struct Archive {
    let root: URL
    var folder: URL { root.appendingPathComponent("Axiligence", isDirectory: true) }
    var history: URL { folder.appendingPathComponent("conversations.json") }
    var preferences: URL { folder.appendingPathComponent("settings.json") }
    init(root: URL = URL.applicationSupportDirectory) { self.root = root }

    func migrate() throws {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let marker = folder.appendingPathComponent(".migration-v1")
        guard !fm.fileExists(atPath: marker.path) else { return }
        for name in ["Seldon", "com.singe.seldon"] {
            let old = root.appendingPathComponent(name)
            guard fm.fileExists(atPath: old.path) else { continue }
            let backup = folder.appendingPathComponent("Legacy-" + name)
            if !fm.fileExists(atPath: backup.path) { try fm.copyItem(at: old, to: backup) }
            for dest in [history, preferences] where !fm.fileExists(atPath: dest.path) {
                let src = backup.appendingPathComponent(dest.lastPathComponent)
                guard let data = try? Data(contentsOf: src) else { continue }
                let decoder = JSONDecoder()
                if dest == history ? (try? decoder.decode([Record].self, from: data)) != nil :
                    (try? decoder.decode(Preferences.self, from: data)) != nil {
                    try data.write(to: dest, options: .withoutOverwriting)
                }
            }
        }
        try Data().write(to: marker, options: .atomic)
    }
    func read<T: Decodable>(_ type: T.Type, _ url: URL) throws -> T? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try JSONDecoder().decode(type, from: Data(contentsOf: url))
    }
    func save<T: Encodable>(_ data: T, to url: URL) throws {
        try JSONEncoder().encode(data).write(to: url, options: .atomic)
    }
}
