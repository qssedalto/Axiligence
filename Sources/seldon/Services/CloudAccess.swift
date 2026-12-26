import Foundation
import FoundationModels
import Security

/// Check the executing task, not an entitlements source file or a preference.
/// Fail closed on an unsigned build, ad hoc signature, missing key or API error.
enum CloudAccess {
    static let entitlement = "com.apple.developer.private-cloud-compute"
    static let authorized: Bool = {
        guard let task = SecTaskCreateFromSelf(nil),
              let flag = SecTaskCopyValueForEntitlement(task, entitlement as CFString, nil),
              CFGetTypeID(flag) == CFBooleanGetTypeID(), (flag as? Bool) == true else { return false }
        var code: SecCode?
        var requirement: SecRequirement?
        let rule = "anchor apple generic and identifier \"studio.qssed.axiligence\""
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess,
              let requirement else { return false }
        return SecCodeCheckValidity(code, [], requirement) == errSecSuccess
    }()

    enum Block: Error, Equatable {
        case permission, offline, system, quota
        func message(_ zh: Bool) -> String {
            switch self {
            case .permission: zh ? "需要 Apple 开发者专用授权" : "Requires a special Apple developer entitlement"
            case .offline: zh ? "已启用离线模式" : "Offline mode is enabled"
            case .system: zh ? "当前系统或地区暂不可用" : "Unavailable on this system or in this region"
            case .quota: zh ? "今日使用额度已用尽" : "Daily quota reached"
            }
        }
    }

    static func block(offline: Bool) -> Block? {
        guard authorized else { return .permission }
        guard !offline else { return .offline }
        #if compiler(>=6.4)
        if #available(macOS 27, *) {
            let model = PrivateCloudComputeLanguageModel()
            guard model.isAvailable else { return .system }
            if case .limitReached = model.quotaUsage.status { return .quota }
            return nil
        }
        #endif
        return .system
    }
}
