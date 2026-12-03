import CacheboxCore
import SwiftUI

/// The hint of the selected cache (Cachebox `ShowHint` with its dialog `Hint`): it comes up encoded with ROT13 so
/// that nothing is given away by accident, and the button runs it through ROT13 again – that is the same step, so
/// the text swaps back and forth between encoded and plain.
///
/// Deviations from Cachebox: its dialog always labels the button "Dekodieren", even when the text is already
/// plain and tapping it encodes again; here the label says what the tap does. The dialog is a sheet in the day
/// skin like `ParkingView`, not a `ButtonDialog`.
struct HintView: View {
    let hint: String
    @Environment(\.dismiss) private var dismiss
    /// Cachebox shows the hint encoded first.
    @State private var isDecoded = false
    /// Height of the hint itself, so the sheet is only as high as it has to be (Cachebox's dialog grows with its
    /// text as well). A long hint scrolls instead of pushing the buttons off the screen.
    @State private var textHeight: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            header
            VStack(spacing: 12) {
                ScrollView {
                    Text(isDecoded ? hint : hint.rot13)
                        .font(.body)
                        .foregroundStyle(Color(white: 0.08))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(Color.white)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .strokeBorder(Color.cacheboxFrame, lineWidth: 1)
                                }
                        }
                        .accessibilityLabel(isDecoded ? hint : "Hinweis verschlüsselt")
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { textHeight = $0 }
                }
                .frame(maxWidth: .infinity)
                .scrollBounceBehavior(.basedOnSize)

                HStack(spacing: 8) {
                    button(isDecoded ? "Kodieren" : "Dekodieren") {
                        isDecoded.toggle()
                    }
                    button("Schließen") { dismiss() }
                }
            }
            .padding(12)
        }
        .background(Color.cacheboxActivity)
        .environment(\.colorScheme, .light)   // Cachebox day skin
        .presentationDetents([.height(sheetHeight), .large])
        .presentationBackground(Color.cacheboxActivity)
    }

    /// Title bar, hint and buttons, the hint at most as high as about a third of a screen.
    private var sheetHeight: CGFloat {
        44 + 12 + min(max(textHeight, 48), 260) + 12 + 48 + 12 + 24
    }

    /// Title bar like a Cachebox dialog (`dialog-title`).
    private var header: some View {
        Text("Hinweis")
            .font(.headline)
            .foregroundStyle(Color.black)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Color.cacheboxFrame)
            .accessibilityAddTraits(.isHeader)
    }

    private func button(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color(white: 0.08))
                .frame(maxWidth: .infinity, minHeight: 48)
        }
        .buttonStyle(CacheboxButtonStyle())
    }
}
