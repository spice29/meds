import SwiftUI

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
        return Digits.s("\(c.day ?? 0)-\(c.month ?? 0)-\(c.year ?? 0)م")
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
