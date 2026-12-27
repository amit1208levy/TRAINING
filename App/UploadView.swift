import PhotosUI
import ScreenshotReader
import SwiftUI
import TrainingCore

/// Adds a workout from a Strava screenshot: choose it, check what was read, confirm.
struct UploadView: View {
    let ledger: Ledger

    private enum Phase {
        case empty
        /// The image shows as soon as it is open, while its text is read.
        case reading(CGImage?)
        case accepted(CGImage, Workout, WorkoutPreview)
        case rejected(CGImage, Workout, reason: String)
        case failed(String)
        case added(Added)

        /// Changes whenever another screen shows, for the fade between them.
        var step: Int {
            switch self {
            case .empty: 0
            case .reading: 1
            case .accepted: 2
            case .rejected: 3
            case .failed: 4
            case .added: 5
            }
        }
    }

    /// What adding the workout did.
    private struct Added {
        let amount: Agorot
        let balanceBefore: Agorot
        let balance: Agorot
        let completesGoals: Bool
    }

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var phase = Phase.empty
    @State private var isPicking = false
    @State private var selection: PhotosPickerItem?
    /// True once the workout is in, so a second tap adds nothing.
    @State private var isAdded = false
    @State private var saveFailed = false

    var body: some View {
        VStack(spacing: 0) {
            header
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity)
                .id(phase.step)
        }
        .animation(.easeInOut(duration: 0.25), value: phase.step)
        .background(Palette.sheet.ignoresSafeArea())
        .presentationBackground(Palette.sheet)
        .presentationCornerRadius(32)
        .photosPicker(isPresented: $isPicking, selection: $selection, matching: .screenshots, preferredItemEncoding: .current)
        .onAppear { isPicking = true }
        .task(id: selection) { await readSelection() }
        .sensoryFeedback(.success, trigger: isAdded)
        .alert("האימון לא נשמר", isPresented: $saveFailed) {
            Button("אישור") {}
        } message: {
            Text("כדאי לבדוק שיש מקום פנוי באייפון ולנסות שוב.")
        }
    }

    private var header: some View {
        ZStack {
            Text("אימון חדש")
                .font(.serif(18, relativeTo: .headline))
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Spacer()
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
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .empty:
            picking
        case .reading(let image):
            reading(image)
        case .accepted(let image, let workout, let preview):
            review(image, workout, preview)
        case .rejected(let image, let workout, let reason):
            review(image, workout, rejectedBecause: reason)
        case .failed(let message):
            failed(message)
        case .added(let added):
            done(added)
        }
    }

    // MARK: Choosing and reading

    private var picking: some View {
        CenteredScroll {
            VStack(spacing: 14) {
                Image(systemName: "photo")
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(Palette.goldInk)
                    .frame(width: 76, height: 76)
                    .background(Palette.goldFill, in: .circle)
                    .shadow(color: Palette.gold.opacity(0.35), radius: 16, y: 10)
                    .accessibilityHidden(true)
                Text("צילום מסך מ-Strava")
                    .font(.serif(21, relativeTo: .title3))
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("צריך לראות בצילום את סוג האימון, את התאריך ואת השעה. בריצה צריך לראות גם את המרחק.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(26)
            .frame(width: 280)
            .frame(minHeight: 300)
            .background(Palette.bar, in: .rect(cornerRadius: 26))
            .overlay { RoundedRectangle(cornerRadius: 26).strokeBorder(Palette.ink.opacity(0.06), lineWidth: 1) }
            .overlay { Brackets().padding(-10) }
            .padding(.vertical, 20)
            .rise()
        }
        .bottomButton {
            MainButton("בחירת צילום", action: pick)
                .rise(0.15)
        }
    }

    private func reading(_ image: CGImage?) -> some View {
        CenteredScroll {
            VStack(spacing: 22) {
                ZStack(alignment: .top) {
                    if let image {
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 236, height: 300, alignment: .top)
                    } else {
                        Palette.raised
                    }
                    ScanLine()
                }
                .frame(width: 236, height: 300)
                .clipShape(.rect(cornerRadius: 22))
                .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(Palette.ink.opacity(0.09), lineWidth: 1) }
                .shadow(color: .black.opacity(0.8), radius: 30, y: 24)
                .pop()

                HStack(spacing: 8) {
                    Text("קורא את הצילום")
                    BlinkingDots()
                }
                .font(.callout.weight(.medium))
                .foregroundStyle(Palette.ink)
            }
            .padding(.vertical, 20)
        }
    }

    // MARK: What was read

    private func review(_ image: CGImage, _ workout: Workout, _ preview: WorkoutPreview) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 2) {
                    BigAmount(amount: preview.amount, size: 66, color: Palette.gold, plus: true)
                    Text("יתווספו ליתרה שלך")
                        .font(.subheadline)
                        .foregroundStyle(Palette.muted)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .rise()
                screenshotRow(image)
                    .rise(0.08)
                details(workout)
                    .rise(0.14)
                checks(preview)
                    .rise(0.2)
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .bottomButton {
            MainButton("הוספת האימון") { add(workout, from: image) }
                .rise(0.28)
        }
    }

    private func review(_ image: CGImage, _ workout: Workout, rejectedBecause reason: String) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(Palette.rose)
                        .frame(width: 64, height: 64)
                        .background(Palette.wine, in: .circle)
                        .overlay { Circle().strokeBorder(Palette.rose.opacity(0.2), lineWidth: 1) }
                        .accessibilityHidden(true)
                    Text("האימון לא נוסף")
                        .font(.serif(30, relativeTo: .title))
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(reason)
                        .font(.subheadline)
                        .foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                .rise()
                screenshotRow(image)
                    .rise(0.08)
                details(workout)
                    .rise(0.14)
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .bottomButton {
            MainButton("בחירת צילום אחר", action: pick)
                .rise(0.2)
        }
    }

    private func failed(_ message: String) -> some View {
        CenteredScroll {
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Palette.rose)
                    .frame(width: 76, height: 76)
                    .background(Palette.wine, in: .circle)
                    .overlay { Circle().strokeBorder(Palette.rose.opacity(0.2), lineWidth: 1) }
                    .accessibilityHidden(true)
                Text("לא הצלחנו לקרוא את האימון")
                    .font(.serif(24, relativeTo: .title2))
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            .padding(28)
            .rise()
        }
        .bottomButton {
            MainButton("בחירת צילום אחר", action: pick)
                .rise(0.15)
        }
    }

    /// The top of the screenshot, where the sport and the date are.
    private func screenshotRow(_ image: CGImage) -> some View {
        HStack(spacing: 12) {
            Image(decorative: image, scale: 1)
                .resizable()
                .scaledToFill()
                .frame(width: 48, height: 48, alignment: .top)
                .clipShape(.rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text("צילום מסך מ-Strava")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Palette.ink)
                Text("נקרא בהצלחה")
                    .font(.footnote)
                    .foregroundStyle(Palette.sage)
            }
            Spacer(minLength: 8)
            Button(action: pick) {
                Text("החלפת צילום")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.gold)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(Pressable())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .card(Palette.bar, radius: 20)
    }

    private struct Fact {
        let title: String
        let value: String
        let fill: Color
        let tone: Color
    }

    private func details(_ workout: Workout) -> some View {
        var facts = [Fact(title: "סוג", value: workout.kind.title, fill: Palette.bronze, tone: Palette.gold)]
        if let meters = workout.distanceMeters {
            facts.append(Fact(title: "מרחק", value: kilometers(meters), fill: Palette.wine, tone: Palette.rose))
        }
        facts.append(Fact(title: "תאריך", value: ledger.weeks.fullDay(workout.startedAt), fill: Palette.olive, tone: Palette.sage))
        facts.append(Fact(title: "שעה", value: ledger.weeks.time(workout.startedAt), fill: Palette.smoke, tone: Palette.muted))
        return Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            ForEach(Array(stride(from: 0, to: facts.count, by: 2)), id: \.self) { first in
                GridRow {
                    tile(facts[first])
                    if first + 1 < facts.count { tile(facts[first + 1]) }
                }
            }
        }
    }

    private func tile(_ fact: Fact) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(fact.title)
                .font(.caption)
                .foregroundStyle(fact.tone)
            Text(fact.value)
                .font(.callout.weight(.semibold))
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxHeight: .infinity, alignment: .top)
        .card(fact.fill, edge: fact.tone.opacity(0.12), radius: 18)
        .accessibilityElement(children: .combine)
    }

    private func checks(_ preview: WorkoutPreview) -> some View {
        var items = ["נעשה השבוע", "עוד לא נספר"]
        if preview.completesGoals { items.append("משלים את היעד השבועי") }
        if preview.hasBonus { items.append("מעבר ליעד, פי 1.5") }
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(items, id: \.self) { item in
                HStack(spacing: 6) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Palette.sage)
                        .accessibilityHidden(true)
                    Text(item)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Palette.ink)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .background(Palette.card, in: .capsule)
                .overlay { Capsule().strokeBorder(Palette.sage.opacity(0.3), lineWidth: 1) }
            }
        }
    }

    // MARK: Added

    private func done(_ added: Added) -> some View {
        ScrollView {
            VStack(spacing: 20) {
                DoneCoin()
                    .padding(.top, 24)
                VStack(spacing: 4) {
                    Text("נוסף ליתרה")
                        .font(.serif(30, relativeTo: .title))
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(plusShekels(added.amount))
                        .font(.callout.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Palette.gold)
                }
                .accessibilityElement(children: .combine)
                .rise(0.2)
                VStack(spacing: 4) {
                    Text("היתרה עכשיו")
                        .font(.footnote)
                        .foregroundStyle(Palette.muted)
                    BigAmount(amount: added.balance, from: added.balanceBefore, size: 48)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.vertical, 18)
                .hero()
                .accessibilityElement(children: .combine)
                .rise(0.3)
                if added.completesGoals {
                    HStack(spacing: 12) {
                        Text(verbatim: "×1.5".leftToRight)
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Palette.goldInk)
                            .frame(width: 44, height: 44)
                            .background(Palette.goldFill, in: .circle)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("שני היעדים הושלמו")
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(Palette.ink)
                            Text("מעכשיו כל אימון נוסף מזכה פי 1.5")
                                .font(.footnote)
                                .foregroundStyle(Palette.rose)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .card(Palette.wine, edge: Palette.rose.opacity(0.14), radius: 20)
                    .accessibilityElement(children: .combine)
                    .rise(0.42)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .bottomButton {
            MainButton("חזרה לשבוע", quiet: true) { dismiss() }
                .rise(0.5)
        }
    }

    // MARK: Actions

    private func pick() {
        // Lets the same screenshot be chosen again after a failure.
        selection = nil
        isPicking = true
    }

    private func add(_ workout: Workout, from image: CGImage) {
        guard !isAdded else { return }
        let now = Date.now
        do {
            let added = try store.update { (ledger: inout Ledger) -> Added in
                let before = ledger.summary(now: now)
                let amount = try ledger.add(workout, now: now)
                let after = ledger.summary(now: now)
                return Added(
                    amount: amount, balanceBefore: before.balance, balance: after.balance,
                    completesGoals: after.bonusIsOn && !before.bonusIsOn
                )
            }
            isAdded = true
            phase = .added(added)
        } catch let rejection as WorkoutRejection {
            // For example, the week ended while this was open.
            phase = .rejected(image, workout, reason: Self.message(for: rejection))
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
            do {
                phase = .accepted(screenshot.image, workout, try ledger.preview(workout, now: .now))
            } catch {
                phase = .rejected(screenshot.image, workout, reason: Self.message(for: error))
            }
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

/// Gold corners around the place for the screenshot, breathing slowly.
private struct Brackets: View {
    @State private var isOut = false

    private static let corners: [(Alignment, Double)] = [(.topLeading, 0), (.topTrailing, 90), (.bottomTrailing, 180), (.bottomLeading, 270)]

    var body: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { index in
                Corner()
                    .stroke(Palette.gold, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .frame(width: 34, height: 34)
                    .rotationEffect(.degrees(Self.corners[index].1))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: Self.corners[index].0)
            }
        }
        // The corners are drawn for a layout from the left; they look the same either way.
        .environment(\.layoutDirection, .leftToRight)
        .scaleEffect(isOut ? 1.025 : 1)
        .opacity(isOut ? 0.65 : 1)
        .animateForever(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { isOut = true }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The top left corner.
    private struct Corner: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addArc(
                tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY),
                radius: 22
            )
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            return path
        }
    }
}

/// A gold line moving down and up over the screenshot while it is read.
private struct ScanLine: View {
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
        .offset(y: isDown ? 292 : 4)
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

/// A gold coin with a check, and rings bursting out of it.
private struct DoneCoin: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isIn = false
    @State private var isBurst = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(Palette.gold.opacity(0.55), lineWidth: 1.5)
                .frame(width: 110, height: 110)
                .scaleEffect(isBurst ? 1.9 : 0.7)
                .opacity(isBurst || reduceMotion ? 0 : 0.9)
            Circle()
                .stroke(Palette.gold.opacity(0.35), lineWidth: 1)
                .frame(width: 130, height: 130)
                .scaleEffect(isBurst ? 1.6 : 0.7)
                .opacity(isBurst || reduceMotion ? 0 : 0.9)
            Circle()
                .fill(Palette.coin)
                .frame(width: 96, height: 96)
                .shadow(color: Palette.gold.opacity(0.4), radius: 20, y: 10)
            Circle()
                .stroke(Palette.goldInk.opacity(0.28), lineWidth: 1)
                .frame(width: 82, height: 82)
            Image(systemName: "checkmark")
                .font(.system(size: 36, weight: .bold))
                .foregroundStyle(Palette.goldInk)
        }
        .frame(width: 150, height: 150)
        .scaleEffect(isIn || reduceMotion ? 1 : 0.6)
        .opacity(isIn || reduceMotion ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.6)) { isIn = true }
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.8).delay(0.2)) { isBurst = true }
        }
        .accessibilityHidden(true)
    }
}
