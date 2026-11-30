import SwiftUI
import SwiftData

@main
struct SithaApp: App {
    @StateObject private var settings = AppSettings()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
        }
        .modelContainer(for: Meeting.self)

        #if os(macOS)
        Settings {
            NavigationStack {
                SettingsView()
            }
            .environmentObject(settings)
            .frame(minWidth: 520, minHeight: 560)
        }
        #endif
    }
}
