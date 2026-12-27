import SwiftUI
import TrainingCore
import UIKit

/// The colors of the design: black, gold for money and the main buttons, and
/// layers of dark glass over the pictures. The text was checked against what is
/// behind it: a contrast of 4.5:1 or more, and 3:1 for the large number.
enum Palette {
    // Surfaces, from the page up.
    static let page = Color(hex: 0x0B0A09)
    /// In place of the glass, when the iPhone is set to reduce transparency.
    static let solid = Color(hex: 0x1C1712)
    /// Darker than the glass, for fields and pickers.
    static let track = Color(hex: 0x0B0A09, opacity: 0.5)
    /// A light tint over the glass, for icons, buttons and empty days.
    static let raised = Color(hex: 0xFFF0D6, opacity: 0.08)
    /// Behind what is chosen.
    static let chosen = Color(hex: 0xE2BC78, opacity: 0.16)

    // Text and marks.
    static let ink = Color(hex: 0xF5EFE6)
    /// The large number of a screen.
    static let bright = Color(hex: 0xFFF9EF)
    static let muted = Color(hex: 0xF5EFE6, opacity: 0.7)
    static let gold = Color(hex: 0xE2BC78)
    /// The bright top of the gold, for amounts and for what is chosen.
    static let goldLight = Color(hex: 0xEDCB8A)
    /// Text on gold.
    static let goldInk = Color(hex: 0x1E1509)
    static let sage = Color(hex: 0xB7CBA3)
    /// The deeper sage of a goal that is done.
    static let sageDeep = Color(hex: 0x93AD7D)
    static let rose = Color(hex: 0xEBB2A2)
    static let error = Color(hex: 0xF0907A)
    /// The light of the road: the ring at the goal and the line to its sign.
    static let road = Color(hex: 0xFFF3D6)

    // Edges.
    static let line = Color(hex: 0xFFF0D6, opacity: 0.1)
    static let goldLine = Color(hex: 0xE2BC78, opacity: 0.55)
    /// The light that passes over the main button.
    static let sheen = Color(hex: 0xFFFAEE, opacity: 0.3)

    static let glass = LinearGradient(
        colors: [Color(hex: 0x2C241B, opacity: 0.5), Color(hex: 0x110D09, opacity: 0.64)],
        startPoint: .top, endPoint: .bottom
    )
    /// The thin light along the edge of the glass, brightest at the top.
    static let glassEdge = LinearGradient(
        stops: [
            .init(color: Color(hex: 0xFFF0D6, opacity: 0.5), location: 0),
            .init(color: Color(hex: 0xFFF0D6, opacity: 0.14), location: 0.28),
            .init(color: Color(hex: 0xFFF0D6, opacity: 0.06), location: 0.62),
            .init(color: Color(hex: 0xFFF0D6, opacity: 0.24), location: 1),
        ],
        startPoint: UnitPoint(x: 0.37, y: 0), endPoint: UnitPoint(x: 0.63, y: 1)
    )
    static let goldFill = LinearGradient(
        colors: [goldLight, Color(hex: 0xC29350)],
        startPoint: UnitPoint(x: 0.3, y: 0), endPoint: UnitPoint(x: 0.7, y: 1)
    )
    /// The bar of a day with payments.
    static let bar = LinearGradient(colors: [goldLight, Color(hex: 0xB08A4C)], startPoint: .top, endPoint: .bottom)
    /// From a day without workouts to the day that earned the most.
    static let heat = [raised, Color(hex: 0x4A3D2B), Color(hex: 0x7A6038), Color(hex: 0xB08A4C), Color(hex: 0xE2BC78)]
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

/// The design has four sizes of text: these two in Frank Ruhl Libre, and `callout`
/// (16) and `footnote` (13) in the system font. All of them grow with the text
/// size chosen in the iPhone's settings.
extension Font {
    /// The one large number of a screen.
    static let huge = Font.custom(Serif.name, size: 72, relativeTo: .largeTitle)
    /// Titles and smaller amounts.
    static let heading = Font.custom(Serif.name, size: 28, relativeTo: .title)
}

/// Frank Ruhl Libre comes with the app under the SIL Open Font License (Fonts/OFL.txt).
enum Serif {
    static let name = "FrankRuhlLibre-Medium"
}

enum Appearance {
    /// The titles of the screens that open from the settings, in the font of the other titles.
    @MainActor static func apply() {
        guard let font = UIFont(name: Serif.name, size: 16) else { return }
        UINavigationBar.appearance().titleTextAttributes = [
            .font: UIFontMetrics(forTextStyle: .callout).scaledFont(for: font), .foregroundColor: UIColor(Palette.ink),
        ]
    }
}
