import Foundation

struct DoseGroup: Identifiable {
    let time: DoseTime
    let meds: [Medication]
    var id: Int { time.id }
}

struct PRNConfig: Codable, Equatable {
    /// تشغيل/إيقاف المسكّن بالكامل (الجديد يبدأ مقفل، والقديم يبقى شغّال)
    var enabled: Bool = false
    var name: String = "المسكّن"
    var form: MedForm = .tablet
    var dose: Double = 1
    var intervalMinutes: Int = 240
    var maxPerDay: Int = 0          // 0 = بدون حد
    var courseDays: Int = 0         // 0 = بدون مدة محددة
    var startDate: Date? = nil
    var note: String = ""
    var askPain: Bool = false
    var tracksStock: Bool = false
    var stock: Double = 0

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "المسكّن"
        form = try c.decodeIfPresent(MedForm.self, forKey: .form) ?? .tablet
        dose = try c.decodeIfPresent(Double.self, forKey: .dose) ?? 1
        intervalMinutes = try c.decodeIfPresent(Int.self, forKey: .intervalMinutes) ?? 240
        maxPerDay = try c.decodeIfPresent(Int.self, forKey: .maxPerDay) ?? 0
        courseDays = try c.decodeIfPresent(Int.self, forKey: .courseDays) ?? 0
        startDate = try c.decodeIfPresent(Date.self, forKey: .startDate)
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        askPain = try c.decodeIfPresent(Bool.self, forKey: .askPain) ?? false
        tracksStock = try c.decodeIfPresent(Bool.self, forKey: .tracksStock) ?? false
        stock = try c.decodeIfPresent(Double.self, forKey: .stock) ?? 0
    }

    var doseText: String { form.text(dose) }

    /// رقم اليوم في مدة الاستخدام (1 = اليوم الأول)
    var courseDay: Int? {
        guard courseDays > 0, let s = startDate else { return nil }
        let cal = Calendar.current
        let d = cal.dateComponents([.day], from: cal.startOfDay(for: s),
                                   to: cal.startOfDay(for: Date())).day ?? 0
        return d + 1
    }

    var courseEnded: Bool {
        if let d = courseDay { return d > courseDays }
        return false
    }
}

enum PRNResult {
    case logged
    case tooSoon(minutes: Int)
    case limitReached
    case courseEnded
}

@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published private(set) var meds: [Medication] = []
    /// مفتاح اليوم -> الجرعات المأخوذة ("medID|timeID")
    @Published private(set) var log: [String: Set<String>] = [:]
    /// مفتاح اليوم -> إجمالي جرعات ذاك اليوم (للسجل)
    @Published private(set) var totals: [String: Int] = [:]
    /// مفتاح اليوم -> (رقم الوقت -> لحظة التأكيد)
    @Published private(set) var confirms: [String: [String: Double]] = [:]
    /// مفتاح اليوم -> لحظة تأكيد إتمام اليوم
    @Published private(set) var dayConfirmed: [String: Double] = [:]
    /// مفتاح اليوم -> (جرعة -> وقت الأخذ الفعلي)
    @Published private(set) var takenAt: [String: [String: Double]] = [:]
    /// مفتاح اليوم -> الأوقات المتخطّاة
    @Published private(set) var skipped: [String: [Int]] = [:]
    /// مفتاح اليوم -> أوقات أخذ المسكّن (عند الحاجة)
    @Published private(set) var prnLog: [String: [Double]] = [:]
    @Published private(set) var prn = PRNConfig()
    /// مفتاح اليوم -> (وقت الجرعة -> درجة الألم)
    @Published private(set) var prnPain: [String: [String: Int]] = [:]

    private struct Saved: Codable {
        var meds: [Medication]
        var log: [String: Set<String>]
        var totals: [String: Int]
        var confirms: [String: [String: Double]]?
        var dayConfirmed: [String: Double]?
        var takenAt: [String: [String: Double]]?
        var skipped: [String: [Int]]?
        var prnLog: [String: [Double]]?
        var prn: PRNConfig?
        var prnPain: [String: [String: Int]]?
    }

    private let storeKey = "jorati.v2"

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func key(for date: Date) -> String { dayFormatter.string(from: date) }

    // MARK: - اليوم المنطقي (يبدأ حسب إعداد "بداية اليوم")

    private var dayStartMinutes: Int { SettingsStore.shared.value.dayStartHour * 60 }

    private func logicalDate(_ d: Date = Date()) -> Date {
        Calendar.current.date(byAdding: .minute, value: -dayStartMinutes, to: d) ?? d
    }

    private var todayKey: String { Self.key(for: logicalDate()) }

    /// ترتيب الوقت داخل اليوم المنطقي (0 = بداية اليوم)
    func lm(_ minutes: Int) -> Int {
        (((minutes - dayStartMinutes) % 1440) + 1440) % 1440
    }

    var nowLM: Int { lm(minutesNow()) }

    private init() {
        if let data = UserDefaults.standard.data(forKey: storeKey),
           let s = try? JSONDecoder().decode(Saved.self, from: data) {
            meds = s.meds
            log = s.log
            totals = s.totals
            confirms = s.confirms ?? [:]
            dayConfirmed = s.dayConfirmed ?? [:]
            takenAt = s.takenAt ?? [:]
            skipped = s.skipped ?? [:]
            prnLog = s.prnLog ?? [:]
            prn = s.prn ?? PRNConfig()
            prnPain = s.prnPain ?? [:]
        } else {
            meds = Self.seed
            persist()
        }
    }

    // MARK: - الجدول

    var activeMeds: [Medication] {
        let d = logicalDate()
        return meds.filter { $0.isActive(on: d) }
    }

    private func makeGroups(_ list: [Medication]) -> [DoseGroup] {
        var dict: [DoseTime: [Medication]] = [:]
        for m in list {
            for t in m.times { dict[t, default: []].append(m) }
        }
        let keys = dict.keys.sorted { lm($0.minutes) < lm($1.minutes) }
        return keys.map { DoseGroup(time: $0, meds: dict[$0] ?? []) }
    }

    var schedule: [DoseGroup] { makeGroups(activeMeds) }

    var tomorrowSchedule: [DoseGroup] {
        let tmr = Calendar.current.date(byAdding: .day, value: 1, to: logicalDate()) ?? Date()
        return makeGroups(meds.filter { $0.isActive(on: tmr) })
    }

    /// بعد كم دقيقة تبدأ جرعة معيّنة غداً
    func minutesUntilTomorrow(_ t: DoseTime) -> Int {
        (1440 - nowLM) + lm(t.minutes)
    }

    private func key(_ med: Medication, _ time: DoseTime) -> String {
        "\(med.id.uuidString)|\(time.id)"
    }

    func isTaken(_ med: Medication, _ time: DoseTime) -> Bool {
        log[todayKey]?.contains(key(med, time)) ?? false
    }

    func takenDate(_ med: Medication, _ time: DoseTime) -> Date? {
        if let t = takenAt[todayKey]?[key(med, time)] { return Date(timeIntervalSince1970: t) }
        return nil
    }

    var totalToday: Int { activeMeds.reduce(0) { $0 + $1.times.count } }

    var doneToday: Int {
        var n = 0
        for g in schedule {
            for m in g.meds where isTaken(m, g.time) { n += 1 }
        }
        return n
    }

    var lowStockMeds: [Medication] { meds.filter { !$0.paused && $0.isLow } }

    func isLate(_ t: DoseTime) -> Bool { lm(t.minutes) <= nowLM }
    func isMissed(_ t: DoseTime) -> Bool { lm(t.minutes) + 45 < nowLM }
    func minutesUntil(_ t: DoseTime) -> Int { lm(t.minutes) - nowLM }

    /// أول وقت لسه ما انحسم (ما انأكد ولا انتخطى)
    var heroGroup: DoseGroup? {
        schedule.first { g in !isSlotConfirmed(g.id) && !isSkipped(g.id) }
    }

    var nextPendingTimeId: Int? {
        for g in schedule {
            let pending = g.meds.contains { !isTaken($0, g.time) }
            if pending && !isSkipped(g.id) && lm(g.time.minutes) + 60 >= nowLM { return g.id }
        }
        return nil
    }

    func summary(daysAgo i: Int) -> (done: Int, total: Int?) {
        let d = Calendar.current.date(byAdding: .day, value: -i, to: logicalDate()) ?? Date()
        let k = Self.key(for: d)
        let done = i == 0 ? doneToday : (log[k]?.count ?? 0)
        let total = i == 0 ? totalToday : totals[k]
        return (done, (total ?? 0) == 0 ? nil : total)
    }

    /// مفتاح يوم سابق (للتحليلات)
    func dayKey(daysAgo i: Int) -> String {
        Self.key(for: Calendar.current.date(byAdding: .day, value: -i, to: logicalDate()) ?? Date())
    }

    func dayConfirmedDate(daysAgo i: Int) -> Date? {
        let d = Calendar.current.date(byAdding: .day, value: -i, to: logicalDate()) ?? Date()
        if let t = dayConfirmed[Self.key(for: d)] { return Date(timeIntervalSince1970: t) }
        return nil
    }

    func refresh() { objectWillChange.send() }

    func appBecameActive() {
        refresh()
        refreshEndOfDay()
        NotificationManager.shared.reschedule(activeMeds)
        refreshPrnReminder()
    }

    func refreshEndOfDay() {
        NotificationManager.shared.scheduleEndOfDay(todayDone: isDayConfirmed || totalToday == 0,
                                                    hasMeds: !activeMeds.isEmpty)
    }

    // MARK: - الحذف الكامل

    /// يحذف كل الأدوية ويصفّر سجل اليوم فقط. السجل القديم والمسكّن والإعدادات تبقى.
    func deleteAllMeds() {
        meds = []
        MedPhotos.shared.deleteAll()
        let k = todayKey
        log[k] = nil
        takenAt[k] = nil
        confirms[k] = nil
        dayConfirmed[k] = nil
        skipped[k] = nil
        totals[k] = nil
        persist()
        NotificationManager.shared.reschedule([])
        refreshEndOfDay()
        refreshPrnReminder()
    }

    /// يرجّع التطبيق كأنه جديد: أدوية، سجل، مسكّن، إعدادات، وكل التنبيهات. يحفظ الحالة الفاضية عشان ما ترجع الأدوية التجريبية.
    func factoryReset() {
        meds = []
        MedPhotos.shared.deleteAll()
        log = [:]
        totals = [:]
        confirms = [:]
        dayConfirmed = [:]
        takenAt = [:]
        skipped = [:]
        prnLog = [:]
        prnPain = [:]
        prn = PRNConfig()
        persist()
        NotificationManager.shared.cancelAll()
        SettingsStore.shared.resetToDefaults()
        refreshEndOfDay()
    }

    // MARK: - التأكيدات

    func slotConfirmDate(_ timeId: Int) -> Date? {
        if let t = confirms[todayKey]?[String(timeId)] { return Date(timeIntervalSince1970: t) }
        return nil
    }

    func isSlotConfirmed(_ timeId: Int) -> Bool { slotConfirmDate(timeId) != nil }

    var dayConfirmDate: Date? {
        if let t = dayConfirmed[todayKey] { return Date(timeIntervalSince1970: t) }
        return nil
    }

    var isDayConfirmed: Bool { dayConfirmDate != nil }

    func isSkipped(_ timeId: Int) -> Bool { skipped[todayKey]?.contains(timeId) ?? false }

    func isLocked(_ timeId: Int) -> Bool {
        guard SettingsStore.shared.value.lockConfirmed else { return false }
        return isDayConfirmed || isSlotConfirmed(timeId)
    }

    func isSlotComplete(_ g: DoseGroup) -> Bool {
        g.meds.allSatisfy { isTaken($0, g.time) }
    }

    /// تقدر تأكد اليوم لما كل وقت يكون مكتمل أو متخطّى
    var canConfirmDay: Bool {
        guard totalToday > 0 else { return false }
        return schedule.allSatisfy { isSlotComplete($0) || isSkipped($0.id) }
    }

    func confirmSlot(_ timeId: Int) {
        guard let g = schedule.first(where: { $0.id == timeId }), isSlotComplete(g) else { return }
        confirms[todayKey, default: [:]][String(timeId)] = Date().timeIntervalSince1970
        persist()
    }

    func undoConfirmSlot(_ timeId: Int) {
        confirms[todayKey]?[String(timeId)] = nil
        dayConfirmed[todayKey] = nil
        persist()
        refreshEndOfDay()
    }

    func skipSlot(_ timeId: Int) {
        var a = skipped[todayKey] ?? []
        if !a.contains(timeId) { a.append(timeId) }
        skipped[todayKey] = a
        persist()
    }

    func unskipSlot(_ timeId: Int) {
        skipped[todayKey]?.removeAll { $0 == timeId }
        dayConfirmed[todayKey] = nil
        persist()
        refreshEndOfDay()
    }

    func confirmDay() {
        guard canConfirmDay else { return }
        let now = Date().timeIntervalSince1970
        for g in schedule where !isSlotConfirmed(g.id) && !isSkipped(g.id) {
            confirms[todayKey, default: [:]][String(g.id)] = now
        }
        dayConfirmed[todayKey] = now
        persist()
        refreshEndOfDay()
    }

    func confirmDayIfComplete() { confirmDay() }

    func undoConfirmDay() {
        dayConfirmed[todayKey] = nil
        persist()
        refreshEndOfDay()
    }

    // MARK: - أخذ الجرعات

    func toggle(_ med: Medication, _ time: DoseTime) {
        guard !isLocked(time.id), !isSkipped(time.id) else { return }
        guard let i = meds.firstIndex(where: { $0.id == med.id }) else { return }
        let k = key(med, time)
        var s = log[todayKey] ?? []
        if s.contains(k) {
            s.remove(k)
            takenAt[todayKey]?[k] = nil
            if meds[i].tracksStock { meds[i].stock += meds[i].dose }
            confirms[todayKey]?[String(time.id)] = nil
        } else {
            s.insert(k)
            takenAt[todayKey, default: [:]][k] = Date().timeIntervalSince1970
            consume(i)
        }
        log[todayKey] = s
        if !canConfirmDay { dayConfirmed[todayKey] = nil }
        persist()
    }

    /// زر "أخذتها كلها" في البطاقة الرئيسية
    func takeAll(_ timeId: Int) {
        markTaken(timeId: timeId, confirm: false)
    }

    /// زر "أخذتها" في إشعار الجرعة: يعلّم كل أدوية الوقت ويؤكده
    func markDosesTaken(timeId: Int) {
        if isSlotConfirmed(timeId) { return }
        markTaken(timeId: timeId, confirm: true)
    }

    private func markTaken(timeId: Int, confirm: Bool) {
        var s = log[todayKey] ?? []
        let now = Date().timeIntervalSince1970
        for i in meds.indices {
            guard meds[i].isActive(on: logicalDate()),
                  let t = meds[i].times.first(where: { $0.id == timeId }) else { continue }
            let k = key(meds[i], t)
            if !s.contains(k) {
                s.insert(k)
                takenAt[todayKey, default: [:]][k] = now
                consume(i)
            }
        }
        log[todayKey] = s
        if confirm { confirms[todayKey, default: [:]][String(timeId)] = now }
        persist()
    }

    private func consume(_ i: Int) {
        guard meds[i].tracksStock else { return }
        let wasLow = meds[i].isLow
        meds[i].stock = max(0, meds[i].stock - meds[i].dose)
        if !wasLow && meds[i].isLow {
            NotificationManager.shared.notifyLowStock(meds[i])
        }
    }

    // MARK: - إدارة الأدوية

    func upsert(_ med: Medication) {
        var m = med
        m.times = Array(Set(m.times)).sorted()
        if let i = meds.firstIndex(where: { $0.id == m.id }) {
            meds[i] = m
        } else {
            meds.append(m)
        }
        pruneToday()
        persist()
        NotificationManager.shared.reschedule(activeMeds)
    }

    func setPaused(_ id: UUID, _ paused: Bool) {
        guard let i = meds.firstIndex(where: { $0.id == id }) else { return }
        meds[i].paused = paused
        persist()
        NotificationManager.shared.reschedule(activeMeds)
    }

    func delete(_ id: UUID) {
        meds.removeAll { $0.id == id }
        MedPhotos.shared.delete(id)
        let prefix = id.uuidString + "|"
        log = log.mapValues { set in set.filter { !$0.hasPrefix(prefix) } }
        takenAt = takenAt.mapValues { d in d.filter { !$0.key.hasPrefix(prefix) } }
        persist()
        NotificationManager.shared.reschedule(activeMeds)
    }

    /// لون جديد للدواء الجديد (يتناوب على الألوان)
    var nextColorIndex: Int { meds.count % MedPalette.hexes.count }

    private func pruneToday() {
        var valid = Set<String>()
        for m in meds {
            for t in m.times { valid.insert(key(m, t)) }
        }
        if let s = log[todayKey] {
            log[todayKey] = s.filter { valid.contains($0) }
        }
    }

    // MARK: - المسكّن (عند الحاجة)

    var prnToday: [Date] {
        (prnLog[todayKey] ?? []).sorted().map { Date(timeIntervalSince1970: $0) }
    }

    func prnCount(daysAgo i: Int) -> Int {
        let d = Calendar.current.date(byAdding: .day, value: -i, to: logicalDate()) ?? Date()
        return prnLog[Self.key(for: d)]?.count ?? 0
    }

    var prnLast: Date? { prnToday.last }

    var prnNextAllowed: Date? {
        prnLast.map { $0.addingTimeInterval(Double(prn.intervalMinutes) * 60) }
    }

    /// الدقائق المتبقية لين تحل الجرعة التالية (0 = متاحة الحين)
    var prnWaitMinutes: Int {
        guard let n = prnNextAllowed else { return 0 }
        return max(0, Int((n.timeIntervalSinceNow / 60).rounded(.up)))
    }

    var prnLimitReached: Bool {
        prn.maxPerDay > 0 && prnToday.count >= prn.maxPerDay
    }

    @discardableResult
    func logPrn(force: Bool = false) -> PRNResult {
        guard prn.enabled else { return .courseEnded }
        if !force {
            if prn.courseEnded { return .courseEnded }
            if prnLimitReached { return .limitReached }
            let wait = prnWaitMinutes
            if wait > 0 { return .tooSoon(minutes: wait) }
        }
        prnLog[todayKey, default: []].append(Date().timeIntervalSince1970)
        if prn.tracksStock { prn.stock = max(0, prn.stock - prn.dose) }
        persist()
        refreshPrnReminder()
        return .logged
    }

    func prnPainLevel(_ d: Date) -> Int? {
        prnPain[todayKey]?[String(Int(d.timeIntervalSince1970))]
    }

    func setPrnPain(_ d: Date, _ level: Int?) {
        let k = String(Int(d.timeIntervalSince1970))
        if let l = level {
            prnPain[todayKey, default: [:]][k] = l
        } else {
            prnPain[todayKey]?[k] = nil
        }
        persist()
    }

    func removePrn(_ d: Date) {
        let t = d.timeIntervalSince1970
        let before = prnLog[todayKey]?.count ?? 0
        prnLog[todayKey]?.removeAll { abs($0 - t) < 0.5 }
        let after = prnLog[todayKey]?.count ?? 0
        if after < before && prn.tracksStock { prn.stock += prn.dose }
        prnPain[todayKey]?[String(Int(t))] = nil
        persist()
        refreshPrnReminder()
    }

    func updatePrn(_ c: PRNConfig) {
        var n = c
        if n.courseDays > 0 {
            if n.startDate == nil { n.startDate = Calendar.current.startOfDay(for: Date()) }
        } else {
            n.startDate = nil
        }
        prn = n
        persist()
        refreshPrnReminder()
    }

    /// تشغيل أو إيقاف المسكّن. الإيقاف يخفي بطاقته ويلغي تنبيهه، والسجل القديم يبقى.
    func setPrnEnabled(_ on: Bool) {
        prn.enabled = on
        persist()
        refreshPrnReminder()
    }

    func setPrnInterval(_ m: Int) {
        prn.intervalMinutes = m
        persist()
        refreshPrnReminder()
    }

    func refreshPrnReminder() {
        if prn.enabled, SettingsStore.shared.value.prnReadyReminder,
           let n = prnNextAllowed, n > Date() {
            NotificationManager.shared.schedulePrnReady(at: n, name: prn.name)
        } else {
            NotificationManager.shared.cancelPrnReady()
        }
    }

    // MARK: - السلسلة والتقرير

    /// عدد الأيام المتتالية المكتملة (اليوم الحالي ما يكسر السلسلة لو ما خلص)
    var currentStreak: Int {
        var n = 0
        for i in 0..<60 {
            let s = summary(daysAgo: i)
            if let t = s.total, s.done >= t { n += 1 }
            else if i == 0 { continue }
            else { break }
        }
        return n
    }

    var bestStreak: Int {
        var best = 0
        var run = 0
        for i in stride(from: 59, through: 0, by: -1) {
            let s = summary(daysAgo: i)
            if let t = s.total, s.done >= t {
                run += 1
                best = max(best, run)
            } else if i != 0 {
                run = 0
            }
        }
        return best
    }

    /// ملخص نصي تشاركه مع الطبيب
    func doctorReport() -> String {
        let off = SettingsStore.shared.value.hijriOffset
        let now = Date()
        var lines: [String] = []
        lines.append("ملخص الأدوية - جرعتي")
        lines.append("التاريخ: \(DateText.gregorian(now)) / \(DateText.hijri(now, offset: off))")
        lines.append("")
        lines.append("الأدوية الحالية:")
        for m in meds {
            var l = "• \(m.name) — \(m.doseText) — \(m.frequencyText)"
            if !m.times.isEmpty {
                l += " (" + m.sortedSlots.map { $0.label }.joined(separator: "، ") + ")"
            }
            if m.meal != .unspecified { l += " — \(m.meal.title)" }
            if m.paused { l += " — موقوف مؤقتاً" }
            lines.append(l)
        }

        var done = 0
        var total = 0
        var full = 0
        var confirmed = 0
        for i in 0..<14 {
            let sm = summary(daysAgo: i)
            if dayConfirmedDate(daysAgo: i) != nil { confirmed += 1 }
            guard let t = sm.total else { continue }
            if i == 0 && sm.done < t { continue }
            total += t
            done += min(sm.done, t)
            if sm.done >= t { full += 1 }
        }
        let pct = total > 0 ? Int((Double(done) / Double(total) * 100).rounded()) : 0
        lines.append("")
        lines.append("الالتزام آخر 14 يوم: \(Digits.n(pct))% · أيام مكتملة \(Digits.n(full)) · أيام مؤكدة \(Digits.n(confirmed))")

        var prnLines: [String] = []
        var prnTotal = 0
        for i in 0..<14 {
            let c = prnCount(daysAgo: i)
            if c > 0 {
                let d = Calendar.current.date(byAdding: .day, value: -i, to: logicalDate()) ?? now
                prnTotal += c
                prnLines.append("  - \(DateText.gregorian(d)): \(Digits.n(c)) جرعات")
            }
        }
        if prn.enabled || prnTotal > 0 {
        lines.append("")
        lines.append("\(prn.name) (\(prn.doseText) كل \(Digits.n(prn.intervalMinutes / 60)) ساعات):")
        if prnLines.isEmpty {
            lines.append("  لا يوجد استخدام آخر 14 يوم")
        } else {
            lines.append("  المجموع آخر 14 يوم: \(Digits.n(prnTotal)) جرعة")
            lines.append(contentsOf: prnLines)
        }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - نسخة احتياطية

    private func makeSaved() -> Saved {
        Saved(meds: meds, log: log, totals: totals, confirms: confirms,
              dayConfirmed: dayConfirmed, takenAt: takenAt, skipped: skipped,
              prnLog: prnLog, prn: prn, prnPain: prnPain)
    }

    func exportBackup() -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let d = try? enc.encode(makeSaved()),
              let str = String(data: d, encoding: .utf8) else { return "" }
        return str
    }

    func importBackup(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8),
              let s = try? JSONDecoder().decode(Saved.self, from: data) else { return false }
        meds = s.meds
        log = s.log
        totals = s.totals
        confirms = s.confirms ?? [:]
        dayConfirmed = s.dayConfirmed ?? [:]
        takenAt = s.takenAt ?? [:]
        skipped = s.skipped ?? [:]
        prnLog = s.prnLog ?? [:]
        prn = s.prn ?? PRNConfig()
        prnPain = s.prnPain ?? [:]
        persist()
        NotificationManager.shared.reschedule(activeMeds)
        refreshEndOfDay()
        return true
    }

    // MARK: - الحفظ

    private func prune<T>(_ dict: inout [String: T]) {
        if dict.count > 60 {
            for k in dict.keys.sorted().dropLast(60) { dict[k] = nil }
        }
    }

    private func persist() {
        totals[todayKey] = totalToday
        prune(&log)
        prune(&totals)
        prune(&confirms)
        prune(&dayConfirmed)
        prune(&takenAt)
        prune(&skipped)
        prune(&prnLog)
        prune(&prnPain)
        if let data = try? JSONEncoder().encode(makeSaved()) {
            UserDefaults.standard.set(data, forKey: storeKey)
        }
    }
}
