import SwiftUI
import UIKit

@main
@MainActor
struct ScannerStudioApp: App {
    @StateObject private var model = ScannerModel()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("keepAwake") private var keepAwake = true

    var body: some Scene {
        WindowGroup {
            TabView(selection: $model.tab) {
                ConnectView(model: model).tabItem { Label("Connect", systemImage: "desktopcomputer") }.tag(0)
                ScanView(model: model).tabItem { Label("Scan", systemImage: "barcode.viewfinder") }.tag(1)
                HistoryView(model: model).tabItem { Label("History", systemImage: "clock.arrow.circlepath") }.tag(2)
                SettingsView(model: model).tabItem { Label("Settings", systemImage: "slider.horizontal.3") }.tag(3)
            }
            .tint(StudioTheme.teal)
            .onAppear { model.setActive(scenePhase == .active); updateIdleTimer() }
            .onChange(of: scenePhase) { _, phase in model.setActive(phase == .active); updateIdleTimer() }
            .onChange(of: model.tab) { _, _ in model.armed = false; updateIdleTimer() }
            .onChange(of: keepAwake) { _, _ in updateIdleTimer() }
            .alert("Scanner Studio", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
                Button("OK", role: .cancel) { model.notice = nil }
            } message: { Text(model.notice ?? "") }
        }
    }

    private func updateIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = scenePhase == .active && model.tab == 1 && keepAwake
    }
}
