import Foundation
import FoundationModels
import NaturalLanguage

enum WritingEngine {
    static func chunks(_ text:String, limit:Int = 1050) -> [String] {
        var rest = text[...]
        var result = [String]()
        while !rest.isEmpty {
            let prefix = rest.prefix(limit)
            if prefix.endIndex == rest.endIndex { result.append(String(rest)); break }
            let tail = prefix.dropFirst(limit/2)
            let boundary = tail.lastIndex(where:\.isNewline) ??
                tail.lastIndex(where:{ "。！？；.!?;".contains($0) }) ??
                tail.lastIndex(where:\.isWhitespace)
            let end = boundary.map { rest.index(after:$0) } ?? prefix.endIndex
            result.append(String(rest[..<end]))
            rest = rest[end...]
        }
        return result
    }

    static func run(_ source:String, options:WritingOptions,
                    update:@Sendable (String,Int,Int,Bool) async -> Void) async throws {
        guard #available(macOS 26, *) else { throw ConversationEngine.Failure.unavailable("macOS 26+") }
        if let failure = ConversationEngine.problem(cloud:false) { throw failure }
        var language = ""
        if options.language == 0, let detected = NLLanguageRecognizer.dominantLanguage(for:String(source.prefix(3000))) {
            let code = detected.rawValue
            let name = Locale(identifier:"en").localizedString(forIdentifier:code) ?? code
            language = "\nOutput only in \(name). Keep all headings in \(name). Do not translate."
        }
        language += "\nReturn the final text directly, without a JSON wrapper. Preserve all uncertainty, dates, numbers, Markdown emphasis and LaTeX exactly."
        let parts = chunks(source)
        if parts.count > 1 && options.feature == .creative { throw ConversationEngine.Failure.context }
        var answers = [String]()
        var accumulated = ""
        for (i,part) in parts.enumerated() {
            try Task.checkCancellation()
            await update(accumulated,i+1,parts.count,false)
            let prefix = accumulated
            let answer = try await generate(part,options:options,instructions:options.instructions(parts:parts.count,index:i)+language) {
                await update(prefix+$0,i+1,parts.count,false)
            }
            answers.append(answer)
            accumulated += answer + "\n\n"
        }
        if parts.count > 1 && options.feature == .summarize {
            // Reduce consecutive groups only while the combined input gets shorter.
            var combined = answers.joined(separator:"\n\n")
            while true {
                let groups = chunks(combined,limit:1600)
                var reduced = [String]()
                for (i,group) in groups.enumerated() {
                    try Task.checkCancellation()
                    let prefix = reduced.isEmpty ? "" : reduced.joined(separator:"\n\n") + "\n\n"
                    let answer = try await generate(group,options:options,instructions:options.instructions(parts:groups.count,index:i,merge:true)+language) {
                        await update(prefix+$0,i+1,groups.count,true)
                    }
                    reduced.append(answer)
                }
                if groups.count == 1 { break }
                let next = reduced.joined(separator:"\n\n")
                guard next.count < combined.count * 9 / 10 else { throw ConversationEngine.Failure.context }
                combined = next
            }
        }
    }

    @available(macOS 26, *)
    private static func generate(_ source:String,options:WritingOptions,instructions:String,
                                 snapshot:@Sendable (String) async -> Void) async throws -> String {
        let session = LanguageModelSession(tools:[],instructions:instructions)
        let prompt = try options.feature.info.input(source)
        var answer = ""
        do {
            for try await partial in session.streamResponse(to:prompt,options:GenerationOptions(temperature:options.mode.temperature)) {
                try Task.checkCancellation()
                answer = partial.content
                await snapshot(answer)
            }
        } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
            throw ConversationEngine.Failure.context
        }
        guard !answer.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { throw ConversationEngine.Failure.empty }
        return answer
    }
}
