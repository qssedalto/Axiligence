import Foundation

struct ChatMessage: Identifiable, Codable, Sendable, Equatable {
    enum Role: String, Codable {
        case user
        case assistant
        case system
    }

    let id: UUID
    let role: Role
    var text: String
    var attachments: [ChatAttachment]?
    var toolNotices: [String]

    init(id: UUID = UUID(), role: Role, text: String, attachments: [ChatAttachment]? = nil, toolNotices: [String] = []) {
        self.id = id
        self.role = role
        self.text = text
        self.attachments = attachments
        self.toolNotices = toolNotices
    }
}
