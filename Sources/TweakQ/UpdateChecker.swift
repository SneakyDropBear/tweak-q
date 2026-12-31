import Foundation

@MainActor
final class UpdateChecker: ObservableObject {
    static let downloadPage = URL(string: "https://github.com/SneakyDropBear/tweak-q/releases/latest")!

    @Published private(set) var newVersion: String?
    private var timer: Timer?

    func start() {
        check()
        timer = Timer.scheduledTimer(withTimeInterval: 24 * 60 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
    }

    private func check() {
        Task {
            struct Release: Decodable { let tag_name: String }
            let url = URL(string: "https://api.github.com/repos/SneakyDropBear/tweak-q/releases/latest")!
            let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
            // Offline or rate limited: say nothing and try again tomorrow.
            guard let (data, _) = try? await URLSession.shared.data(for: request),
                  let release = try? JSONDecoder().decode(Release.self, from: data),
                  let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String else { return }
            let latest = release.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "v"))
            newVersion = latest.compare(current, options: .numeric) == .orderedDescending ? latest : nil
        }
    }
}
