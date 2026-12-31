import SwiftUI

private enum TodaySheet: Identifiable {
    case log(Medication)
    case edit(Medication)

    var id: String {
        switch self {
        case .log(let medication): return "log-\(medication.id)"
        case .edit(let medication): return "edit-\(medication.id)"
        }
    }
}

struct TodayView: View {
    @Environment(Store.self) private var store
    @State private var sheet: TodaySheet?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if store.medications.contains(where: { $0.isConfigured }) {
                    UpcomingStrip()
                }
                if store.medications.isEmpty {
                    emptyState
                }
                ForEach(store.sortedMedications) { (medication: Medication) in
                    card(for: medication)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .animation(.spring(duration: 0.45), value: store.medications)
        }
        .background(Theme.background.ignoresSafeArea())
        .sheet(item: $sheet) { (item: TodaySheet) in
            switch item {
            case .log(let medication): LogShotView(medication: medication, log: nil)
            case .edit(let medication): MedicationEditor(medication: medication, isNew: false)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(store.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accent)
            Text(headline)
                .font(.largeTitle.bold())
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var headline: String {
        guard let next = store.sortedMedications.first(where: { $0.isConfigured }) else {
            return "Set up your shots"
        }
        let days = next.daysUntilDue(from: store.now)
        if days < 0 { return "\(next.name) is overdue" }
        if days == 0 { return "\(next.name) is due today" }
        if days == 1 { return "\(next.name) is due tomorrow" }
        return "Next shot in \(days) days"
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "syringe")
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(Theme.accent)
            Text("No medications yet")
                .font(.headline)
            Button("Add a medication") {
                sheet = .edit(Medication(name: ""))
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(TintChoice.teal.fill)
        }
        .frame(maxWidth: .infinity)
        .cardStyle()
    }

    @ViewBuilder
    private func card(for medication: Medication) -> some View {
        if medication.isConfigured {
            DoseCard(
                medication: medication,
                onLog: { sheet = .log(medication) },
                onEdit: { sheet = .edit(medication) }
            )
        } else {
            SetupCard(medication: medication, onSetUp: { sheet = .edit(medication) })
        }
    }
}

private struct SetupCard: View {
    let medication: Medication
    let onSetUp: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                MedicationBadge(symbol: medication.symbol, tint: medication.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(medication.name)
                        .font(.title3.bold())
                    Text("Add your dose and schedule to start reminders")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            CardButton(title: "Set up", symbol: "slider.horizontal.3", tint: medication.tint, action: onSetUp)
        }
        .cardStyle()
    }
}

private struct CardButton: View {
    let title: String
    let symbol: String
    let tint: TintChoice
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(tint.fill.gradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

private struct DoseCard: View {
    @Environment(Store.self) private var store
    let medication: Medication
    let onLog: () -> Void
    let onEdit: () -> Void
    @State private var confirmSkip = false

    private var days: Int { medication.daysUntilDue(from: store.now) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            titleRow
            HStack(spacing: 20) {
                DueRing(days: days, cycle: medication.cycleLength, tint: medication.tint)
                details
            }
            CardButton(title: "Log shot", symbol: "checkmark", tint: medication.tint, action: onLog)
        }
        .cardStyle()
        .confirmationDialog("Skip this dose?", isPresented: $confirmSkip, titleVisibility: .visible) {
            Button("Skip dose", role: .destructive) { store.skipDose(medication.id) }
        } message: {
            Text("\(medication.name) moves to its next scheduled date. Nothing is added to your history.")
        }
    }

    private var titleRow: some View {
        HStack(spacing: 14) {
            MedicationBadge(symbol: medication.symbol, tint: medication.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(medication.name)
                    .font(.title3.bold())
                Text("\(medication.doseLabel) · \(medication.scheduleLabel)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Menu {
                Button("Edit", systemImage: "pencil", action: onEdit)
                Button("Move to tomorrow", systemImage: "calendar.badge.clock") {
                    store.moveToTomorrow(medication.id)
                }
                Button("Skip this dose", systemImage: "forward.end") { confirmSkip = true }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Options for \(medication.name)")
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            DetailRow(
                title: "Due",
                value: medication.nextDue.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
            )
            if let site = store.suggestedSite(for: medication) {
                DetailRow(title: "Next site", value: site)
            }
            DetailRow(title: "Last shot", value: lastShotText)
        }
    }

    private var lastShotText: String {
        guard let last = store.lastLog(for: medication.id) else { return "None logged" }
        return last.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
}

private struct DetailRow: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
        }
        .accessibilityElement(children: .combine)
    }
}

private struct DueRing: View {
    let days: Int
    let cycle: Double
    let tint: TintChoice

    private var progress: Double {
        min(max(1 - Double(days) / cycle, 0.03), 1)
    }

    private var ringColor: Color { days < 0 ? Theme.late : tint.color }

    private var caption: String {
        if days == 0 { return "today" }
        let unit = abs(days) == 1 ? "day" : "days"
        return days < 0 ? "\(unit) late" : "\(unit) left"
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(ringColor.opacity(0.18), lineWidth: 10)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(ringColor, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                if days == 0 {
                    Text("Due")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                } else {
                    Text("\(abs(days))")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                }
                Text(caption)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(ringColor)
        }
        .frame(width: 112, height: 112)
        .animation(.spring(duration: 0.6), value: days)
        .accessibilityElement(children: .combine)
    }
}

private struct UpcomingStrip: View {
    @Environment(Store.self) private var store
    private let dayCount = 14

    private var days: [Date] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: store.now)
        return (0..<dayCount).compactMap { (offset: Int) -> Date? in
            calendar.date(byAdding: .day, value: offset, to: today)
        }
    }

    var body: some View {
        let configured: [Medication] = store.medications.filter { $0.isConfigured }
        let schedule: [(Medication, Set<Date>)] = configured.map { (medication: Medication) -> (Medication, Set<Date>) in
            (medication, medication.upcomingDays(from: store.now, count: dayCount))
        }
        VStack(alignment: .leading, spacing: 10) {
            Text("Next 2 weeks")
                .font(.headline)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(days, id: \.self) { (day: Date) in
                        DayCell(
                            day: day,
                            isToday: day == days.first,
                            due: schedule.filter { $0.1.contains(day) }.map { $0.0 }
                        )
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
    }
}

private struct DayCell: View {
    let day: Date
    let isToday: Bool
    let due: [Medication]

    private var spokenLabel: String {
        let date = day.formatted(.dateTime.weekday(.wide).month(.wide).day())
        let names = due.map { $0.name }.joined(separator: ", ")
        return names.isEmpty ? "\(date), no shots" : "\(date), \(names)"
    }

    var body: some View {
        VStack(spacing: 6) {
            Text(day.formatted(.dateTime.weekday(.abbreviated)))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(day.formatted(.dateTime.day()))
                .font(.headline)
            HStack(spacing: 3) {
                ForEach(due.prefix(4)) { (medication: Medication) in
                    Circle()
                        .fill(medication.tint.color)
                        .frame(width: 8, height: 8)
                }
            }
            .frame(height: 8)
        }
        .frame(width: 52, height: 76)
        .background(Theme.card.opacity(due.isEmpty ? 0.5 : 1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Theme.accent, lineWidth: isToday ? 2 : 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
    }
}
