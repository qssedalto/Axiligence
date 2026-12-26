import Foundation

extension ChatViewModel {
    func openWriting(_ feature:WritingFeature) {
        query = ""
        if let draft = chats.first(where:{ $0.writing?.feature == feature && ($0.record.messages.isEmpty || $0.busy) }) {
            selected = draft.id
            return
        }
        let chat = Conversation(temporary:preferences.temporary || !preferences.persist,
                                greeting:GreetingService(previous:0,random:false))
        chat.writing = WritingOptions(feature)
        chats.insert(chat,at:0)
        selected = chat.id
    }

    func saveAsChat(_ source:Conversation) {
        guard source.record.messages.count == 2, !source.busy else { return }
        var record = Record()
        record.title = source.record.title
        record.titleLocked = source.record.titleLocked
        record.messages = source.record.messages.map { ChatMessage(role:$0.role,text:$0.text) }
        let chat = Conversation(record,temporary:source.temporary || !preferences.persist || preferences.temporary,
                                greeting:GreetingService(previous:0,random:false))
        chats.insert(chat,at:0)
        selected = chat.id
        scheduleTitle(chat,feature:source.record.writing?.feature)
        save()
    }

    func write(_ chat:Conversation) {
        guard let options = chat.writing, !chat.busy, ChatTextUtilities.normalizePrompt(chat.draft) != nil else { return }
        let p = preferences
        guard !chats.contains(where:{ $0.busy }) else {
            chat.error = p.l("请先等待其他任务完成或停止生成。","Finish or stop the other generation first.")
            return
        }
        let source = chat.draft
        let run = UUID()
        chat.error = nil
        chat.runID = run
        chat.progressLabel = p.l("正在准备…","Preparing…")
        chat.task = Task {
            do {
                try await WritingEngine.run(source,options:options) { value,index,total,merging in
                    await MainActor.run {
                        guard chat.runID == run else { return }
                        chat.preview = value
                        chat.progressLabel = (merging ? p.l("合并摘要","Combining") : p.l("正在生成","Writing")) +
                            (total > 1 ? " · \(index)/\(total)" : "…")
                    }
                }
                guard chat.runID == run else { return }
                if !chat.record.messages.isEmpty {
                    // A revision gets a new identity so past writing stays recoverable.
                    let placeholder = p.zh ? options.feature.info.cn : options.feature.info.en
                    var next = Record()
                    next.writing = options
                    next.messages = [.init(role:.user,text:source),.init(role:.assistant,text:chat.preview)]
                    next.title = placeholder
                    next.titleLocked = false
                    let revision = Conversation(next,temporary:chat.temporary || !preferences.persist || preferences.temporary,greeting:chat.greeting)
                    chat.draft = chat.record.messages.first?.text ?? ""
                    chat.writing = chat.record.writing
                    chats.insert(revision,at:0)
                    if selected == chat.id { selected = revision.id }
                    scheduleTitle(revision)
                } else {
                    chat.record.writing = options
                    if chat.record.titleLocked != true {
                        chat.record.title = p.zh ? options.feature.info.cn : options.feature.info.en
                        chat.record.titleLocked = false
                    }
                    chat.record.updated = .now
                    chat.record.messages = [.init(role:.user,text:source),.init(role:.assistant,text:chat.preview)]
                    scheduleTitle(chat)
                }
                chat.stop()
                save()
            } catch {
                guard chat.runID == run else { return }
                chat.stop()
                if let failure = error as? ConversationEngine.Failure, case .context = failure {
                    chat.error = p.l("内容超过端侧处理范围，请分成更短的段落。原文已保留。","The text exceeds the device limit. Split it into smaller sections. Your input is intact.")
                } else {
                    chat.error = (error as? ConversationEngine.Failure)?.message(p.zh) ?? error.localizedDescription
                }
            }
        }
    }
}
