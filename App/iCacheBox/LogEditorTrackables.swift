import CacheboxCore
import SwiftUI

/// What the trackables in the user's own inventory do with this cache log (Cachebox `EditDraft`:
/// the inventory stands under the log text and each trackable gets "Nichts", "Besucht" or "Abgelegt").
///
/// geocaching.com takes these with the cache log itself, in its `trackables` array - one request, not one
/// per trackable (`GCWebLog.Post.TrackableAction`). The choice lives in the draft's own table
/// (`draft_trackables`), so it survives until the log goes out.
struct LogEditorTrackables: View {
    let draftUUID: String

    @Environment(AppState.self) private var state
    @State private var inventory: [Trackable] = []
    @State private var actions: [String: TrackableLogType] = [:]

    private static let choices: [TrackableLogType?] = [nil, .visited, .dropped]

    var body: some View {
        // a VStack and not a `Group`: a Group that renders nothing is no view, and a `.task` on it
        // never runs - which is exactly why the section stayed empty on the first run
        VStack(alignment: .leading, spacing: 8) {
            if !inventory.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Deine Trackables")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.black)
                    Text("Sie gehen mit dem Log hinaus, ohne weitere Anfrage.")
                        .font(.caption)
                        .foregroundStyle(Color.black.opacity(0.6))
                    ForEach(inventory) { trackable in
                        row(trackable)
                    }
                }
            }
        }
        .task { await load() }
    }

    private func row(_ trackable: Trackable) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                TrackableIcon(trackable: trackable, size: 24)
                Text(trackable.name.isEmpty ? trackable.code : trackable.name)
                    .font(.footnote)
                    .foregroundStyle(Color.black)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            Picker("", selection: Binding(
                get: { actions[trackable.code] },
                set: { choose($0, for: trackable) }
            )) {
                ForEach(Self.choices, id: \.self) { choice in
                    Text(choice?.label ?? "Nichts").tag(choice)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private func choose(_ type: TrackableLogType?, for trackable: Trackable) {
        if let type { actions[trackable.code] = type } else { actions.removeValue(forKey: trackable.code) }
        let uuid = draftUUID
        let list = inventory.compactMap { item -> DraftDatabase.DraftTrackable? in
            guard let action = actions[item.code] else { return nil }
            return DraftDatabase.DraftTrackable(code: item.code, name: item.name, action: action)
        }
        Task { await LogDraftModel.read { try $0.setDraftTrackables(list, of: uuid) } }
    }

    private func load() async {
        // straight from the file: the list in memory is only filled once the trackable view has been open
        inventory = await TrackableModel.read { try $0.inventory() } ?? []
        let uuid = draftUUID
        let stored = await LogDraftModel.read { try $0.draftTrackables(of: uuid) } ?? []
        actions = Dictionary(uniqueKeysWithValues: stored.map { ($0.code, $0.action) })
    }
}
