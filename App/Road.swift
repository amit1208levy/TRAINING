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

/// The runner on the road to the goal.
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
