import SwiftUI

@MainActor @Observable final class GenerationStatusService {
    private(set) var word = ""
    private(set) var started = Date.now
    private(set) var active: [String] = []
    private(set) var waiting = false
    private(set) var timer: Task<Void, Never>?
    private var previous = ""
    private var candidates = [String]()
    private var rotate = false
    static func words(zh: Bool) -> [String] {
        (1...18).map { Resources.word("s\($0)", zh: zh) }
    }
    func start(zh: Bool, dynamic: Bool, custom: String) {
        stop()
        started = .now
        let lines = custom.components(separatedBy: .newlines).compactMap(ChatTextUtilities.normalizePrompt)
        candidates = lines.isEmpty ? Self.words(zh: zh) : lines
        rotate = dynamic
        waiting = true
        resume()
    }
    func pick() {
        word = rotate ? (candidates.filter { $0 != previous }.randomElement() ?? candidates.first ?? "") : candidates.first ?? ""
        previous = word
    }
    private func resume() {
        guard waiting, active.isEmpty else { return }
        pick()
        guard rotate else { return }
        timer = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(Double.random(in: 3...5))) }
                catch { return }
                guard let self, !Task.isCancelled else { return }
                self.pick()
            }
        }
    }
    func tool(_ name: String, finished: Bool) {
        timer?.cancel()
        timer = nil
        if finished {
            if let i = active.firstIndex(of: name) { active.remove(at: i) }
            resume()
        } else { active.append(name) }
    }
    func stop() {
        timer?.cancel()
        timer = nil
        waiting = false
        active = []
    }
}
