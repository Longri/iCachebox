import CacheboxCore
import PhotosUI
import SwiftUI

// The picture row of the log editor (Cachebox `EditDraft` has a camera button beside the text).
//
// Cachebox lets the user take a photo and keeps it with the draft; iCacheBox does the same and adds the
// photo library, a title and a text per picture - geocaching.com shows both under the picture.

/// The row of pictures under the log text: what is there, and the two ways to add one.
struct LogEditorImages: View {
    /// The draft the pictures hang on. A draft gets its uuid when it is made, so pictures can be added
    /// before it has ever been saved.
    let draftUUID: String
    /// `GL…` once the log is on geocaching.com - then a removed picture has to go there too.
    let logReference: String
    @Binding var images: [LogDraftImage]
    let reload: () async -> Void

    @Environment(AppState.self) private var state
    @State private var picked: [PhotosPickerItem] = []
    @State private var showsCamera = false
    @State private var editing: LogDraftImage?
    @State private var isBusy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("Bilder")
                    .font(.footnote)
                    .foregroundStyle(Color.black.opacity(0.62))
                if isBusy { ProgressView().controlSize(.mini) }
                Spacer(minLength: 0)
                if !images.isEmpty {
                    Text("\(images.count)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Color.black.opacity(0.5))
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(images) { image in
                        Button {
                            editing = image
                        } label: {
                            LogImageThumbnail(image: image)
                        }
                        .buttonStyle(.plain)
                    }
                    addButton
                    if Camera.isAvailable { cameraButton }
                }
                .padding(.vertical, 1)
            }
            if !images.isEmpty {
                Text(logReference.isEmpty
                     ? "Die Bilder gehen mit dem Log zu geocaching.com."
                     : "Tipp auf ein Bild: Titel und Text ändern.")
                    .font(.caption2)
                    .foregroundStyle(Color.black.opacity(0.5))
            }
        }
        .sheet(isPresented: $showsCamera) {
            CameraPicker { data in Task { await add(data) } }
                .ignoresSafeArea()
        }
        .sheet(item: $editing) { image in
            LogImageEditor(image: image) { action in
                Task { await handle(action, on: image) }
            }
            .presentationDetents([.height(560), .large])
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            Task { await add(items) }
        }
    }

    /// Out of the photo library. `PhotosPicker` carries its own button, so this is the button.
    private var addButton: some View {
        PhotosPicker(selection: $picked, maxSelectionCount: 8, matching: .images,
                     photoLibrary: .shared()) {
            LogImageTile(systemImage: "photo.on.rectangle", title: "Wählen")
        }
        .buttonStyle(.plain)
    }

    private var cameraButton: some View {
        Button {
            showsCamera = true
        } label: {
            LogImageTile(systemImage: "camera", title: "Foto")
        }
        .buttonStyle(.plain)
    }

    // MARK: - Doing it

    private func add(_ items: [PhotosPickerItem]) async {
        isBusy = true
        defer { isBusy = false; picked = [] }
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            await state.drafts.addImage(data, to: draftUUID)
        }
        await reload()
    }

    private func add(_ data: Data) async {
        isBusy = true
        defer { isBusy = false }
        await state.drafts.addImage(data, to: draftUUID)
        await reload()
    }

    private func handle(_ action: LogImageEditor.Action, on image: LogDraftImage) async {
        switch action {
        case .save(let changed):
            await state.drafts.saveImage(changed)
        case .delete:
            await state.drafts.removeImage(image, logReference: logReference, account: state.web)
        }
        await reload()
    }
}

/// The dashed square that adds a picture. Its own view, because `PhotosPicker` builds its label outside
/// the main actor and cannot take one from a method of this view.
private struct LogImageTile: View {
    let systemImage: String
    let title: String

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: systemImage)
                .font(.title3)
            Text(title)
                .font(.caption2)
        }
        .foregroundStyle(Color.black.opacity(0.7))
        .frame(width: 72, height: 72)
        .background {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.cacheboxRowFirst)
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.black.opacity(0.7),
                                      style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
        }
    }
}

/// Title and text of one picture, and the way to take it off again.
struct LogImageEditor: View {
    enum Action {
        case save(LogDraftImage)
        case delete
    }

    let image: LogDraftImage
    let run: (Action) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var detail: String
    @State private var confirmsDelete = false

    init(image: LogDraftImage, run: @escaping (Action) -> Void) {
        self.image = image
        self.run = run
        _name = State(initialValue: image.name)
        _detail = State(initialValue: image.detail)
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("Bild")
                .font(.headline)
                .foregroundStyle(Color.black)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Color.cacheboxFrame)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    LogImageThumbnail(image: image, side: 140)
                        .frame(maxWidth: .infinity)
                    if image.isUploaded {
                        Label("Dieses Bild ist schon auf geocaching.com.", systemImage: "checkmark.icloud")
                            .font(.caption)
                            .foregroundStyle(Color.black.opacity(0.6))
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                    field("Titel", text: $name, lines: 1)
                    field("Beschreibung", text: $detail, lines: 4)
                }
                .padding(12)
            }
            VStack(spacing: 8) {
                button("Übernehmen") {
                    var changed = image
                    changed.name = name
                    changed.detail = detail
                    run(.save(changed))
                    dismiss()
                }
                button("Bild entfernen", isDestructive: true) { confirmsDelete = true }
                button("Abbruch") { dismiss() }
            }
            .padding(12)
        }
        .background(Color.cacheboxActivity)
        .environment(\.colorScheme, .light)
        .alert("Bild entfernen", isPresented: $confirmsDelete) {
            Button("Abbruch", role: .cancel) {}
            Button("Entfernen", role: .destructive) {
                run(.delete)
                dismiss()
            }
        } message: {
            Text(image.isUploaded
                 ? "Das Bild wird auch auf geocaching.com vom Log genommen."
                 : "Das Bild wird aus dem Entwurf gelöscht.")
        }
    }

    private func field(_ title: String, text: Binding<String>, lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(Color.black.opacity(0.62))
            TextField(title, text: text, axis: .vertical)
                .lineLimit(lines...max(lines, lines))
                .foregroundStyle(Color.black)
                .padding(8)
                .background {
                    RoundedRectangle(cornerRadius: CacheboxRowBox.cornerRadius, style: .continuous)
                        .fill(Color.white)
                        .overlay {
                            RoundedRectangle(cornerRadius: CacheboxRowBox.cornerRadius, style: .continuous)
                                .strokeBorder(Color.black.opacity(0.85), lineWidth: 1)
                        }
                }
        }
    }

    private func button(_ title: String, isDestructive: Bool = false,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(isDestructive ? Color(red: 0.6, green: 0, blue: 0) : Color(white: 0.08))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(CacheboxButtonStyle())
    }
}
