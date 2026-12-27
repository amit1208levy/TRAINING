import SwiftUI
import TrainingCore

// MARK: - Surfaces

extension View {
    /// A card: a dark tone with a thin light edge.
    func card(_ fill: Color = Palette.card, edge: Color = Palette.line, radius: CGFloat = 22) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: .rect(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(edge, lineWidth: 1) }
    }

    /// The card that holds the main amount of a screen, with a gold edge and a
    /// light that passes over it now and then.
    func hero(radius: CGFloat = 24) -> some View {
        background(Palette.hero, in: .rect(cornerRadius: radius))
            .overlay { Sheen().clipShape(.rect(cornerRadius: radius)) }
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(Palette.goldLine, lineWidth: 1) }
    }

    /// Leaves room for the bar at the bottom, so it never hides the end of a screen.
    func bottomBarInset() -> some View {
        safeAreaInset(edge: .bottom) {
            Color.clear.frame(height: BottomBar.height + BottomBar.margin)
        }
    }

    /// Puts the main button of a screen at its bottom, over a fade of the page.
    func bottomButton<Button: View>(@ViewBuilder _ button: () -> Button) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            button()
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 12)
                .background {
                    BottomFade()
                        .padding(.top, -40)
                        .ignoresSafeArea(edges: .bottom)
                }
        }
    }
}

/// The page fading in under the bar and the buttons at the bottom of a screen.
struct BottomFade: View {
    var body: some View {
        LinearGradient(
            stops: [.init(color: Palette.page.opacity(0), location: 0), .init(color: Palette.page.opacity(0.96), location: 0.6)],
            startPoint: .top, endPoint: .bottom
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A thin line between the rows of a card.
struct RowDivider: View {
    var inset: CGFloat = 0

    var body: some View {
        Rectangle()
            .fill(Palette.ink.opacity(0.06))
            .frame(height: 1)
            .padding(.leading, inset)
            .accessibilityHidden(true)
    }
}

/// A wide card with a narrow one beside it. At the largest text sizes the
/// narrow one goes below, so nothing is cut off.
struct WithTile<Main: View, Tile: View>: View {
    private let main: Main
    private let tile: Tile

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var tileWidth = 112.0

    init(@ViewBuilder main: () -> Main, @ViewBuilder tile: () -> Tile) {
        self.main = main()
        self.tile = tile()
    }

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: 10) {
                main
                tile
            }
        } else {
            HStack(spacing: 10) {
                main
                tile.frame(width: tileWidth)
            }
            // Both are as tall as the taller one.
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Centers its content, and scrolls when the content is taller than the screen.
struct CenteredScroll<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        GeometryReader { area in
            ScrollView {
                content.frame(maxWidth: .infinity, minHeight: area.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

// MARK: - Text

/// The small gold title above a group of cards.
struct SectionLabel: View {
    private let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .tracking(1)
            .foregroundStyle(Palette.label)
            .padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A title with its cards below it.
struct TitledSection<Content: View>: View {
    private let title: LocalizedStringKey
    private let content: Content

    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title)
            content
        }
    }
}

/// A short explanation under a card.
struct Note: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Palette.muted)
            .padding(.horizontal, 4)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A large amount in the serif font, with a small gold ₪ beside it. It counts
/// up to its value when it appears, and rolls to the new value when it changes.
struct BigAmount: View {
    let amount: Agorot
    var from: Agorot = 0
    var size: CGFloat = 46
    var color = Palette.ink
    /// Shows "+" before the amount, for money that is about to be added.
    var plus = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            RollingNumber(amount, from: from, plus: plus)
                .font(.serif(size, relativeTo: .largeTitle))
                .monospacedDigit()
                .foregroundStyle(color)
            Text(verbatim: "₪")
                .font(.serif(size * 0.52, relativeTo: .title2, .regular))
                .foregroundStyle(Palette.gold)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(plus ? plusShekels(amount) : shekels(amount))
    }
}

/// A number of shekels, without the ₪, that rolls from one value to another.
struct RollingNumber: View {
    let amount: Agorot
    let plus: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Double

    init(_ amount: Agorot, from start: Agorot = 0, plus: Bool = false) {
        self.amount = amount
        self.plus = plus
        _shown = State(initialValue: Double(start))
    }

    var body: some View {
        Rolling(value: shown, fraction: amount % 100 == 0 ? 0 : 2, plus: plus)
            .onAppear {
                guard !reduceMotion else { shown = Double(amount); return }
                withAnimation(.easeOut(duration: 1.2).delay(0.25)) { shown = Double(amount) }
            }
            .onChange(of: amount) {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.8)) { shown = Double(amount) }
            }
    }
}

/// Shows every value on the way while an amount rolls.
private struct Rolling: View, Animatable {
    var value: Double
    let fraction: Int
    let plus: Bool

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(verbatim: amountNumber(Agorot(value.rounded()), fraction: fraction, plus: plus))
    }
}

// MARK: - Controls

/// Shrinks a little under the finger.
struct Pressable: ButtonStyle {
    var scale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.easeOut(duration: 0.18), value: configuration.isPressed)
    }
}

/// The main button of a screen: gold, with a light passing over it now and then.
/// A quiet one is dark, for going back.
struct MainButton: View {
    private let title: LocalizedStringKey
    private let icon: String?
    private let isQuiet: Bool
    private let action: () -> Void

    init(_ title: LocalizedStringKey, icon: String? = nil, quiet: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.isQuiet = quiet
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title)
                if let icon {
                    Image(systemName: icon)
                        .accessibilityHidden(true)
                }
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(isQuiet ? Palette.ink : Palette.goldInk)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background { surface }
            .contentShape(.capsule)
        }
        .buttonStyle(Pressable())
    }

    @ViewBuilder private var surface: some View {
        if isQuiet {
            Capsule()
                .fill(Palette.bar)
                .overlay { Capsule().strokeBorder(Palette.ink.opacity(0.12), lineWidth: 1) }
        } else {
            Capsule()
                .fill(Palette.goldFill)
                .overlay { Sheen(color: .white.opacity(0.3)).clipShape(.capsule) }
                .shadow(color: Palette.gold.opacity(0.28), radius: 16, y: 10)
        }
    }
}

/// A value with − and + beside it, as one row of a card.
struct StepperRow: View {
    struct Step {
        let label: String
        let isPossible: Bool
        let action: () -> Void
    }

    let title: String
    let value: String
    var kind: WorkoutKind?
    /// Money is in gold; counts are quieter.
    var isMoney = false
    var fill = Palette.raised
    let less: Step
    let more: Step

    var body: some View {
        Stepping(title: title, value: value, fill: fill, less: less, more: more) {
            if let kind { KindIcon(kind: kind) }
            Text(title)
                .font(.callout.weight(.medium))
                .foregroundStyle(Palette.ink)
            Spacer(minLength: 4)
            Text(value)
                .font(isMoney ? .subheadline.weight(.semibold) : .subheadline)
                .monospacedDigit()
                .foregroundStyle(isMoney ? Palette.gold : Palette.muted)
                .contentTransition(.numericText())
                .animation(.snappy, value: value)
        }
    }
}

/// − and + beside whatever shows the value. VoiceOver reads the value and
/// changes it with a swipe up or down, like a system stepper.
struct Stepping<Content: View>: View {
    let title: String
    let value: String
    var fill = Palette.raised
    let less: StepperRow.Step
    let more: StepperRow.Step
    @ViewBuilder let content: Content

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        layout {
            HStack(spacing: 10) { content }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
                .accessibilityValue(value)
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: if more.isPossible { more.action() }
                    case .decrement: if less.isPossible { less.action() }
                    @unknown default: break
                    }
                }
            buttons
        }
        .padding(.vertical, 6)
        .frame(minHeight: 56)
        .sensoryFeedback(.selection, trigger: value)
    }

    private var buttons: some View {
        HStack(spacing: 0) {
            button("minus", less)
            Rectangle()
                .fill(Palette.ink.opacity(0.12))
                .frame(width: 1, height: 20)
                .accessibilityHidden(true)
            button("plus", more)
        }
        .background(fill, in: .capsule)
        .overlay { Capsule().strokeBorder(Palette.line, lineWidth: 1) }
        // Holding a button keeps going.
        .buttonRepeatBehavior(.enabled)
    }

    private func button(_ icon: String, _ step: StepperRow.Step) -> some View {
        Button(action: step.action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(.capsule)
        }
        .buttonStyle(Pressable(scale: 0.88))
        .foregroundStyle(step.isPossible ? Palette.ink : Palette.muted.opacity(0.45))
        .disabled(!step.isPossible)
        .accessibilityLabel(step.label)
    }
}

/// A few options side by side, with a gold pill that slides to the one chosen.
struct PillPicker<Value: Hashable>: View {
    let label: LocalizedStringKey
    @Binding var selection: Value
    let options: [(title: LocalizedStringKey, value: Value)]

    @Namespace private var pill

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { option(options[$0].title, options[$0].value) }
        }
        .padding(3)
        .background(Palette.track, in: .capsule)
        .overlay { Capsule().strokeBorder(Palette.ink.opacity(0.06), lineWidth: 1) }
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func option(_ title: LocalizedStringKey, _ value: Value) -> some View {
        let isOn = selection == value
        return Button {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) { selection = value }
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isOn ? Palette.goldInk : Palette.muted)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background {
                    if isOn {
                        Capsule()
                            .fill(Palette.goldFill)
                            .shadow(color: Palette.gold.opacity(0.35), radius: 8, y: 4)
                            .matchedGeometryEffect(id: "pill", in: pill)
                    }
                }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// One of the options in a card, with a gold check mark on the one chosen.
struct ChoiceRow<Details: View>: View {
    let title: String
    let isOn: Bool
    /// Off when the row is the top of a larger part that is tinted as one.
    var hasTint = true
    let choose: () -> Void
    @ViewBuilder let details: Details

    var body: some View {
        Button {
            withAnimation(.snappy) { choose() }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                        .font(.callout.weight(isOn ? .semibold : .regular))
                        .foregroundStyle(Palette.ink)
                    details
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ZStack {
                    if isOn {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .heavy))
                            .foregroundStyle(Palette.goldInk)
                            .frame(width: 26, height: 26)
                            .background(Palette.goldFill, in: .circle)
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        Circle()
                            .strokeBorder(Palette.ink.opacity(0.24), lineWidth: 1.5)
                            .frame(width: 26, height: 26)
                    }
                }
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 54)
            .background(isOn && hasTint ? Palette.chosen : Color.clear)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isOn) { _, isOn in isOn }
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

extension ChoiceRow where Details == EmptyView {
    init(title: String, isOn: Bool, hasTint: Bool = true, choose: @escaping () -> Void) {
        self.init(title: title, isOn: isOn, hasTint: hasTint, choose: choose) { EmptyView() }
    }
}

// MARK: - Marks

/// The icon of a kind of workout, on a tint of its color.
struct KindIcon: View {
    let kind: WorkoutKind
    var size: CGFloat = 30
    /// A circle unless set.
    var corner: CGFloat?

    var body: some View {
        Image(systemName: kind.icon)
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(kind.tone)
            .frame(width: size, height: size)
            .background(kind.tone.opacity(0.15), in: .rect(cornerRadius: corner ?? size / 2))
            .accessibilityHidden(true)
    }
}

/// How much of a goal is done, as a ring that fills up.
struct GoalRing: View {
    let done: Int
    let goal: Int
    let color: Color
    let track: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isFilled = false

    private var part: Double { goal > 0 ? min(1, Double(done) / Double(goal)) : 0 }

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: 4)
            Circle()
                .trim(from: 0, to: isFilled || reduceMotion ? part : 0)
                .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if goal > 0, done >= goal {
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(color)
            }
        }
        .frame(width: 36, height: 36)
        .padding(4)
        .animation(.snappy, value: part)
        .onAppear {
            withAnimation(.spring(response: 1.2, dampingFraction: 0.9).delay(0.45)) { isFilled = true }
        }
        .accessibilityHidden(true)
    }
}

/// A small dot that glows on and off, for something that is connected.
struct PulseDot: View {
    var color = Palette.sageRing

    @State private var isDim = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .opacity(isDim ? 0.35 : 1)
            .animateForever(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { isDim = true }
            .accessibilityHidden(true)
    }
}

// MARK: - Motion

extension View {
    /// Comes up into place when the screen appears.
    func rise(_ delay: Double = 0) -> some View {
        modifier(Rise(delay: delay))
    }

    /// Grows into place with a little bounce when it appears.
    func pop(_ delay: Double = 0) -> some View {
        modifier(Pop(delay: delay))
    }

    /// Starts an endless animation when the view appears. Nothing moves when
    /// the iPhone is set to reduce motion.
    func animateForever(_ animation: Animation, _ start: @escaping () -> Void) -> some View {
        modifier(Forever(animation: animation, start: start))
    }
}

private struct Rise: ViewModifier {
    let delay: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isUp = false

    func body(content: Content) -> some View {
        let isShown = isUp || reduceMotion
        content
            .opacity(isShown ? 1 : 0)
            .offset(y: isShown ? 0 : 18)
            .onAppear {
                withAnimation(.spring(response: 0.7, dampingFraction: 0.85).delay(delay)) { isUp = true }
            }
    }
}

private struct Pop: ViewModifier {
    let delay: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isIn = false

    func body(content: Content) -> some View {
        let isShown = isIn || reduceMotion
        content
            .scaleEffect(isShown ? 1 : 0.3)
            .opacity(isShown ? 1 : 0)
            .onAppear {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.6).delay(delay)) { isIn = true }
            }
    }
}

private struct Forever: ViewModifier {
    let animation: Animation
    let start: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.onAppear {
            guard !reduceMotion else { return }
            withAnimation(animation, start)
        }
    }
}

/// A soft light that passes over a surface now and then.
struct Sheen: View {
    var color = Palette.sheen

    @State private var isAcross = false

    var body: some View {
        GeometryReader { area in
            let band = max(40, area.size.width * 0.28)
            LinearGradient(colors: [color.opacity(0), color, color.opacity(0)], startPoint: .leading, endPoint: .trailing)
                .frame(width: band, height: area.size.height * 2)
                .rotationEffect(.degrees(18))
                .position(x: isAcross ? area.size.width + band : -band, y: area.size.height / 2)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .animateForever(.easeInOut(duration: 2.2).delay(2.8).repeatForever(autoreverses: false)) { isAcross = true }
    }
}
