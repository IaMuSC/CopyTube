import SwiftUI

/// Asks GitHub whether a newer version has been released: once a day by itself, or when asked.
@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()

    struct Release: Decodable {
        let tagName: String
        let htmlUrl: URL
    }

    @Published var found: Release?
    @Published var note: LocalizedStringKey?   // the answer to asking by hand
    private static let latest = URL(string: "https://api.github.com/repos/IaMuSC/CopyTube/releases/latest")!

    var installed: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

    func check(byHand: Bool) async {
        let store = UserDefaults.standard
        let now = Date().timeIntervalSince1970
        if !byHand {
            guard store.object(forKey: "autoUpdate") as? Bool ?? true,
                  now - store.double(forKey: "updateChecked") > 86_400 else { return }
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let data = try? await URLSession.shared.data(from: Self.latest).0,
              let release = try? decoder.decode(Release.self, from: data) else {
            if byHand { note = "無法檢查更新，請確認網路" }
            return
        }
        store.set(now, forKey: "updateChecked")
        let version = release.tagName.trimmingCharacters(in: CharacterSet(charactersIn: "v"))
        if version.compare(installed, options: .numeric) == .orderedDescending { found = release }
        else if byHand { note = "已是最新版本" }
    }
}

struct UpdateCheck: ViewModifier {
    @ObservedObject private var updater = Updater.shared
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .task { await updater.check(byHand: false) }
            .alert("有新版本", isPresented: Binding(get: { updater.found != nil }, set: { if !$0 { updater.found = nil } }),
                   presenting: updater.found) { release in
                Button("查看") { openURL(release.htmlUrl) }
                Button("稍後", role: .cancel) {}
            } message: { release in
                Text(verbatim: release.tagName)
            }
            .alert(updater.note ?? "", isPresented: Binding(get: { updater.note != nil }, set: { if !$0 { updater.note = nil } })) {
                Button("完成", role: .cancel) {}
            }
    }
}
