import SwiftUI
import UIKit

@main
struct ReaderCompanionApp: App {
    @StateObject private var store = ReaderStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .task {
                    await store.bootstrap()
                }
                .onChange(of: store.session.status) { _, status in
                    UIApplication.shared.isIdleTimerDisabled = status == .loading || status == .playing
                }
                .onDisappear {
                    UIApplication.shared.isIdleTimerDisabled = false
                }
        }
    }
}
