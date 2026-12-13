import SwiftUI

// MARK: - السجل (آخر 14 يوم)

struct DayStat: Identifiable {
    let offset: Int
    let date: Date
    let done: Int
    let total: Int?
    let confirmedAt: Date?
    let prn: Int

    var id: Int { offset }

    var complete: Bool {
        if let t = total { return done >= t }
        return false
    }

    var ratio: Double {
        if let t = total, t > 0 { return min(1, Double(done) / Double(t)) }
        return 0
    }
}

struct StatBox: View {
    let value: String
    let title: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 26, weight: .bold, design: .rounded))
            Text(title).font(.caption).foregroundStyle(Color.softText)
        }
        .frame(maxWidth: .infinity)
    }
}

struct HistoryView: View {
    @EnvironmentObject var store: Store
    @Environment(\.accent) private var accent

    private var stats: [DayStat] {
        (0..<14).map { i in
            let s = store.summary(daysAgo: i)
            let d = Calendar.current.date(byAdding: .day, value: -i, to: Date()) ?? Date()
            return DayStat(offset: i, date: d, done: s.done, total: s.total,
                           confirmedAt: store.dayConfirmedDate(daysAgo: i),
                           prn: store.prnCount(daysAgo: i))
        }
    }

    private func streak(_ stats: [DayStat]) -> Int {
        var n = 0
        for s in stats {
            if s.complete { n += 1 }
            else if s.offset == 0 { continue }
            else { break }
        }
        return n
    }

    private func adherence(_ stats: [DayStat]) -> Int? {
        var done = 0
        var total = 0
        for s in stats {
            guard let t = s.total else { continue }
            if s.offset == 0 && s.done < t { continue }
            done += min(s.done, t)
            total += t
        }
        if total == 0 { return nil }
        return Int((Double(done) / Double(total) * 100).rounded())
    }

    private func barColor(_ s: DayStat) -> Color {
        if s.total == nil { return Color.gray.opacity(0.25) }
        if s.confirmedAt != nil { return Color.green }
        if s.complete { return Color.turquoise }
        return accent
    }

    var body: some View {
        let stats = self.stats
        let fullDays = stats.filter { $0.complete }.count
        let confirmedDays = stats.filter { $0.confirmedAt != nil }.count
        let pct = adherence(stats)
        let run = streak(stats)

        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 8) {
                            StatBox(value: pct.map { Digits.s("\($0)%") } ?? "—", title: "الالتزام")
                            StatBox(value: Digits.n(fullDays), title: "أيام مكتملة")
                            StatBox(value: Digits.n(confirmedDays), title: "أيام مؤكدة")
                        }

                        if run > 1 {
                            Label(Digits.s("\(run) أيام متتالية · أفضل سلسلة \(store.bestStreak)"), systemImage: "flame.fill")
                                .font(.subheadline.bold())
                                .foregroundStyle(Color.orange)
                        }

                        HStack(alignment: .bottom, spacing: 6) {
                            ForEach(stats) { s in
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(barColor(s))
                                    .frame(height: 6 + 54 * s.ratio)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .frame(height: 62, alignment: .bottom)

                        Text("الأخضر = يوم مؤكد · التركوازي = مكتمل بدون تأكيد")
                            .font(.caption2).foregroundStyle(Color.softText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()

                    InsightsCard()

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 12, alignment: .top)],
                              spacing: 12) {
                        ForEach(stats) { s in
                            VStack(alignment: .leading, spacing: 4) {
                                HistoryRow(stat: s)
                                if s.prn > 0 {
                                    Label("المسكّن: \(Digits.n(s.prn)) جرعات", systemImage: "cross.vial.fill")
                                        .font(.caption)
                                        .foregroundStyle(Color.softText)
                                        .padding(.horizontal, 6)
                                }
                            }
                        }
                    }
                }
                .padding()
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
            }
            .background(ThemedBackground().ignoresSafeArea())
            .navigationTitle("السجل")
        }
    }
}

struct HistoryRow: View {
    @Environment(\.accent) private var accent
    let stat: DayStat

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                dayLabel
                    .font(.headline)
                if stat.confirmedAt != nil {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(Color.green)
                } else if stat.complete {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.turquoise)
                }
                Spacer()
                if let t = stat.total {
                    Text(Digits.s("\(stat.done)/\(t)")).monospacedDigit().foregroundStyle(Color.softText)
                } else {
                    Text("لا يوجد تسجيل").font(.footnote).foregroundStyle(Color.softText)
                }
            }
            if let at = stat.confirmedAt {
                Text("مؤكد الساعة \(timeText(at))")
                    .font(.caption).foregroundStyle(Color.green)
            }
            if stat.total != nil {
                ProgressView(value: stat.ratio)
                    .tint(stat.confirmedAt != nil ? Color.green : accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    @ViewBuilder
    private var dayLabel: some View {
        if stat.offset == 0 {
            Text("اليوم")
        } else if stat.offset == 1 {
            Text("أمس")
        } else {
            Text(stat.date, format: .dateTime.weekday(.wide).day().month(.wide))
                .environment(\.locale, arabicLocale)
        }
    }
}
