import PhotosUI
import ScreenshotReader
import SwiftUI
import TrainingCore

/// The window that adds a workout from a Strava screenshot: choose it, check
/// what was read, confirm. It is as tall as what it shows.
struct UploadView: View {
    let ledger: Ledger
    /// Called when the workout is in, just before the window closes.
    let added: () -> Void

    private enum Phase {
        case empty
        /// The image shows as soon as it is open, while its text is read.
        case reading(CGImage?)
        case accepted(Workout, WorkoutPreview)
        case rejected(Workout, reason: String)
        case failed(String)

        var title: LocalizedStringKey {
            switch self {
            case .empty, .reading, .accepted: "אימון חדש"
            case .rejected: "האימון לא נוסף"
            case .failed: "לא הצלחנו לקרוא את האימון"
            }
        }

        /// Changes whenever the window shows something else, for the fade between them.
        var step: Int {
            switch self {
            case .empty: 0
            case .reading: 1
            case .accepted: 2
            case .rejected: 3
            case .failed: 4
            }
        }
    }

    /// The place of the screenshot in the window.
    private static let pictureHeight: CGFloat = 200

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var phase = Phase.empty
    @State private var height: CGFloat = 400
    @State private var isPicking = false
    @State private var selection: PhotosPickerItem?
    /// True once the workout is in, so a second tap adds nothing.
    @State private var isAdded = false
    @State private var saveFailed = false

    var body: some View {
        GeometryReader { area in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    content
                        .transition(.opacity)
                        .id(phase.step)
                }
                .padding([.horizontal, .top], 24)
                // The room of the home indicator is enough, on an iPhone that has one.
                .padding(.bottom, max(0, 24 - area.safeAreaInsets.bottom))
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        .animation(.easeInOut(duration: 0.25), value: phase.step)
        .presentationDetents([.height(height)])
        .modifier(WindowGlass())
        .photosPicker(isPresented: $isPicking, selection: $selection, matching: .screenshots, preferredItemEncoding: .current)
        .onAppear(perform: start)
        .task(id: selection) { await readSelection() }
        .alert("האימון לא נשמר", isPresented: $saveFailed) {
            Button("אישור") {}
        } message: {
            Text("כדאי לבדוק שיש מקום פנוי באייפון ולנסות שוב.")
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            Text(phase.title)
                .font(.heading)
                .foregroundStyle(Palette.bright)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 44, height: 44)
                    .background(Palette.raised, in: .circle)
            }
            .buttonStyle(Pressable(scale: 0.9))
            .accessibilityLabel("סגירה")
        }
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .empty:
            picking
        case .reading(let image):
            reading(image)
        case .accepted(let workout, let preview):
            review(workout, preview)
        case .rejected(let workout, let reason):
            problem(reason, workout)
        case .failed(let message):
            problem(message)
        }
    }

    // MARK: Choosing and reading

    private var picking: some View {
        VStack(spacing: 24) {
            Button(action: pick) {
                VStack(spacing: 8) {
                    Image(systemName: "photo")
                        .font(.system(size: 32, weight: .regular))
                        .foregroundStyle(Palette.goldLight)
                        .frame(height: 40)
                        .accessibilityHidden(true)
                    Text("צילום מסך מ-Strava")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(Palette.ink)
                    Text("צריך לראות בצילום את סוג האימון, את התאריך ואת השעה. בריצה צריך לראות גם את המרחק.")
                        .font(.footnote)
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.center)
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: Self.pictureHeight)
                .overlay {
                    RoundedRectangle(cornerRadius: 24)
                        .strokeBorder(Palette.goldLine, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                }
                .contentShape(.rect)
            }
            .buttonStyle(Pressable(scale: 0.98))
            MainButton("בחירת צילום", action: pick)
        }
    }

    /// The top of the screenshot, where the sport and the date are, while it is read.
    private func reading(_ image: CGImage?) -> some View {
        VStack(spacing: 24) {
            Palette.raised
                .frame(height: Self.pictureHeight)
                .overlay(alignment: .top) {
                    if let image {
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .scaledToFill()
                    }
                }
                .overlay(alignment: .top) { ScanLine(height: Self.pictureHeight) }
                .clipShape(.rect(cornerRadius: 24))
                .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(Palette.line, lineWidth: 1) }
            HStack(spacing: 8) {
                Text("קורא את הצילום")
                BlinkingDots()
            }
            .font(.callout.weight(.medium))
            .foregroundStyle(Palette.ink)
            .frame(maxWidth: .infinity, minHeight: 56)
        }
    }

    // MARK: What was read

    private func review(_ workout: Workout, _ preview: WorkoutPreview) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text("יתווספו ליתרה שלך")
                    .font(.callout)
                    .foregroundStyle(Palette.muted)
                BigAmount(amount: preview.amount, color: Palette.goldLight, plus: true)
            }
            .accessibilityElement(children: .combine)
            RowDivider()
            facts(workout)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(checks(preview), id: \.self) { check in
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Palette.sage)
                            .frame(width: 24)
                            .accessibilityHidden(true)
                        Text(check)
                            .font(.callout)
                            .foregroundStyle(Palette.ink)
                    }
                }
            }
            VStack(spacing: 8) {
                MainButton("הוספת האימון") { add(workout) }
                Button(action: pick) {
                    Text("בחירת צילום אחר")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(Palette.goldLight)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(Pressable())
            }
            .padding(.top, 8)
        }
    }

    /// Why nothing was added, with what was read, if anything was.
    private func problem(_ reason: String, _ workout: Workout? = nil) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "exclamationmark.circle")
                    .fontWeight(.semibold)
                    .foregroundStyle(Palette.rose)
                    .accessibilityHidden(true)
                Text(reason)
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.callout)
            if let workout {
                RowDivider()
                facts(workout)
            }
            MainButton("בחירת צילום אחר", action: pick)
        }
    }

    private func facts(_ workout: Workout) -> some View {
        var facts = [Facts.Fact(title: "סוג", value: workout.kind.title)]
        if let meters = workout.distanceMeters { facts.append(.init(title: "מרחק", value: kilometers(meters))) }
        facts.append(.init(title: "תאריך", value: ledger.weeks.day(workout.startedAt)))
        facts.append(.init(title: "שעה", value: ledger.weeks.time(workout.startedAt)))
        return Facts(facts: facts)
    }

    private func checks(_ preview: WorkoutPreview) -> [String] {
        var checks = ["נעשה השבוע", "עוד לא נספר"]
        if preview.completesGoals { checks.append("משלים את היעד השבועי") }
        if preview.hasBonus { checks.append("מעבר ליעד, פי 1.5") }
        return checks
    }

    // MARK: Actions

    private func start() {
        #if DEBUG
        if let workout = SampleData.workout(now: .now) { return show(workout) }
        #endif
        isPicking = true
    }

    /// Shows what the workout is worth, or why it does not count.
    private func show(_ workout: Workout) {
        do {
            phase = .accepted(workout, try ledger.preview(workout, now: .now))
        } catch {
            phase = .rejected(workout, reason: Self.message(for: error))
        }
    }

    private func pick() {
        // Lets the same screenshot be chosen again after a failure.
        selection = nil
        isPicking = true
    }

    private func add(_ workout: Workout) {
        guard !isAdded else { return }
        do {
            try store.update { try $0.add(workout, now: .now) }
            isAdded = true
            added()
            dismiss()
        } catch let rejection as WorkoutRejection {
            // For example, the week ended while this was open.
            phase = .rejected(workout, reason: Self.message(for: rejection))
        } catch {
            saveFailed = true
        }
    }

    private func readSelection() async {
        guard let selection else { return }
        phase = .reading(nil)
        let started = Date.now
        do {
            let screenshot = try await Self.open(selection, weeks: ledger.weeks)
            guard !Task.isCancelled else { return }
            phase = .reading(screenshot.image)
            let workout = try await Self.workout(in: screenshot)
            // Long enough to see the scan, even when the reading was quick.
            let shown = Date.now.timeIntervalSince(started)
            if shown < 0.8 { try? await Task.sleep(for: .seconds(0.8 - shown)) }
            guard !Task.isCancelled else { return }
            show(workout)
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failed(Self.message(for: error))
        }
    }

    /// Away from the main thread, so the screen stays responsive.
    private nonisolated static func open(_ item: PhotosPickerItem, weeks: WeekCalendar) async throws -> Screenshot {
        guard let data = try await item.loadTransferable(type: Data.self) else { throw ScreenshotProblem.unreadableImage }
        return try Screenshot(data: data, weeks: weeks)
    }

    private nonisolated static func workout(in screenshot: Screenshot) async throws -> Workout {
        try await screenshot.workout()
    }

    private static func message(for error: Error) -> String {
        switch error {
        case ScreenshotProblem.noWorkoutDate:
            "לא מצאנו תאריך ושעה של אימון. כדאי לפתוח את האימון ב-Strava ולצלם כשהתאריך נראה על המסך."
        case ScreenshotProblem.unknownKind:
            "לא מצאנו בראש הצילום Run או Weight Training. רק ריצה ואימון כוח נספרים."
        case ScreenshotProblem.unknownCaptureDay:
            "כתוב בצילום Today או Yesterday, אבל לא רשום בו באיזה יום הוא צולם. כדאי לבחור את הצילום המקורי, בלי לערוך אותו."
        case WorkoutRejection.alreadyCounted:
            "האימון הזה כבר נספר."
        case WorkoutRejection.notThisWeek:
            "האימון נעשה בשבוע אחר. אימון נספר רק אם הוא הועלה באותו שבוע."
        case WorkoutRejection.inTheFuture:
            "לפי הצילום, האימון עוד לא התחיל."
        case WorkoutRejection.missingDistance:
            "לא מצאנו את המרחק, והסכום לריצה נקבע לפיו. כדאי לצלם כשהמרחק נראה על המסך."
        case WorkoutRejection.invalidDistance:
            "המרחק שנקרא מהצילום לא הגיוני."
        default:
            "אי אפשר לפתוח את התמונה. כדאי לנסות צילום אחר."
        }
    }
}

/// The glass of the window. From iOS 26 it is the system's own, floating above
/// the edges of the screen, in the warm tone of the cards.
private struct WindowGlass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.background { Rectangle().fill(Palette.glass).ignoresSafeArea() }
        } else {
            content
                .presentationCornerRadius(32)
                .presentationBackground {
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .overlay { Palette.page.opacity(0.6) }
                }
        }
    }
}

/// A gold line moving down and up over the screenshot while it is read.
private struct ScanLine: View {
    /// How far down it goes.
    let height: CGFloat

    @State private var isDown = false

    var body: some View {
        LinearGradient(
            stops: [
                .init(color: Palette.gold.opacity(0), location: 0),
                .init(color: Palette.gold, location: 0.2),
                .init(color: Palette.gold, location: 0.8),
                .init(color: Palette.gold.opacity(0), location: 1),
            ],
            startPoint: .leading, endPoint: .trailing
        )
        .frame(height: 2)
        .shadow(color: Palette.gold.opacity(0.6), radius: 9)
        .offset(y: isDown ? height - 8 : 8)
        .animateForever(.timingCurve(0.45, 0, 0.55, 1, duration: 1.7).repeatForever(autoreverses: true)) { isDown = true }
        .accessibilityHidden(true)
    }
}

private struct BlinkingDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDim = false

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(Palette.gold)
                    .frame(width: 5, height: 5)
                    .opacity(isDim ? 0.25 : 1)
                    .animation(.easeInOut(duration: 0.6).repeatForever().delay(Double(index) * 0.2), value: isDim)
            }
        }
        .onAppear { if !reduceMotion { isDim = true } }
        .accessibilityHidden(true)
    }
}
