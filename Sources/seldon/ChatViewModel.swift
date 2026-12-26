import SwiftUI
import UniformTypeIdentifiers

@MainActor @Observable final class Conversation: Identifiable {
    nonisolated let id: UUID
    var record: Record
    let temporary: Bool
    var draft = ""
    var files = [ChatAttachment]()
    var importing = 0
    var fileIssue: String?
    var hasFiles: Bool { !files.isEmpty || importing > 0 }
    var titleTask: Task<Void,Never>?
    func rename(_ title: String) {
        titleTask?.cancel()
        record.titleLocked = true
        record.title = title
    }
    var writing: WritingOptions?
    var preview = ""
    var progressLabel = ""
    var runID: UUID?
    var result: String { busy ? preview : record.messages.last?.text ?? "" }
    let greeting: GreetingService
    var status = GenerationStatusService()
    var task: Task<Void,Never>?
    var error: String?
    var busy: Bool { task != nil }
    init(_ record: Record = Record(), temporary: Bool = false, greeting: GreetingService) {
        id = record.id
        self.record = record
        writing = record.writing
        if record.writing != nil { draft = record.messages.first?.text ?? "" }
        self.greeting = greeting
        self.temporary = temporary
    }
    func stop() {
        task?.cancel()
        task = nil
        runID = nil
        preview = ""
        progressLabel = ""
        status.stop()
        if record.messages.last?.role == .assistant && record.messages.last?.text.isEmpty == true &&
            record.messages.last?.toolNotices.isEmpty == true { record.messages.removeLast() }
    }
    func progress(_ name: String, _ result: String?, id: UUID) {
        guard busy, record.messages.last?.id == id else { return }
        status.tool(name, finished: result != nil)
        if let result { record.messages[record.messages.count-1].toolNotices.append(name + "\n" + result) }
    }
    func update(_ text: String, id: UUID) {
        guard busy, record.messages.last?.id == id else { return }
        if status.waiting { status.stop() }
        record.messages[record.messages.count-1].text = text
    }
}

@MainActor @Observable final class ChatViewModel {
    let archive: Archive
    var preferences: Preferences {
        didSet {
            guard loaded else { return }
            if preferences.offline && !oldValue.offline {
                for chat in chats where chat.busy { chat.stop() }
            }
            do { try archive.save(preferences, to: archive.preferences) }
            catch { issue = error.localizedDescription }
            if preferences.persist && !oldValue.persist {
                do {
                    let saved = try archive.read([Record].self, archive.history) ?? []
                    for record in saved where !chats.contains(where: { $0.id == record.id }) {
                        chats.append(Conversation(record, greeting: GreetingService(previous: 0, random: false)))
                    }
                    save()
                } catch {
                    loaded = false
                    issue = error.localizedDescription
                }
            }
        }
    }
    var chats: [Conversation] = []
    var selected: UUID? {
        didSet {
            if loaded, preferences.persist, let current, !current.temporary {
                defaults.set(current.id.uuidString, forKey: "selection")
            }
        }
    }
    var current: Conversation? { chats.first { $0.id == selected } }
    var query = ""
    var searchRequest = 0
    var issue: String?
    private var loaded = false
    private let defaults: UserDefaults
    init(archive: Archive = Archive(), defaults: UserDefaults = .standard) {
        self.archive = archive
        self.defaults = defaults
        preferences = Preferences()
        do {
            try archive.migrate()
            preferences = try archive.read(Preferences.self, archive.preferences) ?? Preferences()
            if let x = AppRuntime.defaultTemperature { preferences.temperature = x }
            if let x = AppRuntime.defaultSystemPrompt { preferences.instructions = x }
            if let x = AppRuntime.toolsPath { preferences.config = x }
            if preferences.persist {
                let records = try archive.read([Record].self, archive.history) ?? []
                chats = records.filter { !$0.messages.isEmpty }.map {
                    Conversation($0, greeting: GreetingService(previous: 0, random: false))
                }
            }
            loaded = true
        } catch { issue = error.localizedDescription }
        if preferences.restore, let first = chats.first {
            selected = chats.first { $0.id.uuidString == defaults.string(forKey: "selection") }?.id ?? first.id
        } else { newChat() }
    }
    func newChat() {
        query = ""
        chats.removeAll { $0.writing == nil && $0.record.messages.isEmpty && $0.draft.isEmpty && !$0.hasFiles }
        let p = preferences
        let greeting = GreetingService(previous: defaults.integer(forKey: "previousGreeting"),
                                       random: p.random, time: p.time, week: p.week)
        defaults.set(greeting.id, forKey: "previousGreeting")
        let chat = Conversation(temporary: p.temporary || !p.persist, greeting: greeting)
        chats.insert(chat, at: 0)
        selected = chat.id
    }
    func save() {
        guard loaded, preferences.persist else { return }
        do {
            try archive.save(chats.filter { !$0.temporary && !$0.record.messages.isEmpty }.map(\.record), to: archive.history)
        } catch { issue = error.localizedDescription }
    }
    func remove(_ chat: Conversation) {
        chat.stop()
        chat.titleTask?.cancel()
        chats.removeAll { $0.id == chat.id }
        if selected == chat.id { selected = chats.first?.id }
        if selected == nil { newChat() }
        save()
    }
    func clear() {
        do {
            if FileManager.default.fileExists(atPath: archive.history.path) { try FileManager.default.removeItem(at: archive.history) }
            chats.forEach { $0.stop(); $0.titleTask?.cancel() }
            chats = []
            newChat()
        } catch { issue = error.localizedDescription }
    }
    func export(_ chat: Conversation, _ format: String) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: format) ?? .plainText]
        panel.nameFieldStringValue = "Axiligence." + format
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try chat.record.export(format, zh: preferences.zh).write(to: url, options: .atomic) }
        catch { issue = error.localizedDescription }
    }
    private func allowRequest(_ chat: Conversation) -> Bool {
        if chats.contains(where:{ $0.writing != nil && $0.busy }) {
            chat.error = preferences.l("请先等待写作完成或停止生成。","Finish or stop the writing task first.")
            return false
        }
        if preferences.cloud && (chat.hasFiles || chat.record.messages.contains { $0.attachments != nil }) {
            chat.fileIssue = preferences.l("附件对话仅支持端侧模型，请手动切换。","Select On Device for chats with files.")
            return false
        }
        if preferences.cloud, let reason = CloudAccess.block(offline: preferences.offline) {
            chat.error = ConversationEngine.Failure.cloudBlocked(reason).message(preferences.zh)
            return false
        }
        return true
    }
    func retry(_ chat: Conversation, at index: Int? = nil, replacement: String? = nil) {
        guard !chat.busy, allowRequest(chat), let i = index ?? chat.record.messages.lastIndex(where: { $0.role == .user }) else { return }
        let priorDraft = chat.draft
        let priorFiles = chat.files
        guard chat.importing == 0 else { return }
        chat.files = chat.record.messages[i].attachments ?? []
        chat.draft = replacement ?? chat.record.messages[i].text
        chat.record.messages.removeSubrange(i...)
        send(chat)
        chat.draft = priorDraft
        chat.files = priorFiles
    }
    func send(_ chat: Conversation) {
        guard !chat.busy, chat.importing == 0, allowRequest(chat) else { return }
        let files = chat.files.map(\.archived)
        let fallback = preferences.l("请概述附件内容。","Summarize the attachments.")
        guard let prompt = ChatTextUtilities.normalizePrompt(chat.draft) ?? (files.isEmpty ? nil : fallback) else { return }
        chat.files = []
        chat.fileIssue = nil
        if chat.record.messages.isEmpty && chat.record.titleLocked != true {
            chat.titleTask?.cancel()
            chat.record.titleLocked = false
        }
        chat.error = nil
        chat.draft = ""
        if chat.record.title.isEmpty { chat.record.title = preferences.l("新对话","New Chat") }
        chat.record.updated = .now
        let history = chat.record.messages
        let id = UUID()
        chat.record.messages.append(.init(role: .user, text: prompt, attachments: files.isEmpty ? nil : files))
        save()
        chat.record.messages.append(.init(id: id, role: .assistant, text: ""))
        let p = preferences
        chat.status.start(zh: p.zh, dynamic: p.dynamic, custom: p.status)
        chat.task = Task {
            do {
                try await ConversationEngine.stream(history: history, prompt: prompt, attachments: files, settings: p) { name,result in
                    await chat.progress(name, result, id: id)
                } snapshot: { text in
                    await chat.update(text, id: id)
                }
                if !Task.isCancelled, chat.record.messages.last?.id == id {
                    self.scheduleTitle(chat)
                }
            } catch {
                guard !Task.isCancelled else { return }
                chat.error = (error as? ConversationEngine.Failure)?.message(p.zh) ?? error.localizedDescription
            }
            guard !Task.isCancelled else { return }
            chat.stop()
            self.save()
        }
    }
}

extension ChatViewModel {
    // Queue only the short naming sessions. Never wait for a title in the reply path.
    private static var titleTail:Task<Void,Never>?

    func scheduleTitle(_ chat:Conversation,feature:WritingFeature? = nil) {
        guard chat.record.titleLocked == false, chat.record.messages.count >= 2,
              let reply = chat.record.messages.last, reply.role == .assistant,
              !reply.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { return }
        let user = chat.record.messages[chat.record.messages.count-2]
        guard user.role == .user else { return }
        let context = TitleContext(user.text,reply.text,feature:feature ?? chat.record.writing?.feature,
                                   files:user.attachments ?? [],chinese:preferences.zh)
        if context.vague {
            if chat.record.messages.count == 2 { chat.record.title = context.fallback }
            return
        }
        chat.titleTask?.cancel()
        let previous = Self.titleTail
        let id = chat.id
        let work = Task { [weak self, weak chat] in
            await previous?.value
            guard !Task.isCancelled else { return }
            let title = await ConversationTitleService.generate(context)
            guard !Task.isCancelled, let self, let chat, chat.record.titleLocked == false,
                  self.chats.first(where:{ $0.id == id }) === chat else { return }
            chat.record.title = title
            chat.record.titleLocked = true
            self.save()
        }
        chat.titleTask = work
        Self.titleTail = work
    }
}
