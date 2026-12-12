import CacheboxCore
import SwiftUI

/// The user's own inventory (Cachebox `TrackableListView`, main button 1 → nach rechts wischen).
///
/// One box per trackable with its icon, name, code and where it is; a tap opens the details. The menu
/// holds what Cachebox's context menu holds: TB suchen, Inventar aktualisieren and the three bulk logs
/// (Alle: Notiz, Alle: Besucht, Alle: Abgelegt).
struct TrackableListView: View {
    @Environment(AppState.self) private var state
    @State private var shown: Trackable?
    @State private var bulk: TrackableLogType?
    @State private var bulkText = ""

    private var model: TrackableModel { state.trackables }

    var body: some View {
        @Bindable var model = state.trackables
        NavigationStack {
            List {
                if let progress = model.progress {
                    progressRow(progress)
                }
                if let message = model.message {
                    banner(message, isError: false)
                }
                if let error = model.errorMessage {
                    banner(error, isError: true)
                }
                if model.inventory.isEmpty, !model.isLoading {
                    empty
                }
                ForEach(Array(model.inventory.enumerated()), id: \.element.id) { index, trackable in
                    Button { shown = trackable } label: {
                        TrackableRow(trackable: trackable,
                                     pending: model.pendingDrafts[trackable.code] ?? 0)
                    }
                    .buttonStyle(.plain)
                    .cacheboxListRow(index: index)
                }
            }
            .cacheboxPage()
            .navigationTitle("Trackables")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    CacheboxMenuButton {
                        ViewContextMenu(title: "Trackables", entries: state.trackableEntries)
                    } label: {
                        Label("Aktionen", systemImage: "ellipsis.circle")
                    }
                }
            }
            .toolbarBackground(Color.cacheboxFrame, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .environment(\.colorScheme, .light)
        }
        .task { await model.load() }
        .sheet(item: $shown) { trackable in
            TrackableDetailView(code: trackable.code)
        }
        .sheet(isPresented: $model.isSearching) {
            TrackableSearchView()
        }
        // the three bulk logs of the Cachebox menu
        .sheet(item: $bulk) { type in
            TrackableBulkLogView(type: type, trackables: model.inventory)
        }
        .onChange(of: state.trackableBulkType) { _, type in
            if let type { bulk = type; state.trackableBulkType = nil }
        }
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Image("tb")
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 44, height: 44)
                .opacity(0.5)
            Text("Kein Trackable im Inventar")
                .font(.headline)
                .foregroundStyle(Color.black.opacity(0.7))
            Text(state.web.isSignedIn
                 ? "„Inventar aktualisieren“ holt, was du gerade bei dir trägst. "
                   + "Mit „TB suchen“ findest du jedes Trackable über seinen Code."
                 : "Melde dich in Mehr › Geocaching-Konto an, dann holt „Inventar aktualisieren“, "
                   + "was du gerade bei dir trägst.")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.black.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .padding(.horizontal, 24)
        .cacheboxPlainRow()
    }

    private func progressRow(_ text: String) -> some View {
        HStack {
            ProgressView()
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Color.black)
            Spacer()
            Button("Abbruch") { model.cancel() }
                .font(.footnote)
        }
        .padding(.vertical, 4)
        .cacheboxListRow(index: 1)
    }

    private func banner(_ text: String, isError: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? Color(red: 0.6, green: 0, blue: 0) : .cachebox)
            Text(text)
                .font(.footnote)
                .foregroundStyle(Color.black)
            Spacer(minLength: 0)
            Button {
                if isError { model.errorMessage = nil } else { model.message = nil }
            } label: {
                Image(systemName: "xmark")
                    .font(.footnote)
                    .foregroundStyle(Color.black.opacity(0.5))
            }
        }
        .padding(.vertical, 4)
        .cacheboxListRow(index: 0)
    }
}

/// One line of the inventory (Cachebox `TrackableListViewItem`).
struct TrackableRow: View {
    let trackable: Trackable
    var pending: Int = 0

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            TrackableIcon(trackable: trackable, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(trackable.name.isEmpty ? trackable.code : trackable.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.black)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                    if pending > 0 {
                        HStack(spacing: 2) {
                            Image(systemName: "clock")
                            if pending > 1 { Text("\(pending)") }
                        }
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(Color.black.opacity(0.6))
                    }
                    if trackable.hasTrackingCode {
                        Image(systemName: "key.fill")
                            .font(.caption2)
                            .foregroundStyle(Color.black.opacity(0.45))
                    }
                }
                HStack(spacing: 6) {
                    Text(trackable.code)
                        .font(.caption.monospaced())
                        .foregroundStyle(Color.black.opacity(0.6))
                    if let distance = trackable.distanceText {
                        Text(distance)
                            .font(.caption)
                            .foregroundStyle(Color.black.opacity(0.6))
                    }
                }
                Text(trackable.whereabouts)
                    .font(.caption)
                    .foregroundStyle(Color.black.opacity(0.6))
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
