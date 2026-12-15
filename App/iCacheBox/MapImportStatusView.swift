import SwiftUI

/// Progress and result of a map or theme import (`MapLibrary.importFiles`): as a card over the main screen when a
/// file was shared to the app, inline at the top of "Karten und Themes" when that page is open.
struct MapImportStatusView: View {
    /// Inside a list row: no card background of its own.
    let inline: Bool

    @Environment(AppState.self) private var state

    private var library: MapLibrary { state.mapLibrary }

    var body: some View {
        if let status = library.importStatus {
            VStack(alignment: .leading, spacing: 8) {
                if status.isRunning {
                    Label("Importiere „\(status.title)“ …", systemImage: "square.and.arrow.down")
                        .font(.headline)
                    if let fraction = status.fraction, fraction > 0 {
                        ProgressView(value: fraction)
                        Text("\(Int(fraction * 100)) %").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    } else {
                        ProgressView()
                    }
                } else {
                    if let message = status.message {
                        Label(message, systemImage: "checkmark.circle.fill")
                            .font(.headline)
                            .foregroundStyle(.green)
                    }
                    if let error = status.error {
                        Label(status.message == nil ? "Import fehlgeschlagen" : "Nicht alles ließ sich importieren",
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.headline)
                            .foregroundStyle(.red)
                        Text(error).font(.subheadline)
                    }
                }
                HStack {
                    Spacer()
                    if status.isRunning {
                        Button("Abbrechen", role: .cancel) { library.cancelImport() }
                    } else {
                        if !status.maps.isEmpty || !status.themes.isEmpty {
                            Button("Auf der Karte zeigen") {
                                state.map.use(maps: status.maps, themes: status.themes)
                                library.importStatus = nil
                                state.showMapDownload = false
                                state.show(.map)
                            }
                        }
                        Button("OK") { library.importStatus = nil }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .padding(inline ? 0 : 16)
            .background {
                if !inline { RoundedRectangle(cornerRadius: 20).fill(.regularMaterial).shadow(radius: 8, y: 2) }
            }
            .padding(.horizontal, inline ? 0 : 16)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}
