import SwiftUI
import UIKit

// MARK: - خزانة الأدوية (صفحة مستقلة)

struct CabinetView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var settings: SettingsStore
    @State private var editing: Medication?
    @State private var deleting: Medication?
    @State private var query = ""

    private var filtered: [Medication] {
        query.isEmpty ? store.meds : store.meds.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            List {
                if !store.meds.isEmpty {
                    Text("عدد الأدوية \(Digits.n(store.meds.count)) · فعّالة اليوم \(Digits.n(store.activeMeds.count))")
                        .font(.footnote)
                        .foregroundStyle(Color.softText)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                if store.meds.isEmpty {
                    Text("الخزانة فاضية، اضغط + لإضافة دواء")
                        .foregroundStyle(Color.softText)
                        .frame(maxWidth: .infinity)
                        .card()
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }

                ForEach(filtered) { med in
                    CabinetCard(med: med,
                                onEdit: { editing = med },
                                onPause: { store.setPaused(med.id, !med.paused) },
                                onDelete: { deleting = med })
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                deleting = med
                            } label: {
                                Label("حذف", systemImage: "trash")
                            }
                            Button {
                                editing = med
                            } label: {
                                Label("تعديل", systemImage: "pencil")
                            }
                            .tint(Color.blue)
                        }
                        .swipeActions(edge: .leading) {
                            Button {
                                store.setPaused(med.id, !med.paused)
                            } label: {
                                Label(med.paused ? "استئناف" : "إيقاف",
                                      systemImage: med.paused ? "play.fill" : "pause.fill")
                            }
                            .tint(Color.orange)
                        }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(ThemedBackground().ignoresSafeArea())
            .navigationTitle("خزانة الأدوية")
            .searchable(text: $query, prompt: "ابحث عن دواء")
            .toolbar {
                // في الواجهة العربية (RTL) هذا المكان هو أعلى اليمين
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        editing = Medication.blank(colorIndex: store.nextColorIndex)
                    } label: {
                        Image(systemName: "plus.circle.fill").font(.title2)
                    }
                    .accessibilityLabel("إضافة دواء")
                }
            }
            .sheet(item: $editing) { med in
                MedEditor(med: med).appSheetEnv(store, settings)
            }
            .confirmationDialog("حذف الدواء؟",
                                isPresented: Binding(get: { deleting != nil },
                                                     set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible,
                                presenting: deleting) { med in
                Button("حذف \(med.name)", role: .destructive) { store.delete(med.id) }
                Button("إلغاء", role: .cancel) {}
            } message: { _ in
                Text("ينحذف الدواء وكل تسجيلاته من اليوم.")
            }
        }
    }
}

struct CabinetCard: View {
    @Environment(\.accent) private var accent
    let med: Medication
    let onEdit: () -> Void
    let onPause: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button(action: onEdit) {
                    HStack(spacing: 10) {
                        MedIcon(med: med, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(med.name).font(.headline)
                            Text("\(med.doseText) · \(med.frequencyText)")
                                .font(.subheadline).foregroundStyle(Color.softText)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Menu {
                    Button { onEdit() } label: { Label("تعديل", systemImage: "pencil") }
                    Button { onPause() } label: {
                        Label(med.paused ? "استئناف" : "إيقاف مؤقت",
                              systemImage: med.paused ? "play.fill" : "pause.fill")
                    }
                    Button(role: .destructive) { onDelete() } label: {
                        Label("حذف", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                        .foregroundStyle(accent)
                        .frame(width: 36, height: 36)
                }
            }

            if med.meal != .unspecified || !med.note.isEmpty {
                let extra = [med.meal == .unspecified ? "" : med.meal.title, med.note]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
                Text(extra).font(.footnote).foregroundStyle(Color.softText)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84))], alignment: .leading, spacing: 6) {
                ForEach(med.sortedSlots) { t in
                    Text(t.label)
                        .font(.caption.bold())
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(t.period.color.opacity(0.15), in: Capsule())
                        .foregroundStyle(t.period.color)
                }
                if med.paused {
                    badge("موقوف مؤقتاً", Color.gray)
                }
                if let d = med.courseDaysLeft {
                    badge(d == 0 ? "انتهت المدة" : "باقي \(Digits.n(d)) يوم", Color.orange)
                }
            }

            if med.tracksStock {
                HStack(spacing: 6) {
                    Image(systemName: med.isLow ? "exclamationmark.triangle.fill" : "shippingbox.fill")
                    Text(stockLine)
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(med.isLow ? Color.orange : Color.softText)
            }
        }
        .opacity(med.paused ? 0.65 : 1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func badge(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.caption.bold())
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }

    private var stockLine: String {
        var s = "المتوفر: \(med.stockText)"
        if let d = med.daysLeft { s += " · يكفي حوالي \(Digits.n(d)) يوم" }
        return s
    }
}

// MARK: - إضافة / تعديل دواء

struct MedEditor: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: Store
    @State private var med: Medication
    @State private var hasEnd: Bool
    @State private var endDate: Date
    @State private var pickHour = 12
    @State private var pickMinute = 0
    @State private var confirmDelete = false
    @State private var photoEdit: PhotoEdit = .unchanged

    private static let presets = [DoseTime(hour: 8, minute: 0),
                                  DoseTime(hour: 14, minute: 0),
                                  DoseTime(hour: 20, minute: 0)]

    init(med: Medication) {
        _med = State(initialValue: med)
        _hasEnd = State(initialValue: med.endDate != nil)
        _endDate = State(initialValue: med.endDate
                         ?? (Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()))
    }

    private var isNew: Bool { !store.meds.contains { $0.id == med.id } }

    private var canSave: Bool {
        !med.name.trimmingCharacters(in: .whitespaces).isEmpty && !med.times.isEmpty
    }

    private var allTimes: [DoseTime] {
        Array(Set(Self.presets + med.times)).sorted()
    }

    private func toggleTime(_ t: DoseTime) {
        if let i = med.times.firstIndex(of: t) {
            med.times.remove(at: i)
        } else {
            med.times.append(t)
            med.times.sort()
        }
    }

    private func addPicked() {
        let t = DoseTime(hour: pickHour, minute: pickMinute)
        if !med.times.contains(t) {
            med.times.append(t)
            med.times.sort()
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("بيانات الدواء") {
                    TextField("اسم الدواء", text: $med.name)

                    Picker("شكل الدواء", selection: $med.form) {
                        ForEach(MedForm.allCases) { f in
                            Label(f.title, systemImage: f.icon).tag(f)
                        }
                    }

                    Stepper(value: $med.dose, in: 0.5...20, step: med.form.step) {
                        HStack {
                            Text("جرعة واحدة")
                            Spacer()
                            Text(med.doseText).bold()
                        }
                    }

                    TextField("ملاحظات إضافية", text: $med.note, axis: .vertical)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("لون الدواء").font(.subheadline).foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 10)], spacing: 10) {
                            ForEach(0..<MedPalette.hexes.count, id: \.self) { i in
                                Circle()
                                    .fill(MedPalette.color(i))
                                    .frame(width: 34, height: 34)
                                    .overlay {
                                        if med.colorIndex == i {
                                            Image(systemName: "checkmark")
                                                .font(.caption.bold())
                                                .foregroundStyle(Color.white)
                                        }
                                    }
                                    .onTapGesture { med.colorIndex = i }
                            }
                        }
                    }
                }

                MedPhotoSection(medID: med.id, edit: $photoEdit)

                Section("التعليمات والمواعيد") {
                    Picker("علاقة الوجبة", selection: $med.meal) {
                        ForEach(MealRelation.allCases) { m in
                            Text(m.title).tag(m)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("أوقات الأخذ").font(.subheadline).foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92))], spacing: 8) {
                            ForEach(allTimes) { t in
                                let on = med.times.contains(t)
                                Text(t.label)
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(on ? t.period.color.opacity(0.18) : Color.gray.opacity(0.12),
                                                in: Capsule())
                                    .foregroundStyle(on ? t.period.color : Color.secondary)
                                    .onTapGesture { toggleTime(t) }
                            }
                        }
                    }

                    HStack {
                        Text("وقت آخر")
                        Spacer()
                        TimeOfDayPicker(hour: $pickHour, minute: $pickMinute)
                        Button("إضافة") { addPicked() }
                            .buttonStyle(.borderless)
                    }
                }

                Section {
                    Toggle("تتبع الحبات المتبقية", isOn: $med.tracksStock)
                    if med.tracksStock {
                        HStack {
                            Text("العدد المتوفر حالياً:")
                            Spacer()
                            NumberField(placeholder: "0", value: $med.stock)
                            Stepper("", value: $med.stock, in: 0...5000,
                                    step: med.form == .liquid ? 10 : 1)
                                .labelsHidden()
                        }
                        HStack {
                            Text("تنبيه النقص عند:")
                            Spacer()
                            NumberField(placeholder: "0", value: $med.lowStockAt)
                            Stepper("", value: $med.lowStockAt, in: 0...500, step: 1)
                                .labelsHidden()
                        }
                    }
                } header: {
                    Text("إدارة المخزون")
                } footer: {
                    if med.tracksStock {
                        Text("ينقص المخزون تلقائياً كل ما علّمت جرعة، ويجيك إشعار لما يوصل حد التنبيه.")
                    }
                }

                Section {
                    Toggle("تحديد مدة العلاج", isOn: $hasEnd)
                    if hasEnd {
                        DatePicker("آخر يوم", selection: $endDate, in: Date()...,
                                   displayedComponents: .date)
                    }
                    Toggle("إيقاف مؤقت", isOn: $med.paused)
                } header: {
                    Text("مدة العلاج")
                } footer: {
                    Text("لو حددت مدة، الدواء يختفي من جدولك تلقائياً بعد آخر يوم. الإيقاف المؤقت يخفيه بدون ما تحذفه.")
                }

                if !isNew {
                    Section {
                        Button("حذف الدواء", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(ThemedBackground().ignoresSafeArea())
            .keyboardTools()
            .navigationTitle(isNew ? "دواء جديد" : "بيانات الدواء")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        med.name = med.name.trimmingCharacters(in: .whitespaces)
                        med.endDate = hasEnd ? endDate : nil
                        store.upsert(med)
                        switch photoEdit {
                        case .replaced(let img): MedPhotos.shared.save(img, for: med.id)
                        case .removed: MedPhotos.shared.delete(med.id)
                        case .unchanged: break
                        }
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
            .onChange(of: med.form) { f in
                if f == .injection { med.dose = max(1, med.dose.rounded()) }
            }
            .confirmationDialog("حذف هذا الدواء؟", isPresented: $confirmDelete,
                                titleVisibility: .visible) {
                Button("حذف", role: .destructive) {
                    store.delete(med.id)
                    dismiss()
                }
            }
        }
    }
}
