import SwiftUI

struct SettingsView: View {
    @Environment(Station.self) private var station
    @Environment(AlertSettings.self) private var alerts
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var grid = ""
    @State private var testResult: String?
    @FocusState private var gridFocused: Bool

    private var isValid: Bool { Maidenhead.coordinate(grid) != nil }

    var body: some View {
        @Bindable var station = station
        @Bindable var alerts = alerts
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Grid Square") {
                        TextField("FN20", text: $grid)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .keyboardType(.asciiCapable)
                            .submitLabel(.done)
                            .focused($gridFocused)
                            .monospaced()
                    }

                    Button {
                        gridFocused = false
                        station.useCurrentLocation()
                    } label: {
                        HStack {
                            Label("Use Current Location", systemImage: "location.fill")
                            Spacer()
                            if station.isLocating {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(station.isLocating)
                } header: {
                    Text("Station")
                } footer: {
                    if !grid.isEmpty && !isValid {
                        Text("Enter a 4- or 6-character Maidenhead locator, such as FN20 or FN20xr.")
                            .foregroundStyle(.red)
                    } else {
                        Text("Your Maidenhead locator sets where band predictions are calculated from. It stays on this device.")
                    }
                }

                Section {
                    Picker("Power", selection: $station.transmitter.powerWatts) {
                        ForEach(Transmitter.powerChoices, id: \.self) { watts in
                            Text("\(watts.formatted(.number.precision(.fractionLength(0)))) W").tag(watts)
                        }
                    }
                    Picker("Mode", selection: $station.transmitter.mode) {
                        ForEach(OperatingMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                } header: {
                    Text("Transmitter")
                } footer: {
                    Text("Band predictions use this power, and count a band as open when the signal would be good enough for this mode.")
                }

                Section {
                    Toggle("Geomagnetic Storms", isOn: $alerts.geomagnetic)
                    if alerts.geomagnetic {
                        Picker("Alert At", selection: $alerts.geomagneticLevel) {
                            Text("G1 Minor · Kp 5").tag(1)
                            Text("G2 Moderate · Kp 6").tag(2)
                            Text("G3 Strong · Kp 7").tag(3)
                            Text("G4 Severe · Kp 8").tag(4)
                        }
                    }
                    Toggle("Radio Blackouts", isOn: $alerts.blackout)
                    if alerts.blackout {
                        Picker("Alert At", selection: $alerts.blackoutLevel) {
                            Text("R1 Minor · M1 flare").tag(1)
                            Text("R2 Moderate · M5 flare").tag(2)
                            Text("R3 Strong · X1 flare").tag(3)
                            Text("R4 Severe · X10 flare").tag(4)
                        }
                    }
                    Toggle("Radiation Storms", isOn: $alerts.radiation)
                    if alerts.radiation {
                        Picker("Alert At", selection: $alerts.radiationLevel) {
                            Text("S1 Minor").tag(1)
                            Text("S2 Moderate").tag(2)
                            Text("S3 Strong").tag(3)
                        }
                    }
                    Toggle("Excellent Conditions", isOn: $alerts.goodConditions)
                    if alerts.goodConditions {
                        Picker("Solar Flux At Least", selection: $alerts.goodFlux) {
                            ForEach(AlertSettings.fluxChoices, id: \.self) { Text("\($0)").tag($0) }
                        }
                    }
                    Toggle("Meteor Showers", isOn: $alerts.meteors)
                    if alerts.anyNotifications {
                        Button("Send a Test Alert") {
                            Task { testResult = await alerts.sendTest() }
                        }
                        if let testResult {
                            Text(testResult)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Alerts")
                } footer: {
                    if alerts.notificationsDenied {
                        Text("Notifications are off for SWX. Turn them on in Settings to receive alerts.")
                            .foregroundStyle(.red)
                    } else {
                        Text("Storm alerts follow NOAA’s latest K index, X-ray and proton measurements. Excellent conditions means solar flux at or above your level with a quiet geomagnetic field, at most once a day. SWX checks in the background when iOS allows, so an alert can arrive an hour or more after conditions change, and Background App Refresh must be on. Meteor shower reminders come three days before each major shower peaks and again as the peak nears, when the radiant climbs above 20° from your grid square.")
                    }
                }

                if alerts.notificationsDenied {
                    Section {
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                openURL(url)
                            }
                        }
                    }
                }

                if station.locationDenied {
                    Section {
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                openURL(url)
                            }
                        }
                    } footer: {
                        Text("Location access is off for SWX. Turn it on in Settings, or enter your grid square above.")
                    }
                }

                Section("About") {
                    LabeledContent("Data", value: "NOAA SWPC")
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                grid = station.gridSquare ?? ""
                Task { await alerts.refreshPermission() }
                gridFocused = station.coordinate == nil
            }
            .onChange(of: grid) { _, text in
                // Keep the conventional form: FN20xr.
                let tidy = String(text.filter { $0.isLetter || $0.isNumber }.prefix(6))
                let formatted = tidy.prefix(4).uppercased() + tidy.dropFirst(4).lowercased()
                guard formatted == text else {
                    grid = formatted
                    return
                }
                // Apply as soon as the text is a complete locator.
                if text.caseInsensitiveCompare(station.gridSquare ?? "") != .orderedSame {
                    _ = station.setGridSquare(text)
                }
            }
            .onChange(of: station.coordinate) { _, _ in
                // Reflect a GPS fix, but never rewrite what is being typed.
                if let locator = station.gridSquare, Maidenhead.coordinate(grid) != station.coordinate {
                    grid = locator
                }
            }
        }
    }
}

/// A toolbar gear that presents Settings.
struct SettingsButton: ToolbarContent {
    @Binding var isPresented: Bool

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button("Settings", systemImage: "gearshape") { isPresented = true }
        }
    }
}
