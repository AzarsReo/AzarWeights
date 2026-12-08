import SwiftUI

/// Minimal settings: weight unit (default lbs) and plateau notification toggle.
struct SettingsView: View {
    @AppStorage(SettingsKeys.weightUnit) private var weightUnitRaw = WeightUnit.lbs.rawValue
    @AppStorage(SettingsKeys.plateauNotificationsEnabled) private var plateauNotificationsEnabled = true

    var body: some View {
        Form {
            Section {
                Picker("Weight Unit", selection: $weightUnitRaw) {
                    ForEach(WeightUnit.allCases) { unit in
                        Text(unit.displayName).tag(unit.rawValue)
                    }
                }
                .pickerStyle(.inline)
            } header: {
                Text("Log new sets in")
            } footer: {
                Text("Pounds are the default; a new set is stored in the unit you pick, older sets keep the unit they were logged in, and charts only convert those for display.")
            }

            Section {
                Toggle("Plateau Alerts", isOn: $plateauNotificationsEnabled)
            } header: {
                Text("When a notification can appear")
            } footer: {
                Text("Only a confirmed plateau of 6 or more flat sessions can send a notification on this phone, and badges on Progress always show either way.")
            }
        }
        .gymVerticalScroll()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
}
