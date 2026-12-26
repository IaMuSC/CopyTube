import SwiftUI

/// Asks GitHub once a day whether a newer version has been released.
struct UpdateCheck: ViewModifier {
    private struct Release: Decodable {
        let tagName: String
        let htmlUrl: URL
    }

    private static let latest = URL(string: "https://api.github.com/repos/IaMuSC/CopyTube/releases/latest")!
    @AppStorage("updateChecked") private var checked = 0.0
    @State private var release: Release?
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .task { await check() }
            .alert("有新版本", isPresented: Binding(get: { release != nil }, set: { if !$0 { release = nil } }),
                   presenting: release) { release in
                Button("查看") { openURL(release.htmlUrl) }
                Button("稍後", role: .cancel) {}
            } message: { release in
                Text(verbatim: release.tagName)
            }
    }

    private func check() async {
        let now = Date().timeIntervalSince1970
        guard now - checked > 86_400,
              let data = try? await URLSession.shared.data(from: Self.latest).0 else { return }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let found = try? decoder.decode(Release.self, from: data) else { return }
        checked = now
        let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let version = found.tagName.trimmingCharacters(in: CharacterSet(charactersIn: "v"))
        if version.compare(installed, options: .numeric) == .orderedDescending { release = found }
    }
}
