import SwiftUI
import UIKit

let arabicLocale = Locale(identifier: "ar_SA@calendar=gregorian")

// MARK: - تبويب اليوم

struct TodayView: View {
    @EnvironmentObject var store: Store
    @State private var showTomorrow = false
    @State private var showConfetti = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    GreetingHeader()

                    if !store.meds.isEmpty {
                        Picker("", selection: $showTomorrow) {
                            Text("جرعات اليوم").tag(false)
                            Text("جرعات يوم غد").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }

                    NotificationsBanner()

                    if showTomorrow {
                        TomorrowContent()
                    } else {
                        TodayContent(showTomorrow: $showTomorrow)
                    }

                    Color.clear.frame(height: 12)
                }
                .padding()
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
            }
            .background(ThemedBackground().ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .overlay {
                if showConfetti {
                    ConfettiView().ignoresSafeArea()
                }
            }
            // بعد تأكيد اليوم تنتقل الصفحة لجدول الغد مع احتفال خفيف
            .onChange(of: store.isDayConfirmed) { confirmed in
                if confirmed {
                    withAnimation(.easeInOut(duration: 0.3)) { showTomorrow = true }
                    showConfetti = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3.4) { showConfetti = false }
                }
            }
        }
    }
}

struct DateChip: View {
    @Environment(\.accent) private var accent
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(accent.opacity(0.14), in: Capsule())
            .foregroundStyle(accent)
    }
}

struct GreetingHeader: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        let now = Date()
        let hour = Calendar.current.component(.hour, from: now)
        let name = settings.value.userName.trimmingCharacters(in: .whitespaces)
        let hi = hour < 12 ? "صباح الخير" : "مساء الخير"
        let emoji = hour < 12 ? "🌅" : (hour < 18 ? "☀️" : "🌙")
        let streak = store.currentStreak

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(emoji) " + (name.isEmpty ? hi : "\(hi) يا \(name)"))
                        .font(.title2.bold())
                    Text(DateText.weekday(now)).font(.headline)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) {
                            DateChip(text: DateText.gregorian(now))
                            DateChip(text: DateText.hijri(now, offset: settings.value.hijriOffset))
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            DateChip(text: DateText.gregorian(now))
                            DateChip(text: DateText.hijri(now, offset: settings.value.hijriOffset))
                        }
                    }
                }
                Spacer(minLength: 0)
                ProgressRing(done: store.doneToday, total: store.totalToday)
            }

            HStack(spacing: 8) {
                if streak > 1 {
                    Label(Digits.s("\(streak) أيام متتالية"), systemImage: "flame.fill")
                        .font(.caption.bold())
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Color.orange.opacity(0.15), in: Capsule())
                        .foregroundStyle(Color.orange)
                }
                Text(Phrases.today())
                    .font(.footnote)
                    .foregroundStyle(Color.softText)
            }
        }
    }
}

struct ProgressRing: View {
    @Environment(\.accent) private var accent
    let done: Int
    let total: Int

    var body: some View {
        let p = total > 0 ? min(1.0, Double(done) / Double(total)) : 0.0
        ZStack {
            Circle().stroke(Color.softText.opacity(0.2), lineWidth: 8)
            Circle()
                .trim(from: 0, to: p)
                .stroke(p >= 1 ? Color.green : accent,
                        style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.5), value: p)
            Text(Digits.s("\(done)/\(total)"))
                .font(.footnote.bold())
                .monospacedDigit()
        }
        .frame(width: 64, height: 64)
    }
}

struct NotificationsBanner: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var ok = true

    var body: some View {
        Group {
            if !ok {
                HStack(spacing: 10) {
                    Image(systemName: "bell.slash.fill").foregroundStyle(Color.orange)
                    Text("الإشعارات مقفلة، فما راح يوصلك تذكير").font(.subheadline)
                    Spacer()
                    Button("الإعدادات") {
                        if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) }
                    }
                    .font(.subheadline.bold())
                }
                .card()
            }
        }
        .task { ok = await NotificationManager.shared.isAuthorized() }
        .onChange(of: phase) { p in
            if p == .active {
                Task { ok = await NotificationManager.shared.isAuthorized() }
            }
        }
    }
}

// MARK: - محتوى اليوم

struct TodayContent: View {
    @EnvironmentObject var store: Store
    @Binding var showTomorrow: Bool

    var body: some View {
        VStack(spacing: 14) {
            if store.activeMeds.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "pills").font(.largeTitle)
                    Text("ما عندك جرعات اليوم").font(.headline)
                    Text("أضف أدويتك من تبويب الخزانة")
                        .font(.footnote).foregroundStyle(Color.softText)
                }
                .frame(maxWidth: .infinity)
                .card()
            } else {
                HeroCard(showTomorrow: $showTomorrow)
                LowStockBanner()
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 14, alignment: .top)],
                      spacing: 14) {
                ForEach(store.schedule) { g in
                    SlotCard(group: g)
                }
                PRNCard()
            }

            if !store.activeMeds.isEmpty {
                DayConfirmCard()
            }
        }
    }
}

struct HeroCard: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: SettingsStore
    @Binding var showTomorrow: Bool
    @State private var askConfirm = false

    private let heroText = Color(red: 0.04, green: 0.31, blue: 0.70)

    var body: some View {
        if let g = store.heroGroup {
            let pending = g.meds.filter { !store.isTaken($0, g.time) }.count
            let allTaken = pending == 0
            let late = store.isLate(g.time)
            let missed = store.isMissed(g.time) && !allTaken

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(g.time.label)
                        .font(.system(size: 42, weight: .bold, design: .rounded))
                    Text(missed ? "فاتتك" : (late ? "الآن" : "القادمة"))
                        .font(.caption.bold())
                        .padding(.horizontal, 10).padding(.vertical, 3)
                        .background(missed ? Color.red : Color.white.opacity(0.25), in: Capsule())
                    Spacer()
                }

                Text(late
                     ? "\(g.time.period.title) · وقتها \(g.time.label) · \(Digits.n(g.meds.count)) أدوية"
                     : "\(g.time.period.title) · بعد \(durationText(store.minutesUntil(g.time))) · \(Digits.n(g.meds.count)) أدوية")
                    .font(.subheadline)
                    .opacity(0.9)

                HStack(spacing: 6) {
                    ForEach(g.meds) { m in
                        Circle()
                            .fill(m.color)
                            .frame(width: 14, height: 14)
                            .overlay(Circle().stroke(Color.white.opacity(0.7), lineWidth: 2))
                    }
                }

                HStack(spacing: 10) {
                    Button {
                        if allTaken {
                            askConfirm = true
                        } else {
                            if settings.value.haptics {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            }
                            withAnimation { store.takeAll(g.id) }
                        }
                    } label: {
                        Text(allTaken ? "تأكيد أخذ الجرعات"
                             : (missed ? "خذها الآن (\(Digits.n(pending)))" : "أخذتها كلها (\(Digits.n(pending)))"))
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .foregroundStyle(heroText)
                    }
                    .buttonStyle(.plain)

                    if missed {
                        Button {
                            store.skipSlot(g.id)
                        } label: {
                            Text("تخطّيتها")
                                .font(.headline)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 14)
                                .background(Color.white.opacity(0.22),
                                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(LinearGradient(colors: settings.value.theme.hero,
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: Color.black.opacity(0.14), radius: 12, x: 0, y: 5)
            .confirmationDialog("تأكيد جرعات \(g.time.label)",
                                isPresented: $askConfirm, titleVisibility: .visible) {
                Button("نعم، أخذتها كلها") {
                    if settings.value.haptics {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    }
                    store.confirmSlot(g.id)
                }
                Button("إلغاء", role: .cancel) {}
            } message: {
                Text("بعد التأكيد تنقفل الجرعات عشان ما تنشال علامة الصح بالغلط.")
            }
        } else if store.totalToday > 0 {
            VStack(alignment: .leading, spacing: 8) {
                Text("ما شاء الله 🎉")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                Text(store.isDayConfirmed
                     ? "خلّصت جرعات اليوم وانحفظت في السجل."
                     : "خلّصت كل الأوقات. أكّد إتمام اليوم من الأسفل.")
                    .font(.subheadline)
                Button {
                    withAnimation { showTomorrow = true }
                } label: {
                    Text("عرض جرعات الغد")
                        .font(.headline)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(Color.white, in: Capsule())
                        .foregroundStyle(heroText)
                }
                .buttonStyle(.plain)
            }
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(LinearGradient(colors: [Color(light: 0x1E9E5A, dark: 0x137A45),
                                                Color(light: 0x0DA9A2, dark: 0x0D7F7B)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: Color.black.opacity(0.14), radius: 12, x: 0, y: 5)
        }
    }
}

struct LowStockBanner: View {
    @EnvironmentObject var store: Store

    var body: some View {
        let low = store.lowStockMeds
        if !low.isEmpty {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("مخزون قارب على الانتهاء").font(.subheadline.bold())
                    Text(low.map { $0.name }.joined(separator: "، "))
                        .font(.footnote).foregroundStyle(Color.softText)
                }
                Spacer()
            }
            .card()
        }
    }
}

// MARK: - بطاقة وقت (صباح / ظهر / مساء)

struct SlotCard: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: SettingsStore
    let group: DoseGroup
    @State private var askConfirm = false
    @State private var askUndo = false

    var body: some View {
        let confirmedAt = store.slotConfirmDate(group.id)
        let skipped = store.isSkipped(group.id)

        Group {
            if confirmedAt != nil || skipped {
                collapsed(confirmedAt: confirmedAt, skipped: skipped)
            } else {
                full
            }
        }
        .confirmationDialog("تأكيد جرعات \(group.time.label)",
                            isPresented: $askConfirm, titleVisibility: .visible) {
            Button("نعم، أخذتها كلها") {
                if settings.value.haptics {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
                store.confirmSlot(group.id)
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("بعد التأكيد تنقفل الجرعات عشان ما تنشال علامة الصح بالغلط.")
        }
        .confirmationDialog("إلغاء التأكيد؟", isPresented: $askUndo, titleVisibility: .visible) {
            Button("إلغاء التأكيد", role: .destructive) {
                if skipped { store.unskipSlot(group.id) } else { store.undoConfirmSlot(group.id) }
            }
            Button("رجوع", role: .cancel) {}
        } message: {
            Text("راح تنفتح الجرعات من جديد ويسقط تأكيد اليوم لو كان مؤكد.")
        }
    }

    // وقت مكتمل ومؤكد: ينطوي في سطر واحد
    private func collapsed(confirmedAt: Date?, skipped: Bool) -> some View {
        let p = group.time.period
        return HStack(spacing: 10) {
            Image(systemName: skipped ? "forward.fill" : "checkmark.seal.fill")
                .foregroundStyle(skipped ? Color.softText : Color.green)
            Text(group.time.label).font(.headline).foregroundStyle(p.color)
            Text(p.title).font(.subheadline)
            Spacer()
            if skipped {
                Text("تم التخطي").font(.footnote).foregroundStyle(Color.softText)
            } else if let at = confirmedAt {
                Text("مؤكدة \(at.formatted(date: .omitted, time: .shortened))")
                    .font(.footnote).foregroundStyle(Color.green)
            }
            if skipped || settings.value.allowUndoConfirm {
                Button("تراجع") { askUndo = true }.font(.footnote)
            }
        }
        .card()
    }

    private var full: some View {
        let p = group.time.period
        let doneCount = group.meds.filter { store.isTaken($0, group.time) }.count
        let allDone = doneCount == group.meds.count

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(systemName: p.icon).foregroundStyle(p.color)
                Text(group.time.label).font(.title3.bold()).foregroundStyle(p.color)
                Text(p.title).font(.headline)
                StatusTag(group: group, allDone: allDone)
                Spacer()
                Text(Digits.s("\(doneCount)/\(group.meds.count)"))
                    .monospacedDigit()
                    .foregroundStyle(Color.softText)
            }

            ForEach(group.meds) { med in
                DoseRow(med: med, time: group.time, locked: store.isLocked(group.id))
            }

            if allDone {
                Button { askConfirm = true } label: {
                    Label("تأكيد أخذ جرعات \(group.time.label)", systemImage: "checkmark.shield.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 6)
            }
        }
        .card()
    }
}

struct StatusTag: View {
    @EnvironmentObject var store: Store
    @Environment(\.accent) private var accent
    let group: DoseGroup
    let allDone: Bool

    private var tag: (String, Color)? {
        if allDone { return nil }
        if store.isMissed(group.time) { return ("فاتتك", Color.red) }
        if store.nextPendingTimeId == group.id { return ("التالي", accent) }
        return nil
    }

    var body: some View {
        if let t = tag {
            Text(t.0)
                .font(.caption.bold())
                .padding(.horizontal, 8).padding(.vertical, 2)
                .background(t.1.opacity(0.15), in: Capsule())
                .foregroundStyle(t.1)
        }
    }
}

struct DoseRow: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.accent) private var accent
    @Environment(\.dynamicTypeSize) private var typeSize
    let med: Medication
    let time: DoseTime
    let locked: Bool

    private var taken: Bool { store.isTaken(med, time) }

    private var infoLine: String {
        var parts: [String] = []
        if med.meal != .unspecified { parts.append(med.meal.title) }
        if !med.note.isEmpty { parts.append(med.note) }
        if let t = store.takenDate(med, time) {
            parts.append("أخذتها \(t.formatted(date: .omitted, time: .shortened))")
        }
        return parts.joined(separator: " · ")
    }

    private var bar: some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(med.color)
            .frame(width: 5, height: 42)
    }

    private var textBlock: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(med.name)
                .font(.body.weight(.semibold))
                .strikethrough(taken)
                .opacity(taken ? 0.55 : 1)
            if !infoLine.isEmpty {
                Text(infoLine).font(.caption).foregroundStyle(Color.softText)
            }
        }
    }

    private var chip: some View {
        Text(med.doseText)
            .font(.subheadline.bold())
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(accent.opacity(0.14), in: Capsule())
            .foregroundStyle(accent)
    }

    private var check: some View {
        HStack(spacing: 6) {
            Image(systemName: taken ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(taken ? Color.green : time.period.color)
                .scaleEffect(taken ? 1.08 : 1.0)
            if locked {
                Image(systemName: "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(Color.softText)
            }
        }
    }

    var body: some View {
        Button {
            if settings.value.haptics {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                store.toggle(med, time)
            }
        } label: {
            Group {
                // مع الخط الكبير ننقل شارة الجرعة تحت الاسم عشان ما تتزاحم العناصر
                if typeSize >= .xxLarge {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) {
                            bar
                            textBlock
                            Spacer(minLength: 6)
                            check
                        }
                        chip
                    }
                } else {
                    HStack(spacing: 12) {
                        bar
                        textBlock
                        Spacer(minLength: 6)
                        chip
                        check
                    }
                }
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!locked)
    }
}

// MARK: - تأكيد اليوم

struct DayConfirmCard: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: SettingsStore
    @State private var ask = false
    @State private var askUndo = false

    var body: some View {
        let total = store.totalToday
        let done = store.doneToday

        VStack(alignment: .leading, spacing: 10) {
            if let at = store.dayConfirmDate {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title2)
                        .foregroundStyle(Color.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("تم تأكيد إتمام اليوم").font(.headline)
                        Text("انحفظ في السجل الساعة \(at.formatted(date: .omitted, time: .shortened))")
                            .font(.footnote).foregroundStyle(Color.softText)
                    }
                    Spacer()
                    if settings.value.allowUndoConfirm {
                        Button("تراجع") { askUndo = true }.font(.footnote)
                    }
                }
            } else if store.canConfirmDay {
                Text("خلّصت كل جرعات اليوم 🎉").font(.headline)
                Text("أكّد إتمام اليوم عشان ينحفظ في السجل وتنتقل لجدول الغد.")
                    .font(.footnote).foregroundStyle(Color.softText)
                Button { ask = true } label: {
                    Label("تأكيد إتمام جرعات اليوم", systemImage: "checkmark.seal.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Label("أكمل كل الجرعات لتأكيد اليوم · المتبقي \(Digits.n(max(total - done, 0)))",
                      systemImage: "lock.fill")
                    .font(.subheadline)
                    .foregroundStyle(Color.softText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .confirmationDialog("هل أخذت جميع أدويتك اليوم؟", isPresented: $ask, titleVisibility: .visible) {
            Button("نعم، أكّد اليوم") {
                if settings.value.haptics {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
                store.confirmDay()
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("ينحفظ اليوم في السجل كيوم مؤكد، وتنتقل الصفحة لجدول الغد.")
        }
        .confirmationDialog("إلغاء تأكيد اليوم؟", isPresented: $askUndo, titleVisibility: .visible) {
            Button("إلغاء التأكيد", role: .destructive) { store.undoConfirmDay() }
            Button("رجوع", role: .cancel) {}
        }
    }
}

// MARK: - جدول الغد

struct TomorrowContent: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        let groups = store.tomorrowSchedule

        VStack(spacing: 14) {
            if let first = groups.first {
                VStack(alignment: .leading, spacing: 8) {
                    Label("جرعات يوم غد", systemImage: "calendar")
                        .font(.headline)
                    Text(first.time.label)
                        .font(.system(size: 42, weight: .bold, design: .rounded))
                    Text("أول جرعة بعد \(durationText(store.minutesUntilTomorrow(first.time)))")
                        .font(.subheadline)
                        .opacity(0.9)
                    if store.isDayConfirmed {
                        Label("اليوم مؤكد ✓", systemImage: "checkmark.seal.fill")
                            .font(.footnote.bold())
                    }
                }
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .background(LinearGradient(colors: settings.value.theme.hero,
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                .shadow(color: Color.black.opacity(0.14), radius: 12, x: 0, y: 5)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 14, alignment: .top)],
                          spacing: 14) {
                    ForEach(groups) { g in
                        TomorrowSlotCard(group: g)
                    }
                }
            } else {
                Text("ما عندك جرعات مجدولة للغد")
                    .foregroundStyle(Color.softText)
                    .frame(maxWidth: .infinity)
                    .card()
            }
        }
    }
}

struct TomorrowSlotCard: View {
    @Environment(\.accent) private var accent
    let group: DoseGroup

    var body: some View {
        let p = group.time.period
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: p.icon).foregroundStyle(p.color)
                Text(group.time.label).font(.title3.bold()).foregroundStyle(p.color)
                Text(p.title).font(.headline)
                Spacer()
            }
            ForEach(group.meds) { med in
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 3).fill(med.color).frame(width: 5, height: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(med.name).font(.body.weight(.semibold))
                        if med.meal != .unspecified {
                            Text(med.meal.title).font(.caption).foregroundStyle(Color.softText)
                        }
                    }
                    Spacer()
                    Text(med.doseText)
                        .font(.subheadline.bold())
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(accent.opacity(0.14), in: Capsule())
                        .foregroundStyle(accent)
                }
                .padding(.vertical, 3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
