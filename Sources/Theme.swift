import SwiftUI

/// Colours taken from the capybara icon: orange fruit, warm brown, cream.
enum Theme {
    static let orange = Color(red: 0.91, green: 0.47, blue: 0.09)
    static let background = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark ? UIColor(red: 0.09, green: 0.07, blue: 0.05, alpha: 1)
                                          : UIColor(red: 1.0, green: 0.97, blue: 0.93, alpha: 1)
    })
    static let card = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark ? UIColor(red: 0.17, green: 0.13, blue: 0.10, alpha: 1) : .white
    })
}

/// The picture on a home tile: an SF Symbol, or one character of the language being learnt.
struct TileIcon {
    var symbol: String?
    var letter: String?
    let color: Color
}

struct Tile: View {
    let title: Text
    let icon: TileIcon

    var body: some View {
        VStack(spacing: 8) {
            Group {
                if let letter = icon.letter {
                    Text(verbatim: letter).font(.system(size: 26, weight: .bold, design: .rounded))
                } else {
                    Image(systemName: icon.symbol ?? "star.fill").font(.system(size: 24, weight: .semibold))
                }
            }
            .foregroundStyle(icon.color)
            .frame(width: 52, height: 52)
            .background(icon.color.opacity(0.16), in: Circle())
            title.font(.footnote.weight(.medium)).foregroundStyle(.primary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.07), radius: 6, y: 3)
    }
}

/// A small press-down, so a tap is felt.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
