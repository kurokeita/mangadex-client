import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var showingImporter = false

    var body: some View {
        @Bindable var settings = model.settings
        Form {
            Section("Downloads") {
                LabeledContent("Save to") {
                    HStack {
                        Text(settings.destination)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                        Button("Browse") { showingImporter = true }
                    }
                }
                Stepper(
                    "Max concurrent downloads: \(settings.maxConcurrentDownloads)",
                    value: $settings.maxConcurrentDownloads,
                    in: SettingsStore.concurrencyRange
                )
                Stepper(
                    "Delay between pages: \(settings.delayMs) ms",
                    value: $settings.delayMs,
                    in: SettingsStore.delayRange,
                    step: 50
                )
                Picker("On conflict", selection: $settings.overwritePolicy) {
                    Text("Skip").tag(OverwritePolicy.skip)
                    Text("Overwrite").tag(OverwritePolicy.overwrite)
                    Text("Rename").tag(OverwritePolicy.rename)
                }
                .pickerStyle(.segmented)
            }

            Section("Output") {
                Toggle("CBZ archive", isOn: $settings.outputCbz)
                Toggle("Image folder", isOn: $settings.outputFolder)
                Toggle("Data saver (smaller images)", isOn: $settings.dataSaver)
            }

            Section("Content") {
                Toggle("Show NSFW content in search", isOn: $settings.showNSFW)
            }
        }
        .onChange(of: settings.showNSFW) { model.browse.refreshForFilterChange() }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [.folder]
        ) { result in
            if case let .success(url) = result {
                settings.destination = url.path
            }
        }
    }
}

#if DEBUG
#Preview {
    SettingsView()
        .environment(AppModel())
        .frame(width: 700, height: 500)
}
#endif
