import SwiftUI

/// A compact EQ that sits on the wallpaper, above desktop icons and below ordinary windows.
@MainActor
final class DesktopWidget: ObservableObject {
    @Published var isShown = UserDefaults.standard.bool(forKey: "widget") {
        didSet {
            UserDefaults.standard.set(isShown, forKey: "widget")
            update()
        }
    }

    private let model: EQModel
    private let openMainWindow: () -> Void
    private var observer: NSObjectProtocol?

    private lazy var panel: NSPanel = {
        let view = PanelHostingView(rootView: PanelView(model: model, openMainWindow: openMainWindow) { [weak self] in
            self?.isShown = false
        })
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: view.fittingSize),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "Tweak Q widget"
        panel.contentView = glass(around: view)
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.center()
        panel.setFrameAutosaveName("widget")
        return panel
    }()

    init(model: EQModel, openMainWindow: @escaping () -> Void) {
        self.model = model
        self.openMainWindow = openMainWindow
        // A borderless window isn't moved back by macOS when its display is unplugged.
        observer = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
    }

    func update() {
        guard isShown else {
            if panel.isVisible { panel.orderOut(nil) }
            return
        }
        if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(panel.frame) }) { panel.center() }
        panel.orderFrontRegardless()
    }
}

private let cornerRadius: CGFloat = 26

@MainActor
private func glass(around view: NSView) -> NSView {
    let size = view.fittingSize
    if #available(macOS 26, *) {
        let glass = NSGlassEffectView(frame: NSRect(origin: .zero, size: size))
        glass.style = .clear
        glass.cornerRadius = cornerRadius
        // A light tint keeps the white lettering readable on pale wallpapers.
        glass.tintColor = NSColor.black.withAlphaComponent(0.25)
        glass.contentView = view
        return glass
    }
    let frosted = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
    frosted.material = .hudWindow
    frosted.blendingMode = .behindWindow
    frosted.state = .active
    frosted.appearance = NSAppearance(named: .darkAqua)
    frosted.maskImage = NSImage(size: size, flipped: false) { rect in
        NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius).fill()
        return true
    }
    view.frame = frosted.bounds
    view.autoresizingMask = [.width, .height]
    frosted.addSubview(view)
    return frosted
}

private extension View {
    @ViewBuilder func glassButtons() -> some View {
        if #available(macOS 26, *) { buttonStyle(.glass) } else { self }
    }
}

/// Lets a slider respond to the first click even though the app is in the background.
private final class PanelHostingView: NSHostingView<PanelView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct DragArea: NSViewRepresentable {
    final class Handle: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        private var grab = NSPoint.zero
        override func mouseDown(with event: NSEvent) { grab = event.locationInWindow }
        override func mouseDragged(with event: NSEvent) {
            guard let window else { return }
            let p = event.locationInWindow
            window.setFrameOrigin(NSPoint(x: window.frame.minX + p.x - grab.x, y: window.frame.minY + p.y - grab.y))
        }
    }
    func makeNSView(context: Context) -> Handle { Handle() }
    func updateNSView(_ view: Handle, context: Context) {}
}

private struct PanelView: View {
    @ObservedObject var model: EQModel
    let openMainWindow: () -> Void
    let hide: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Text("Tweak Q").font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 24)
                    .overlay(DragArea())
                    .help("Drag to move")
                Menu(model.presetName) { PresetButtons(model: model) }.menuStyle(.borderlessButton).frame(width: 110)
                Button("Open full EQ", systemImage: "slider.horizontal.3", action: openMainWindow).help("Open full EQ")
                Button("Remove widget", systemImage: "xmark", action: hide).help("Remove widget")
                // Not a switch: macOS greys those out in windows that are never key, so on looks like off.
                Button { model.enabled.toggle() } label: {
                    Image(systemName: "power").fontWeight(.bold).foregroundStyle(model.enabled ? Color.green : .secondary)
                }
                .accessibilityLabel("Tweak Q")
                .accessibilityValue(model.enabled ? "On" : "Off")
                .help(model.enabled ? "Turn the EQ off" : "Turn the EQ on")
            }
            .labelStyle(.iconOnly)
            .controlSize(.small)
            .glassButtons()
            HStack(spacing: 0) {
                ForEach(model.bands.indices, id: \.self) { BandColumn(model: model, index: $0, compact: true) }
            }
            .opacity(model.enabled ? 1 : 0.45)
        }
        .padding(14)
        .frame(width: 400)
        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
        .environment(\.colorScheme, .dark)
    }
}
