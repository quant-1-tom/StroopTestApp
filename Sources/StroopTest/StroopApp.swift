import AppKit
import StroopCore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Launched via `swift run` there is no bundle, so make it a normal foreground app.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct StroopApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = StroopModel(dataDirectory: StroopApp.dataDirectory())

    var body: some Scene {
        Window("Stroop Test", id: "main") {
            ContentView(model: model)
                .frame(minWidth: 900, minHeight: 720)
        }
    }

    /// StroopTest/data next to Package.swift, or $STROOP_DATA_DIR if set.
    static func dataDirectory() -> URL {
        if let env = ProcessInfo.processInfo.environment["STROOP_DATA_DIR"], !env.isEmpty {
            return URL(fileURLWithPath: env, isDirectory: true)
        }
        return URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // StroopTest
            .deletingLastPathComponent() // Sources
            .deletingLastPathComponent() // package root
            .appendingPathComponent("data", isDirectory: true)
    }
}
