import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    // NSApp.delegate is SwiftUI's own wrapper, not this object.
    private static weak var shared: AppDelegate?
    static let model = EQModel()
    static let updates = UpdateChecker()
    static let devices = AudioDevices()
    static let remote = RemoteServer(model: model, devices: devices)
    static let widget = DesktopWidget(model: model) { shared?.showWindow() }

    private lazy var window: NSWindow = {
        let window = NSWindow(contentViewController: NSHostingController(rootView: EQView(model: Self.model, updates: Self.updates, widget: Self.widget, devices: Self.devices, remote: Self.remote)))
        window.title = "Tweak Q"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.center()
        window.setFrameAutosaveName("main")
        return window
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.shared = self
        _ = Self.model
        Self.updates.start()
        Self.widget.update()
        Self.devices.start()
        Self.remote.startIfOn()
        // An open sheet otherwise stops the app quitting, and with it a restart of the Mac.
        NotificationCenter.default.addObserver(forName: NSWindow.willBeginSheetNotification, object: nil, queue: .main) { _ in
            DispatchQueue.main.async { NSApp.windows.forEach { $0.attachedSheet?.preventsApplicationTerminationWhenModal = false } }
        }
        let event = NSAppleEventManager.shared().currentAppleEvent
        let openedAtLogin = event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if !openedAtLogin { showWindow() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return false
    }

    // Closing the window leaves the EQ running; Quit stops it.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func showWindow() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func applicationWillTerminate(_ notification: Notification) { Self.model.engine.shutDown() }
}

struct TweakQApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @ObservedObject private var model = AppDelegate.model

    var body: some Scene {
        MenuBarExtra("Tweak Q", systemImage: "slider.vertical.3") { EQView(model: model, updates: AppDelegate.updates, widget: AppDelegate.widget, devices: AppDelegate.devices, remote: AppDelegate.remote) }
            .menuBarExtraStyle(.window)
            .commands {
                CommandGroup(before: .toolbar) { WidgetCommand(widget: AppDelegate.widget) }
            }
    }
}

private struct WidgetCommand: View {
    @ObservedObject var widget: DesktopWidget

    var body: some View {
        Button(widget.isShown ? "Remove Widget" : "Add Widget") { widget.isShown.toggle() }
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
        let view = NSHostingView(rootView: EQView(model: model, updates: UpdateChecker(), widget: DesktopWidget(model: model) {}, devices: AudioDevices(), remote: RemoteServer(model: model, devices: AudioDevices())).background(Color(nsColor: .windowBackgroundColor)))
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
