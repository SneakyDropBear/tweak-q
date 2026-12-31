import SwiftUI

@main
struct TweakQRemoteApp: App {
    @StateObject private var client = RemoteClient()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView(client: client)
                .preferredColorScheme(.dark)
                .onOpenURL { client.pair(from: $0) }
                .onChange(of: scenePhase, initial: true) {
                    if scenePhase == .active { client.start() } else if scenePhase == .background { client.stop() }
                }
        }
    }
}
