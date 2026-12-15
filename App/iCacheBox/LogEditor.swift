import CacheboxCore
import SwiftUI

/// What the editor was opened with (Cachebox `EditDraft(draft, handler, isNewDraft)`).
struct LogDraftEditRequest: Identifiable, Equatable {
    var draft: LogDraft
    var isNew: Bool
    var id: String { "\(draft.id)-\(draft.cacheCode)-\(isNew)" }
}

/// What the user pressed in the editor (Cachebox `EditDraft.SaveMode`).
enum LogSaveMode {
    /// Cachebox "OK": keep it here, upload later.
    case keep
    /// Cachebox "GCLog": write it and post it to geocaching.com right away.
    case post
}

/// Writing a log (Cachebox `EditDraft`): type and cache at the top, date and time, the text, and below it
/// the buttons - keep it here, or post it to geocaching.com.
///
/// Deviations from Cachebox: there is no "GCDraft" button, because geocaching.com's own API takes drafts and
/// the website does not (`GCWebLog`); the find number can be corrected here, where Cachebox only shows it;
/// and of the text templates of Cachebox only the settings texts are built (`LogTemplate`), not "aus den
/// Notizen" and "aus einer Datei".
struct LogEditor: View {
    let request: LogDraftEditRequest
    /// Whether posting is possible at all (signed in to geocaching.com, cache from there).
    let canPost: Bool
    /// Whether a favourite point can be spent (premium members only).
    let canUseFavoritePoint: Bool
    let save: (LogDraft, LogSaveMode) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var state
    @State private var draft: LogDraft
    @State private var date: Date
    @State private var images: [LogDraftImage] = []
    @FocusState private var textFocused: Bool

    init(request: LogDraftEditRequest, canPost: Bool, canUseFavoritePoint: Bool,
         save: @escaping (LogDraft, LogSaveMode) -> Void) {
        self.request = request
        self.canPost = canPost
        self.canUseFavoritePoint = canUseFavoritePoint
        self.save = save
        _draft = State(initialValue: request.draft)
        _date = State(initialValue: request.draft.date)
    }

    private var hasText: Bool {
        !draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    cacheRow
                    typeRow
                    dateRow
                    if draft.type.countsAsFound { findNumberRow }
                    if canUseFavoritePoint { favoriteRow }
                    textEditor
                    LogEditorImages(draftUUID: draft.uuid, logReference: draft.logReference,
                                    images: $images) { await loadImages() }
                    // what the trackables in the inventory do with this log (Cachebox `EditDraft`)
                    LogEditorTrackables(draftUUID: draft.uuid)
                }
                .padding(12)
            }
            .scrollDismissesKeyboard(.interactively)
            buttons
        }
        .background(Color.cacheboxActivity)
        .environment(\.colorScheme, .light)      // Cachebox day skin
        .task { await loadImages() }
    }

    private func loadImages() async {
        images = await state.drafts.images(of: draft.uuid)
    }

    /// Title bar like a Cachebox dialog (`dialog-title`).
    private var header: some View {
        Text(request.isNew ? "Log schreiben" : "Log bearbeiten")
            .font(.headline)
            .foregroundStyle(Color.black)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Color.cacheboxFrame)
            .accessibilityAddTraits(.isHeader)
    }

    /// Icon and name of the cache (Cachebox puts the type icon and the cache name above the text).
    private var cacheRow: some View {
        HStack(spacing: 10) {
            CacheboxIcon(name: draft.cacheType.iconName(solved: false), size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(draft.cacheName.isEmpty ? draft.cacheCode : draft.cacheName)
                    .font(.headline)
                    .foregroundStyle(Color.black)
                    .lineLimit(2)
                Text(draft.cacheCode)
                    .font(.caption)
                    .monospaced()
                    .foregroundStyle(Color.black.opacity(0.6))
            }
            Spacer(minLength: 0)
        }
    }

    /// The log type, changeable here (Cachebox picks it in the menu before the editor opens).
    private var typeRow: some View {
        let types = LogType.userTypes(for: draft.cacheType, isGeocachingCom: draft.isGeocachingCom)
        return HStack(spacing: 10) {
            Image(draft.type.iconName)
                .resizable()
                .interpolation(.high)
                .frame(width: 26, height: 26)
            Picker("Logtyp", selection: $draft.type) {
                ForEach(types.contains(draft.type) ? types : types + [draft.type], id: \.self) { type in
                    Text(type.title).tag(type)
                }
            }
            .pickerStyle(.menu)
            .tint(Color.black)
            Spacer(minLength: 0)
        }
        .cacheboxBox()
    }

    private var dateRow: some View {
        HStack {
            Text("Datum")
                .foregroundStyle(Color.black)
            Spacer()
            DatePicker("Datum", selection: $date, in: ...Date(), displayedComponents: [.date])
                .labelsHidden()
                .onChange(of: date) { draft.date = date }
        }
        .cacheboxBox()
    }

    /// "#123" - which find this is (Cachebox `tvFinds`, counted up from the setting `foundOffset`).
    private var findNumberRow: some View {
        HStack {
            Text("Fundzahl")
                .foregroundStyle(Color.black)
            Spacer()
            Stepper(value: $draft.foundNumber, in: 0...1_000_000) {
                Text(draft.foundNumber > 0 ? "#\(draft.foundNumber)" : "ohne")
                    .monospacedDigit()
                    .foregroundStyle(Color.black)
            }
            .fixedSize()
        }
        .cacheboxBox()
    }

    /// Cachebox `giveFavoritePoint`, shown only to premium members with points left.
    private var favoriteRow: some View {
        Toggle(isOn: $draft.usedFavoritePoint) {
            Label {
                Text("Favoritenpunkt vergeben")
                    .foregroundStyle(Color.black)
            } icon: {
                Image("FavPoi").resizable().interpolation(.high)
                    .frame(width: 22, height: 22)
            }
        }
        .tint(.cachebox)
        .cacheboxBox()
    }

    private var textEditor: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Logtext")
                    .font(.footnote)
                    .foregroundStyle(Color.black.opacity(0.62))
                Spacer()
                templateMenu
            }
            TextEditor(text: $draft.text)
                .focused($textFocused)
                .font(.body)
                .foregroundStyle(Color.black)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 160)
                .padding(6)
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

    /// "Vorlage": brings one of the templates the user wrote into the text - in place of an empty text, or
    /// below what is already there. Not shown if there is none (Mehr › Einstellungen › Log-Vorlagen).
    @ViewBuilder
    private var templateMenu: some View {
        let kinds = LogTemplateKind.allCases.filter { !state.logTemplate($0).isEmpty }
        if !kinds.isEmpty {
            Menu {
                ForEach(kinds) { kind in
                    Button(kind.title) { insertTemplate(kind) }
                }
            } label: {
                Label("Vorlage", systemImage: "text.badge.plus")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.black)
            }
        }
    }

    private func insertTemplate(_ kind: LogTemplateKind) {
        let text = state.renderedLogTemplate(kind, for: draft)
        guard !text.isEmpty else { return }
        draft.text = draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? text : draft.text.trimmingCharacters(in: .newlines) + "\n" + text
    }

    /// How many pictures still have to go to geocaching.com. One that is already there (it carries its
    /// guid) is not counted, so a second upload does not promise to send it again.
    private var waitingImages: Int { images.filter { !$0.isUploaded }.count }

    /// Cachebox: OK, GCLog, GCDraft, Abbruch - here without GCDraft (see the type comment).
    private var buttons: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                button("Speichern", isEnabled: hasText) {
                    save(draft, .keep)
                    dismiss()
                }
                button(waitingImages == 0 ? "Hochladen"
                       : "Hochladen (+\(waitingImages) Bild\(waitingImages == 1 ? "" : "er"))",
                       isEnabled: hasText && canPost) {
                    save(draft, .post)
                    dismiss()
                }
            }
            Button {
                dismiss()
            } label: {
                Text("Abbruch")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color(white: 0.08))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(CacheboxButtonStyle())
        }
        .padding(12)
        .background(Color.cacheboxActivity)
    }

    private func button(_ title: String, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color(white: isEnabled ? 0.08 : 0.5))
                .frame(maxWidth: .infinity, minHeight: 48)
        }
        .buttonStyle(CacheboxButtonStyle())
        .disabled(!isEnabled)
    }
}

private extension View {
    /// A row on a Cachebox box, as the list rows have.
    func cacheboxBox() -> some View {
        padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: CacheboxRowBox.cornerRadius, style: .continuous)
                    .fill(Color.cacheboxRowFirst)
                    .overlay {
                        RoundedRectangle(cornerRadius: CacheboxRowBox.cornerRadius, style: .continuous)
                            .strokeBorder(Color.black.opacity(0.85), lineWidth: 1)
                    }
            }
    }
}

extension LogType {
    /// The Cachebox sprite of this log type (`Sprites.LogIcons`, `log<n>icon`).
    var iconName: String { "log\(iconID)icon" }
}
