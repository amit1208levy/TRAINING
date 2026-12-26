import PhotosUI
import ScreenshotReader
import SwiftUI
import TrainingCore

/// Adds a workout from a Strava screenshot: choose it, check what was read, confirm.
struct UploadView: View {
    @Binding var ledger: Ledger

    private enum Phase {
        case empty
        case reading
        case read(CGImage, Workout)
        case failed(String)
    }

    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .largeTitle) private var amountSize = 56.0
    @State private var phase = Phase.empty
    @State private var isPicking = false
    @State private var selection: PhotosPickerItem?
    /// When the workout was last checked against the ledger.
    @State private var now = Date.now

    var body: some View {
        NavigationStack {
            content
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
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .empty:
            ContentUnavailableView {
                Label("צילום מסך מ-Strava", systemImage: "photo")
            } description: {
                Text("צריך לראות בצילום את סוג האימון, את התאריך ואת השעה. בריצה צריך לראות גם את המרחק.")
            } actions: {
                Button("בחירת צילום", action: pick)
            }
        case .reading:
            ProgressView("קורא את הצילום")
        case .read(let image, let workout):
            switch Result(catching: { try ledger.preview(workout, now: now) }) {
            case .success(let preview):
                review(image, workout, preview)
            case .failure(let error):
                review(image, workout, rejectedBecause: Self.message(for: error))
            }
        case .failed(let message):
            ContentUnavailableView {
                Label("לא הצלחנו לקרוא את האימון", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("בחירת צילום אחר", action: pick)
            }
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
            mainButton("הוספת האימון") { add(workout) }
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
            mainButton("בחירת צילום אחר", action: pick)
        }
    }

    private func details(_ workout: Workout) -> some View {
        let calendar = ledger.weeks.calendar
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
        return Section {
            LabeledContent("סוג", value: workout.kind == .run ? "ריצה" : "כוח")
            if let meters = workout.distanceMeters {
                let distance = Measurement(value: Double(meters) / 1000, unit: UnitLength.kilometers)
                LabeledContent("מרחק", value: distance.formatted(.measurement(
                    width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0...2))
                )))
            }
            LabeledContent("תאריך", value: workout.startedAt.formatted(style.weekday(.wide).day().month(.wide)))
            LabeledContent("שעה", value: workout.startedAt.formatted(style.hour().minute()))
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

    private func mainButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .fontWeight(.semibold)
                .foregroundStyle(Color(.systemBackground))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .padding()
        .background(.bar)
    }

    // MARK: Actions

    private func pick() {
        // Lets the same screenshot be chosen again after a failure.
        selection = nil
        isPicking = true
    }

    private func add(_ workout: Workout) {
        // If the week ended while this was open, the screen now shows why it can't be added.
        now = .now
        guard (try? ledger.add(workout, now: now)) != nil else { return }
        dismiss()
    }

    private func readSelection() async {
        guard let selection else { return }
        phase = .reading
        do {
            let (image, workout) = try await Self.read(selection, weeks: ledger.weeks)
            guard !Task.isCancelled else { return }
            now = .now
            phase = .read(image, workout)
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

#Preview {
    UploadView(ledger: .constant(Ledger(goals: Goals(run: 2, strength: 1), pay: PayRules(run: .perKilometer(500), strength: 4000))))
}
