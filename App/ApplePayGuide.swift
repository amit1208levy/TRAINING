import SwiftUI

/// How to connect Apple Pay. An app can't see payments by itself, so everyone
/// sets up an automation in Shortcuts once.
struct ApplePayGuide: View {
    /// When the last payment arrived, if any did.
    let lastPayment: String?

    @Environment(\.openURL) private var openURL

    private let app = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? ""

    private var steps: [LocalizedStringKey] {
        let fields: LocalizedStringKey = "בשדה **סכום** בוחרים **קלט הקיצור** (Shortcut Input), לוחצים עליו ובוחרים **Amount**. בשדה **שם העסק** עושים אותו דבר ובוחרים **Merchant**."
        if #available(iOS 27.0, *) {
            return [
                "באפליקציית **קיצורים** לוחצים על **+** ליצירת קיצור חדש.",
                "עוברים אל **אוטומציה** (Automation), בוחרים **Wallet** ואת הכרטיסים שאיתם משלמים.",
                "מוסיפים לקיצור את הפעולה **רישום הוצאה** של \(app).",
                fields,
                "תחת **פרטיות** (Privacy) מפעילים את **Allow Running When Locked**, כדי שהתשלום יירשם בלי לבקש אישור.",
            ]
        }
        return [
            "באפליקציית **קיצורים** עוברים אל **אוטומציה** (Automation) ולוחצים על **+**.",
            "בוחרים **Wallet** (ב-iOS 17 ו-18 זה נקרא Transaction), ואת הכרטיסים שאיתם משלמים.",
            "בוחרים **הפעלה מיידית** (Run Immediately), כדי שהתשלום יירשם בלי לבקש אישור.",
            "יוצרים אוטומציה ריקה ומוסיפים את הפעולה **רישום הוצאה** של \(app).",
            fields,
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let lastPayment {
                    HStack(spacing: 10) {
                        PulseDot()
                        Text("מחובר. התשלום האחרון נרשם ב\(lastPayment).")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.subheadline)
                    .foregroundStyle(Palette.sage)
                    .padding(14)
                    .card(Palette.olive, edge: Palette.sage.opacity(0.14))
                    .rise()
                }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(steps.indices, id: \.self) { index in
                        if index > 0 { RowDivider(inset: 54) }
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(verbatim: "\(index + 1)")
                                .font(.serif(16, relativeTo: .body))
                                .foregroundStyle(Palette.goldInk)
                                .frame(width: 28, height: 28)
                                .background(Palette.goldFill, in: .circle)
                            Text(steps[index])
                                .font(.subheadline)
                                .foregroundStyle(Palette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(14)
                    }
                }
                .card()
                .rise(0.06)
                Note("השמות באייפון שלך יכולים להיות קצת שונים. אחרי התשלום הבא בחנות, הוא יופיע במסך ההוצאות.")
                    .rise(0.1)
                MainButton("פתיחת קיצורים", icon: "arrow.up.forward.app") {
                    if let url = URL(string: "shortcuts://") { openURL(url) }
                }
                .padding(.top, 4)
                .rise(0.14)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .bottomBarInset()
        .background(Palette.page)
        .navigationTitle("חיבור ל-Apple Pay")
        .navigationBarTitleDisplayMode(.inline)
    }
}
