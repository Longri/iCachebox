import CacheboxCore
import SwiftUI

/// Mehr › Einstellungen › Log-Vorlagen: the texts a new log starts with (Cachebox `FoundTemplate` and its
/// siblings in the settings), with placeholders that are filled in when the log is written.
///
/// Deviations from Cachebox: three texts instead of one per log type, a preview under each, and the texts
/// are part of the user's own data, so they travel between devices with the iCloud sync.
struct LogTemplatesView: View {
    @Environment(AppState.self) private var state
    @State private var texts: [LogTemplateKind: String] = [:]
    @State private var loaded = false

    var body: some View {
        List {
            CacheboxListText("Platzhalter", isHeader: true)
            CacheboxListText("Ein neues Log beginnt mit dem Text seiner Art. Darin darf stehen:")
            ForEach(LogTemplate.placeholders, id: \.token) { item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(item.token)
                        .font(.footnote.monospaced())
                        .foregroundStyle(Color.black)
                        .frame(width: 104, alignment: .leading)
                    Text(item.meaning)
                        .font(.footnote)
                        .foregroundStyle(Color(white: 0.3))
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .listRowInsets(EdgeInsets(top: 1, leading: 0, bottom: 1, trailing: 0))
                .cacheboxPlainRow()
                .accessibilityElement(children: .combine)
            }
            CacheboxListText("Was kein Platzhalter ist, bleibt wie getippt. Ein Text ohne Inhalt heißt: "
                             + "das Log beginnt leer.")
            CacheboxDivider().cacheboxListDivider()

            ForEach(LogTemplateKind.allCases) { kind in
                CacheboxListText(kind.title, isHeader: true)
                editor(kind)
                preview(kind)
                CacheboxDivider().cacheboxListDivider()
            }
            CacheboxListText("Im Log selbst holt „Vorlage“ über dem Text eine Vorlage nachträglich herein, "
                             + "zum Beispiel wenn aus einem Fund doch ein „Nicht gefunden“ wird. Der "
                             + "Schnell-Entwurf nimmt die Vorlage gleich mit.")
        }
        .cacheboxPage()
        .navigationTitle("Log-Vorlagen")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            for kind in LogTemplateKind.allCases { texts[kind] = state.logTemplate(kind) }
            loaded = true
        }
        .onDisappear { flush() }
    }

    private func editor(_ kind: LogTemplateKind) -> some View {
        let binding = Binding(get: { texts[kind] ?? "" }, set: { texts[kind] = $0 })
        return TextEditor(text: binding)
            .font(.body)
            .foregroundStyle(Color.black)
            .scrollContentBackground(.hidden)
            .frame(minHeight: 96)
            .padding(6)
            .background {
                RoundedRectangle(cornerRadius: CacheboxRowBox.cornerRadius, style: .continuous)
                    .fill(Color.white)
                    .overlay {
                        RoundedRectangle(cornerRadius: CacheboxRowBox.cornerRadius, style: .continuous)
                            .strokeBorder(Color.black.opacity(0.85), lineWidth: 1)
                    }
            }
            .overlay(alignment: .topLeading) {
                if (texts[kind] ?? "").isEmpty {
                    Text(kind.example)
                        .font(.body)
                        .foregroundStyle(Color.black.opacity(0.3))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 14)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 12)
            .cacheboxPlainRow()
            .accessibilityLabel("Vorlage \(kind.title)")
            // written a moment after the last keystroke, not with every letter
            .task(id: texts[kind]) {
                guard loaded else { return }
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                state.setLogTemplate(texts[kind] ?? "", kind: kind)
            }
    }

    @ViewBuilder
    private func preview(_ kind: LogTemplateKind) -> some View {
        let text = texts[kind] ?? ""
        if !text.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text("So sieht es aus")
                    .font(.caption)
                    .foregroundStyle(Color(white: 0.35))
                Text(LogTemplate.render(text, state.sampleTemplateContext))
                    .font(.footnote)
                    .foregroundStyle(Color(white: 0.1))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cacheboxPlainRow()
        }
    }

    /// Writes what is still waiting for its second of quiet - leaving the page must not lose it.
    private func flush() {
        guard loaded else { return }
        for kind in LogTemplateKind.allCases { state.setLogTemplate(texts[kind] ?? "", kind: kind) }
    }
}
