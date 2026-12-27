import SwiftUI
import TrainingCore

/// The spaces of the design: this one at the sides of every screen, and between
/// things 8 or a multiple of it.
enum Metrics {
    static let margin: CGFloat = 24
}

// MARK: - Glass

extension EnvironmentValues {
    /// Set over the sharp picture of the road, where glass has to blur what is
    /// behind it. The picture behind the other screens is soft already.
    var isOverRoad: Bool {
        get { self[IsOverRoad.self] }
        set { self[IsOverRoad.self] = newValue }
    }
}

private struct IsOverRoad: EnvironmentKey {
    static let defaultValue = false
}

/// The small round button at the top corner of a main screen: ⋯ for the
/// settings, or × to close them.
struct CornerButton {
    let icon: String
    let label: String
    let action: () -> Void
}

extension EnvironmentValues {
    /// Set by whoever shows the screen, so the screens themselves don't need to know.
    var cornerButton: CornerButton? {
        get { self[CornerButtonKey.self] }
        set { self[CornerButtonKey.self] = newValue }
    }
}

private struct CornerButtonKey: EnvironmentKey {
    static let defaultValue: CornerButton? = nil
}

extension View {
    /// A layer of dark glass with a thin light along its edge.
    func glass<Outline: InsettableShape>(in outline: Outline) -> some View {
        modifier(Glazed(outline: outline))
    }

    /// A card of glass, as wide as it can be.
    func card() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .glass(in: .rect(cornerRadius: 24))
    }
}

private struct Glazed<Outline: InsettableShape>: ViewModifier {
    let outline: Outline

    @Environment(\.isOverRoad) private var isOverRoad
    @Environment(\.accessibilityReduceTransparency) private var isSolid

    func body(content: Content) -> some View {
        content
            .background {
                if isSolid {
                    outline.fill(Palette.solid)
                } else {
                    ZStack {
                        if isOverRoad { outline.fill(.ultraThinMaterial) }
                        outline.fill(Palette.glass)
                    }
                }
            }
            .overlay {
                outline
                    .strokeBorder(Palette.glassEdge, lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}

/// A thin line between the rows of a card.
struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Palette.line)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

// MARK: - The bottom of a screen

extension View {
    /// Puts the main button of a screen at its bottom, over a fade of the page.
    func bottomButton<Button: View>(@ViewBuilder _ button: () -> Button) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            button()
                .padding(.horizontal, Metrics.margin)
                .padding(.vertical, 8)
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
            stops: [
                .init(color: Palette.page.opacity(0), location: 0),
                .init(color: Palette.page.opacity(0.96), location: 0.34),
                .init(color: Palette.page, location: 0.6),
            ],
            startPoint: .top, endPoint: .bottom
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Text

/// The top of a main screen: its state with a small text beside it, and below
/// them the one large number, with a smaller line under it.
struct ScreenHeader: View {
    let state: StatePill
    /// The dates of the week, or the version of the app.
    let side: String
    let title: String
    let amount: Agorot
    var color = Palette.bright
    /// A smaller line under the large number, such as what was spent of it.
    var detail: String?

    @Environment(\.cornerButton) private var cornerButton

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    state.fixedSize()
                    Spacer(minLength: 0)
                    sideText.fixedSize()
                    corner
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 16) {
                        state
                        Spacer(minLength: 0)
                        corner
                    }
                    sideText
                }
            }
            .rise()
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Palette.ink)
                    .rise(0.08)
                BigAmount(amount: amount, color: color)
                    .rise(0.14)
                if let detail {
                    Text(detail)
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(Palette.muted)
                        .padding(.top, 8)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: detail)
                        .rise(0.18)
                }
            }
            .padding(.top, 16)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onSky()
    }

    private var sideText: some View {
        Text(side)
            .font(.footnote)
            .monospacedDigit()
            .foregroundStyle(Palette.muted)
            .lineLimit(1)
    }

    @ViewBuilder private var corner: some View {
        if let cornerButton {
            Button(action: cornerButton.action) {
                Image(systemName: cornerButton.icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 40, height: 40)
                    .glass(in: .circle)
                    .contentShape(.circle)
            }
            .buttonStyle(Pressable(scale: 0.9))
            .accessibilityLabel(cornerButton.label)
        }
    }
}

/// A short state in a capsule of glass, with a dot in its color.
struct StatePill: View {
    let text: String
    let tone: Color

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(tone)
                .frame(width: 8, height: 8)
                .shadow(color: tone, radius: 6)
            Text(text)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.ink)
                .contentTransition(.opacity)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .frame(minHeight: 32)
        .glass(in: .capsule)
        .animation(.easeInOut(duration: 0.6), value: text)
        .accessibilityElement(children: .combine)
    }
}

extension StatePill {
    /// Whether payments arrive from Apple Pay.
    init(isApplePayConnected: Bool) {
        self.init(
            text: isApplePayConnected ? "מחובר ל-Apple Pay" : "לא מחובר ל-Apple Pay",
            tone: isApplePayConnected ? Palette.sageDeep : Palette.muted
        )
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
            Text(title)
                .font(.callout.weight(.semibold))
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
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
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A few small facts side by side, or as rows when they don't fit.
struct Facts: View {
    struct Fact {
        let title: String
        let value: String
    }

    let facts: [Fact]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 16) {
                ForEach(facts.indices, id: \.self) { index in
                    if index > 0 { Spacer(minLength: 0) }
                    VStack(alignment: .leading, spacing: 2) {
                        title(facts[index])
                        value(facts[index])
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            VStack(spacing: 8) {
                ForEach(facts.indices, id: \.self) { index in
                    HStack(spacing: 16) {
                        title(facts[index])
                            .frame(maxWidth: .infinity, alignment: .leading)
                        value(facts[index])
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func title(_ fact: Fact) -> some View {
        Text(fact.title)
            .font(.footnote)
            .foregroundStyle(Palette.muted)
    }

    private func value(_ fact: Fact) -> some View {
        Text(fact.value)
            .font(.callout.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(Palette.ink)
            .contentTransition(.numericText())
            .animation(.snappy, value: fact.value)
    }
}

/// The large number of a screen, with a small gold ₪ beside it. It counts up to
/// its value when it appears, and rolls to the new value when it changes.
struct BigAmount: View {
    let amount: Agorot
    var color = Palette.bright
    /// Shows "+" before the amount, for money that is about to be added.
    var plus = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            RollingNumber(amount: amount, plus: plus)
                .font(.huge)
                .tracking(-1.5)
                .monospacedDigit()
                .foregroundStyle(color)
            Text(verbatim: "₪")
                .font(.heading)
                .foregroundStyle(Palette.goldLight)
                .shadow(color: Palette.page.opacity(0.4), radius: 3)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.4)
        // Keeps the number readable where the sky behind it is bright.
        .shadow(color: Palette.page.opacity(0.6), radius: 14)
        // The font leaves room above and below its digits.
        .padding(.vertical, -6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(plus ? plusShekels(amount) : shekels(amount))
    }
}

/// A number of shekels, without the ₪, that rolls from one value to another.
private struct RollingNumber: View {
    let amount: Agorot
    let plus: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.0

    var body: some View {
        Rolling(value: shown, fraction: amount % 100 == 0 ? 0 : 2, plus: plus)
            .onAppear {
                guard !reduceMotion else { shown = Double(amount); return }
                withAnimation(.easeOut(duration: 1.2).delay(0.25)) { shown = Double(amount) }
            }
            .onChange(of: amount) {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 1.2)) { shown = Double(amount) }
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
struct MainButton: View {
    private let title: LocalizedStringKey
    private let icon: String?
    private let action: () -> Void

    init(_ title: LocalizedStringKey, icon: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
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
            .font(.callout.weight(.semibold))
            .foregroundStyle(Palette.goldInk)
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background {
                Capsule()
                    .fill(Palette.goldFill)
                    .overlay { Sheen().clipShape(.capsule) }
                    .shadow(color: Palette.gold.opacity(0.36), radius: 16, y: 8)
            }
            .contentShape(.capsule)
        }
        .buttonStyle(Pressable())
    }
}

/// The look of a smaller button: gold text in a gold outline.
struct OutlineLabel: View {
    private let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.callout.weight(.semibold))
            .foregroundStyle(Palette.goldLight)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Palette.chosen, in: .capsule)
            .overlay { Capsule().strokeBorder(Palette.goldLine, lineWidth: 1) }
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
    let less: Step
    let more: Step

    var body: some View {
        Stepping(title: title, value: value, less: less, more: more) {
            if let kind { KindIcon(kind: kind) }
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Palette.ink)
                Text(value)
                    .font(isMoney ? .callout.weight(.semibold) : .footnote)
                    .monospacedDigit()
                    .foregroundStyle(isMoney ? Palette.goldLight : Palette.muted)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: value)
            }
            Spacer(minLength: 0)
        }
    }
}

/// − and + beside whatever shows the value. VoiceOver reads the value and
/// changes it with a swipe up or down, like a system stepper.
struct Stepping<Content: View>: View {
    let title: String
    let value: String
    let less: StepperRow.Step
    let more: StepperRow.Step
    @ViewBuilder let content: Content

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            HStack(spacing: 16) { content }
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
        .padding(.vertical, 8)
        .frame(minHeight: 64)
        .sensoryFeedback(.selection, trigger: value)
    }

    private var buttons: some View {
        HStack(spacing: 0) {
            button("minus", less)
            Rectangle()
                .fill(Palette.line)
                .frame(width: 1, height: 24)
                .accessibilityHidden(true)
            button("plus", more)
        }
        .background(Palette.raised, in: .capsule)
        .overlay { Capsule().strokeBorder(Palette.line, lineWidth: 1) }
        // Holding a button keeps going.
        .buttonRepeatBehavior(.enabled)
    }

    private func button(_ icon: String, _ step: StepperRow.Step) -> some View {
        Button(action: step.action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(.capsule)
        }
        .buttonStyle(Pressable(scale: 0.88))
        .foregroundStyle(step.isPossible ? Palette.ink : Palette.ink.opacity(0.3))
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
        .padding(4)
        .background(Palette.track, in: .capsule)
        .overlay { Capsule().strokeBorder(Palette.line, lineWidth: 1) }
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
                .font(.callout.weight(.semibold))
                .foregroundStyle(isOn ? Palette.goldInk : Palette.muted)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background {
                    if isOn {
                        Capsule()
                            .fill(Palette.goldFill)
                            .shadow(color: Palette.gold.opacity(0.36), radius: 8, y: 4)
                            .matchedGeometryEffect(id: "pill", in: pill)
                    }
                }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// One of the options in a card, tinted and with a gold check mark when it is chosen.
struct ChoiceRow<Details: View>: View {
    let title: String
    let isOn: Bool
    let choose: () -> Void
    @ViewBuilder let details: Details

    var body: some View {
        Button {
            withAnimation(.snappy) { choose() }
        } label: {
            HStack(spacing: 16) {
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
                            .frame(width: 24, height: 24)
                            .background(Palette.goldFill, in: .circle)
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        Circle()
                            .strokeBorder(Palette.ink.opacity(0.46), lineWidth: 1.5)
                            .frame(width: 24, height: 24)
                    }
                }
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 56)
            .background(isOn ? Palette.chosen : Color.clear, in: .rect(cornerRadius: 16))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isOn) { _, isOn in isOn }
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

extension ChoiceRow where Details == EmptyView {
    init(title: String, isOn: Bool, choose: @escaping () -> Void) {
        self.init(title: title, isOn: isOn, choose: choose) { EmptyView() }
    }
}

/// The icon of a kind of workout, on a light tile.
struct KindIcon: View {
    let kind: WorkoutKind

    var body: some View {
        Image(systemName: kind.icon)
            .font(.system(size: 20, weight: .medium))
            // The runner runs in the direction of the text.
            .flipsForRightToLeftLayoutDirection(true)
            .foregroundStyle(kind.tone)
            .frame(width: 40, height: 40)
            .background(Palette.raised, in: .rect(cornerRadius: 16))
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
            .offset(y: isShown ? 0 : 16)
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

/// A soft light that passes over a gold surface now and then.
private struct Sheen: View {
    @State private var isAcross = false

    var body: some View {
        GeometryReader { area in
            let band = max(40, area.size.width * 0.28)
            LinearGradient(colors: [Palette.sheen.opacity(0), Palette.sheen, Palette.sheen.opacity(0)], startPoint: .leading, endPoint: .trailing)
                .frame(width: band, height: area.size.height * 2)
                .rotationEffect(.degrees(18))
                .position(x: isAcross ? area.size.width + band : -band, y: area.size.height / 2)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .animateForever(.easeInOut(duration: 2.2).delay(2.8).repeatForever(autoreverses: false)) { isAcross = true }
    }
}
