import SwiftUI
import PhotosUI
import UIKit

// MARK: - صور علب الأدوية (تنحفظ على الجهاز فقط)

/// يحفظ صورة لكل دواء في مجلد التطبيق، ويخزّنها مؤقتاً في الذاكرة عشان العرض يكون سريع.
@MainActor
final class MedPhotos: ObservableObject {
    static let shared = MedPhotos()

    /// يتغيّر مع كل حفظ أو حذف عشان الشاشات تتحدث
    @Published private(set) var version = 0
    private var cache: [UUID: UIImage] = [:]
    private var missing: Set<UUID> = []

    private let folder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("MedPhotos", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private func url(_ id: UUID) -> URL { folder.appendingPathComponent(id.uuidString + ".jpg") }

    func image(for id: UUID) -> UIImage? {
        if let img = cache[id] { return img }
        if missing.contains(id) { return nil }
        if let data = try? Data(contentsOf: url(id)), let img = UIImage(data: data) {
            cache[id] = img
            return img
        }
        missing.insert(id)
        return nil
    }

    func hasPhoto(_ id: UUID) -> Bool { image(for: id) != nil }

    /// يصغّر الصورة (أطول ضلع 900 نقطة) ويحفظها JPEG
    func save(_ image: UIImage, for id: UUID) {
        let small = Self.resized(image, maxSide: 900)
        guard let data = small.jpegData(compressionQuality: 0.8) else { return }
        try? data.write(to: url(id), options: .atomic)
        cache[id] = small
        missing.remove(id)
        version += 1
    }

    func delete(_ id: UUID) {
        try? FileManager.default.removeItem(at: url(id))
        cache[id] = nil
        missing.insert(id)
        version += 1
    }

    func deleteAll() {
        if let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
            for f in files { try? FileManager.default.removeItem(at: f) }
        }
        cache = [:]
        missing = []
        version += 1
    }

    static func resized(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxSide, longest > 0 else { return image }
        let scale = maxSide / longest
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

// MARK: - أيقونة الدواء: صورة العلبة لو موجودة، وإلا أيقونة الشكل بلون الدواء

struct MedIcon: View {
    @ObservedObject private var photos = MedPhotos.shared
    let med: Medication
    var size: CGFloat = 38

    var body: some View {
        let _ = photos.version
        Group {
            if let img = photos.image(for: med.id) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(med.color, lineWidth: 2.5))
            } else {
                Image(systemName: med.form.icon)
                    .font(.system(size: size * 0.45, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: size, height: size)
                    .background(med.color, in: Circle())
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - عرض الصورة بالحجم الكامل

struct MedPhotoViewer: View {
    @Environment(\.dismiss) private var dismiss
    let name: String
    let image: UIImage

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding()
            }
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                }
            }
        }
    }
}

// MARK: - الكاميرا (UIImagePickerController)

struct CameraPicker: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onPick: (UIImage) -> Void

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.allowsEditing = false
        p.delegate = context.coordinator
        return p
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.onPick(img) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

// MARK: - قسم الصورة داخل شاشة تعديل الدواء

/// الصورة ما تنحفظ إلا لما تضغط «حفظ» في شاشة الدواء
enum PhotoEdit: Equatable {
    case unchanged
    case replaced(UIImage)
    case removed

    static func == (a: PhotoEdit, b: PhotoEdit) -> Bool {
        switch (a, b) {
        case (.unchanged, .unchanged), (.removed, .removed): return true
        case let (.replaced(x), .replaced(y)): return x === y
        default: return false
        }
    }
}

struct MedPhotoSection: View {
    @ObservedObject private var photos = MedPhotos.shared
    let medID: UUID
    @Binding var edit: PhotoEdit
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var loading = false

    private var current: UIImage? {
        switch edit {
        case .replaced(let img): return img
        case .removed: return nil
        case .unchanged:
            let _ = photos.version
            return photos.image(for: medID)
        }
    }

    var body: some View {
        Section {
            if let img = current {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
            } else if loading {
                HStack { Spacer(); ProgressView(); Spacer() }
            }

            PhotosPicker(selection: $pickerItem, matching: .images) {
                Label(current == nil ? "اختيار صورة من الألبوم" : "تغيير الصورة من الألبوم",
                      systemImage: "photo.on.rectangle")
            }

            if CameraPicker.isAvailable {
                Button {
                    showCamera = true
                } label: {
                    Label("تصوير العلبة بالكاميرا", systemImage: "camera.fill")
                }
            }

            if current != nil {
                Button(role: .destructive) {
                    edit = .removed
                } label: {
                    Label("حذف الصورة", systemImage: "trash")
                }
            }
        } header: {
            Text("صورة العلبة")
        } footer: {
            Text("الصورة تساعدك تميّز الدواء بسرعة. تنحفظ على جهازك فقط، وما تدخل في النسخة الاحتياطية النصية.")
        }
        .onChange(of: pickerItem) { item in
            guard let item else { return }
            loading = true
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                await MainActor.run {
                    if let data, let img = UIImage(data: data) {
                        edit = .replaced(MedPhotos.resized(img, maxSide: 900))
                    }
                    loading = false
                    pickerItem = nil
                }
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { img in
                edit = .replaced(MedPhotos.resized(img, maxSide: 900))
            }
            .ignoresSafeArea()
        }
    }
}
