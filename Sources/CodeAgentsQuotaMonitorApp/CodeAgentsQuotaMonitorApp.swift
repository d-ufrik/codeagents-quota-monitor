import AppKit
import QuotaMonitorCore
import SwiftUI

@main
enum CodeAgentsQuotaMonitorEntry {
    @MainActor
    static func main() {
        let args = CommandLine.arguments

        if let idx = args.firstIndex(of: "--render-docs-assets"), idx + 1 < args.count {
            let outputDir = args[idx + 1]
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            PreviewSnapshotRenderer.renderSanitizedDocsAssets(to: outputDir)
            return
        }

        if let idx = args.firstIndex(of: "--render-previews"), idx + 1 < args.count {
            let outputDir = args[idx + 1]
            let semaphore = DispatchSemaphore(value: 0)
            Task { @MainActor in
                await PreviewSnapshotRenderer.renderLive(to: outputDir)
                semaphore.signal()
            }
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            while semaphore.wait(timeout: .now() + 0.05) == .timedOut {
                RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            }
            return
        }

        CodeAgentsQuotaMonitorApp.main()
    }
}

struct CodeAgentsQuotaMonitorApp: App {
    @NSApplicationDelegateAdaptor(StatusBarController.self) private var statusBarController

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}
