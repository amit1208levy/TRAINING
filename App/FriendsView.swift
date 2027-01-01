import SwiftUI
import TrainingCore

/// The group of friends: this week's boards, what everyone did, and inviting,
/// joining and leaving. Only workouts, goals and the streak are shared.
struct FriendsView: View {
    let ledger: Ledger
    let now: Date

    @State private var contest = Contest.goals
    @State private var draftName = ""
    @State private var isConfirmingLeave = false
    @FocusState private var isTypingName: Bool
    @Environment(\.cornerButton) private var cornerButton

    private var friends: Friends { Friends.shared }
    private var weeks: WeekCalendar { ledger.weeks }

    var body: some View {
        Page(picture: .light) { _ in
            header
            switch friends.status {
            case .group(let group): groupContent(group)
            case .noAccount: noAccount
            case .unknown, .loading: loading
            case .noGroup, .closed, .failed: noGroup
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await friends.sync(ledger, now: now) }
        .task { await friends.sync(ledger, now: now) }
        .onAppear { draftName = friends.name }
        .confirmationDialog(friends.isOwner ? "לסגור את הקבוצה?" : "לצאת מהקבוצה?", isPresented: $isConfirmingLeave, titleVisibility: .visible) {
            Button(friends.isOwner ? "סגירת הקבוצה" : "יציאה מהקבוצה", role: .destructive) {
                Task { await friends.leave() }
            }
        } message: {
            Text(friends.isOwner
                 ? "יצרת את הקבוצה, ולכן היא תיסגר לכל החברים. מה שכל אחד שיתף יימחק."
                 : "מה ששיתפת יימחק מהקבוצה. אפשר לחזור עם הקישור.")
        }
    }

    // MARK: Header

    /// The one large number: my place on the board that is chosen.
    private var header: some View {
        let standings = board
        let mine = standings?.first { $0.isMe }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                StatePill(text: pillText, tone: standings == nil ? Palette.muted : Palette.sageDeep)
                Spacer(minLength: 0)
                Text(weeks.range(from: weeks.weekStart(of: now), to: lastDay))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
                corner
            }
            .rise()
            VStack(alignment: .leading, spacing: 0) {
                Text(standings == nil ? "חברים" : "המקום שלך השבוע")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Palette.ink)
                    .rise(0.08)
                if let standings {
                    Text(mine?.place.map { "\($0)" } ?? "–")
                        .font(.huge)
                        .tracking(-1.5)
                        .monospacedDigit()
                        .foregroundStyle(mine?.place == 1 ? Palette.goldLight : Palette.bright)
                        .shadow(color: Palette.page.opacity(0.6), radius: 14)
                        .padding(.vertical, -6)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: mine?.place)
                        .rise(0.14)
                    Text(verbatim: "מתוך \(standings.count), ב\(contest.title)")
                        .font(.callout)
                        .foregroundStyle(Palette.muted)
                        .padding(.top, 8)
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

    /// The ⋯ that opens the settings, as on the other screens.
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

    private var board: [Standing]? {
        guard case .group(let group) = friends.status else { return nil }
        return group.board(contest, now: now)
    }

    private var pillText: String {
        switch friends.status {
        case .group(let group): "\(group.members.count) בקבוצה"
        case .noAccount: "לא מחובר ל-iCloud"
        case .unknown, .loading: "מתחבר ל-iCloud"
        case .noGroup, .closed, .failed: "לא בקבוצה"
        }
    }

    private var lastDay: Date {
        weeks.calendar.date(byAdding: .day, value: 6, to: weeks.weekStart(of: now)) ?? now
    }

    // MARK: In a group

    @ViewBuilder private func groupContent(_ group: FriendsGroup) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            PillPicker(label: "מה משווים", selection: $contest, options: Contest.allCases.map { (title: $0.pickerTitle, value: $0) })
            standings(group.board(contest, now: now))
            if friends.syncFailed {
                Note("לא הצלחנו להתחבר ל-iCloud, ולכן אולי זה לא הכי עדכני. כדאי למשוך למטה כדי לנסות שוב.")
            }
        }
        .rise(0.2)

        let feed = group.feed(limit: 15, now: now)
        TitledSection("מה קרה בקבוצה") {
            if feed.isEmpty {
                Text("עוד אין אימונים בקבוצה.")
                    .font(.callout)
                    .foregroundStyle(Palette.muted)
                    .padding(24)
                    .card()
            } else {
                VStack(spacing: 0) {
                    ForEach(feed) { item in
                        FeedRow(item: item, weeks: weeks)
                        if item.id != feed.last?.id { RowDivider() }
                    }
                }
                .card()
            }
        }
        .rise(0.28)

        TitledSection("הקבוצה") {
            if let url = friends.inviteURL {
                ShareLink(item: url, subject: Text("קבוצת אימונים"), message: Text("קבוצת אימונים: פותחים את הקישור באייפון כדי להצטרף.")) {
                    OutlineLabel("הזמנת חברים")
                }
                .buttonStyle(Pressable())
            }
            nameField
            Note("החברים רואים רק את האימונים שלך, את היעד ואת הרצף. כסף, תקציב והוצאות לא יוצאים מהאייפון.")
            Button {
                isConfirmingLeave = true
            } label: {
                Text(friends.isOwner ? "סגירת הקבוצה" : "יציאה מהקבוצה")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Palette.error)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(.rect)
            }
            .buttonStyle(Pressable())
            .disabled(friends.isWorking)
        }
        .rise(0.34)
        invite
    }

    private func standings(_ standings: [Standing]) -> some View {
        VStack(spacing: 0) {
            ForEach(standings) { standing in
                StandingRow(standing: standing, contest: contest)
                if standing.id != standings.last?.id { RowDivider() }
            }
        }
        .card()
        .animation(.snappy, value: standings)
    }

    // MARK: Not in a group

    @ViewBuilder private var noGroup: some View {
        invite
        VStack(alignment: .leading, spacing: 16) {
            if friends.status == .closed {
                Note("הקבוצה נסגרה. אפשר ליצור קבוצה חדשה או להצטרף לקבוצה של חבר.")
            } else if friends.status == .failed {
                Note("לא הצלחנו להתחבר ל-iCloud. כדאי לבדוק את החיבור לאינטרנט ולמשוך למטה כדי לנסות שוב.")
            }
            Text("מתחרים עם חברים בשבוע: מי השלים את היעדים, מי ברצף הכי ארוך, מי רץ הכי הרבה ומי התאמן הכי הרבה.")
                .font(.callout)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(24)
        .card()
        .rise(0.2)

        if friends.pendingInvite == nil {
            TitledSection("קבוצה חדשה") {
                nameField
                MainButton("יצירת קבוצה", icon: "person.2") {
                    isTypingName = false
                    Task { await friends.makeGroup(ledger, now: now) }
                }
                .disabled(!friends.hasName || friends.isWorking)
                Note("אחרי שהקבוצה נוצרת, שולחים לחברים קישור. כדי להצטרף לקבוצה של חבר, פותחים את הקישור ששלח.")
            }
            .rise(0.28)
        }
        Note("החברים רואים רק את האימונים שלך, את היעד ואת הרצף. כסף, תקציב והוצאות לא יוצאים מהאייפון.")
            .rise(0.34)
    }

    /// A link to a group that was opened: a name first, then joining.
    @ViewBuilder private var invite: some View {
        if friends.pendingInvite != nil {
            VStack(alignment: .leading, spacing: 16) {
                Text("הוזמנת לקבוצת אימונים")
                    .font(.heading)
                    .foregroundStyle(Palette.ink)
                if friends.status.isGroup {
                    Text("אפשר להיות רק בקבוצה אחת, ולכן ההצטרפות תוציא אותך מהקבוצה הנוכחית.")
                        .font(.callout)
                        .foregroundStyle(Palette.muted)
                }
                nameField
                MainButton("הצטרפות", icon: "checkmark") {
                    isTypingName = false
                    Task { await friends.join(ledger, now: now) }
                }
                .disabled(!friends.hasName || friends.isWorking)
                Button("לא עכשיו") { friends.dropInvite() }
                    .font(.callout)
                    .foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .padding(24)
            .card()
            .rise(0.1)
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("השם שלך בקבוצה")
                .font(.footnote)
                .foregroundStyle(Palette.muted)
            TextField("למשל דני", text: $draftName)
                .font(.callout)
                .foregroundStyle(Palette.ink)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($isTypingName)
                .padding(.horizontal, 16)
                .frame(minHeight: 48)
                .background(Palette.track, in: .rect(cornerRadius: 16))
                .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Palette.line, lineWidth: 1) }
                .onChange(of: draftName) {
                    if draftName.count > SharedProgress.maxNameLength { draftName = String(draftName.prefix(SharedProgress.maxNameLength)) }
                    friends.name = draftName
                }
                .onSubmit {
                    if friends.status.isGroup { Task { await friends.sync(ledger, now: now) } }
                }
        }
    }

    // MARK: Other states

    private var noAccount: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("כדי להתחרות עם חברים, צריך להתחבר ל-iCloud.")
                .font(.callout.weight(.semibold))
                .foregroundStyle(Palette.ink)
            Text("בהגדרות של האייפון לוחצים על השם שלך למעלה ומתחברים. אחר כך חוזרים לכאן.")
                .font(.callout)
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(24)
        .card()
        .rise(0.2)
    }

    private var loading: some View {
        ProgressView()
            .tint(Palette.goldLight)
            .frame(maxWidth: .infinity, minHeight: 120)
            .accessibilityLabel("מתחבר ל-iCloud")
    }
}

private extension Friends.Status {
    var isGroup: Bool { if case .group = self { true } else { false } }
}

// MARK: - Rows

private struct StandingRow: View {
    let standing: Standing
    let contest: Contest

    var body: some View {
        HStack(spacing: 16) {
            Text(standing.place.map { "\($0)" } ?? "–")
                .font(.heading)
                .monospacedDigit()
                .foregroundStyle(standing.place == 1 ? Palette.goldLight : Palette.muted)
                .frame(minWidth: 32)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(standing.name)
                        .font(.callout.weight(standing.isMe ? .semibold : .regular))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                    if standing.isMe {
                        Text("אני")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Palette.goldInk)
                            .padding(.horizontal, 8)
                            .background(Palette.goldFill, in: .capsule)
                    }
                }
                if contest == .goals, let share = standing.value {
                    GeometryReader { area in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Palette.track)
                            Capsule().fill(Palette.goldFill).frame(width: max(8, area.size.width * share))
                        }
                    }
                    .frame(height: 8)
                    .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(contest.text(for: standing.value))
                .font(.callout.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(standing.value == nil ? Palette.muted : Palette.ink)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(standing.isMe ? Palette.chosen : Color.clear)
        .accessibilityElement(children: .combine)
    }
}

private struct FeedRow: View {
    let item: FeedItem
    let weeks: WeekCalendar

    var body: some View {
        HStack(spacing: 16) {
            KindIcon(kind: item.workout.kind)
            VStack(alignment: .leading, spacing: 2) {
                // Verbatim: as a format, the name and the workout are each set apart and read left to right.
                Text(verbatim: "\(item.isMe ? "אני" : item.name) · \(what)")
                    .font(.callout)
                    .foregroundStyle(Palette.ink)
                Text(weeks.fullDay(item.workout.startedAt))
                    .font(.footnote)
                    .foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if item.completesGoals {
                Label("היעד הושלם", systemImage: "checkmark.seal.fill")
                    .labelStyle(.iconOnly)
                    .font(.system(size: 20))
                    .foregroundStyle(Palette.goldLight)
                    .accessibilityLabel("עם האימון הזה היעד של השבוע הושלם")
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .accessibilityElement(children: .combine)
    }

    private var what: String {
        switch item.workout.kind {
        case .run: item.workout.distanceMeters.map { "ריצה של \(kilometers($0))" } ?? "ריצה"
        case .strength: "אימון כוח"
        }
    }
}

// MARK: - Texts

extension Contest {
    /// "ב\(title)" follows "מתוך 4".
    var title: String {
        switch self {
        case .goals: "יעדים"
        case .streak: "רצף"
        case .distance: "קילומטרים"
        case .workouts: "אימונים"
        }
    }

    var pickerTitle: LocalizedStringKey {
        switch self {
        case .goals: "יעדים"
        case .streak: "רצף"
        case .distance: "ק״מ"
        case .workouts: "אימונים"
        }
    }

    func text(for value: Double?) -> String {
        guard let value else { return "אין יעד" }
        switch self {
        case .goals: return value.formatted(.percent.precision(.fractionLength(0)).locale(.app))
        case .streak: return value == 1 ? "שבוע אחד" : "\(Int(value)) שבועות"
        case .distance: return kilometers(Int(value))
        case .workouts: return value == 1 ? "אימון אחד" : "\(Int(value)) אימונים"
        }
    }
}
