import SwiftUI
import TrainingCore

/// The name of the space that a screen's scrolling is measured in.
private let screenSpace = "screen"

/// A screen that scrolls over a picture. Its content fades out before it gets
/// to the clock, and ends above the bar at the bottom.
struct Page<Content: View>: View {
    enum Picture {
        /// The runner on the road to the goal, with what the sign at its end says, if anything.
        case road(sign: String?)
        /// Only the light of the hour, soft and still.
        case light
    }

    let picture: Picture
    /// Left empty after the content, for what covers the bottom of the screen.
    var bottomSpace = BottomBar.space
    @ViewBuilder let content: (GeometryProxy) -> Content

    /// How tall the text on the sky is.
    @State private var skyTextHeight: CGFloat = 0

    private var isOverRoad: Bool {
        if case .road = picture { true } else { false }
    }

    var body: some View {
        GeometryReader { area in
            ScrollView {
                VStack(alignment: .leading, spacing: 32) { content(area) }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Metrics.margin)
                    .padding(.top, 8)
                    .padding(.bottom, bottomSpace)
                    .background(alignment: .top) {
                        if case .road(let sign) = picture {
                            MovingRoad(
                                sign: sign, width: area.size.width,
                                topInset: area.safeAreaInsets.top, textBottom: area.safeAreaInsets.top + 8 + skyTextHeight
                            )
                        }
                    }
                    .overlay(alignment: .top) { ClockFade(topInset: area.safeAreaInsets.top) }
                    .environment(\.isOverRoad, isOverRoad)
            }
            .scrollIndicators(.hidden)
            .onPreferenceChange(SkyTextHeight.self) { [$skyTextHeight] in $skyTextHeight.wrappedValue = $0 }
        }
        .coordinateSpace(.named(screenSpace))
        .background {
            if isOverRoad { Palette.page.ignoresSafeArea() } else { SoftLight() }
        }
    }
}

private struct SkyTextHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

extension View {
    /// Marks the text at the top of a screen. When it is tall, for example in
    /// large text, the picture moves down, so the sun and the road stay below it.
    func onSky() -> some View {
        background {
            GeometryReader { text in
                Color.clear.preference(key: SkyTextHeight.self, value: text.size.height)
            }
        }
    }
}

/// The page fading in behind the clock as the content scrolls up to it.
private struct ClockFade: View {
    let topInset: CGFloat

    var body: some View {
        LinearGradient(
            stops: [.init(color: Palette.page.opacity(0.97), location: 0.5), .init(color: Palette.page.opacity(0), location: 1)],
            startPoint: .top, endPoint: .bottom
        )
        .frame(height: topInset + 24)
        .visualEffect { fade, view in
            // Stays at the top of the screen while the content moves under it.
            let scrolled = max(0, -topInset - view.frame(in: .named(screenSpace)).minY)
            return fade.offset(y: scrolled).opacity(min(1, scrolled / 24))
        }
        .padding(.top, -topInset)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - The pictures

/// The pictures were made for the app on a computer, one for every part of the
/// day. The runner is not a real person.
extension DayPart {
    fileprivate var road: Image { Image(rawValue) }
    /// The same light without the details.
    fileprivate var softRoad: Image { Image("\(rawValue)-soft") }
}

/// Where the picture is placed, for a screen of any width.
private enum RoadLayout {
    /// The size that the places in the picture were measured on.
    static let size = CGSize(width: 402, height: 748)
    /// How much of the top of the picture is above the screen.
    static let hidden: CGFloat = 40
    /// The top of the sun in the picture. The text on the sky ends above it.
    static let sun: CGFloat = 269

    static func scale(for width: CGFloat) -> CGFloat { width / size.width }
}

/// The light of the hour behind the screens that don't show the road itself.
struct SoftLight: View {
    @Environment(Store.self) private var store

    var body: some View {
        GeometryReader { area in
            let scale = RoadLayout.scale(for: area.size.width)
            store.light.softRoad
                .resizable()
                .interpolation(.high)
                .frame(width: area.size.width, height: RoadLayout.size.height * scale)
                .overlay { RoadEdges() }
                .overlay { Palette.page.opacity(0.45) }
                .offset(y: -RoadLayout.hidden * scale)
        }
        .background(Palette.page)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The top and the bottom of a picture, fading into the page.
private struct RoadEdges: View {
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: Palette.page, location: 0),
                .init(color: Palette.page.opacity(0), location: RoadLayout.hidden / RoadLayout.size.height),
                .init(color: Palette.page.opacity(0), location: 0.7),
                .init(color: Palette.page.opacity(0.5), location: 0.82),
                .init(color: Palette.page, location: 0.976),
            ],
            startPoint: .top, endPoint: .bottom
        )
    }
}

/// The road at the top of a screen. It moves slower than the content and gets
/// darker as the content covers it.
private struct MovingRoad: View {
    let sign: String?
    let width: CGFloat
    let topInset: CGFloat
    /// Where the text on the sky ends on the screen.
    let textBottom: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let scale = RoadLayout.scale(for: width)
        let height = RoadLayout.size.height * scale
        // The last line of the text has some room below it.
        let lowered = max(0, textBottom - 8 - (RoadLayout.sun - RoadLayout.hidden) * scale)
        let top = topInset + RoadLayout.hidden * scale - lowered
        let slowness = reduceMotion ? 0 : 0.65
        ZStack(alignment: .top) {
            RoadPicture(sign: sign, width: width)
                .visualEffect { road, view in
                    // Pulling the content down stretches the picture, so no gap opens above it.
                    let moved = top + view.frame(in: .named(screenSpace)).minY
                    return road
                        .scaleEffect(1 + max(0, moved) / height, anchor: .bottom)
                        .offset(y: max(0, -moved) * slowness)
                }
            Palette.page
                .frame(width: width, height: height)
                .visualEffect { shade, view in
                    let scrolled = max(0, -top - view.frame(in: .named(screenSpace)).minY)
                    return shade.opacity(min(1, scrolled / 560)).offset(y: scrolled * slowness)
                }
        }
        .padding(.top, -top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The runner on the road, with a light that runs along its dashes to the goal.
private struct RoadPicture: View {
    /// The end of the road in the picture.
    private static let goal = CGPoint(x: 110, y: 320)

    let sign: String?
    let width: CGFloat

    @Environment(Store.self) private var store

    var body: some View {
        let scale = RoadLayout.scale(for: width)
        let height = RoadLayout.size.height * scale
        ZStack(alignment: .topLeading) {
            store.light.road.resizable()
            RoadLight()
            Halo()
                .frame(width: 14, height: 14)
                .position(x: Self.goal.x * scale, y: Self.goal.y * scale)
            if let sign {
                Path { line in
                    line.move(to: CGPoint(x: 126 * scale, y: 306 * scale))
                    line.addLine(to: CGPoint(x: 114 * scale, y: 317 * scale))
                }
                .stroke(Palette.road.opacity(0.6), lineWidth: 1)
                Text(sign)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 2)
                    .frame(minHeight: 24)
                    .glass(in: .capsule)
                    .rise(0.4)
                    // Sits just above the end of the road.
                    .padding(.leading, 100 * scale)
                    .frame(width: width, height: 314 * scale, alignment: .bottomLeading)
            }
        }
        .frame(width: width, height: height)
        .overlay { RoadEdges() }
        // The places are the picture's own, and it looks the same in every language.
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// Brightens the dashes of the road one after another, from the runner to the goal.
private struct RoadLight: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBright = false

    var body: some View {
        ZStack {
            ForEach(Dashes.all.indices, id: \.self) { index in
                Dashes(dashes: Dashes.all[index])
                    .fill(Palette.road)
                    .opacity(isBright ? 1 : 0)
                    .animation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true).delay(Double(index) * 0.16), value: isBright)
            }
        }
        .onAppear { if !reduceMotion { isBright = true } }
    }
}

/// Some of the dashes along the middle of the road.
private struct Dashes: Shape {
    /// The start, middle and end of a dash and its width, which gets smaller with the distance.
    struct Dash {
        let points: [CGPoint]
        let width: CGFloat

        init(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ width: CGFloat) {
            points = [CGPoint(x: x0, y: y0), CGPoint(x: x1, y: y1), CGPoint(x: x2, y: y2)]
            self.width = width
        }
    }

    let dashes: [Dash]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for dash in dashes {
            var line = Path()
            line.addLines(dash.points)
            path.addPath(line.strokedPath(StrokeStyle(lineWidth: dash.width, lineJoin: .round)))
        }
        let scale = RoadLayout.scale(for: rect.width)
        return path.applying(CGAffineTransform(scaleX: scale, y: scale))
    }

    /// Measured on the pictures, from the runner to the goal.
    static let all: [[Dash]] = [
        [Dash(171.2, 446.3, 167.8, 438.8, 164.4, 431.1, 6.1), Dash(160.1, 420.8, 157.6, 413.9, 155.4, 407, 5.4)],
        [Dash(153.2, 397.2, 152.8, 390.9, 153.6, 384.6, 4.7), Dash(157.2, 376.6, 160.4, 372.4, 164.2, 368.4, 4.1)],
        [Dash(169.3, 362.6, 167.2, 359, 162.6, 357.6, 3.7), Dash(155.8, 356.4, 151.3, 355.8, 146.8, 355.2, 3.5)],
        [Dash(140.3, 354.5, 135.8, 354.1, 131.4, 353.6, 3.4), Dash(125.1, 353, 120.7, 352.6, 116.3, 352.3, 3.3)],
        [Dash(109.9, 351.7, 105.7, 351.4, 101.4, 351, 3.3), Dash(95.2, 350.4, 91, 350, 86.7, 349.5, 3.3)],
        [Dash(80.6, 348.8, 76.5, 348.2, 72.3, 347.5, 3.2), Dash(67.9, 345, 71.6, 343.6, 75.4, 342.9, 3.1)],
        [Dash(81.2, 341.9, 85, 341.4, 88.8, 341, 3), Dash(94.5, 340.3, 98.2, 339.9, 101.8, 339.5, 3)],
        [Dash(107.4, 338.9, 111.1, 338.4, 114.8, 338.1, 2.9), Dash(120.2, 337.4, 123.8, 337.1, 127.3, 336.6, 2.9)],
        [Dash(132.7, 335.9, 136.1, 335.4, 139.6, 334.8, 2.8), Dash(144.4, 333.1, 142.1, 331.1, 139, 330, 2.7)],
        [Dash(134.1, 328.6, 131.1, 327.7, 128.1, 326.8, 2.6)],
        [Dash(123.6, 325.4, 120.8, 324.4, 118, 323.5, 2.5)],
        [Dash(113.8, 321.8, 111.3, 320.6, 109.1, 319.2, 2.3)],
    ]
}

/// A ring that keeps growing out of the goal.
private struct Halo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOut = false

    var body: some View {
        Circle()
            .stroke(Palette.road, lineWidth: 1.5)
            .scaleEffect(isOut ? 2.6 : 0.5)
            .opacity(reduceMotion || isOut ? 0 : 0.9)
            .animateForever(.easeOut(duration: 2.6).repeatForever(autoreverses: false)) { isOut = true }
    }
}
