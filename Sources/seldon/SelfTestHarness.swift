import Foundation

enum SelfTestHarness {
    @MainActor static func runGUIFlow() async -> Int32 {
        let status = GenerationStatusService()
        status.start(zh: false, dynamic: true, custom: "")
        guard status.waiting, !status.word.isEmpty else { return 1 }
        status.tool("calculator", finished: false)
        guard status.timer == nil else { return 1 }
        status.tool("calculator", finished: true)
        status.stop()
        guard !status.waiting, status.timer == nil else { return 1 }
        print("SELFTEST_OK")
        return 0
    }
}
