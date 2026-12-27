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
        List {
            if let lastPayment {
                Section {
                    Label("מחובר. התשלום האחרון נרשם ב\(lastPayment).", systemImage: "checkmark")
                }
            }
            Section {
                ForEach(steps.indices, id: \.self) { index in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(verbatim: "\(index + 1)")
                            .fontWeight(.semibold)
                            .foregroundStyle(.secondary)
                        Text(steps[index])
                    }
                }
            } footer: {
                Text("השמות באייפון שלך יכולים להיות קצת שונים. אחרי התשלום הבא בחנות, הוא יופיע במסך ההוצאות.")
            }
            Section {
                Button("פתיחת קיצורים", systemImage: "arrow.up.forward.app") {
                    if let url = URL(string: "shortcuts://") { openURL(url) }
                }
            }
        }
        .bottomBarInset()
        .navigationTitle("חיבור ל-Apple Pay")
        .navigationBarTitleDisplayMode(.inline)
    }
}
