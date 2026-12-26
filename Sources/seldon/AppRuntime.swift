import Foundation

@MainActor
enum AppRuntime {
    static var defaultTemperature: Double?
    static var defaultSystemPrompt: String?
    static var toolsPath: String?
}
