import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor static let model = EQModel()

    func applicationDidFinishLaunching(_ notification: Notification) { _ = Self.model }
    func applicationWillTerminate(_ notification: Notification) { Self.model.engine.shutDown() }
}

struct TweakQApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @ObservedObject private var model = AppDelegate.model

    var body: some Scene {
        MenuBarExtra("Tweak Q", systemImage: "slider.vertical.3") { EQView(model: model) }
            .menuBarExtraStyle(.window)
    }
}

@main
enum Main {
    @MainActor static func main() {
        #if DEBUG
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot") { return snapshot(to: CommandLine.arguments[i + 1]) }
        #endif
        TweakQApp.main()
    }

    #if DEBUG
    @MainActor static func snapshot(to path: String) {
        _ = NSApplication.shared
        let model = EQModel(start: false)
        model.bands = Preset.builtIn[4].bands
        model.selected = 2
        let view = NSHostingView(rootView: EQView(model: model).background(Color(nsColor: .windowBackgroundColor)))
        view.frame.size = view.fittingSize
        let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = view
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }
    #endif
}
