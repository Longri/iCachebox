import SwiftUI

/// Mehr › Schnellzugriffe: which quick buttons the slider shows and in which order (Cachebox
/// `SettingsItem_QuickButton` in its settings, setting `quickButtonList`).
///
/// Cachebox puts a list of the chosen buttons beside four small buttons - up, down, delete and add, the last one
/// opening a menu of everything not chosen yet; what is chosen there goes to the end of the list. Here every row
/// carries its own up, down and remove, and the ones to add stand below in a group of their own, so that nothing
/// has to be selected first. The row at the top shows what the band will look like.
struct QuickButtonsView: View {
    @Environment(AppState.self) private var state
    /// Width of the sample row; measured, because its height follows from it.
    @State private var sampleWidth: CGFloat = 390

    var body: some View {
        let settings = state.quickButtons
        List {
            CacheboxListText("Leiste", isHeader: true)
            QuickButtonRow(width: sampleWidth, isPreview: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { sampleWidth = $0 }
                .listRowInsets(EdgeInsets())
                .cacheboxPlainRow()
                .accessibilityHidden(true)
            CacheboxListText("So steht die Leiste über den Ansichten, wenn du den Balken oben herunterziehst. "
                             + "Sind es zu viele Knöpfe für die Breite, lässt sie sich seitlich schieben.")
            CacheboxDivider().cacheboxListDivider()

            CacheboxListText("In der Leiste", isHeader: true)
            ForEach(Array(settings.buttons.enumerated()), id: \.element) { index, button in
                chosenRow(button, index: index, settings: settings)
            }
            CacheboxListText("Die Pfeile verschieben einen Knopf; am Ende der Leiste geht es vorn weiter. "
                             + "Der letzte Knopf bleibt stehen.")
            CacheboxDivider().cacheboxListDivider()

            CacheboxListText("Hinzufügen", isHeader: true)
            if available(settings).isEmpty {
                CacheboxListText("Alles, was der gewählte Funktionsumfang hergibt, steht schon in der Leiste.")
            } else {
                ForEach(Array(available(settings).enumerated()), id: \.element) { index, button in
                    addRow(button, index: index, settings: settings)
                }
            }
            CacheboxListText("Mehr steht zur Wahl, je höher der Funktionsumfang "
                             + "(Mehr › Einstellungen): \(state.featureLevel.title).")
            CacheboxDivider().cacheboxListDivider()

            Button {
                settings.reset()
            } label: {
                Label("Cachebox-Grundbelegung", systemImage: "arrow.counterclockwise")
                    // greyed by hand: `CacheboxTapStyle` takes hold of the action itself
                    // (a `PrimitiveButtonStyle`), and such a style is not dimmed by `disabled`
                    .opacity(settings.isStandard ? 0.4 : 1)
            }
            .disabled(settings.isStandard)
            .cacheboxListRow(index: 0)
            CacheboxListText("Wegpunkte, Hinweis, Spoiler, Schnell-Entwurf, Automatisch sortieren, Notizen, "
                             + "Logs und Solver 2 - die acht Knöpfe, mit denen Cachebox startet (dort steht an der Stelle der Solver 1).")
        }
        .cacheboxPage()
        .navigationTitle("Schnellzugriffe")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// What can still be added: not in the band and not above the chosen range of functions.
    private func available(_ settings: QuickButtonSettings) -> [QuickButton] {
        settings.available.filter { $0.level <= state.featureLevel }
    }

    private func chosenRow(_ button: QuickButton, index: Int, settings: QuickButtonSettings) -> some View {
        HStack(spacing: 10) {
            label(button)
            Spacer(minLength: 4)
            smallButton("chevron.up", "Nach vorn") { settings.move(button, by: -1) }
            smallButton("chevron.down", "Nach hinten") { settings.move(button, by: 1) }
            smallButton("minus.circle", "Entfernen", isRed: true,
                        isEnabled: settings.buttons.count > 1) { settings.remove(button) }
        }
        .cacheboxListRow(index: index)
    }

    private func addRow(_ button: QuickButton, index: Int, settings: QuickButtonSettings) -> some View {
        Button {
            settings.add(button)
        } label: {
            HStack(spacing: 10) {
                label(button)
                Spacer(minLength: 4)
                Image(systemName: "plus.circle")
                    .foregroundStyle(Color.black.opacity(0.55))
            }
        }
        .cacheboxListRow(index: index)
    }

    /// Icon and name of a button, with a word on the ones that do nothing yet.
    private func label(_ button: QuickButton) -> some View {
        HStack(spacing: 10) {
            Image(button.imageName)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 28, height: 28)
                .opacity(button.isBuilt ? 1 : 0.35)
            VStack(alignment: .leading, spacing: 1) {
                Text(button.title)
                    .foregroundStyle(Color.black.opacity(button.isBuilt ? 1 : 0.5))
                if !button.isBuilt {
                    Text("noch nicht gebaut")
                        .font(.caption2)
                        .foregroundStyle(Color.black.opacity(0.45))
                }
            }
        }
    }

    /// The small buttons at the end of a row. The grey of a disabled one is set here: `CacheboxTapStyle`
    /// takes hold of the action itself, and such a style is not dimmed by `disabled`.
    private func smallButton(_ symbol: String, _ label: String, isRed: Bool = false, isEnabled: Bool = true,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body)
                .foregroundStyle(isRed ? Color.red.opacity(0.75) : Color.black.opacity(0.55))
                .opacity(isEnabled ? 1 : 0.3)
                .frame(width: 34, height: 30)
                .contentShape(Rectangle())
        }
        .disabled(!isEnabled)
        .accessibilityLabel(label)
    }
}

#Preview {
    NavigationStack { QuickButtonsView() }
        .environment(AppState())
}
