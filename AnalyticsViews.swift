import SwiftUI
import Charts

// MARK: - تحليل الالتزام (رسوم بيانية + دقة المواعيد)

struct DayPoint: Identifiable {
    let offset: Int
    let date: Date
    let percent: Double      // 0...100
    let complete: Bool
    let confirmed: Bool
    var id: Int { offset }
}

struct TimeAccuracy: Identifiable {
    let time: DoseTime
    let count: Int
    let avgDelay: Int        // بالدقائق، موجب = متأخر
    var id: Int { time.id }
}

@MainActor
enum Insights {
    /// نقاط الرسم: أيام فيها جرعات مسجّلة فقط
    static func points(_ store: Store, days: Int) -> [DayPoint] {
        (0..<days).compactMap { i in
            let s = store.summary(daysAgo: i)
            guard let t = s.total, t > 0 else { return nil }
            let d = Calendar.current.date(byAdding: .day, value: -i, to: Date()) ?? Date()
            let pct = min(100, Double(s.done) / Double(t) * 100)
            return DayPoint(offset: i, date: Calendar.current.startOfDay(for: d), percent: pct,
                            complete: s.done >= t, confirmed: store.dayConfirmedDate(daysAgo: i) != nil)
        }
        .sorted { $0.date < $1.date }
    }

    /// متوسط الالتزام (اليوم الحالي ما ينحسب إلا إذا اكتمل)
    static func average(_ pts: [DayPoint]) -> Double? {
        let used = pts.filter { $0.offset > 0 || $0.complete }
        guard !used.isEmpty else { return nil }
        return used.map(\.percent).reduce(0, +) / Double(used.count)
    }

    /// لكل موعد: كم مرة انأخذ، ومتوسط الفرق بين وقت الأخذ والموعد
    static func accuracy(_ store: Store, days: Int) -> [TimeAccuracy] {
        var sum: [Int: Int] = [:]
        var count: [Int: Int] = [:]
        let cal = Calendar.current
        for i in 0..<days {
            guard let entries = store.takenAt[store.dayKey(daysAgo: i)] else { continue }
            for (k, ts) in entries {
                guard let idPart = k.split(separator: "|").last, let tid = Int(idPart) else { continue }
                let d = Date(timeIntervalSince1970: ts)
                let c = cal.dateComponents([.hour, .minute], from: d)
                let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                // الفرق ضمن ±12 ساعة (عشان الجرعات اللي حول منتصف الليل)
                let diff = ((m - tid + 720) % 1440 + 1440) % 1440 - 720
                sum[tid, default: 0] += diff
                count[tid, default: 0] += 1
            }
        }
        return count.keys.sorted { store.lm($0) < store.lm($1) }.map { tid in
            let n = count[tid] ?? 1
            return TimeAccuracy(time: DoseTime(hour: tid / 60, minute: tid % 60), count: n,
                                avgDelay: Int((Double(sum[tid] ?? 0) / Double(n)).rounded()))
        }
    }

    static func delayText(_ m: Int) -> String {
        if abs(m) <= 10 { return "في الموعد تقريباً" }
        if m > 0 { return "متأخر " + durationText(m) }
        return "مبكّر " + durationText(-m)
    }
}

struct InsightsCard: View {
    @EnvironmentObject var store: Store
    @Environment(\.accent) private var accent
    @State private var days = 14

    private func color(_ p: DayPoint) -> Color {
        if p.confirmed { return .green }
        if p.complete { return .turquoise }
        return accent
    }

    var body: some View {
        let pts = Insights.points(store, days: days)
        let avg = Insights.average(pts)
        let acc = Insights.accuracy(store, days: days)
        let worst = acc.filter { $0.avgDelay > 10 }.max { $0.avgDelay < $1.avgDelay }

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("تحليل الالتزام", systemImage: "chart.xyaxis.line")
                    .font(.headline)
                Spacer()
                Picker("المدة", selection: $days) {
                    Text(Digits.s("14 يوم")).tag(14)
                    Text(Digits.s("30 يوم")).tag(30)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 180)
            }

            if pts.isEmpty {
                Text("ما فيه بيانات كافية للحين. سجّل جرعاتك كم يوم وبيطلع لك التحليل هنا.")
                    .font(.subheadline)
                    .foregroundStyle(Color.softText)
            } else {
                Chart {
                    ForEach(pts) { p in
                        BarMark(x: .value("اليوم", p.date, unit: .day),
                                y: .value("النسبة", p.percent))
                            .foregroundStyle(color(p))
                            .cornerRadius(3)
                    }
                    if let avg {
                        RuleMark(y: .value("المتوسط", avg))
                            .foregroundStyle(Color.softText)
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                            .annotation(position: .top, alignment: .leading) {
                                Text(Digits.s("المتوسط \(Int(avg.rounded()))%"))
                                    .font(.caption2.bold())
                                    .foregroundStyle(Color.softText)
                            }
                    }
                }
                .chartYScale(domain: 0...100)
                .chartYAxis {
                    AxisMarks(values: [0, 50, 100]) { v in
                        AxisGridLine()
                        AxisValueLabel {
                            if let n = v.as(Int.self) { Text(Digits.s("\(n)%")) }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: days > 14 ? 7 : 3)) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    }
                }
                .environment(\.locale, arabicLocale)
                .frame(height: 170)

                Text("الأخضر = يوم مؤكد · التركوازي = مكتمل · الخط المتقطع = متوسطك")
                    .font(.caption2).foregroundStyle(Color.softText)
            }

            if !acc.isEmpty {
                Divider()
                Text("دقة المواعيد").font(.subheadline.bold())
                if let w = worst {
                    Label("أكثر موعد تتأخر فيه: \(Digits.s(w.time.label)) (\(Insights.delayText(w.avgDelay)))",
                          systemImage: "exclamationmark.clock.fill")
                        .font(.footnote.bold())
                        .foregroundStyle(Color.orange)
                }
                ForEach(acc) { a in
                    HStack(spacing: 10) {
                        Image(systemName: a.time.period.icon)
                            .foregroundStyle(a.time.period.color)
                            .frame(width: 22)
                        Text(Digits.s(a.time.label)).font(.subheadline.bold()).monospacedDigit()
                        Spacer()
                        Text(Insights.delayText(a.avgDelay))
                            .font(.footnote)
                            .foregroundStyle(a.avgDelay > 10 ? Color.orange : (a.avgDelay < -10 ? Color.turquoise : Color.green))
                        Text(Digits.s("· \(a.count) مرة"))
                            .font(.caption)
                            .foregroundStyle(Color.softText)
                    }
                }
                Text("الفرق بين وقت ما ضغطت «أخذتها» والموعد المحدد، بالمتوسط.")
                    .font(.caption2).foregroundStyle(Color.softText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
