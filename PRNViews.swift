import SwiftUI
import UIKit

// MARK: - المسكّن (عند الحاجة)

struct PainTarget: Identifiable {
    let id = UUID()
    let date: Date
}

struct PRNCard: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.accent) private var accent
    @State private var force: String?
    @State private var removing: Date?
    @State private var showSettings = false
    @State private var painFor: PainTarget?

    private func afterLogged() {
        if settings.value.haptics {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        if store.prn.askPain, let d = store.prnLast {
            painFor = PainTarget(date: d)
        }
    }

    private func tapLog() {
        switch store.logPrn() {
        case .logged:
            afterLogged()
        case .tooSoon(let m):
            force = "لسه ما مرّت المدة بين الجرعتين. المتاح بعد \(durationText(m))."
        case .limitReached:
            force = "وصلت الحد اليومي (\(Digits.n(store.prn.maxPerDay)) جرعات)."
        case .courseEnded:
            force = "انتهت مدة \(store.prn.name) اللي حددتها (\(Digits.n(store.prn.courseDays)) أيام)."
        }
    }

    private var subtitle: String {
        "\(store.prn.doseText) · كل \(Digits.n(store.prn.intervalMinutes / 60)) ساعات"
    }

    private var countText: String {
        let n = store.prnToday.count
        if store.prn.maxPerDay > 0 {
            return "جرعات اليوم: \(Digits.n(n)) من \(Digits.n(store.prn.maxPerDay))"
        }
        return "جرعات اليوم: \(Digits.n(n))"
    }

    var body: some View {
        let wait = store.prnWaitMinutes
        let ok = wait == 0
        let interval = Double(store.prn.intervalMinutes)
        let last = store.prnLast
        let progress: Double = {
            guard let l = last else { return 1 }
            return min(1, max(0, -l.timeIntervalSinceNow / 60 / interval))
        }()

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: store.prn.form.icon)
                    .font(.title3)
                    .foregroundStyle(Color.white)
                    .frame(width: 38, height: 38)
                    .background(accent, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.prn.name).font(.headline)
                    Text(subtitle).font(.subheadline).foregroundStyle(Color.softText)
                }
                Spacer(minLength: 0)
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.title3)
                        .foregroundStyle(accent)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("إعدادات المسكّن")
            }

            if store.prn.courseDays > 0, let d = store.prn.courseDay {
                Text(store.prn.courseEnded
                     ? "انتهت مدة \(store.prn.name)"
                     : "اليوم \(dayOrdinal(d)) من \(Digits.n(store.prn.courseDays))")
                    .font(.caption.bold())
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background((store.prn.courseEnded ? Color.red : Color.orange).opacity(0.15),
                                in: Capsule())
                    .foregroundStyle(store.prn.courseEnded ? Color.red : Color.orange)
            }

            Picker("", selection: Binding(get: { store.prn.intervalMinutes },
                                          set: { store.setPrnInterval($0) })) {
                ForEach([120, 180, 240, 360, 480], id: \.self) { m in
                    Text("كل \(Digits.n(m / 60)) س").tag(m)
                }
            }
            .pickerStyle(.segmented)

            ProgressView(value: progress)
                .tint(ok ? Color.green : accent)

            if let l = last {
                Text("آخر جرعة \(l.formatted(date: .omitted, time: .shortened)) · قبل \(durationText(Int(-l.timeIntervalSinceNow / 60)))")
                    .font(.footnote)
                    .foregroundStyle(Color.softText)
            } else {
                Text("ما أخذت \(store.prn.name) اليوم")
                    .font(.footnote)
                    .foregroundStyle(Color.softText)
            }

            Text(ok ? "تقدر تاخذه الحين" : "المتاح بعد \(durationText(wait))")
                .font(.subheadline.bold())
                .foregroundStyle(ok ? Color.green : Color.orange)

            Text(countText)
                .font(.footnote)
                .foregroundStyle(Color.softText)

            if store.prn.tracksStock {
                Label("المتوفر: \(fmt(store.prn.stock)) \(store.prn.form.stockUnit)",
                      systemImage: "shippingbox.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.softText)
            }

            Button { tapLog() } label: {
                Label("أخذت \(store.prn.name) الآن", systemImage: "plus.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(ok ? accent : Color.gray)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 6)],
                      alignment: .leading, spacing: 6) {
                ForEach(store.prnToday, id: \.self) { d in
                    Button { removing = d } label: {
                        HStack(spacing: 4) {
                            Text(d.formatted(date: .omitted, time: .shortened))
                            if let p = store.prnPainLevel(d) {
                                Text("· ألم \(Digits.n(p))")
                            }
                            Image(systemName: "xmark.circle.fill")
                        }
                        .font(.caption.bold())
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(accent.opacity(0.14), in: Capsule())
                        .foregroundStyle(accent)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .confirmationDialog("تنبيه",
                            isPresented: Binding(get: { force != nil },
                                                 set: { if !$0 { force = nil } }),
                            titleVisibility: .visible,
                            presenting: force) { _ in
            Button("سجّلها رغم ذلك", role: .destructive) {
                store.logPrn(force: true)
                afterLogged()
            }
            Button("إلغاء", role: .cancel) {}
        } message: { reason in
            Text("\(reason) تأكد قبل ما تسجّل.")
        }
        .confirmationDialog("حذف هذا التسجيل؟",
                            isPresented: Binding(get: { removing != nil },
                                                 set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible,
                            presenting: removing) { d in
            Button("حذف", role: .destructive) { store.removePrn(d) }
            Button("إلغاء", role: .cancel) {}
        }
        .sheet(isPresented: $showSettings) {
            NavigationStack { PRNSettingsView(isSheet: true) }
                .appSheetEnv(store, settings)
        }
        .sheet(item: $painFor) { t in
            PainSheet(date: t.date).appSheetEnv(store, settings)
        }
    }
}

// MARK: - درجة الألم (اختياري)

struct PainSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: Store
    let date: Date

    private func color(_ n: Int) -> Color {
        n <= 3 ? Color.green : (n <= 6 ? Color.orange : Color.red)
    }

    var body: some View {
        VStack(spacing: 16) {
            Text("كيف درجة الألم الحين؟").font(.title3.bold())
            Text("اختياري، ويفيدك لما تراجع طبيبك.")
                .font(.footnote)
                .foregroundStyle(Color.softText)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4),
                      spacing: 10) {
                ForEach(0...10, id: \.self) { n in
                    Button {
                        store.setPrnPain(date, n)
                        dismiss()
                    } label: {
                        Text(Digits.n(n))
                            .font(.title3.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(color(n).opacity(0.2),
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundStyle(color(n))
                    }
                    .buttonStyle(.plain)
                }
            }

            Button("تخطي") { dismiss() }
        }
        .padding()
        .frame(maxHeight: .infinity, alignment: .top)
        .background(ThemedBackground().ignoresSafeArea())
        .presentationDetents([.medium])
    }
}

// MARK: - إعدادات المسكّن

struct PRNSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: Store
    @State private var cfg: PRNConfig
    let isSheet: Bool

    init(isSheet: Bool = false) {
        self.isSheet = isSheet
        _cfg = State(initialValue: Store.shared.prn)
    }

    var body: some View {
        Form {
            Section("المسكّن") {
                TextField("اسم المسكّن", text: $cfg.name)

                Picker("النوع", selection: $cfg.form) {
                    ForEach(MedForm.allCases) { f in
                        Label(f.title, systemImage: f.icon).tag(f)
                    }
                }

                Stepper(value: $cfg.dose, in: 0.5...20, step: cfg.form.step) {
                    HStack {
                        Text("كم في الجرعة")
                        Spacer()
                        Text(cfg.doseText).bold()
                    }
                }

                TextField("ملاحظة (اختياري)", text: $cfg.note, axis: .vertical)
            }

            Section {
                Picker("الفاصل بين الجرعتين", selection: $cfg.intervalMinutes) {
                    ForEach([60, 120, 180, 240, 300, 360, 480, 720], id: \.self) { m in
                        Text("كل \(Digits.n(m / 60)) ساعات").tag(m)
                    }
                }

                Stepper(value: $cfg.maxPerDay, in: 0...12) {
                    HStack {
                        Text("الحد الأقصى يومياً")
                        Spacer()
                        Text(cfg.maxPerDay == 0 ? "بدون حد" : Digits.n(cfg.maxPerDay)).bold()
                    }
                }
            } header: {
                Text("التوقيت")
            } footer: {
                Text("الفاصل والحد اليومي يحددهم طبيبك أو الصيدلي، والتطبيق ينبّهك لو سجّلت قبل وقتها.")
            }

            Section {
                Toggle("تحديد مدة بعدد الأيام",
                       isOn: Binding(get: { cfg.courseDays > 0 },
                                     set: { cfg.courseDays = $0 ? 5 : 0
                                            if !$0 { cfg.startDate = nil } }))
                if cfg.courseDays > 0 {
                    Stepper(value: $cfg.courseDays, in: 1...60) {
                        HStack {
                            Text("عدد الأيام")
                            Spacer()
                            Text(Digits.n(cfg.courseDays)).bold()
                        }
                    }
                    if let d = cfg.courseDay {
                        Text(cfg.courseEnded
                             ? "انتهت المدة"
                             : "اليوم \(dayOrdinal(d)) من \(Digits.n(cfg.courseDays))")
                            .foregroundStyle(Color.softText)
                    }
                    Button("ابدأ العدّ من اليوم") {
                        cfg.startDate = Calendar.current.startOfDay(for: Date())
                    }
                }
            } header: {
                Text("مدة الاستخدام")
            } footer: {
                Text("بعد ما تنتهي المدة، التطبيق ينبّهك قبل ما تسجّل جرعة جديدة.")
            }

            Section {
                Toggle("تتبع الكمية المتبقية", isOn: $cfg.tracksStock)
                if cfg.tracksStock {
                    Stepper(value: $cfg.stock, in: 0...5000, step: cfg.form == .liquid ? 10 : 1) {
                        HStack {
                            Text("المتوفر حالياً")
                            Spacer()
                            Text(fmt(cfg.stock)).bold()
                        }
                    }
                }
                Toggle("اسألني عن درجة الألم بعد كل جرعة", isOn: $cfg.askPain)
            } header: {
                Text("إضافات")
            } footer: {
                Text("درجة الألم من 0 إلى 10 تنحفظ مع وقت الجرعة وتدخل في ملخص الطبيب.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(ThemedBackground().ignoresSafeArea())
        .navigationTitle("إعدادات \(cfg.name)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isSheet {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                }
            }
        }
        .onChange(of: cfg) { c in store.updatePrn(c) }
    }
}
