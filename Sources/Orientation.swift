import UIKit

/// Turns the whole app to portrait or landscape and keeps it there.
@MainActor
enum Orientation {
    static var allowed: UIInterfaceOrientationMask = .portrait

    private static var scene: UIWindowScene? { UIApplication.shared.connectedScenes.first as? UIWindowScene }

    static var isLandscape: Bool { scene?.effectiveGeometry.interfaceOrientation.isLandscape == true }

    static func set(_ mask: UIInterfaceOrientationMask) {
        allowed = mask
        guard let scene else { return }
        var top = scene.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        top?.setNeedsUpdateOfSupportedInterfaceOrientations()
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask))
    }
}
