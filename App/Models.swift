import SwiftUI

enum TintChoice: String, Codable, CaseIterable, Identifiable {
    case teal, blue, indigo, plum, coral, amber, green

    var id: String { rawValue }

    private var deepHex: UInt32 {
        switch self {
        case .teal: return 0x0F7C86
        case .blue: return 0x1F6FC4
        case .indigo: return 0x4B50C8
        case .plum: return 0x8E3F9E
        case .coral: return 0xC9473F
        case .amber: return 0xA8650A
        case .green: return 0x2F7D46
        }
    }

    private var brightHex: UInt32 {
        switch self {
        case .teal: return 0x4FD1C5
        case .blue: return 0x74B4FF
        case .indigo: return 0xA3A7FF
        case .plum: return 0xDD9BEA
        case .coral: return 0xFF9A90
        case .amber: return 0xF5BC5C
        case .green: return 0x7FD697
        }
    }

    /// For text and accents on cards.
    var color: Color { Color(light: deepHex, dark: brightHex) }
    /// For solid fills behind white content.
    var fill: Color { Color(hex: deepHex) }
}

enum ScheduleKind: String, Codable, CaseIterable, Identifiable {
    case interval, weekdays

    var id: String { rawValue }

    var title: String {
        switch self {
        case .interval: return "Every few days"
        case .weekdays: return "Days of week"
        }
    }
}

struct Medication: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    /// Zero until the user enters their prescribed dose.
    var dose: Double = 0
    var unit: String = "mg"
    var schedule: ScheduleKind = .interval
    var intervalDays: Int = 7
    /// Calendar weekdays, 1 is Sunday.
    var weekdays: Set<Int> = []
    var nextDue: Date = Date()
    var reminderHour: Int = 9
    var reminderMinute: Int = 0
    var remindersOn: Bool = true
    var remindDayBefore: Bool = false
    var remindUntilLogged: Bool = true
    var tint: TintChoice = .teal
    var symbol: String = "syringe.fill"
    var sites: [String] = []

    static let units: [String] = ["mg", "mcg", "mL", "units", "IU"]
    static let symbols: [String] = [
        "syringe.fill", "cross.vial.fill", "pills.fill", "drop.fill",
        "bolt.fill", "heart.fill", "leaf.fill"
    ]

    static var starters: [Medication] {
        [
            Medication(
                name: "Semaglutide",
                tint: .teal,
                symbol: "syringe.fill",
                sites: ["Left abdomen", "Right abdomen", "Left thigh", "Right thigh", "Left upper arm", "Right upper arm"]
            ),
            Medication(
                name: "Testosterone",
                tint: .indigo,
                symbol: "bolt.fill",
                sites: ["Left glute", "Right glute", "Left thigh", "Right thigh", "Left delt", "Right delt"]
            )
        ]
    }

    var isConfigured: Bool { dose > 0 }

    var doseLabel: String { "\(DoseFormat.text(dose)) \(unit)" }

    var scheduleLabel: String {
        switch schedule {
        case .interval:
            if intervalDays == 1 { return "Every day" }
            return "Every \(intervalDays) days"
        case .weekdays:
            if weekdays.count == 7 { return "Every day" }
            let names: [String] = Calendar.current.shortWeekdaySymbols
            return weekdays.sorted().map { (day: Int) -> String in names[day - 1] }.joined(separator: ", ")
        }
    }

    /// Typical number of days between doses, used for the progress ring.
    var cycleLength: Double {
        switch schedule {
        case .interval: return Double(max(intervalDays, 1))
        case .weekdays: return 7 / Double(max(weekdays.count, 1))
        }
    }

    func atReminderTime(_ date: Date) -> Date {
        Calendar.current.date(bySettingHour: reminderHour, minute: reminderMinute, second: 0, of: date) ?? date
    }

    func daysUntilDue(from now: Date) -> Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let due = calendar.startOfDay(for: nextDue)
        return calendar.dateComponents([.day], from: today, to: due).day ?? 0
    }

    /// The due date that follows a shot taken on `date`.
    func nextDue(after date: Date) -> Date {
        let day = Calendar.current.startOfDay(for: date)
        if schedule == .interval || weekdays.isEmpty {
            return atReminderTime(Self.shift(day, by: max(intervalDays, 1)))
        }
        // Match the shot to its nearest scheduled day, so a shot taken a day
        // early does not leave the same dose still due tomorrow.
        var anchor = day
        for offset in 0...3 {
            let earlier = Self.shift(day, by: -offset)
            if isScheduled(earlier) {
                anchor = earlier
                break
            }
            let later = Self.shift(day, by: offset)
            if isScheduled(later) {
                anchor = later
                break
            }
        }
        return firstScheduledDay(from: Self.shift(anchor, by: 1))
    }

    /// First matching weekday on or after `date`.
    func firstScheduledDay(from date: Date) -> Date {
        for step in 0...6 {
            let candidate = Self.shift(date, by: step)
            if isScheduled(candidate) { return atReminderTime(candidate) }
        }
        return atReminderTime(date)
    }

    /// Start-of-day dates on which a dose is expected, beginning today.
    func upcomingDays(from now: Date, count: Int) -> Set<Date> {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let end = Self.shift(today, by: count)
        var current = max(calendar.startOfDay(for: nextDue), today)
        var days: Set<Date> = []
        while current < end {
            days.insert(current)
            current = calendar.startOfDay(for: nextDue(after: current))
        }
        return days
    }

    private func isScheduled(_ date: Date) -> Bool {
        weekdays.contains(Calendar.current.component(.weekday, from: date))
    }

    private static func shift(_ date: Date, by days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: date) ?? date.addingTimeInterval(Double(days) * 86_400)
    }
}

struct ShotLog: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var medicationID: UUID
    var date: Date
    var dose: Double
    var unit: String
    var site: String
    var notes: String
    /// Due date before this shot was logged, restored if the entry is deleted.
    var previousDue: Date

    var doseLabel: String { "\(DoseFormat.text(dose)) \(unit)" }
}

enum DoseFormat {
    static func text(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...3)).grouping(.never))
    }

    /// Returns nil unless the text is a positive number.
    static func parse(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(cleaned), value.isFinite, value > 0 else { return nil }
        return value
    }
}
