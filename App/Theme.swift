import SwiftUI
import TrainingCore
import UIKit

/// The colors of the design: black, gold for money and the main buttons, and
/// dark tones for cards that stand out. Each text color here was checked
/// against the backgrounds it sits on, at a contrast of 4.5:1 or more.
enum Palette {
    // Surfaces, from the page up.
    static let page = Color(hex: 0x0B0A09)
    static let sheet = Color(hex: 0x131210)
    static let card = Color(hex: 0x161412)
    static let hero = Color(hex: 0x1A1714)
    static let bar = Color(hex: 0x1A1816)
    static let smoke = Color(hex: 0x1F1D1B)
    static let raised = Color(hex: 0x24211E)
    static let track = Color(hex: 0x0E0D0C)
    static let tabOn = Color(hex: 0x2C261D)

    // Tones.
    static let olive = Color(hex: 0x1B211A)
    static let wine = Color(hex: 0x2A1C1B)
    static let bronze = Color(hex: 0x261F17)
    static let payCard = Color(hex: 0x1E1A15)
    static let payRaised = Color(hex: 0x2B2620)
    /// Over the card, behind the option that is chosen.
    static let chosen = Color(hex: 0xE2BC78, opacity: 0.1)

    // Text and marks.
    static let ink = Color(hex: 0xF5EFE6)
    static let muted = Color(hex: 0xA99F92)
    static let label = Color(hex: 0xBFA27A)
    static let gold = Color(hex: 0xE2BC78)
    /// The bright top of the gold, for small sparks.
    static let goldLight = Color(hex: 0xEDCB8A)
    /// Text on gold.
    static let goldInk = Color(hex: 0x1E1509)
    static let sage = Color(hex: 0xB7CBA3)
    static let sageRing = Color(hex: 0x93AD7D)
    static let rose = Color(hex: 0xEBB2A2)
    static let error = Color(hex: 0xF0907A)
    /// Bars of days that already had payments.
    static let spent = Color(hex: 0x8C7350)
    static let future = Color(hex: 0x1E1C1A)

    // Edges.
    static let line = Color(hex: 0xFFECD2, opacity: 0.07)
    static let goldLine = Color(hex: 0xE2BC78, opacity: 0.22)
    /// The light that passes over the hero cards.
    static let sheen = Color(hex: 0xFFECC8, opacity: 0.09)

    static let goldFill = LinearGradient(
        colors: [goldLight, Color(hex: 0xC29350)],
        startPoint: UnitPoint(x: 0.3, y: 0), endPoint: UnitPoint(x: 0.7, y: 1)
    )
    static let coin = LinearGradient(
        stops: [
            .init(color: Color(hex: 0xF2D69C), location: 0),
            .init(color: Color(hex: 0xD4A85F), location: 0.55),
            .init(color: Color(hex: 0xA97A3B), location: 1),
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
    /// From a day without workouts to the day that earned the most.
    static let heat = [Color(hex: 0x2A2622), Color(hex: 0x4A3D2B), Color(hex: 0x7A6038), Color(hex: 0xB08A4C), Color(hex: 0xE2BC78)]
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

extension WorkoutKind {
    /// Gold for running, sage for strength.
    var tone: Color { self == .run ? Palette.gold : Palette.sage }
}

/// Frank Ruhl Libre, the font of the titles and the large amounts. It comes with
/// the app under the SIL Open Font License (Fonts/OFL.txt).
enum Serif {
    case regular, medium

    var name: String { self == .regular ? "FrankRuhlLibre-Regular" : "FrankRuhlLibre-Medium" }
}

extension Font {
    /// Grows with the text size chosen in the iPhone's settings, like the system fonts.
    static func serif(_ size: CGFloat, relativeTo style: Font.TextStyle = .body, _ weight: Serif = .medium) -> Font {
        .custom(weight.name, size: size, relativeTo: style)
    }
}

enum Appearance {
    /// The titles of the navigation bars, in the same font as the other titles.
    @MainActor static func apply() {
        let bar = UINavigationBar.appearance()
        let ink = UIColor(Palette.ink)
        if let font = UIFont(name: Serif.medium.name, size: 34) {
            bar.largeTitleTextAttributes = [.font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: font), .foregroundColor: ink]
        }
        if let font = UIFont(name: Serif.medium.name, size: 18) {
            bar.titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: font), .foregroundColor: ink]
        }
    }
}
