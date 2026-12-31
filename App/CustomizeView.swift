import SwiftUI
import UIKit

struct CustomizeView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(Appearance.key) private var appearance: Appearance = .system
    @AppStorage(Reminders.discreetKey) private var discreet = false

    @State private var editing: Medication?
    @State private var adding: Medication?
    @State private var notificationsDenied = false

    var body: some View {
        NavigationStack {
            List {
                medicationSection
                reminderSection
                Section("Appearance") {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(Appearance.allCases) { (option: Appearance) in
                            Text(option.title).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                .listRowBackground(Theme.card)
            }
            .themedList()
            .navigationTitle("Customize")
        }
        .sheet(item: $editing) { (medication: Medication) in
            MedicationEditor(medication: medication, isNew: false)
        }
        .sheet(item: $adding) { (medication: Medication) in
            MedicationEditor(medication: medication, isNew: true)
        }
        .onChange(of: discreet) { _, _ in store.syncReminders() }
        .task(id: scenePhase) {
            notificationsDenied = await Reminders.isDenied()
        }
    }

    private var medicationSection: some View {
        Section("Medications") {
            ForEach(store.medications) { (medication: Medication) in
                Button {
                    editing = medication
                } label: {
                    medicationRow(medication)
                }
                .buttonStyle(.plain)
            }
            Button {
                adding = Medication(name: "", tint: .plum, sites: ["Left abdomen", "Right abdomen", "Left thigh", "Right thigh"])
            } label: {
                Label("Add medication", systemImage: "plus.circle.fill")
                    .font(.headline)
                    .frame(minHeight: 44)
            }
        }
        .listRowBackground(Theme.card)
    }

    private func medicationRow(_ medication: Medication) -> some View {
        HStack(spacing: 14) {
            MedicationBadge(symbol: medication.symbol, tint: medication.tint, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(medication.name)
                    .font(.headline)
                Text(medication.isConfigured ? "\(medication.doseLabel) · \(medication.scheduleLabel)" : "Needs setup")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private var reminderSection: some View {
        Section {
            if notificationsDenied {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    Label("Notifications are off. Open Settings", systemImage: "bell.slash.fill")
                        .foregroundStyle(Theme.late)
                        .frame(minHeight: 44)
                }
            }
            Toggle("Discreet reminders", isOn: $discreet)
        } header: {
            Text("Reminders")
        } footer: {
            Text("Discreet reminders hide the medication name and dose on your lock screen.")
        }
        .listRowBackground(Theme.card)
    }
}
