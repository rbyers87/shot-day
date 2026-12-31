import SwiftUI

struct MedicationEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    let isNew: Bool
    @State private var draft: Medication
    @State private var doseText: String
    @State private var newSite = ""
    @State private var confirmDelete = false

    init(medication: Medication, isNew: Bool) {
        self.isNew = isNew
        var initial = medication
        if !medication.isConfigured { initial.nextDue = Date() }
        _draft = State(initialValue: initial)
        _doseText = State(initialValue: medication.isConfigured ? DoseFormat.text(medication.dose) : "")
    }

    private var trimmedName: String { draft.name.trimmingCharacters(in: .whitespaces) }

    private var canSave: Bool {
        !trimmedName.isEmpty
            && DoseFormat.parse(doseText) != nil
            && (draft.schedule == .interval || !draft.weekdays.isEmpty)
    }

    private var reminderTime: Binding<Date> {
        Binding<Date>(
            get: { draft.atReminderTime(Date()) },
            set: { (value: Date) in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: value)
                draft.reminderHour = parts.hour ?? 9
                draft.reminderMinute = parts.minute ?? 0
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                doseSection
                scheduleSection
                reminderSection
                lookSection
                siteSection
                if !isNew && store.medication(draft.id) != nil {
                    deleteSection
                }
            }
            .themedList()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(trimmedName.isEmpty ? "New medication" : trimmedName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(!canSave)
                }
            }
        }
        .fontDesign(.rounded)
        .onChange(of: draft.schedule) { _, _ in recalculateNextDue() }
        .onChange(of: draft.intervalDays) { _, _ in recalculateNextDue() }
        .onChange(of: draft.weekdays) { _, _ in recalculateNextDue() }
    }

    // MARK: Sections

    private var doseSection: some View {
        Section {
            TextField("Medication name", text: $draft.name)
                .font(.headline)
            HStack {
                Text("Dose")
                TextField("Amount", text: $doseText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
            }
            Picker("Unit", selection: $draft.unit) {
                ForEach(Medication.units, id: \.self) { (unit: String) in
                    Text(unit).tag(unit)
                }
            }
        } header: {
            Text("Dose")
        } footer: {
            Text("Enter the dose and schedule from your prescriber.")
        }
    }

    private var scheduleSection: some View {
        Section("Schedule") {
            Picker("Repeat", selection: $draft.schedule) {
                ForEach(ScheduleKind.allCases) { (kind: ScheduleKind) in
                    Text(kind.title).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            if draft.schedule == .interval {
                Stepper(value: $draft.intervalDays, in: 1...90) {
                    Text(draft.scheduleLabel)
                }
            } else {
                WeekdayPicker(selection: $draft.weekdays, tint: draft.tint)
            }
            DatePicker("Next dose", selection: $draft.nextDue, displayedComponents: .date)
            DatePicker("Time", selection: reminderTime, displayedComponents: .hourAndMinute)
        }
    }

    private var reminderSection: some View {
        Section("Reminders") {
            Toggle("Remind me when due", isOn: $draft.remindersOn.animation())
            if draft.remindersOn {
                Toggle("Also the day before", isOn: $draft.remindDayBefore)
                Toggle("Daily follow-ups if not logged", isOn: $draft.remindUntilLogged)
            }
        }
    }

    private var lookSection: some View {
        Section("Look") {
            HStack(spacing: 0) {
                ForEach(TintChoice.allCases) { (tint: TintChoice) in
                    tintButton(tint)
                }
            }
            HStack(spacing: 0) {
                ForEach(Medication.symbols, id: \.self) { (symbol: String) in
                    symbolButton(symbol)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: draft.tint)
        .sensoryFeedback(.selection, trigger: draft.symbol)
    }

    private func tintButton(_ tint: TintChoice) -> some View {
        let isSelected = draft.tint == tint
        return Button {
            withAnimation(.spring(duration: 0.25)) { draft.tint = tint }
        } label: {
            Circle()
                .fill(tint.fill.gradient)
                .frame(width: 30, height: 30)
                .overlay {
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.footnote.bold())
                            .foregroundStyle(.white)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tint.rawValue.capitalized)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func symbolButton(_ symbol: String) -> some View {
        let isSelected = draft.symbol == symbol
        return Button {
            withAnimation(.spring(duration: 0.25)) { draft.symbol = symbol }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(isSelected ? Color.white : draft.tint.color)
                .frame(width: 36, height: 36)
                .background(isSelected ? draft.tint.fill : Color.clear, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var siteSection: some View {
        Section {
            ForEach(draft.sites, id: \.self) { (site: String) in
                Text(site)
            }
            .onDelete { (offsets: IndexSet) in draft.sites.remove(atOffsets: offsets) }
            .onMove { (source: IndexSet, destination: Int) in
                draft.sites.move(fromOffsets: source, toOffset: destination)
            }
            HStack {
                TextField("Add a site", text: $newSite)
                    .onSubmit(addSite)
                Button(action: addSite) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.borderless)
                .disabled(newSite.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityLabel("Add site")
            }
        } header: {
            Text("Site rotation")
        } footer: {
            Text("Sites are suggested in this order. Hold and drag to reorder, swipe to remove.")
        }
    }

    private var deleteSection: some View {
        Section {
            Button("Delete medication", role: .destructive) { confirmDelete = true }
                .frame(maxWidth: .infinity, minHeight: 44)
                .confirmationDialog("Delete this medication?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) {
                        store.delete(draft)
                        dismiss()
                    }
                } message: {
                    Text("Its reminders and logged shots are deleted too.")
                }
        }
    }

    // MARK: Actions

    private func recalculateNextDue() {
        if draft.schedule == .weekdays && draft.weekdays.isEmpty { return }
        if let last = store.lastLog(for: draft.id) {
            draft.nextDue = draft.nextDue(after: last.date)
        } else if draft.schedule == .weekdays {
            draft.nextDue = draft.firstScheduledDay(from: Date())
        }
    }

    private func addSite() {
        let site = newSite.trimmingCharacters(in: .whitespaces)
        guard !site.isEmpty else { return }
        if !draft.sites.contains(site) {
            withAnimation { draft.sites.append(site) }
        }
        newSite = ""
    }

    private func save() {
        guard let dose = DoseFormat.parse(doseText) else { return }
        draft.name = trimmedName
        draft.dose = dose
        draft.nextDue = draft.atReminderTime(draft.nextDue)
        store.save(draft)
        dismiss()
    }
}

private struct WeekdayPicker: View {
    @Binding var selection: Set<Int>
    let tint: TintChoice

    private var orderedDays: [Int] {
        let first = Calendar.current.firstWeekday
        return (0..<7).map { (offset: Int) -> Int in (first - 1 + offset) % 7 + 1 }
    }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(orderedDays, id: \.self) { (day: Int) in
                dayButton(day)
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func dayButton(_ day: Int) -> some View {
        let isSelected = selection.contains(day)
        return Button {
            if isSelected {
                selection.remove(day)
            } else {
                selection.insert(day)
            }
        } label: {
            Text(Calendar.current.veryShortWeekdaySymbols[day - 1])
                .font(.subheadline.bold())
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(
                    isSelected ? tint.fill : tint.color.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Calendar.current.weekdaySymbols[day - 1])
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
