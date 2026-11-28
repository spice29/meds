import SwiftUI
import LocalAuthentication
import UIKit

// ملاحظة: اسم الملف MedsApp.swift عشان يستبدل ملف التطبيق القديم تلقائياً عند الرفع على GitHub.

/// يضبط مستقبل الإشعارات قبل ما يخلص تشغيل التطبيق (مهم لما يفتح من الضغط على إشعار)
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        NotificationManager.shared.configure()
        return true
    }
}

@main
struct JoratiApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = Store.shared
    @StateObject private var settings = SettingsStore.shared

    init() {
        SoundLibrary.installAll()
        NotificationManager.shared.configure()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(settings)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.accent, settings.value.theme.accent)
                .tint(settings.value.theme.accent)
                .task {
                    await NotificationManager.shared.requestAuthorization()
                    NotificationManager.shared.reschedule(store.activeMeds)
                    store.refreshEndOfDay()
                    store.refreshPrnReminder()
                }
        }
    }
}

// MARK: - التبويبات

enum AppTab: Int, CaseIterable, Identifiable {
    case today, cabinet, history, settings
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .today: return "اليوم"
        case .cabinet: return "الخزانة"
        case .history: return "السجل"
        case .settings: return "الإعدادات"
        }
    }

    var icon: String {
        switch self {
        case .today: return "checklist"
        case .cabinet: return "pills.fill"
        case .history: return "chart.bar.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

/// شريط سفلي عائم: أيقونات كبيرة وواضحة، والتبويب النشط يتنقّل بحركة ناعمة
struct FloatingTabBar: View {
    @Binding var selection: AppTab
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.accent) private var accent
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { t in
                let on = selection == t
                Button {
                    if settings.value.haptics {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.72)) {
                        selection = t
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon)
                            .font(.system(size: 21, weight: .semibold))
                            .scaleEffect(on ? 1.18 : 1.0)
                            .offset(y: on ? -1 : 0)
                        Text(t.title)
                            .font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(on ? Color.onAccent : Color.softText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        if on {
                            Capsule()
                                .fill(accent)
                                .shadow(color: accent.opacity(0.4), radius: 8, x: 0, y: 3)
                                .matchedGeometryEffect(id: "tabBG", in: ns)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t.title)
            }
        }
        .padding(6)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.16), radius: 14, x: 0, y: 6)
        .frame(maxWidth: 520)
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.scenePhase) private var phase
    @State private var tab: AppTab = .today
    @State private var locked: Bool
    private let tick = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    init() {
        _locked = State(initialValue: AppSettings.load().requireBiometric)
    }

    var body: some View {
        ZStack {
            ThemedBackground().ignoresSafeArea()

            // المحتوى فوق، والشريط السفلي تحته (ما يغطي آخر الصفحة)
            VStack(spacing: 0) {
                Group {
                    switch tab {
                    case .today: TodayView()
                    case .cabinet: CabinetView()
                    case .history: HistoryView()
                    case .settings: SettingsView()
                    }
                }
                .id(tab)
                .transition(.opacity.combined(with: .scale(scale: 0.985)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .dynamicTypeSize(settings.value.fontScale.size)

                FloatingTabBar(selection: $tab)
                    .dynamicTypeSize(.large)
            }
        }
        .preferredColorScheme(settings.value.appearance.scheme(at: Date()))
        .overlay {
            if locked {
                LockView(unlock: authenticate)
            }
        }
        .onAppear {
            DispatchQueue.main.async { KeyboardHelper.install() }
            if locked { authenticate() }
        }
        .onReceive(tick) { _ in store.refresh() }
        .onChange(of: phase) { p in
            if p == .active {
                KeyboardHelper.install()
                store.appBecameActive()
                if locked { authenticate() }
            } else if p == .background && settings.value.requireBiometric {
                locked = true
            }
        }
    }

    private func authenticate() {
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else {
            locked = false
            return
        }
        ctx.evaluatePolicy(.deviceOwnerAuthentication,
                           localizedReason: "افتح جرعتي لعرض أدويتك") { ok, _ in
            DispatchQueue.main.async {
                if ok { locked = false }
            }
        }
    }
}

struct LockView: View {
    let unlock: () -> Void

    var body: some View {
        ZStack {
            ThemedBackground().ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "lock.fill").font(.system(size: 44))
                Text("جرعتي مقفل").font(.title2.bold())
                Button("فتح") { unlock() }
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}
