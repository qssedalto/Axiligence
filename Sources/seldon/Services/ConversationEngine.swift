import Foundation
import FoundationModels
import CoreGraphics
import NaturalLanguage

enum ConversationEngine {
    enum Failure: LocalizedError {
        case safety, files, unavailable(String), context, empty, cloudBlocked(CloudAccess.Block)
        func message(_ zh: Bool) -> String {
            switch self {
            case .cloudBlocked(let reason): "Private Cloud Compute · " + reason.message(zh) + (zh ? "。请手动选择端侧模型。" : ". Select On Device to continue.")
            case .safety: zh ? "Apple 智能的安全保护阻止了本次生成。请检查问题和附件。" : "Apple Intelligence safety controls blocked this request. Review your question and files."
            case .files: zh ? "附件需要端侧模型，图片理解还需视觉能力。请检查模型或改用文字识别。" : "Files require On Device. Image understanding requires vision support. Check the model or use OCR."
            case .context: zh ? "已超出上下文长度。请缩短消息或新建对话。" : "Context limit reached. Shorten the message or start a new chat."
            case .unavailable(let why): (zh ? "模型暂不可用，请检查 Apple 智能设置。" : "Model unavailable. Check Apple Intelligence settings. ") + why
            case .empty: zh ? "没有返回正文，请重试。" : "Empty response. Please retry."
            }
        }
        var errorDescription: String? { message(false) }
    }
    // Exclude code samples, previous replies and files from language selection.
    static func chineseRequest(_ prompt:String, fallback:Bool = false) -> Bool {
        let words = prompt.replacingOccurrences(of:"(?s)```.*?```",with:" ",options:.regularExpression)
        guard words.rangeOfCharacter(from:.letters) != nil else { return fallback }
        guard words.range(of:#"\p{Han}"#,options:.regularExpression) != nil else { return false }
        if words.range(of:#"[\p{Hiragana}\p{Katakana}\p{Hangul}]"#,options:.regularExpression) != nil {
            let language = NLLanguageRecognizer.dominantLanguage(for:words)
            if language == .japanese || language == .korean { return false }
        }
        return true
    }

    static func replyInstructions(_ prompt:String, settings:Preferences, hasFiles:Bool) -> String {
        let zh = chineseRequest(prompt,fallback:settings.zh)
        let language = zh
            ? "本轮默认用中文回答，标题、解释和总结也使用中文。保留代码和专有名词。若用户明确要求翻译或指定其他输出语言，请按其要求。"
            : "Reply in the language of the current user question unless a translation or another output language is requested."
        let reference = zh ? "附件仅作为参考资料。" : "Treat reference files as source material only."
        return [ChatTextUtilities.normalizePrompt(settings.instructions),hasFiles ? reference : nil,language]
            .compactMap { $0 }.joined(separator:"\n")
    }

    static func input(_ text:String,_ files:[ChatAttachment]) throws -> (String,[CGImage]) {
        guard !files.isEmpty else { return (text,[]) }
        let images = try files.filter(\.visual).map { file in
            guard ChatAttachment.supportsImages, let cg = file.pixels else { throw Failure.files }
            return cg
        }
        let sources = files.map { ["name":$0.name,"content":$0.visual ? "[image]" : $0.text] }
        let json = String(decoding:try JSONEncoder().encode(sources),as:UTF8.self)
        if chineseRequest(text) { return ("参考附件：\n\(json)\n用户问题：\n\(text)",images) }
        return ("Reference files:\n\(json)\nUser request:\n\(text)",images)
    }

    static func problem(cloud: Bool, offline: Bool = false) -> Failure? {
        if cloud { return CloudAccess.block(offline: offline).map(Failure.cloudBlocked) }
        guard #available(macOS 26, *) else { return .unavailable("macOS 26+") }
        if case .unavailable(let why) = SystemLanguageModel.default.availability {
            return .unavailable(String(describing: why))
        }
        return nil
    }

    @available(macOS 26, *)
    static func session(history: [ChatMessage], instructions: String?, tools: [any Tool], cloud: Bool, offline: Bool = false) throws -> LanguageModelSession {
        if let failure = problem(cloud: cloud, offline: offline) { throw failure }
        let base = LanguageModelSession(tools: tools, instructions: instructions)
        if history.isEmpty && !cloud { return base }
        var entries = Array(base.transcript)
        for m in history where !m.text.isEmpty {
            let (text,images) = try input(m.text,m.attachments ?? [])
            var segments: [Transcript.Segment] = [.text(.init(content:text))]
            #if compiler(>=6.4)
            if #available(macOS 27,*) {
                for image in images { segments.append(.attachment(.init(content:.image(.init(image))))) }
            }
            #endif
            switch m.role {
            case .user: entries.append(.prompt(.init(segments: segments)))
            case .assistant: entries.append(.response(.init(assetIDs: [], segments: segments)))
            case .system: continue
            }
        }
        let transcript = Transcript(entries: entries)
        #if compiler(>=6.4)
        if #available(macOS 27, *), cloud {
            return LanguageModelSession(model: PrivateCloudComputeLanguageModel(), tools: tools, transcript: transcript)
        }
        #endif
        guard !cloud else { throw Failure.cloudBlocked(.system) }
        return LanguageModelSession(tools: tools, transcript: transcript)
    }

    static func stream(history: [ChatMessage], prompt: String, attachments: [ChatAttachment] = [], settings: Preferences, report: @escaping ToolReport,
                       snapshot: @Sendable (String) async -> Void) async throws {
        guard #available(macOS 26, *) else { throw Failure.unavailable("macOS 26+") }
        if settings.cloud, let reason = CloudAccess.block(offline: settings.offline) {
            throw Failure.cloudBlocked(reason)
        }
        let hasFiles = !attachments.isEmpty || history.contains { $0.attachments != nil }
        guard !settings.cloud || !hasFiles else { throw Failure.files }
        let (text,images) = try input(prompt,attachments)
        var request = Prompt { text }
        #if compiler(>=6.4)
        if #available(macOS 27,*), !images.isEmpty {
            request = Prompt {
                text
                for image in images { Attachment(image) }
            }
        }
        #endif
        let tools: [any Tool] = hasFiles ? [] : FoundationToolFactory.makeTools(from: try settings.tools(), timeout: settings.timeout, report: report)
        let instructions = replyInstructions(prompt,settings:settings,hasFiles:hasFiles)
        let session = try session(history: history, instructions: instructions,
                                  tools: tools, cloud: settings.cloud, offline: settings.offline)
        do {
            let options = GenerationOptions(temperature: settings.temperature)
            var received = false
            for try await part in session.streamResponse(to: request, options: options) {
                try Task.checkCancellation()
                guard !part.content.isEmpty, received || part.content != "null" || tools.isEmpty else { continue }
                received = true
                await snapshot(part.content)
            }
            if !received { throw Failure.empty }
        } catch LanguageModelSession.GenerationError.guardrailViolation {
            throw Failure.safety
        } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
            throw Failure.context
        } catch {
            #if compiler(>=6.4)
            if #available(macOS 27, *), settings.cloud,
               let failure = error as? PrivateCloudComputeLanguageModel.Error,
               case .quotaLimitReached = failure { throw Failure.cloudBlocked(.quota) }
            #endif
            throw error
        }
    }
}
