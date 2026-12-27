import PhotosUI
import ScreenshotReader
import SwiftUI
import TrainingCore

/// Adds a workout from a Strava screenshot: choose it, check what was read, confirm.
struct UploadView: View {
    let ledger: Ledger

    private enum Phase {
        case empty
        case reading
        case accepted(CGImage, Workout, WorkoutPreview)
        case rejected(CGImage, Workout, reason: String)
        case failed(String)
    }

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .largeTitle) private var amountSize = 56.0
    @State private var phase = Phase.empty
    @State private var isPicking = false
    @State private var selection: PhotosPickerItem?
    /// True while the screen closes, so a second tap adds nothing.
    @State private var isAdded = false
    @State private var saveFailed = false

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(.systemGroupedBackground))
                .navigationTitle("אימון חדש")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("סגירה", systemImage: "xmark") { dismiss() }
                    }
                }
        }
        .photosPicker(isPresented: $isPicking, selection: $selection, matching: .screenshots, preferredItemEncoding: .current)
        .onAppear { isPicking = true }
        .task(id: selection) { await readSelection() }
        .alert("האימון לא נשמר", isPresented: $saveFailed) {
            Button("אישור") {}
        } message: {
            Text("כדאי לבדוק שיש מקום פנוי באייפון ולנסות שוב.")
        }
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .empty:
            notice(
                "צילום מסך מ-Strava", systemImage: "photo",
                text: "צריך לראות בצילום את סוג האימון, את התאריך ואת השעה. בריצה צריך לראות גם את המרחק.",
                button: "בחירת צילום"
            )
        case .reading:
            ProgressView("קורא את הצילום")
        case .accepted(let image, let workout, let preview):
            review(image, workout, preview)
        case .rejected(let image, let workout, let reason):
            review(image, workout, rejectedBecause: reason)
        case .failed(let reason):
            notice("לא הצלחנו לקרוא את האימון", systemImage: "exclamationmark.triangle", text: reason, button: "בחירת צילום אחר")
        }
    }

    /// A screen with nothing to check yet, only a screenshot to choose.
    private func notice(_ title: LocalizedStringKey, systemImage: String, text: String, button: LocalizedStringKey) -> some View {
        ContentUnavailableView(title, systemImage: systemImage, description: Text(text))
            .safeAreaInset(edge: .bottom) {
                MainButton(button, action: pick)
            }
    }

    // MARK: What was read

    private func review(_ image: CGImage, _ workout: Workout, _ preview: WorkoutPreview) -> some View {
        List {
            Section {
                VStack(spacing: 4) {
                    Text(shekels(preview.amount))
                        .font(.system(size: amountSize, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text("יתווספו ליתרה שלך")
                        .foregroundStyle(.secondary)
                    card(image)
                    Button("החלפת צילום", action: pick)
                        .buttonStyle(.borderless)
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.clear)

            details(workout)

            Section {
                check("נעשה השבוע")
                check("עוד לא נספר")
                if preview.completesGoals { check("משלים את היעד השבועי") }
                if preview.hasBonus { check("מעבר ליעד, פי 1.5") }
            }
        }
        .safeAreaInset(edge: .bottom) {
            MainButton("הוספת האימון") { add(workout, from: image) }
        }
    }

    private func review(_ image: CGImage, _ workout: Workout, rejectedBecause reason: String) -> some View {
        List {
            Section {
                VStack(spacing: 8) {
                    Text("האימון לא נוסף")
                        .font(.title.bold())
                    Text(reason)
                        .foregroundStyle(.secondary)
                    card(image)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.clear)

            details(workout)
        }
        .safeAreaInset(edge: .bottom) {
            MainButton("בחירת צילום אחר", action: pick)
        }
    }

    private func details(_ workout: Workout) -> some View {
        Section {
            LabeledContent("סוג", value: workout.kind.title)
            if let meters = workout.distanceMeters {
                LabeledContent("מרחק", value: kilometers(meters))
            }
            LabeledContent("תאריך", value: ledger.weeks.fullDay(workout.startedAt))
            LabeledContent("שעה", value: ledger.weeks.time(workout.startedAt))
        }
    }

    /// The top of the screenshot, where the sport and the date are.
    private func card(_ image: CGImage) -> some View {
        Image(decorative: image, scale: 1)
            .resizable()
            .scaledToFill()
            .frame(width: 230, height: 170, alignment: .top)
            .clipShape(.rect(cornerRadius: 20))
            .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
            .padding(.vertical, 16)
    }

    private func check(_ title: LocalizedStringKey) -> some View {
        LabeledContent(title) {
            Image(systemName: "checkmark")
                .fontWeight(.semibold)
                .foregroundStyle(.primary)
                .accessibilityLabel("כן")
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
        do {
            try store.update { try $0.add(workout, now: .now) }
            isAdded = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        } catch let rejection as WorkoutRejection {
            // For example, the week ended while this was open.
            phase = .rejected(image, workout, reason: Self.message(for: rejection))
        } catch {
            saveFailed = true
        }
    }

    private func readSelection() async {
        guard let selection else { return }
        phase = .reading
        do {
            let (image, workout) = try await Self.read(selection, weeks: ledger.weeks)
            guard !Task.isCancelled else { return }
            do {
                phase = .accepted(image, workout, try ledger.preview(workout, now: .now))
            } catch {
                phase = .rejected(image, workout, reason: Self.message(for: error))
            }
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failed(Self.message(for: error))
        }
    }

    /// Away from the main thread, so the screen stays responsive.
    private nonisolated static func read(_ item: PhotosPickerItem, weeks: WeekCalendar) async throws -> (CGImage, Workout) {
        guard let data = try await item.loadTransferable(type: Data.self) else { throw ScreenshotProblem.unreadableImage }
        let screenshot = try Screenshot(data: data, weeks: weeks)
        return (screenshot.image, try await screenshot.workout())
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
