import SwiftUI
import UIKit
import UserNotifications
import LocalAuthentication

// MARK: - الإعدادات

struct SettingsView: View {
    @EnvironmentObject var settingsStore: SettingsStore
    @EnvironmentObject var store: Store
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var notifOK = true
    @State private var showBackup = false
    @State private var resetKind: ResetKind?

    private var eodDate: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: settingsStore.value.endOfDayHour,
                                      minute: settingsStore.value.endOfDayMinute,
                                      second: 0, of: Date()) ?? Date()
            },
            set: { d in
                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                settingsStore.value.endOfDayHour = c.hour ?? 22
                settingsStore.value.endOfDayMinute = c.minute ?? 0
            })
    }

    var body: some View {
        NavigationStack {
            Form {
                displaySection
                dayStartSection
                remindersSection
                prnSection
                soundSection
                confirmSection
                privacySection
                dataSection
                dangerSection
                aboutSection
                Section { Color.clear.frame(height: 16) }
                    .listRowBackground(Color.clear)
            }
            .scrollContentBackground(.hidden)
            .background(ThemedBackground().ignoresSafeArea())
            .keyboardTools()
            .navigationTitle("الإعدادات")
            .task { notifOK = await NotificationManager.shared.isAuthorized() }
            .onChange(of: phase) { p in
                if p == .active {
                    Task { notifOK = await NotificationManager.shared.isAuthorized() }
                }
            }
            .sheet(isPresented: $showBackup) {
                BackupView().appSheetEnv(store, settingsStore)
            }
            .sheet(item: $resetKind) { k in
                ResetSheet(kind: k).appSheetEnv(store, settingsStore)
            }
        }
    }

    private var versionLine: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "-"
        return "جرعتي · الإصدار " + Digits.s("\(v) (\(b))")
    }

    // MARK: العرض

    private var displaySection: some View {
        Section {
            Picker("الوضع", selection: $settingsStore.value.appearance) {
                ForEach(AppearanceMode.allCases) { m in
                    Text(m.title).tag(m)
                }
            }

            HStack(spacing: 14) {
                ForEach(AppTheme.allCases) { t in
                    let selected = settingsStore.value.theme == t
                    VStack(spacing: 6) {
                        Circle()
                            .fill(LinearGradient(colors: t.hero,
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 46, height: 46)
                            .overlay {
                                if selected {
                                    Image(systemName: "checkmark")
                                        .font(.headline)
                                        .foregroundStyle(Color.white)
                                }
                            }
                            .overlay {
                                Circle()
                                    .stroke(selected ? t.accent : Color.clear, lineWidth: 3)
                                    .padding(-4)
                            }
                        Text(t.title).font(.caption)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                    .onTapGesture { settingsStore.value.theme = t }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("حجم الخط").font(.subheadline)
                Picker("حجم الخط", selection: $settingsStore.value.fontScale) {
                    ForEach(FontScale.allCases) { f in
                        Text(f.title).tag(f)
                    }
                }
                .pickerStyle(.segmented)
            }

            TextField("اسمك (يظهر في التحية)", text: $settingsStore.value.userName)

            Toggle("الأرقام العربية (١٢٣)", isOn: $settingsStore.value.arabicDigits)

            Picker("التاريخ الهجري", selection: $settingsStore.value.hijriOffset) {
                Text("يوم أقل").tag(-1)
                Text("حسب أم القرى").tag(0)
                Text("يوم أكثر").tag(1)
            }
        } header: {
            Text("العرض والمظهر")
        } footer: {
            Text("الليلي التلقائي: داكن من 7 مساءً إلى 6 صباحاً. حجم الخط يتغير في كل التطبيق، والشاشات تتمرّر لو كبّرته، والشريط السفلي يظل بحجم ثابت عشان ما يتزاحم.")
        }
    }

    // MARK: بداية اليوم

    private var dayStartSection: some View {
        Section {
            Picker("بداية اليوم", selection: $settingsStore.value.dayStartHour) {
                ForEach(0..<7, id: \.self) { h in
                    Text(h == 0 ? Digits.s("12:00") + " صباحاً (منتصف الليل)" : Digits.s("\(h):00") + " صباحاً").tag(h)
                }
            }
        } header: {
            Text("اليوم")
        } footer: {
            Text("لو جرعاتك تبدأ بعد منتصف الليل (مثل الساعة 1 صباحاً)، خلّ بداية اليوم 3 أو 6 صباحاً عشان تنحسب مع اليوم اللي قبلها.")
        }
    }

    // MARK: التذكيرات

    private var remindersSection: some View {
        Section {
            if !notifOK {
                HStack(spacing: 10) {
                    Image(systemName: "bell.slash.fill").foregroundStyle(Color.orange)
                    Text("الإشعارات مقفلة من إعدادات الجهاز").font(.subheadline)
                    Spacer()
                    Button("فتح") {
                        if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) }
                    }
                    .buttonStyle(.borderless)
                }
            }

            Toggle("تذكيرات الجرعات", isOn: $settingsStore.value.remindersEnabled)

            if settingsStore.value.remindersEnabled {
                Picker("مدة التأجيل", selection: $settingsStore.value.snoozeMinutes) {
                    ForEach([5, 10, 15, 20, 30], id: \.self) { m in
                        Text("\(m) دقيقة").tag(m)
                    }
                }
            }

            Toggle("تنبيه نقص المخزون", isOn: $settingsStore.value.lowStockAlerts)
            Toggle("تنبيه لما يحل موعد المسكّن", isOn: $settingsStore.value.prnReadyReminder)

            Toggle("تذكير تأكيد نهاية اليوم", isOn: $settingsStore.value.endOfDayReminder)
            if settingsStore.value.endOfDayReminder {
                HStack {
                    Text("وقت التذكير")
                    Spacer()
                    TimeOfDayPicker(hour: $settingsStore.value.endOfDayHour,
                                    minute: $settingsStore.value.endOfDayMinute)
                }
            }
        } header: {
            Text("التذكيرات والإشعارات")
        } footer: {
            Text("تذكير نهاية اليوم يوصلك فقط لو ما أكّدت إتمام جرعات اليوم.")
        }
    }

    // MARK: المسكّن

    private var prnSection: some View {
        Section {
            Toggle(isOn: Binding(get: { store.prn.enabled },
                                 set: { store.setPrnEnabled($0) })) {
                Label("تفعيل المسكّن", systemImage: "cross.vial.fill")
            }
            if store.prn.enabled {
                NavigationLink {
                    PRNSettingsView()
                } label: {
                    Label("إعدادات المسكّن", systemImage: "slider.horizontal.3")
                }
            }
        } header: {
            Text("المسكّن (عند الحاجة)")
        } footer: {
            Text(store.prn.enabled
                 ? "غيّر اسم المسكّن ونوعه وعدد الحبات والفاصل بين الجرعات ومدة الاستخدام بالأيام."
                 : "المسكّن مقفل: ما يظهر في الرئيسية ولا تجيك تنبيهاته. فعّله لو احتجته (السجل القديم يبقى).")
        }
    }

    // MARK: الصوت

    private var soundSection: some View {
        Section {
            Toggle("تشغيل صوت الإشعارات", isOn: $settingsStore.value.soundEnabled)

            if settingsStore.value.soundEnabled {
                ForEach(NotifSound.allCases) { s in
                    HStack {
                        Image(systemName: "speaker.wave.2.fill")
                            .foregroundStyle(Color.softText)
                        Text(s.title)
                        Spacer()
                        if settingsStore.value.sound == s {
                            Image(systemName: "checkmark")
                                .foregroundStyle(settingsStore.value.theme.accent)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        settingsStore.value.sound = s
                        SoundPlayer.shared.preview(s)
                    }
                }
            }
        } header: {
            Text("الصوت")
        } footer: {
            Text("اضغط على النغمة لتسمعها وتختارها. النغمات مصمّمة عالية وطويلة، لكن قوتها الفعلية تتبع صوت الرنين في جهازك، فخلّه مرتفع وتأكد إن الصامت وأوضاع التركيز مطفية.")
        }
    }

    // MARK: التأكيدات

    private var confirmSection: some View {
        Section {
            Toggle("قفل الجرعات بعد التأكيد", isOn: $settingsStore.value.lockConfirmed)
            if settingsStore.value.lockConfirmed {
                Toggle("السماح بالتراجع عن التأكيد", isOn: $settingsStore.value.allowUndoConfirm)
            }
            Toggle("اهتزاز عند التأكيد", isOn: $settingsStore.value.haptics)
        } header: {
            Text("التأكيدات")
        } footer: {
            Text("بعد ما تأكّد جرعات وقت معيّن تنقفل علامات الصح فيه، فما تنشال بالغلط. التراجع يحتاج ضغطة مقصودة على زر مخصص.")
        }
    }

    // MARK: الخصوصية

    private var privacySection: some View {
        Section {
            Toggle("قفل التطبيق (Face ID أو رمز الجهاز)", isOn: $settingsStore.value.requireBiometric)
        } header: {
            Text("الخصوصية")
        } footer: {
            Text("يحمي بيانات أدويتك لو أحد فتح جوالك أو آيبادك.")
        }
    }

    // MARK: البيانات

    private var dataSection: some View {
        Section {
            Button {
                showBackup = true
            } label: {
                Label("نسخة احتياطية واستعادة", systemImage: "externaldrive.fill.badge.checkmark")
            }
            ShareLink(item: store.doctorReport()) {
                Label("مشاركة ملخص للطبيب", systemImage: "doc.text.fill")
            }
        } header: {
            Text("البيانات")
        } footer: {
            Text("الملخص نص فيه أدويتك والتزامك آخر 14 يوم واستخدام المسكّن، ترسله للطبيب لو حبيت.")
        }
    }

    private var dangerSection: some View {
        Section {
            Button(role: .destructive) {
                resetKind = .deleteMeds
            } label: {
                Label("حذف كل الأدوية", systemImage: "trash.fill")
            }
            Button(role: .destructive) {
                resetKind = .factory
            } label: {
                Label("إعادة التطبيق كأنه جديد", systemImage: "arrow.counterclockwise.circle.fill")
            }
        } header: {
            Text("منطقة الخطر")
        } footer: {
            Text("العمليتان تحتاجان كود تأكيد وFace ID أو رمز الجهاز، ولا يمكن التراجع عنهما.")
        }
    }

    private var dataSectionOld: some View {
        Section {
            Button {
                showBackup = true
            } label: {
                Label("نسخة احتياطية واستعادة", systemImage: "externaldrive.fill.badge.checkmark")
            }
        } header: {
            Text("البيانات")
        }
    }

    // MARK: عن التطبيق

    private var aboutSection: some View {
        Section {
            NavigationLink {
                DeveloperView()
            } label: {
                Label("صفحة المطور", systemImage: "person.crop.circle.badge.checkmark")
            }
        } header: {
            Text("عن التطبيق")
        } footer: {
            Text(versionLine)
        }
    }
}

// MARK: - النسخ الاحتياطي

struct BackupView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: Store
    @State private var text = ""
    @State private var message: String?
    @State private var askImport = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ShareLink(item: store.exportBackup()) {
                        Label("مشاركة النسخة الاحتياطية", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        UIPasteboard.general.string = store.exportBackup()
                        message = "تم نسخ النسخة الاحتياطية للحافظة ✅"
                    } label: {
                        Label("نسخ للحافظة", systemImage: "doc.on.doc")
                    }
                } header: {
                    Text("تصدير")
                } footer: {
                    Text("تحفظ كل شي: الأدوية والسجل والتأكيدات. احفظها في الملاحظات أو أرسلها لنفسك.")
                }

                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 140)
                        .font(.system(.footnote, design: .monospaced))
                    Button("استيراد من النص") { askImport = true }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } header: {
                    Text("استيراد")
                } footer: {
                    Text("الصق نسخة احتياطية سابقة. الاستيراد يستبدل بيانات التطبيق الحالية.")
                }

                if let m = message {
                    Section { Text(m) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ThemedBackground().ignoresSafeArea())
            .keyboardTools()
            .navigationTitle("نسخة احتياطية")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                }
            }
            .confirmationDialog("استبدال البيانات الحالية؟", isPresented: $askImport,
                                titleVisibility: .visible) {
                Button("استيراد", role: .destructive) {
                    if store.importBackup(text) {
                        message = "تم الاستيراد بنجاح ✅"
                        text = ""
                    } else {
                        message = "النص غير صالح، تأكد إنك نسخته كامل."
                    }
                }
                Button("إلغاء", role: .cancel) {}
            }
        }
    }
}

// MARK: - صفحة المطور

struct DeveloperView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: SettingsStore
    @State private var authText = "..."
    @State private var pending: [PendingInfo] = []
    @State private var message: String?

    // غيّر الاسم من هنا
    private let developerName = "أبو ريماس"

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-"
    }

    private var build: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "-"
    }

    private var bundleId: String {
        Bundle.main.bundleIdentifier ?? "-"
    }

    private func reload() async {
        authText = await NotificationManager.shared.authStatusText()
        pending = await NotificationManager.shared.pendingInfo()
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 10) {
                    Image(systemName: "pills.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(Color.white)
                        .frame(width: 76, height: 76)
                        .background(LinearGradient(colors: settings.value.theme.hero,
                                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    Text("جرعتي").font(.title2.bold())
                    Text("تطوير \(developerName)").foregroundStyle(.secondary)
                    Text("بياناتك محفوظة على جهازك فقط، والتطبيق ما يتصل بأي إنترنت.")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }

            Section("معلومات التطبيق") {
                LabeledContent("الإصدار", value: "\(version) (\(build))")
                LabeledContent("معرّف الحزمة", value: bundleId)
                LabeledContent("الجهاز", value: UIDevice.current.model)
                LabeledContent("نظام iOS", value: UIDevice.current.systemVersion)
                LabeledContent("عدد الأدوية", value: "\(store.meds.count)")
                LabeledContent("جرعات اليوم", value: "\(store.doneToday)/\(store.totalToday)")
            }

            Section {
                LabeledContent("إذن الإشعارات", value: authText)
                LabeledContent("إشعارات مجدولة", value: "\(pending.count)")
                ForEach(pending) { p in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.title).font(.subheadline)
                        if let d = p.next {
                            Text(dateTimeText(d))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("حالة الإشعارات")
            } footer: {
                Text("هذي قائمة الإشعارات المجدولة فعلياً في جهازك، مفيدة للتأكد إن التذكيرات شغالة.")
            }

            Section("أدوات") {
                Button {
                    NotificationManager.shared.sendTest()
                    message = "راح يوصلك إشعار تجريبي بعد 5 ثواني ⏱️"
                } label: {
                    Label("إرسال إشعار تجريبي", systemImage: "bell.badge")
                }

                Button {
                    NotificationManager.shared.reschedule(store.activeMeds)
                    store.refreshEndOfDay()
                    message = "تمت إعادة جدولة الإشعارات ✅"
                    Task {
                        try? await Task.sleep(nanoseconds: 700_000_000)
                        await reload()
                    }
                } label: {
                    Label("إعادة جدولة الإشعارات", systemImage: "arrow.triangle.2.circlepath")
                }

                Button {
                    SoundPlayer.shared.preview(settings.value.sound)
                } label: {
                    Label("تجربة النغمة الحالية", systemImage: "speaker.wave.2")
                }

                if let m = message {
                    Text(m).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(ThemedBackground().ignoresSafeArea())
        .navigationTitle("صفحة المطور")
        .navigationBarTitleDisplayMode(.inline)
        .task { await reload() }
    }
}


// MARK: - الحذف وإعادة الضبط

enum ResetKind: String, Identifiable {
    case deleteMeds, factory
    var id: String { rawValue }
}

struct ResetSheet: View {
    let kind: ResetKind
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: Store
    @State private var code = String(Int.random(in: 1000...9999))
    @State private var typed = ""
    @State private var busy = false
    @State private var done = false
    @State private var error: String?

    private var title: String { kind == .factory ? "إعادة التطبيق كأنه جديد" : "حذف كل الأدوية" }

    private var details: String {
        kind == .factory
        ? "يُحذف: كل الأدوية، السجل والتأكيدات، إعدادات المسكّن، وكل الإعدادات (ترجع للافتراضي) والتنبيهات المجدولة. يرجع التطبيق فاضي مثل أول تشغيل."
        : "يُحذف: كل الأدوية وتنبيهاتها وسجل اليوم. يبقى: السجل القديم، إعدادات المسكّن، وإعدادات التطبيق."
    }

    private func normalized(_ s: String) -> String {
        let map: [Character: Character] = ["٠":"0","١":"1","٢":"2","٣":"3","٤":"4","٥":"5","٦":"6","٧":"7","٨":"8","٩":"9"]
        return String(s.map { map[$0] ?? $0 }).trimmingCharacters(in: .whitespaces)
    }

    private var codeOK: Bool { normalized(typed) == code }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(details)
                    Text("ما فيه تراجع بعد التأكيد.").foregroundStyle(.red)
                }
                Section {
                    ShareLink(item: store.exportBackup()) {
                        Label("احفظ نسخة احتياطية أول", systemImage: "square.and.arrow.up")
                    }
                } footer: {
                    Text("ننصحك تحفظ نسخة قبل الحذف، تقدر ترجّعها لاحقاً من النسخ الاحتياطي.")
                }
                Section {
                    Text(Digits.s(code))
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .frame(maxWidth: .infinity)
                    TextField("اكتب الكود هنا", text: $typed)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                } header: {
                    Text("كود التأكيد")
                }
                if let e = error {
                    Section { Text(e).foregroundStyle(.red) }
                }
                Section {
                    Button(role: .destructive) {
                        authenticate()
                    } label: {
                        Text(busy ? "..." : title).frame(maxWidth: .infinity)
                    }
                    .disabled(!codeOK || busy)
                }
            }
            .keyboardTools()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { dismiss() }
                }
            }
            .alert("تم", isPresented: $done) {
                Button("تمام") { dismiss() }
            } message: {
                Text(kind == .factory ? "رجع التطبيق كأنه جديد." : "انحذفت كل الأدوية.")
            }
        }
    }

    private func authenticate() {
        error = nil
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else {
            // ما فيه رمز جهاز: نكتفي بكود التأكيد
            perform()
            return
        }
        busy = true
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "تأكيد " + title) { ok, _ in
            DispatchQueue.main.async {
                busy = false
                if ok { perform() } else { error = "ما تم التحقق، ما انحذف شيء." }
            }
        }
    }

    private func perform() {
        if kind == .factory { store.factoryReset() } else { store.deleteAllMeds() }
        done = true
    }
}
