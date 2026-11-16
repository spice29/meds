import SwiftUI
import UIKit

// MARK: - الأرقام (هندية ١٢٣ أو إنجليزية 123 حسب الإعدادات)

enum Digits {
    static var arabic = true

    private static let map: [Character: Character] = [
        "0": "٠", "1": "١", "2": "٢", "3": "٣", "4": "٤",
        "5": "٥", "6": "٦", "7": "٧", "8": "٨", "9": "٩"
    ]

    static func s(_ str: String) -> String {
        guard arabic else { return str }
        return String(str.map { map[$0] ?? $0 })
    }

    static func n(_ v: Int) -> String { s(String(v)) }
}

/// المدة بصيغة: 17 س 41 د
func durationText(_ m: Int) -> String {
    if m < 1 { return "أقل من دقيقة" }
    let h = m / 60
    let r = m % 60
    if h == 0 { return Digits.s("\(r) د") }
    if r == 0 { return Digits.s("\(h) س") }
    return Digits.s("\(h) س \(r) د")
}

/// الترتيب بالكلمات: الأول، الثاني، الثالث...
func dayOrdinal(_ n: Int) -> String {
    let w = ["", "الأول", "الثاني", "الثالث", "الرابع", "الخامس", "السادس", "السابع", "الثامن",
             "التاسع", "العاشر", "الحادي عشر", "الثاني عشر", "الثالث عشر", "الرابع عشر",
             "الخامس عشر", "السادس عشر", "السابع عشر", "الثامن عشر", "التاسع عشر", "العشرون",
             "الحادي والعشرون", "الثاني والعشرون", "الثالث والعشرون", "الرابع والعشرون",
             "الخامس والعشرون", "السادس والعشرون", "السابع والعشرون", "الثامن والعشرون",
             "التاسع والعشرون", "الثلاثون"]
    return (n >= 1 && n < w.count) ? w[n] : Digits.n(n)
}

// MARK: - التاريخ الميلادي والهجري

enum DateText {
    static func weekday(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ar")
        f.dateFormat = "EEEE"
        return f.string(from: d)
    }

    static func gregorian(_ d: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.day, .month, .year], from: d)
        return Digits.s("\(c.day ?? 0)-\(c.month ?? 0)-\(c.year ?? 0)")
    }

    /// التقويم الهجري (أم القرى) مع إمكانية تقديم أو تأخير يوم
    static func hijri(_ d: Date, offset: Int) -> String {
        let shifted = Calendar.current.date(byAdding: .day, value: offset, to: d) ?? d
        let c = Calendar(identifier: .islamicUmmAlQura).dateComponents([.day, .month, .year], from: shifted)
        return Digits.s("\(c.day ?? 0)-\(c.month ?? 0)-\(c.year ?? 0)هـ")
    }
}

// MARK: - عبارات لطيفة (تتغير كل يوم)

enum Phrases {
    static let list = [
        "الله يعطيك العافية 🌿",
        "سلامتك وسلامة أحبابك 🤍",
        "التزامك اليوم يفرّحني 👏",
        "خطوة خطوة وتصير أحسن 💪",
        "صحتك تاج على راسك 👑",
        "لا تنسى تشرب موية 💧",
        "دعواتي لك بالصحة والعافية 🤲",
        "كل يوم تلتزم فيه هو إنجاز ⭐️"
    ]

    static func today() -> String {
        let d = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 0
        return list[d % list.count]
    }
}

// MARK: - احتفال خفيف لما تكمل اليوم

struct ConfettiView: View {
    struct Piece: Identifiable {
        let id = UUID()
        let x: CGFloat
        let delay: Double
        let dur: Double
        let emoji: String
        let size: CGFloat
    }

    @State private var pieces: [Piece] = (0..<26).map { _ in
        Piece(x: CGFloat.random(in: 0...1),
              delay: Double.random(in: 0...0.8),
              dur: Double.random(in: 1.6...2.6),
              emoji: ["🎉", "✨", "💙", "💚", "⭐️", "🎊"].randomElement() ?? "🎉",
              size: CGFloat.random(in: 18...30))
    }
    @State private var fall = false

    var body: some View {
        GeometryReader { geo in
            ForEach(pieces) { p in
                Text(p.emoji)
                    .font(.system(size: p.size))
                    .position(x: p.x * geo.size.width,
                              y: fall ? geo.size.height + 40 : -40)
                    .animation(.easeIn(duration: p.dur).delay(p.delay), value: fall)
            }
        }
        .allowsHitTesting(false)
        .onAppear { fall = true }
    }
}


// MARK: - الوقت بالكلمات: صباحاً / مساءً (بدون ص أو م)

func timeText(_ d: Date) -> String {
    let c = Calendar.current.dateComponents([.hour, .minute], from: d)
    let h = c.hour ?? 0
    let m = c.minute ?? 0
    let h12 = h % 12 == 0 ? 12 : h % 12
    return Digits.s(String(format: "%d:%02d", h12, m)) + (h < 12 ? " صباحاً" : " مساءً")
}

func dateTimeText(_ d: Date) -> String {
    "\(DateText.gregorian(d)) \(timeText(d))"
}

/// يحوّل الأرقام الهندية (٠-٩) والفاصلة العربية لأرقام إنجليزية عشان نقرأ الأرقام المكتوبة
func normalizeDigits(_ s: String) -> String {
    let map: [Character: Character] = [
        "٠": "0", "١": "1", "٢": "2", "٣": "3", "٤": "4",
        "٥": "5", "٦": "6", "٧": "7", "٨": "8", "٩": "9",
        "٫": ".", "،": ".", ",": "."
    ]
    return String(s.map { map[$0] ?? $0 })
}

// MARK: - اختيار الوقت بصباحاً / مساءً

struct TimeOfDayPicker: View {
    @Binding var hour: Int
    @Binding var minute: Int

    private var h12: Int { hour % 12 == 0 ? 12 : hour % 12 }
    private var isPM: Bool { hour >= 12 }

    var body: some View {
        HStack(spacing: 4) {
            Picker("", selection: Binding(get: { h12 },
                                          set: { hour = ($0 % 12) + (isPM ? 12 : 0) })) {
                ForEach(1...12, id: \.self) { Text(Digits.n($0)).tag($0) }
            }
            .pickerStyle(.menu)

            Text(":")

            Picker("", selection: $minute) {
                ForEach(0..<60, id: \.self) { Text(Digits.s(String(format: "%02d", $0))).tag($0) }
            }
            .pickerStyle(.menu)

            Picker("", selection: Binding(get: { isPM },
                                          set: { hour = (hour % 12) + ($0 ? 12 : 0) })) {
                Text("صباحاً").tag(false)
                Text("مساءً").tag(true)
            }
            .pickerStyle(.menu)
        }
    }
}

// MARK: - حقل رقمي (تكتب الرقم بالكيبورد)

struct NumberField: View {
    let placeholder: String
    @Binding var value: Double
    @State private var text = ""

    private func plain(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
    }

    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .frame(minWidth: 60, maxWidth: 110)
            .onAppear { text = plain(value) }
            .onChange(of: text) { t in
                if let v = Double(normalizeDigits(t)) {
                    value = max(0, v)
                } else if t.isEmpty {
                    value = 0
                }
            }
            .onChange(of: value) { v in
                if Double(normalizeDigits(text)) != v { text = plain(v) }
            }
    }
}

// MARK: - الكيبورد: يختفي بالضغط خارج المربعات، وزر إخفاء فوق الكيبورد

private final class TapDelegate: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldReceive touch: UITouch) -> Bool {
        var v: UIView? = touch.view
        while let view = v {
            if view is UITextField || view is UITextView { return false }
            v = view.superview
        }
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }
}

enum KeyboardHelper {
    private static let delegate = TapDelegate()
    private static var installed = false

    /// يركّب مستمع ضغط على نافذة التطبيق: أي ضغطة خارج مربع نصي تخفي الكيبورد
    static func install() {
        guard !installed else { return }
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        guard let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first else { return }
        let tap = UITapGestureRecognizer(target: window, action: #selector(UIView.endEditing(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = delegate
        window.addGestureRecognizer(tap)
        installed = true
    }
}

func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                    to: nil, from: nil, for: nil)
}

extension View {
    /// زر "إخفاء الكيبورد" فوق الكيبورد + إخفاؤه عند تمرير الصفحة
    func keyboardTools() -> some View {
        self
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("إخفاء الكيبورد") { hideKeyboard() }
                }
            }
    }
}
