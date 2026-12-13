import SwiftUI
import UIKit
import Metal
import Darwin

private enum SupportTab: String, CaseIterable {
    case help = "Help"
    case device = "Device Info"
    case donate = "Donate"
}

struct SettingsView: View {
    @EnvironmentObject private var store: ProjectStore
    @ObservedObject private var memoryMonitor = MemoryPressureMonitor.shared
    @AppStorage("astra.defaults.aspect") private var aspect = "1:1"
    @AppStorage("astra.defaults.resolution") private var resolution = "1080p"
    @AppStorage("astra.defaults.fps") private var frameRate = 30
    @AppStorage("astra.defaults.background") private var background = "#080B0C"
    @AppStorage("astra.export.autoSaveToPhotos") private var autoSaveRendersToPhotos = true
    @AppStorage("astra.preview.cacheWhenIdle") private var cacheFramesWhenIdle = true
    @AppStorage("astra.preview.diskCacheEnabled") private var diskCacheEnabled = true
    @AppStorage("astra.editing.showAllLayersWhenSelected") private var showAllLayersWhenSelected = true
    @AppStorage("astra.editing.trackpadSnapping") private var trackpadSnappingEnabled = true
    @AppStorage("astra.feedback.enabled") private var taskFeedbackEnabled = true
    @AppStorage("astra.theme") private var theme = "Astra Default"
    @AppStorage("astra.theme.background") private var customThemeBackground = "#080B0C"
    @AppStorage("astra.theme.surface") private var customThemeSurface = "#131719"
    @AppStorage("astra.theme.elevated") private var customThemeElevated = "#1B2022"
    @AppStorage("astra.theme.accent") private var customThemeAccent = "#57E99A"
    @State private var showingPurgePreviewCache = false
    @State private var showingPurgeAllCaches = false
    @State private var showingSupport = false
    @State private var isRunningCPU = false
    @State private var isRunningGPU = false
    @State private var isRunningMemory = false
    @State private var memoryResult: String?
    @State private var previewRecommendation: String?
    @State private var cpuResult: String?
    @State private var gpuResult: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 23) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Settings").font(.system(size: 29, weight: .bold, design: .rounded)).foregroundStyle(AstraTheme.primaryText)
                    Text("Preferences, storage, diagnostics and application information.")
                        .font(.system(size: 12)).foregroundStyle(AstraTheme.secondaryText)
                }

                section("WORKSPACE", "Defaults used when creating a new composition.") {
                    settingRow("Aspect Ratio", detail: "Default composition shape") {
                        Picker("Aspect Ratio", selection: $aspect) {
                            ForEach(["16:9", "9:16", "4:5", "1:1", "4:3", "Custom"], id: \.self) { Text($0).tag($0) }
                        }.labelsHidden().tint(AstraTheme.accent)
                    }
                    divider
                    settingRow("Resolution", detail: "Maximum default output size") {
                        Picker("Resolution", selection: $resolution) {
                            ForEach(["480p", "720p", "1080p", "1440p", "4K"], id: \.self) { Text($0).tag($0) }
                        }.labelsHidden().tint(AstraTheme.accent)
                    }
                    divider
                    settingRow("Frame Rate", detail: "Default composition frame rate") {
                        Picker("Frame Rate", selection: $frameRate) {
                            ForEach([24, 25, 30, 48, 50, 60, 90, 120], id: \.self) { Text("\($0) FPS").tag($0) }
                        }.labelsHidden().tint(AstraTheme.accent)
                    }
                    divider
                    VStack(alignment: .leading, spacing: 12) {
                        settingRow("Background", detail: "Default composition background") {
                            Menu {
                                ForEach(AstraColorPreset.all) { preset in
                                    Button { background = preset.hex } label: {
                                        Label(preset.name, systemImage: background.uppercased() == preset.hex ? "checkmark.circle.fill" : "circle.fill")
                                    }
                                }
                            } label: {
                                HStack(spacing: 7) {
                                    Circle().fill(Color(hex: background)).frame(width: 23, height: 23)
                                        .overlay(Circle().stroke(.white.opacity(0.35), lineWidth: 1))
                                    Text(AstraColorPreset.name(for: background))
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(AstraTheme.primaryText)
                                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(AstraTheme.secondaryText)
                                }
                            }
                        }
                        AstraColorPicker(title: "Custom background", hex: $background)
                    }
                }

                section("EXPORT", "Choose how completed video renders are saved.") {
                    Toggle(isOn: $autoSaveRendersToPhotos) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Automatically save renders to Photos")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AstraTheme.primaryText)
                            Text("Save each successful render to your Photos library. You can still save manually from the render or queue panel.")
                                .font(.system(size: 10))
                                .foregroundStyle(AstraTheme.secondaryText)
                        }
                    }
                    .tint(AstraTheme.accent)
                }

                section("APPEARANCE", "Choose the workspace appearance and interface colours.") {
                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(["Astra Default", "White Theme", "Dark Theme (OLED)", "Eye Protection", "Custom"], id: \.self) { option in
                            Button { theme = option } label: {
                                HStack(spacing: 12) {
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(themeSwatch(option))
                                        .frame(width: 42, height: 32)
                                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(AstraTheme.separator, lineWidth: 1))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(option).font(.system(size: 12, weight: .semibold)).foregroundStyle(AstraTheme.primaryText)
                                        Text(themeDescription(option)).font(.system(size: 10)).foregroundStyle(AstraTheme.secondaryText)
                                    }
                                    Spacer()
                                    if theme == option { Image(systemName: "checkmark.circle.fill").foregroundStyle(AstraTheme.accent) }
                                }
                                .padding(9)
                                .background(theme == option ? AstraTheme.accent.opacity(0.10) : Color.clear, in: RoundedRectangle(cornerRadius: 11))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        if theme == "Custom" {
                            AstraColorPicker(title: "Background", hex: $customThemeBackground)
                            AstraColorPicker(title: "Panel", hex: $customThemeSurface)
                            AstraColorPicker(title: "Raised controls", hex: $customThemeElevated)
                            AstraColorPicker(title: "Accent", hex: $customThemeAccent)
                        }
                    }
                }

                section("EDITING", "Choose how the timeline behaves when a layer is selected.") {
                    Toggle(isOn: $showAllLayersWhenSelected) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Show All Layers")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AstraTheme.primaryText)
                            Text("Keep every layer visible and highlight the active layer. Turn this off to focus the timeline on the active layer only.")
                                .font(.system(size: 10))
                                .foregroundStyle(AstraTheme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tint(AstraTheme.accent)
                    .accessibilityLabel("Show all timeline layers when a layer is selected")
                    divider
                    Toggle(isOn: $trackpadSnappingEnabled) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Trackpad Snapping")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AstraTheme.primaryText)
                            Text("Snap Move trackpad values to five-pixel increments. Anchor editing always remains free of snapping.")
                                .font(.system(size: 10))
                                .foregroundStyle(AstraTheme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tint(AstraTheme.accent)
                    .accessibilityLabel("Trackpad snapping")
                }

                section("PREFERENCES", "Application-level display preferences.") {
                    settingRow("Interface Language", detail: "English is the currently supported interface language.") {
                        Text("English")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(AstraTheme.secondaryText)
                    }
                    divider
                    Toggle(isOn: $taskFeedbackEnabled) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Task Sounds & Haptics")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AstraTheme.primaryText)
                            Text("Play a short confirmation or error tone and haptic when important tasks finish.")
                                .font(.system(size: 10))
                                .foregroundStyle(AstraTheme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tint(AstraTheme.accent)
                    .accessibilityLabel("Task sounds and haptics")
                }


                section("PERFORMANCE", "Control preview decoding and temporary frame storage.") {
                    Toggle(isOn: $cacheFramesWhenIdle) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Cache Frames When Idle")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AstraTheme.primaryText)
                            Text("Decode upcoming preview frames in the background, reuse them while scrubbing, and discard frames outside the active window.")
                                .font(.system(size: 10))
                                .foregroundStyle(AstraTheme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tint(AstraTheme.accent)
                    .accessibilityLabel("Cache frames when idle")
                    divider
                    Toggle(isOn: $diskCacheEnabled) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Persistent Disk Cache")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AstraTheme.primaryText)
                            Text("Keep rendered composition frames on device storage so they can be restored after closing and reopening a project. Live playback still prioritizes RAM frames.")
                                .font(.system(size: 10))
                                .foregroundStyle(AstraTheme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tint(AstraTheme.accent)
                    .accessibilityLabel("Persistent disk cache")
                    divider
                    settingRow("Memory Pressure", detail: "Proactive iOS memory-pressure monitoring") {
                        Text(memoryMonitor.pressureLevel.rawValue.capitalized)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(memoryMonitor.pressureLevel == .normal ? AstraTheme.accent : AstraTheme.primaryText)
                    }
                    divider
                    settingRow("OS-Reported Available Memory", detail: "Live headroom reported by the operating system") {
                        Text(memoryMonitor.availableMemoryBytes.map { formattedSize(Int64($0)) } ?? "Unavailable")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(AstraTheme.primaryText)
                    }
                    divider
                    settingRow("Preview Frame Cache", detail: "In-memory composition frames") {
                        Text(formattedSize(Int64(memoryMonitor.cacheUsage.previewFrameBytes)))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(AstraTheme.primaryText)
                    }
                    divider
                    settingRow("Decoded Frame Cache", detail: "Decoded video pixel buffers") {
                        Text(formattedSize(Int64(memoryMonitor.cacheUsage.decodedFrameBytes)))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(AstraTheme.primaryText)
                    }
                    divider
                    settingRow("Tracked Metal Texture Pool", detail: "Engine-reported reusable GPU texture allocations") {
                        Text(formattedSize(Int64(memoryMonitor.cacheUsage.metalTextureBytes)))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(AstraTheme.primaryText)
                    }
                    divider
                    settingRow("Tracked Engine Cache", detail: "Sum of registered preview, decoded-frame and Metal cache usage") {
                        Text(formattedSize(Int64(memoryMonitor.cacheUsage.totalBytes)))
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(AstraTheme.accent)
                    }
                }

                section("STORAGE", "Project files and disposable cache are stored separately.") {
                    settingRow("Project Storage", detail: "Manifests and imported media") {
                        Text(formattedSize(store.storageSize()))
                            .font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(AstraTheme.accent)
                    }
                    divider
                    Button { showingPurgePreviewCache = true } label: {
                        actionRow("Purge Preview Cache", detail: "Release editor RAM and GPU preview resources", symbol: "memorychip")
                    }
                    .confirmationDialog("Purge preview cache?", isPresented: $showingPurgePreviewCache, titleVisibility: .visible) {
                        Button("Purge Preview Cache", role: .destructive) {
                            memoryMonitor.purgePreviewCaches()
                            memoryMonitor.refreshMetrics()
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Active preview, decoded-frame and pooled Metal resources are released. Projects and imported media are preserved.")
                    }
                    divider
                    Button { showingPurgeAllCaches = true } label: {
                        actionRow("Purge All Caches", detail: "Release RAM and remove disposable disk caches", symbol: "trash")
                    }
                    .confirmationDialog("Purge all caches?", isPresented: $showingPurgeAllCaches, titleVisibility: .visible) {
                        Button("Purge All Caches", role: .destructive) {
                            Task {
                                await memoryMonitor.purgeAllCaches()
                                store.clearCache()
                                memoryMonitor.refreshMetrics()
                            }
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("All registered preview caches and disposable disk caches are removed. Projects and imported media are preserved.")
                    }
                }

                section("DEVICE DIAGNOSTICS", "Run separate CPU and Metal GPU workloads on this device.") {
                    diagnosticRow("Run CPU Test", detail: "Measure a local processor workload", symbol: "cpu",
                                  running: isRunningCPU, result: cpuResult) { runCPUTest() }
                    divider
                    diagnosticRow("Run GPU Test", detail: "Render the radial-blur workload through Metal", symbol: "square.3.layers.3d",
                                  running: isRunningGPU, result: gpuResult) { runGPUTest() }
                    divider
                    diagnosticRow("Run Memory Pressure Test", detail: "Check bounded allocation and memory headroom", symbol: "memorychip",
                                  running: isRunningMemory, result: memoryResult) { runMemoryTest() }
                    if let previewRecommendation {
                        HStack(spacing: 9) {
                            Image(systemName: "sparkles").foregroundStyle(AstraTheme.accent)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Recommended Preview Quality").font(.system(size: 11, weight: .semibold)).foregroundStyle(AstraTheme.primaryText)
                                Text(previewRecommendation).font(.system(size: 10)).foregroundStyle(AstraTheme.secondaryText)
                            }
                        }
                        .padding(11).background(AstraTheme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 11))
                    }
                    Text("Benchmarks execute local editor CPU and Metal render workloads. Memory testing is opt-in and bounded; results are device measurements, not certified hardware scores.")
                        .font(.system(size: 10)).foregroundStyle(AstraTheme.subtleText)
                }

                section("ABOUT", "Application identity and project information.") {
                    settingRow("Version", detail: "Astra Editor") {
                        Text("0.1.0").font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(AstraTheme.accent)
                    }
                    divider
                    NavigationLink { PatchNotesView() } label: {
                        actionRow("Patch Notes", detail: "Recent changes and release notes", symbol: "doc.text")
                    }
                    divider
                    NavigationLink { DeviceInformationView() } label: {
                        actionRow("Device Information", detail: "Hardware, operating system and runtime details", symbol: "iphone")
                    }
                    divider
                    settingRow("License", detail: "Proprietary software · All rights reserved") {
                        Text("CLOSED SOURCE").font(.system(size: 9, weight: .bold)).tracking(0.7).foregroundStyle(AstraTheme.accent)
                    }
                    divider
                    Button { showingSupport = true } label: {
                        actionRow("Help & Support", detail: "Guides, troubleshooting and ways to support development", symbol: "questionmark.circle")
                    }
                }

                Text("ASTRA EDITOR  ·  BUILT FOR CREATORS")
                    .font(.system(size: 9, weight: .semibold)).tracking(1.3)
                    .foregroundStyle(AstraTheme.subtleText).frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 18).padding(.top, 25).padding(.bottom, 30)
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
        .background(AstraTheme.background)
        .task {
            memoryMonitor.refreshMemoryAvailability()
            while !Task.isCancelled {
                memoryMonitor.refreshMemoryAvailability()
                memoryMonitor.refreshMetrics()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
        .sheet(isPresented: $showingSupport) {
            NavigationStack {
                HelpSupportView()
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Done") { showingSupport = false }.foregroundStyle(AstraTheme.accent)
                        }
                    }
            }
        }
    }

    private func themeSwatch(_ option: String) -> Color {
        switch option {
        case "White Theme": return Color(hex: "#F3F5F4")
        case "Dark Theme (OLED)": return .black
        case "Eye Protection": return Color(hex: "#DCE6D2")
        case "Custom": return Color(hex: customThemeBackground)
        default: return Color(hex: "#080B0C")
        }
    }

    private func themeDescription(_ option: String) -> String {
        switch option {
        case "White Theme": return "Bright surfaces with dark interface text"
        case "Dark Theme (OLED)": return "True black surfaces for OLED displays"
        case "Eye Protection": return "Soft green-tinted low-glare surfaces"
        case "Custom": return "Choose your own interface colours"
        default: return "Astra's signature dark and green appearance"
        }
    }

    private var divider: some View { Rectangle().fill(AstraTheme.separator).frame(height: 1) }

    private func section<Content: View>(_ title: String, _ subtitle: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 10, weight: .bold)).tracking(1.5).foregroundStyle(AstraTheme.accent)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(AstraTheme.secondaryText)
            }
            VStack(alignment: .leading, spacing: 11, content: content)
                .padding(14).background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 17))
                .overlay(RoundedRectangle(cornerRadius: 17).stroke(AstraTheme.separator, lineWidth: 1))
        }
    }

    private func settingRow<Trailing: View>(_ title: String, detail: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(AstraTheme.primaryText)
                Text(detail).font(.system(size: 10)).foregroundStyle(AstraTheme.secondaryText)
            }
            Spacer(minLength: 8)
            trailing()
        }
    }

    private func actionRow(_ title: String, detail: String, symbol: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(AstraTheme.accent)
                .frame(width: 32, height: 32).background(AstraTheme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(AstraTheme.primaryText)
                Text(detail).font(.system(size: 10)).foregroundStyle(AstraTheme.secondaryText)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(AstraTheme.subtleText)
        }
        .contentShape(Rectangle()).padding(.vertical, 2)
    }

    private func diagnosticRow(_ title: String, detail: String, symbol: String, running: Bool, result: String?, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: action) {
                HStack(spacing: 11) {
                    Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(AstraTheme.accent)
                        .frame(width: 32, height: 32).background(AstraTheme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(running ? "Testing…" : title).font(.system(size: 13, weight: .semibold)).foregroundStyle(AstraTheme.primaryText)
                        Text(detail).font(.system(size: 10)).foregroundStyle(AstraTheme.secondaryText)
                    }
                    Spacer()
                    if running { ProgressView().tint(AstraTheme.accent) }
                    else { Image(systemName: "play.fill").font(.system(size: 10)).foregroundStyle(AstraTheme.accent) }
                }
            }
            .buttonStyle(.plain).disabled(running || isRunningCPU || isRunningGPU || isRunningMemory)
            if let result { Text(result).font(.system(size: 10)).foregroundStyle(AstraTheme.secondaryText) }
        }
    }

    private func formattedSize(_ bytes: Int64) -> String {
        if bytes < 1_048_576 { return "\(bytes / 1_024) KB" }
        return String(format: "%.1f MB", Double(bytes) / 1_048_576)
    }

    private func runCPUTest() {
        isRunningCPU = true
        cpuResult = nil
        Task.detached(priority: .userInitiated) {
            let result = RenderingDiagnostics.measure(backend: .cpu)
            await MainActor.run {
                cpuResult = result
                isRunningCPU = false
            }
        }
    }

    private func runGPUTest() {
        isRunningGPU = true
        gpuResult = nil
        Task.detached(priority: .userInitiated) {
            let result = RenderingDiagnostics.measure(backend: .gpu)
            await MainActor.run {
                gpuResult = result
                isRunningGPU = false
            }
        }
    }

    private func runMemoryTest() {
        isRunningMemory = true
        memoryResult = nil
        Task.detached(priority: .userInitiated) {
            let report = RenderingDiagnostics.memoryPressureTest()
            await MainActor.run {
                memoryResult = report.summary
                previewRecommendation = report.recommendation
                isRunningMemory = false
            }
        }
    }

}

private struct DeviceInformationView: View {
    @State private var didCopy = false
    private let device = UIDevice.current
    private let gpu = MTLCreateSystemDefaultDevice()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 12) {
                        Image(systemName: "iphone.gen3")
                            .font(.system(size: 24, weight: .light))
                            .foregroundStyle(AstraTheme.accent)
                            .frame(width: 56, height: 56)
                            .background(AstraTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(device.name.isEmpty ? device.model : device.name)
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .foregroundStyle(AstraTheme.primaryText)
                            Text("DEVICE INFORMATION")
                                .font(.system(size: 9, weight: .bold))
                                .tracking(1.4)
                                .foregroundStyle(AstraTheme.accent)
                        }
                        Spacer()
                    }
                    Text("Hardware and system details for troubleshooting and compatibility checks.")
                        .font(.system(size: 11))
                        .foregroundStyle(AstraTheme.secondaryText)
                }
                .padding(17)
                .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(AstraTheme.separator, lineWidth: 1))

                infoSection("DEVICE") {
                    infoRow("Device", device.model)
                    infoRow("Model", hardwareIdentifier)
                    infoRow("OS", "iOS \(device.systemVersion)")
                }
                infoSection("HARDWARE") {
                    infoRow("Processor", "Apple Silicon · \(ProcessInfo.processInfo.processorCount) cores")
                    infoRow("Architecture", "ARM64")
                    infoRow("RAM", ByteCountFormatter.string(fromByteCount: Int64(ProcessInfo.processInfo.physicalMemory), countStyle: .memory))
                    infoRow("Storage", storageSummary)
                    infoRow("Thermals", thermalState)
                    infoRow("GPU", gpu?.name ?? "Metal unavailable")
                    infoRow("Hardware Acceleration", gpu == nil ? "Metal unavailable" : "Metal compute available")
                    infoRow("Display", screenDescription)
                }
                infoSection("APPLICATION") {
                    infoRow("App", "Astra Editor")
                    infoRow("Version", Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown")
                    infoRow("Build", Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown")
                    infoRow("Bundle ID", Bundle.main.bundleIdentifier ?? "Unknown")
                }

                Button(action: copyInformation) {
                    Label(didCopy ? "Copied Device Information" : "Copy Device Information",
                          systemImage: didCopy ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AstraTheme.background)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(AstraTheme.accent, in: RoundedRectangle(cornerRadius: 13))
                }
                .buttonStyle(.plain)

                Text("This information is read locally and copied only when you choose to use the copy action. Astra does not upload diagnostics automatically.")
                    .font(.system(size: 10))
                    .foregroundStyle(AstraTheme.subtleText)
            }
            .padding(18)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .background(AstraTheme.background)
        .navigationTitle("Device Information")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var hardwareIdentifier: String {
        var size = 0
        sysctlbyname("hw.machine", nil, &size, nil, 0)
        guard size > 0 else { return "Unavailable" }
        var value = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.machine", &value, &size, nil, 0)
        return String(cString: value)
    }

    private var storageSummary: String {
        let attributes = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
        let total = (attributes?[.systemSize] as? NSNumber)?.int64Value
        let free = (attributes?[.systemFreeSize] as? NSNumber)?.int64Value
        guard let total, let free else { return "Unavailable" }
        return "\(ByteCountFormatter.string(fromByteCount: total, countStyle: .file)) total · \(ByteCountFormatter.string(fromByteCount: free, countStyle: .file)) available"
    }

    private var screenDescription: String {
        let screen = UIScreen.main
        return String(format: "%.0f × %.0f @ %.1fx", screen.bounds.width * screen.scale, screen.bounds.height * screen.scale, screen.scale)
    }

    private var thermalState: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }

    private var diagnosticReport: String {
        """
        Astra Editor Device Report
        Device: \(device.model)
        Model: \(hardwareIdentifier)
        OS: iOS \(device.systemVersion)
        Processor: Apple Silicon · \(ProcessInfo.processInfo.processorCount) cores
        Architecture: ARM64
        RAM: \(ByteCountFormatter.string(fromByteCount: Int64(ProcessInfo.processInfo.physicalMemory), countStyle: .memory))
        Storage: \(storageSummary)
        Thermals: \(thermalState)
        GPU: \(gpu?.name ?? "Metal unavailable")
        Hardware Acceleration: \(gpu == nil ? "Metal unavailable" : "Metal compute available")
        Display: \(screenDescription)
        App: Astra Editor
        Version: \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown")
        Build: \(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown")
        Bundle ID: \(Bundle.main.bundleIdentifier ?? "Unknown")
        """
    }

    private func copyInformation() {
        UIPasteboard.general.string = diagnosticReport
        didCopy = true
    }

    private func infoSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .tracking(1.4)
                .foregroundStyle(AstraTheme.accent)
            VStack(spacing: 0, content: content)
                .padding(.horizontal, 14)
                .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(AstraTheme.separator, lineWidth: 1))
        }
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(title).foregroundStyle(AstraTheme.secondaryText)
            Spacer(minLength: 8)
            Text(value)
                .foregroundStyle(AstraTheme.primaryText)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .font(.system(size: 11))
        .padding(.vertical, 11)
        .overlay(alignment: .bottom) { Rectangle().fill(AstraTheme.separator).frame(height: 1) }
    }
}

private struct HelpSupportView: View {
    @State private var selectedTab: SupportTab = .help

    var body: some View {
        VStack(spacing: 0) {
            Picker("Support", selection: $selectedTab) {
                ForEach(SupportTab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).padding(16)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch selectedTab {
                    case .help:
                        NavigationLink {
                            DeviceInformationView()
                        } label: {
                            supportCard("Device Information", detail: "Review diagnostics to include in a bug report.", symbol: "iphone")
                        }
                        Text("When reporting a problem, include your device model, iOS version, app version, reproduction steps and relevant screenshots.")
                            .font(.system(size: 11)).foregroundStyle(AstraTheme.secondaryText)
                    case .device:
                        NavigationLink {
                            DeviceInformationView()
                        } label: {
                            supportCard("Open Device Information", detail: "Hardware, OS, memory, graphics and application build details.", symbol: "iphone")
                        }
                    case .donate:
                        VStack(alignment: .leading, spacing: 10) {
                            Image(systemName: "heart").font(.system(size: 28, weight: .light)).foregroundStyle(AstraTheme.accent)
                            Text("Support Astra").font(.system(size: 20, weight: .bold)).foregroundStyle(AstraTheme.primaryText)
                            Text("Astra Editor is independently developed. Official donation options will appear here once a verified support channel is available.")
                                .font(.system(size: 12)).foregroundStyle(AstraTheme.secondaryText)
                            Text("DONATION LINK COMING SOON")
                                .font(.system(size: 9, weight: .bold)).tracking(1.1).foregroundStyle(AstraTheme.accent)
                                .padding(.horizontal, 11).padding(.vertical, 8)
                                .background(AstraTheme.accent.opacity(0.1), in: Capsule())
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(17)
                        .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                    }
                }.padding(.horizontal, 16).padding(.bottom, 24)
            }
        }
        .background(AstraTheme.background)
        .navigationTitle("Help & Support").navigationBarTitleDisplayMode(.inline)
    }

    private func supportCard(_ title: String, detail: String, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(AstraTheme.accent)
                .frame(width: 35, height: 35).background(AstraTheme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(AstraTheme.primaryText)
                Text(detail).font(.system(size: 10)).foregroundStyle(AstraTheme.secondaryText).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .bold)).foregroundStyle(AstraTheme.subtleText)
        }
        .padding(14).background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AstraTheme.separator, lineWidth: 1))
    }
}

private struct PatchNoteRelease: Identifiable {
    let version: String
    let date: String
    let title: String
    let changes: [String]
    var id: String { version }
}

private struct PatchNotesView: View {
    private let releases = [
        PatchNoteRelease(version: "0.2.0", date: "December 2026", title: "Astra identity", changes: [
            "Rebranded the application, project format and development tooling as Astra.",
            "Introduced the Astra project format and editor foundation.",
            "Established the modular preview and multi-layer editing foundations."
        ]),
        PatchNoteRelease(version: "0.1.0", date: "Foundation", title: "The first editing workspace", changes: [
            "Initial Astra workspace and project library.",
            "Project persistence, media import and composition presets.",
            "Preview and multi-layer timeline foundations."
        ])
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("What’s new").font(.system(size: 27, weight: .bold, design: .rounded)).foregroundStyle(AstraTheme.primaryText)
                    Text("Release history and product changes.").font(.system(size: 12)).foregroundStyle(AstraTheme.secondaryText)
                }
                ForEach(releases) { release in
                    VStack(alignment: .leading, spacing: 13) {
                        HStack {
                            Text(release.version).font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundStyle(AstraTheme.background).padding(.horizontal, 10).padding(.vertical, 6)
                                .background(AstraTheme.accent, in: Capsule())
                            Spacer()
                            Text(release.date.uppercased()).font(.system(size: 9, weight: .semibold)).tracking(1)
                                .foregroundStyle(AstraTheme.subtleText)
                        }
                        Text(release.title).font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(AstraTheme.primaryText)
                        ForEach(release.changes, id: \.self) { change in
                            HStack(alignment: .top, spacing: 9) {
                                Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(AstraTheme.accent).padding(.top, 2)
                                Text(change).font(.system(size: 11)).foregroundStyle(AstraTheme.secondaryText).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(AstraTheme.separator, lineWidth: 1))
                }
            }
            .padding(18).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }
        .background(AstraTheme.background)
        .navigationTitle("Patch Notes").navigationBarTitleDisplayMode(.inline)
    }
}
