import SwiftUI
import UIKit

// MARK: - أدوات مساعدة

func fmt(_ v: Double) -> String {
    Digits.s(v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v))
}

func minutesNow() -> Int {
    let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
    return (c.hour ?? 0) * 60 + (c.minute ?? 0)
}

/// ألوان الأدوية (لون مميز لكل دواء)
enum MedPalette {
    static let hexes: [UInt32] = [0xF5A524, 0x12A594, 0xE5484D, 0x3E63DD,
                                  0x8E4EC6, 0x30A46C, 0xE54666, 0x0091FF]

    static func color(_ i: Int) -> Color {
        let n = hexes.count
        return Color(UIColor(hex: hexes[((i % n) + n) % n]))
    }
}

// MARK: - شكل الدواء

enum MedForm: String, CaseIterable, Codable, Identifiable {
    case tablet, capsule, liquid, injection

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tablet: return "حبة عادية"
        case .capsule: return "كبسولة"
        case .liquid: return "قطرات / شراب"
        case .injection: return "حقنة"
        }
    }

    var icon: String {
        switch self {
        case .tablet: return "pills.fill"
        case .capsule: return "capsule.fill"
        case .liquid: return "drop.fill"
        case .injection: return "syringe.fill"
        }
    }

    var stockUnit: String {
        switch self {
        case .tablet: return "حبة"
        case .capsule: return "كبسولة"
        case .liquid: return "مل"
        case .injection: return "حقنة"
        }
    }

    var step: Double { self == .injection ? 1 : 0.5 }

    func text(_ q: Double) -> String {
        switch self {
        case .tablet: return countable(q, "حبة", "حبتين", "حبات")
        case .capsule: return countable(q, "كبسولة", "كبسولتين", "كبسولات")
        case .injection: return countable(q, "حقنة", "حقنتين", "حقن")
        case .liquid: return "\(fmt(q)) مل"
        }
    }

    private func countable(_ q: Double, _ one: String, _ two: String, _ few: String) -> String {
        let w = Int(q.rounded(.down))
        let half = q - Double(w) >= 0.5
        if w == 0 { return "نصف \(one)" }
        let base = w == 1 ? one : (w == 2 ? two : (w <= 10 ? "\(Digits.n(w)) \(few)" : "\(Digits.n(w)) \(one)"))
        return half ? "\(base) ونصف" : base
    }
}

// MARK: - علاقة الوجبة

enum MealRelation: String, CaseIterable, Codable, Identifiable {
    case unspecified, onEmpty, beforeMeal, withMeal, afterMeal, beforeSleep

    var id: String { rawValue }

    var title: String {
        switch self {
        case .unspecified: return "بدون تحديد"
        case .onEmpty: return "على الريق"
        case .beforeMeal: return "قبل الطعام"
        case .withMeal: return "وسط الوجبة"
        case .afterMeal: return "بعد الطعام"
        case .beforeSleep: return "قبل النوم"
        }
    }
}

// MARK: - الأوقات

enum Period {
    case morning, afternoon, evening, night

    var title: String {
        switch self {
        case .morning: return "الصباح"
        case .afternoon: return "بعد الظهر"
        case .evening: return "المساء"
        case .night: return "الليل"
        }
    }

    var icon: String {
        switch self {
        case .morning: return "sunrise.fill"
        case .afternoon: return "sun.max.fill"
        case .evening: return "sunset.fill"
        case .night: return "moon.stars.fill"
        }
    }

    var color: Color {
        switch self {
        case .morning: return .orange
        case .afternoon: return .teal
        case .evening: return .indigo
        case .night: return .purple
        }
    }
}

struct DoseTime: Codable, Hashable, Comparable, Identifiable {
    var hour: Int
    var minute: Int

    var id: Int { hour * 60 + minute }
    var minutes: Int { hour * 60 + minute }

    static func < (a: DoseTime, b: DoseTime) -> Bool { a.minutes < b.minutes }

    var label: String {
        let h = hour % 12 == 0 ? 12 : hour % 12
        return Digits.s(String(format: "%d:%02d", h, minute)) + (hour < 12 ? " صباحاً" : " مساءً")
    }

    var period: Period {
        switch hour {
        case 4..<12: return .morning
        case 12..<17: return .afternoon
        case 17..<21: return .evening
        default: return .night
        }
    }
}

// MARK: - الدواء

struct Medication: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String = ""
    var form: MedForm = .tablet
    var dose: Double = 1
    var meal: MealRelation = .unspecified
    var times: [DoseTime] = []
    var note: String = ""
    var tracksStock: Bool = false
    var stock: Double = 0
    var lowStockAt: Double = 5
    var paused: Bool = false
    var endDate: Date? = nil
    var colorIndex: Int = 0

    enum CodingKeys: String, CodingKey {
        case id, name, form, dose, meal, times, note, tracksStock, stock, lowStockAt
        case paused, endDate, colorIndex
    }

    static func blank(colorIndex: Int = 0) -> Medication {
        var m = Medication()
        m.times = [DoseTime(hour: 8, minute: 0)]
        m.colorIndex = colorIndex
        return m
    }

    var color: Color { MedPalette.color(colorIndex) }

    var sortedSlots: [DoseTime] { times.sorted() }

    var doseText: String { form.text(dose) }

    var frequencyText: String {
        switch times.count {
        case 0: return "بدون مواعيد"
        case 1: return "مرة يومياً"
        case 2: return "مرتين يومياً"
        default: return "\(Digits.n(times.count)) مرات يومياً"
        }
    }

    var isLow: Bool { tracksStock && stock <= lowStockAt }

    var stockText: String { "\(fmt(stock)) \(form.stockUnit)" }

    /// كم يوم يكفي المخزون تقريباً
    var daysLeft: Int? {
        let perDay = dose * Double(times.count)
        guard tracksStock, perDay > 0 else { return nil }
        return Int(stock / perDay)
    }

    /// هل الدواء فعّال في هذا اليوم؟ (مو موقوف ولا انتهت مدته)
    func isActive(on date: Date) -> Bool {
        if paused { return false }
        if let e = endDate {
            let cal = Calendar.current
            return cal.startOfDay(for: e) >= cal.startOfDay(for: date)
        }
        return true
    }

    /// الأيام المتبقية في مدة العلاج (تشمل اليوم)
    var courseDaysLeft: Int? {
        guard let e = endDate else { return nil }
        let cal = Calendar.current
        let d = cal.dateComponents([.day], from: cal.startOfDay(for: Date()),
                                   to: cal.startOfDay(for: e)).day ?? 0
        return max(0, d + 1)
    }
}

// قراءة مرنة: الحقول الجديدة ما تخرب بيانات النسخ القديمة
extension Medication {
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        form = try c.decodeIfPresent(MedForm.self, forKey: .form) ?? .tablet
        dose = try c.decodeIfPresent(Double.self, forKey: .dose) ?? 1
        meal = try c.decodeIfPresent(MealRelation.self, forKey: .meal) ?? .unspecified
        times = try c.decodeIfPresent([DoseTime].self, forKey: .times) ?? []
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        tracksStock = try c.decodeIfPresent(Bool.self, forKey: .tracksStock) ?? false
        stock = try c.decodeIfPresent(Double.self, forKey: .stock) ?? 0
        lowStockAt = try c.decodeIfPresent(Double.self, forKey: .lowStockAt) ?? 5
        paused = try c.decodeIfPresent(Bool.self, forKey: .paused) ?? false
        endDate = try c.decodeIfPresent(Date.self, forKey: .endDate)
        colorIndex = try c.decodeIfPresent(Int.self, forKey: .colorIndex) ?? 0
    }
}
