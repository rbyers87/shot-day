import SwiftUI

/// Logs a new shot, or edits an existing one when `log` is set.
struct LogShotView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    let medication: Medication
    let log: ShotLog?

    @State private var date: Date
    @State private var doseText: String
    @State private var site: String
    @State private var notes: String

    init(medication: Medication, log: ShotLog?) {
        self.medication = medication
        self.log = log
        _date = State(initialValue: log?.date ?? Date())
        _doseText = State(initialValue: DoseFormat.text(log?.dose ?? medication.dose))
        _site = State(initialValue: log?.site ?? "")
        _notes = State(initialValue: log?.notes ?? "")
    }

    private var siteOptions: [String] {
        guard let saved = log?.site, !saved.isEmpty, !medication.sites.contains(saved) else {
            return medication.sites
        }
        return medication.sites + [saved]
    }

    private var isEarly: Bool {
        log == nil && Calendar.current.startOfDay(for: date) < Calendar.current.startOfDay(for: medication.nextDue)
    }

    /// Only the newest shot moves the schedule.
    private var newDueDate: Date? {
        guard log == nil else { return nil }
        if let last = store.lastLog(for: medication.id), last.date > date { return nil }
        return medication.nextDue(after: date)
    }

    var body: some View {
        NavigationStack {
            Form {
                detailsSection
                if !siteOptions.isEmpty {
                    Section("Injection site") {
                        SiteGrid(sites: siteOptions, tint: medication.tint, selection: $site)
                    }
                }
                Section("Notes") {
                    TextField("Side effects, lot number, how it felt", text: $notes, axis: .vertical)
                        .lineLimit(2...5)
                }
            }
            .themedList()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(log == nil ? "Log \(medication.name)" : "Edit shot")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(DoseFormat.parse(doseText) == nil)
                }
            }
        }
        .fontDesign(.rounded)
        .onAppear {
            if log == nil && site.isEmpty {
                site = store.suggestedSite(for: medication) ?? ""
            }
        }
    }

    private var detailsSection: some View {
        Section {
            DatePicker("Taken", selection: $date, in: ...Date.now)
            HStack {
                Text("Dose")
                TextField("Amount", text: $doseText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                Text(log?.unit ?? medication.unit)
                    .foregroundStyle(.secondary)
            }
            if let newDueDate {
                LabeledContent("Next due", value: newDueDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
            }
        } footer: {
            if isEarly {
                Label(
                    "This is before the scheduled date, \(medication.nextDue.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())).",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .foregroundStyle(TintChoice.amber.color)
            }
        }
    }

    private func save() {
        guard let dose = DoseFormat.parse(doseText) else { return }
        let cleanNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if var updated = log {
            updated.date = date
            updated.dose = dose
            updated.site = site
            updated.notes = cleanNotes
            store.updateLog(updated)
        } else {
            store.addLog(medicationID: medication.id, date: date, dose: dose, site: site, notes: cleanNotes)
        }
        dismiss()
    }
}

private struct SiteGrid: View {
    let sites: [String]
    let tint: TintChoice
    @Binding var selection: String

    private let columns: [GridItem] = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(sites, id: \.self) { (site: String) in
                chip(site)
            }
        }
        .padding(.vertical, 6)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func chip(_ site: String) -> some View {
        let isSelected = site == selection
        return Button {
            withAnimation(.spring(duration: 0.25)) {
                selection = isSelected ? "" : site
            }
        } label: {
            Text(site)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(
                    isSelected ? tint.fill : tint.color.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
