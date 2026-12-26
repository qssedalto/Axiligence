import Foundation

enum Resources {
    static let bundle: Bundle = {
        #if DEBUG
        return .module
        #else
        if let url = Bundle.main.resourceURL?.appendingPathComponent("Axiligence_AxiligenceCore.bundle"),
           let bundle = Bundle(url: url) { return bundle }
        return Bundle(url: Bundle.main.bundleURL.appendingPathComponent("Axiligence_AxiligenceCore.bundle")) ?? .main
        #endif
    }()
    static func word(_ key: String, zh: Bool) -> String {
        let path = (bundle.resourceURL ?? bundle.bundleURL).appendingPathComponent(zh ? "zh-Hans.lproj" : "en.lproj")
        return (Bundle(url: path) ?? bundle).localizedString(forKey: key, value: nil, table: nil)
    }
}

// AERTEX selectWorkTexGreeting, extended with stable template identifiers.
// Calendar weekday is Sunday = 1, Friday = 6, Saturday = 7.
struct GreetingService {
    struct Template: Identifiable {
        let id: Int
        var hours: Range<Int> {
            switch id {
            case 15...18: 5..<11
            case 19...22: 14..<18
            case 23...26: 18..<24
            case 27...28: 0..<5
            default: 0..<24
            }
        }
        var days: Set<Int> {
            switch id {
            case 29: [1,7]
            case 31: [6]
            case 32: [1]
            default: Set(1...7)
            }
        }
        func format(zh: Bool, hour: Int) -> String {
            Resources.word(id == 14 ? "t\(period(hour))" : "g\(id)", zh: zh)
        }
        func includesName(zh: Bool) -> Bool { format(zh: zh, hour: 0).contains("{name}") }
    }
    static let templates = (1...32).map(Template.init)
    static func period(_ hour: Int) -> Int {
        switch hour {
        case 0..<5: 0
        case 5..<11: 1
        case 11..<14: 2
        case 14..<18: 3
        default: 4
        }
    }
    let hour: Int
    let weekday: Int
    let id: Int
    init(date: Date = .now, calendar: Calendar = .current, previous: Int,
         random: Bool = true, time: Bool = true, week: Bool = true) {
        let h = calendar.component(.hour, from: date)
        let day = calendar.component(.weekday, from: date)
        hour = h
        weekday = day
        id = random ? Self.pool(hour: h, day: day, time: time, week: week, previous: previous).randomElement() ?? 1 : 1
    }
    static func pool(hour: Int, day: Int, time: Bool = true, week: Bool = true, previous: Int = 0) -> [Int] {
        templates.filter {
            $0.id != previous && $0.hours.contains(hour) && $0.days.contains(day)
            && (time || !(14...28).contains($0.id)) && (week || $0.id < 29)
        }.map(\.id)
    }
    func render(zh: Bool, name: String, custom: String = "") -> String {
        let format = ChatTextUtilities.normalizePrompt(custom) ?? Template(id: id).format(zh: zh, hour: hour)
        let day = (zh ? ["日","一","二","三","四","五","六"] :
                   ["Sunday","Monday","Tuesday","Wednesday","Thursday","Friday","Saturday"])[weekday-1]
        return format.replacingOccurrences(of: "{weekday}", with: day)
            .replacingOccurrences(of: "{name}", with: ChatTextUtilities.normalizePrompt(name) ?? (zh ? "朋友" : "there"))
    }
}
