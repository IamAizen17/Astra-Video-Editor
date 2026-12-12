import SwiftUI

@main
struct AstraEditorApp: App {
    @StateObject private var projectStore = ProjectStore()
    @StateObject private var memoryPressureMonitor = MemoryPressureMonitor.shared

    init() {
        DispatchQueue.global(qos: .utility).async {
            AstraEffectPackageCatalogCache.shared.preload()
        }
    }

    var body: some Scene {
        WindowGroup {
            AppRootView()
                .environmentObject(projectStore)
                .environmentObject(memoryPressureMonitor)
        }
    }
}
