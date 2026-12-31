import SwiftUI

struct HistoryView: View {
    @Environment(Store.self) private var store
    let showToday: () -> Void

    @State private var filter: UUID? = nil
    @State private var editing: ShotLog? = nil

    private struct MonthGroup: Identifiable {
        let id: Date
        let logs: [ShotLog]
    }

    private var groups: [MonthGroup] {
        let calendar = Calendar.current
        let visible: [ShotLog] = store.logs.filter { filter == nil || $0.medicationID == filter }
        let byMonth: [Date: [ShotLog]] = Dictionary(grouping: visible) { (log: ShotLog) -> Date in
            calendar.dateInterval(of: .month, for: log.date)?.start ?? log.date
        }
        return byMonth.keys.sorted(by: >).map { (month: Date) -> MonthGroup in
            let logs: [ShotLog] = (byMonth[month] ?? []).sorted { $0.date > $1.date }
            return MonthGroup(id: month, logs: logs)
        }
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("History")
                .toolbar {
                    if !store.logs.isEmpty {
                        ToolbarItemGroup(placement: .topBarTrailing) {
                            filterMenu
                            ShareLink(item: store.historyText)
                        }
                    }
                }
        }
        .sheet(item: $editing) { (log: ShotLog) in
            if let medication = store.medication(log.medicationID) {
                LogShotView(medication: medication, log: log)
            }
        }
        .onChange(of: store.medications) { _, medications in
            if let filter, !medications.contains(where: { $0.id == filter }) {
                self.filter = nil
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if groups.isEmpty {
            ContentUnavailableView {
                Label("No shots logged", systemImage: "clock.arrow.circlepath")
            } description: {
                Text("Each shot you log appears here with its dose and site.")
            } actions: {
                Button("Log a shot", action: showToday)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(TintChoice.teal.fill)
            }
            .background(Theme.background.ignoresSafeArea())
        } else {
            List {
                ForEach(groups) { (group: MonthGroup) in
                    Section(group.id.formatted(.dateTime.month(.wide).year())) {
                        ForEach(group.logs) { (log: ShotLog) in
                            row(log)
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .themedList()
        }
    }

    private var filterMenu: some View {
        Menu {
            Picker("Medication", selection: $filter) {
                Text("All medications").tag(UUID?.none)
                ForEach(store.medications) { (medication: Medication) in
                    Text(medication.name).tag(UUID?.some(medication.id))
                }
            }
        } label: {
            Image(systemName: filter == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
        .accessibilityLabel("Filter by medication")
    }

    @ViewBuilder
    private func row(_ log: ShotLog) -> some View {
        if let medication = store.medication(log.medicationID) {
            Button {
                editing = log
            } label: {
                LogRow(log: log, medication: medication)
            }
            .buttonStyle(.plain)
            .swipeActions(edge: .trailing) {
                Button("Delete", systemImage: "trash", role: .destructive) {
                    withAnimation { store.deleteLog(log) }
                }
            }
        }
    }
}

private struct LogRow: View {
    let log: ShotLog
    let medication: Medication

    private var detail: String {
        log.site.isEmpty ? log.doseLabel : "\(log.doseLabel) · \(log.site)"
    }

    var body: some View {
        HStack(spacing: 14) {
            MedicationBadge(symbol: medication.symbol, tint: medication.tint, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(medication.name)
                    .font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if !log.notes.isEmpty {
                    Text(log.notes)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(log.date.formatted(.dateTime.weekday(.abbreviated).day()))
                    .font(.subheadline.weight(.semibold))
                Text(log.date.formatted(date: .omitted, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
