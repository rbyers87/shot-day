import Foundation
import Observation

@Observable
final class Store {
    private(set) var medications: [Medication] = []
    private(set) var logs: [ShotLog] = []
    /// Refreshed whenever the app becomes active, so day counts stay right.
    private(set) var now: Date = Date()

    private struct Snapshot: Codable {
        var medications: [Medication]
        var logs: [ShotLog]
    }

    private static var fileURL: URL {
        URL.documentsDirectory.appending(path: "shotday.json")
    }

    init() {
        if let data = try? Data(contentsOf: Self.fileURL),
           let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) {
            medications = snapshot.medications
            logs = snapshot.logs
        } else {
            medications = Medication.starters
        }
    }

    // MARK: Reading

    /// Soonest due first, with medications still needing setup at the end.
    var sortedMedications: [Medication] {
        medications.sorted { (a: Medication, b: Medication) -> Bool in
            if a.isConfigured != b.isConfigured { return a.isConfigured }
            return a.isConfigured ? a.nextDue < b.nextDue : false
        }
    }

    func medication(_ id: UUID) -> Medication? {
        medications.first { $0.id == id }
    }

    func lastLog(for id: UUID) -> ShotLog? {
        logs.filter { $0.medicationID == id }.max { $0.date < $1.date }
    }

    /// Next site in the user's rotation order.
    func suggestedSite(for medication: Medication) -> String? {
        guard let first = medication.sites.first else { return nil }
        guard let last = lastLog(for: medication.id),
              let index = medication.sites.firstIndex(of: last.site) else { return first }
        return medication.sites[(index + 1) % medication.sites.count]
    }

    var historyText: String {
        let lines = logs.sorted { $0.date > $1.date }.map { (log: ShotLog) -> String in
            var parts: [String] = [
                log.date.formatted(date: .abbreviated, time: .shortened),
                medication(log.medicationID)?.name ?? "",
                log.doseLabel
            ]
            if !log.site.isEmpty { parts.append(log.site) }
            if !log.notes.isEmpty { parts.append(log.notes) }
            return parts.joined(separator: " | ")
        }
        return "Shot history\n" + lines.joined(separator: "\n")
    }

    // MARK: Medications

    func save(_ medication: Medication) {
        if let index = medications.firstIndex(where: { $0.id == medication.id }) {
            medications[index] = medication
        } else {
            medications.append(medication)
        }
        persist()
        if medication.remindersOn {
            Task { @MainActor in
                await Reminders.requestAccess()
                syncReminders()
            }
        }
    }

    func delete(_ medication: Medication) {
        medications.removeAll { $0.id == medication.id }
        logs.removeAll { $0.medicationID == medication.id }
        persist()
    }

    func skipDose(_ id: UUID) {
        guard let index = medications.firstIndex(where: { $0.id == id }) else { return }
        repeat {
            medications[index].nextDue = medications[index].nextDue(after: medications[index].nextDue)
        } while medications[index].daysUntilDue(from: Date()) < 0
        persist()
    }

    func moveToTomorrow(_ id: UUID) {
        guard let index = medications.firstIndex(where: { $0.id == id }),
              let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) else { return }
        medications[index].nextDue = medications[index].atReminderTime(tomorrow)
        persist()
    }

    // MARK: Shots

    func addLog(medicationID: UUID, date: Date, dose: Double, site: String, notes: String) {
        guard let index = medications.firstIndex(where: { $0.id == medicationID }) else { return }
        let medication = medications[index]
        let isLatest = (lastLog(for: medicationID)?.date ?? .distantPast) <= date
        logs.append(ShotLog(
            medicationID: medicationID,
            date: date,
            dose: dose,
            unit: medication.unit,
            site: site,
            notes: notes,
            previousDue: medication.nextDue
        ))
        if isLatest {
            medications[index].nextDue = medication.nextDue(after: date)
        }
        persist()
    }

    func updateLog(_ log: ShotLog) {
        guard let index = logs.firstIndex(where: { $0.id == log.id }) else { return }
        let dateChanged = logs[index].date != log.date
        logs[index] = log
        if dateChanged,
           let medIndex = medications.firstIndex(where: { $0.id == log.medicationID }),
           let latest = lastLog(for: log.medicationID) {
            medications[medIndex].nextDue = medications[medIndex].nextDue(after: latest.date)
        }
        persist()
    }

    func deleteLog(_ log: ShotLog) {
        let wasLatest = lastLog(for: log.medicationID)?.id == log.id
        logs.removeAll { $0.id == log.id }
        if wasLatest, let index = medications.firstIndex(where: { $0.id == log.medicationID }) {
            medications[index].nextDue = medications[index].atReminderTime(log.previousDue)
        }
        persist()
    }

    // MARK: Saving

    func refresh() {
        now = Date()
        syncReminders()
    }

    func syncReminders() {
        Reminders.sync(medications)
    }

    private func persist() {
        now = Date()
        if let data = try? JSONEncoder().encode(Snapshot(medications: medications, logs: logs)) {
            try? data.write(to: Self.fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
        syncReminders()
    }
}
