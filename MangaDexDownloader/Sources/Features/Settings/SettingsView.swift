import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var showingImporter = false
    @State private var confirmingReset = false

    var body: some View {
        @Bindable var settings = model.settings
        ScrollView {
            VStack(spacing: 24) {
                SettingsIsland(title: "Downloads") {
                    SettingRow("Save to", detail: settings.destination) {
                        Button("Browse") { showingImporter = true }
                    }
                    Divider()
                    SettingRow("Max concurrent downloads") {
                        StepperField(
                            value: $settings.maxConcurrentDownloads,
                            range: SettingsStore.concurrencyRange
                        )
                    }
                    Divider()
                    SettingRow("Delay between pages") {
                        StepperField(
                            value: $settings.delayMs,
                            range: SettingsStore.delayRange,
                            step: 50,
                            unit: "ms"
                        )
                    }
                    Divider()
                    SettingRow("On conflict") {
                        Picker("On conflict", selection: $settings.overwritePolicy) {
                            Text("Skip").tag(OverwritePolicy.skip)
                            Text("Overwrite").tag(OverwritePolicy.overwrite)
                            Text("Rename").tag(OverwritePolicy.rename)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                    }
                }

                SettingsIsland(title: "Output") {
                    SettingRow("CBZ archive") {
                        Toggle("", isOn: $settings.outputCbz).labelsHidden()
                    }
                    Divider()
                    SettingRow("Image folder") {
                        Toggle("", isOn: $settings.outputFolder).labelsHidden()
                    }
                }

                SettingsIsland(title: "Reader") {
                    SettingRow("Page layout") {
                        Picker("Page layout", selection: $settings.readerPageMode) {
                            ForEach(ReaderPageMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                    Divider()
                    SettingRow("Fit mode") {
                        Picker("Fit mode", selection: $settings.readerFitMode) {
                            ForEach(ReaderFitMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                    Divider()
                    SettingRow("Right-to-Left (RTL)") {
                        Toggle("", isOn: $settings.readerIsRTL).labelsHidden()
                    }
                    Divider()
                    SettingRow("Show progress bar") {
                        Toggle("", isOn: $settings.readerShowProgressBar).labelsHidden()
                    }
                }

                SettingsIsland(title: "Content") {
                    SettingRow("Show NSFW content in search") {
                        Toggle("", isOn: $settings.showNSFW).labelsHidden()
                    }
                    Divider()
                    SettingRow("Preferred languages") {
                        LanguagePicker(selected: $settings.contentLanguages)
                    }
                }

                Button {
                    confirmingReset = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.red)
                            .frame(width: 28, height: 28)
                            .background(Color.red.opacity(0.12), in: Circle())
                        Text("Reset to Default").foregroundStyle(.red)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(20)
                .glassCard(in: RoundedRectangle(cornerRadius: 16))
            }
            .frame(maxWidth: 800)
            .padding(32)
            .frame(maxWidth: .infinity)
        }
        .toggleStyle(.switch)
        .onChange(of: settings.showNSFW) { model.browse.refreshForFilterChange() }
        .navigationTitle("Settings")
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [.folder]
        ) { result in
            if case let .success(url) = result {
                settings.destination = url.path
            }
        }
        .confirmationDialog(
            "Reset all settings to their defaults?",
            isPresented: $confirmingReset,
            titleVisibility: .visible
        ) {
            Button("Reset to Default", role: .destructive) { settings.resetToDefaults() }
            Button("Cancel", role: .cancel) {}
        }
    }
}

private struct SettingsIsland<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.headline)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .glassCard(in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct SettingRow<Control: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder var control: Control

    init(_ title: String, detail: String? = nil, @ViewBuilder control: () -> Control) {
        self.title = title
        self.detail = detail
        self.control = control()
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 12)
            control
        }
    }
}

private struct LanguagePicker: View {
    @Binding var selected: [String]
    @State private var showPopover = false

    var body: some View {
        Button {
            showPopover.toggle()
        } label: {
            HStack(spacing: 6) {
                Text(summary).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .popover(isPresented: $showPopover, arrowEdge: .bottom) {
            VStack(spacing: 0) {
                HStack {
                    Text("Preferred languages").font(.headline)
                    Spacer()
                    Button("All") { selected.removeAll() }
                        .disabled(selected.isEmpty)
                }
                .padding(12)
                Divider()
                List {
                    ForEach(MangaLanguages.all) { language in
                        Button {
                            toggle(language.code)
                        } label: {
                            HStack {
                                Text(language.name)
                                Spacer()
                                if selected.contains(language.code) {
                                    Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .listStyle(.plain)
            }
            .frame(width: 280, height: 380)
        }
    }

    private func toggle(_ code: String) {
        if let index = selected.firstIndex(of: code) {
            selected.remove(at: index)
        } else {
            selected.append(code)
        }
    }

    private var summary: String {
        if selected.isEmpty { return "All languages" }
        if selected.count <= 2 { return selected.map { MangaLanguages.name(for: $0) }.joined(separator: ", ") }
        return "\(selected.count) selected"
    }
}

#if DEBUG
#Preview {
    SettingsView()
        .environment(AppModel())
        .frame(width: 700, height: 640)
}
#endif
