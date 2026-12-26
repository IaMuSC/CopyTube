import SwiftUI
import UserNotifications

/// A free Apple ID signature lasts 7 days, then the app no longer opens. This warns a day ahead.
enum Signature {
    /// Nil where there is no signing file: the simulator, the Mac.
    static var expires: Date? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return nil }
        return expiry(in: data)
    }

    /// The file is a signed envelope with a property list readable inside.
    static func expiry(in data: Data) -> Date? {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let list = try? PropertyListSerialization.propertyList(
                from: data[start.lowerBound..<end.upperBound], format: nil) as? [String: Any]
        else { return nil }
        return list["ExpirationDate"] as? Date
    }

    static var soon: Bool { expires.map { $0.timeIntervalSinceNow < 86_400 } ?? false }

    /// A notification a day before the end, so it arrives even if the app is not opened again.
    /// Scheduled again on every launch, which moves it after a new signature.
    static func remind() async {
        guard let expires else { return }
        let wait = expires.timeIntervalSinceNow - 86_400
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["signature"])
        guard wait > 0, (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "CopyTube 簽章快到期")
        content.body = String(localized: "剩不到 1 天。讓手機和 Mac 連上同一個網路，才能繼續使用。")
        content.sound = .default
        try? await center.add(UNNotificationRequest(identifier: "signature", content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false)))
    }
}

struct SignatureWarning: ViewModifier {
    @State private var warning = false

    func body(content: Content) -> some View {
        content
            .task {
                warning = Signature.soon
                await Signature.remind()
            }
            .alert("CopyTube 簽章快到期", isPresented: $warning) {
                Button("完成", role: .cancel) {}
            } message: {
                Text("剩不到 1 天。讓手機和 Mac 連上同一個網路，才能繼續使用。")
            }
    }
}
