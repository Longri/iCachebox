import SwiftUI
import UIKit

// Colors and shapes of the Cachebox day skin (`skins/default/day`: `skin.json` and the sprites `listrec-*`,
// `activity-back`, `dialog-*`, `menu-divider`). The views drawn with them stay light in dark mode, as Cachebox shows
// its day skin until night mode is switched on (not built yet).

extension Color {
    /// Skin color `background` (`ListBack`): behind lists and views.
    static let cacheboxBackground = Color(red: 0.7921, green: 0.8313, blue: 0.6980)
    /// `activity-back`: light green of boxes and menus.
    static let cacheboxActivity = Color(red: 212 / 255, green: 219 / 255, blue: 191 / 255)
    /// Green frame of dialogs and menus and of the line between menu groups (`dialog-*`, `menu-divider`).
    static let cacheboxFrame = Color(red: 166 / 255, green: 193 / 255, blue: 129 / 255)
    /// List rows (`ListViewItemBackground`): `listrec-first` (odd rows), `listrec-secend` (even rows) and
    /// `listrec-selected`.
    static let cacheboxRowFirst = Color.white
    static let cacheboxRowSecond = Color(white: 241 / 255)
    static let cacheboxRowSelected = Color(red: 1, green: 217 / 255, blue: 80 / 255)
    /// Briefly fills a row to say that something just happened there - the skin's green, lightened
    /// so that black text stays readable on it.
    static let cacheboxRowFlash = Color(red: 0.561, green: 0.839, blue: 0.459)
}

/// Background of a list or menu row (Cachebox `ListViewItemBackground`): a rounded box with a dark rim, white and
/// light grey in turn, yellow for the selected row.
struct CacheboxRowBox: View {
    /// Position in the list; Cachebox draws odd rows white and even rows grey.
    var index: Int
    var isSelected = false
    /// Set briefly to flash the row green; not in Cachebox.
    var flashes = false

    static let cornerRadius: CGFloat = 7

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
        shape.fill(fill)
            .overlay { shape.strokeBorder(Color.black.opacity(0.85), lineWidth: 1) }
            // in fast, out slowly: the eye should catch the start and not be hurried at the end
            .animation(flashes ? .easeIn(duration: 0.1) : .easeOut(duration: 0.65), value: flashes)
    }

    private var fill: Color {
        if flashes { return .cacheboxRowFlash }
        if isSelected { return .cacheboxRowSelected }
        return index % 2 == 1 ? .cacheboxRowFirst : .cacheboxRowSecond
    }
}

/// Green line between groups of rows (Cachebox `menu-divider`).
struct CacheboxDivider: View {
    var isThick = false

    var body: some View {
        Capsule()
            .fill(Color.cacheboxFrame)
            .frame(height: isThick ? 5 : 3)
            .padding(.vertical, 2)
            .accessibilityHidden(true)
    }
}

extension View {
    /// A row of a plain `List` on its Cachebox box, with a little green between the boxes; at least 44 pt high, also
    /// in a list with a lower `defaultMinListRowHeight` (for `cacheboxListDivider`).
    func cacheboxListRow(index: Int, isSelected: Bool = false, flashes: Bool = false) -> some View {
        // The style goes first, closest to the button. Set after the listRow modifiers it never
        // reached the button in the row - measured: every list button stayed silent while the
        // menus, which carry their style directly, already answered.
        buttonStyle(CacheboxTapStyle())
            .frame(minHeight: 32)
            .listRowInsets(EdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 12))
            .listRowSeparator(.hidden)
            .listRowBackground(
                CacheboxRowBox(index: index, isSelected: isSelected, flashes: flashes)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
            )
    }

    /// A `CacheboxDivider` as a row of a plain `List`; needs a low `defaultMinListRowHeight` to stay thin.
    func cacheboxListDivider() -> some View {
        listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

/// Text on the green between the boxes of a plain `List`: the title of a group (`isHeader`) or a note below it.
/// Used instead of section headers and footers, which a plain list pins to the edges while scrolling.
struct CacheboxListText: View {
    let text: String
    var isHeader = false

    init(_ text: String, isHeader: Bool = false) {
        self.text = text
        self.isHeader = isHeader
    }

    var body: some View {
        Text(text)
            .font(isHeader ? .subheadline.weight(.semibold) : .footnote)
            .foregroundStyle(Color.black.opacity(isHeader ? 0.75 : 0.62))
            .accessibilityAddTraits(isHeader ? .isHeader : [])
            .listRowInsets(EdgeInsets(top: isHeader ? 14 : 4, leading: 18, bottom: isHeader ? 4 : 10, trailing: 18))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

extension View {
    /// A plain `List` as a page in the Cachebox day skin: green background, light also in dark mode, thin rows
    /// allowed for `CacheboxListText` and `cacheboxListDivider` (the boxes keep 44 pt).
    func cacheboxPage() -> some View {
        cacheboxPage { Color.cacheboxBackground }
    }

    /// `cacheboxPage()` with another background, e.g. `CacheboxSplashBackground` on Über.
    func cacheboxPage<Background: View>(@ViewBuilder background: () -> Background) -> some View {
        listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 8)
            .scrollContentBackground(.hidden)
            .background(background())
            .environment(\.colorScheme, .light)
            // Every button on a Cachebox page answers the finger: a short tap and a dim while held.
            // Set here rather than on each button, and a button that brings its own style keeps it.
            .buttonStyle(CacheboxTapStyle())
    }

        /// Answers the tap that brought this page up. A `NavigationLink` is not a button, so no button
    /// style reaches it - which is why the whole of "Mehr" stayed silent while its one real button
    /// did not. A gesture laid over the link is no way out: tried, and the rows stopped opening at
    /// all, because the gesture swallowed the navigation. So the tap rides on the arrival of the
    /// page instead, a few milliseconds later than the finger - near enough to read as an answer.
    func cacheboxArrival() -> some View {
        onAppear { CacheboxHaptics.tap() }
    }

    /// Clear row background without a separator, for content that is not a box (progress, empty state).
    func cacheboxPlainRow() -> some View {
        listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

/// How hard a button answers. Not in Cachebox, which has no haptics at all - asked for because a
/// single strength suits neither a quiet room nor a coat pocket on a bike.
enum HapticStrength: String, CaseIterable, Identifiable {
    case off, light, medium, heavy

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: "Aus"
        case .light: "Niedrig"
        case .medium: "Mittel"
        case .heavy: "Stark"
        }
    }

    var style: UIImpactFeedbackGenerator.FeedbackStyle? {
        switch self {
        case .off: nil
        case .light: .light
        case .medium: .medium
        case .heavy: .heavy
        }
    }
}

/// The short tap under a finger. Driven through UIKit rather than SwiftUI's `sensoryFeedback`,
/// which never fired here: inside a ButtonStyle it is rebuilt around every press and so never sees
/// the change it watches. Generators are kept per strength, which also keeps the delay short.
@MainActor
enum CacheboxHaptics {
    static let key = "haptics.strength"

    static var strength: HapticStrength {
        get { HapticStrength(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .medium }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }

    private static var generators: [String: UIImpactFeedbackGenerator] = [:]

    static func tap() {
        guard let style = strength.style else { return }
        let key = "\(style.rawValue)"
        let generator = generators[key] ?? {
            let fresh = UIImpactFeedbackGenerator(style: style)
            generators[key] = fresh
            return fresh
        }()
        generator.impactOccurred()
    }
}

/// Wraps the content of a button style so that the tap is actually felt. A view of its own, and that
/// is the whole point: `makeBody` is called afresh around every press, so a handler written there is
/// a new one each time and never sees a change. Measured on the phone: the style was built, the
/// handler fired zero times in ten presses. Every Cachebox button style goes through here.
struct CacheboxPressed<Content: View>: View {
    let isPressed: Bool
    var isEnabled = true
    @ViewBuilder let content: Content

    var body: some View {
        content.overlay {
            if isPressed, isEnabled {
                // An empty view that exists only while the finger is down, and its arrival is the
                // signal. `onChange` was the obvious way and never fired once: it needs a previous
                // value to compare against, and a style body is built afresh around every press, so
                // it never has one. `onAppear` needs no history. Measured, not assumed: with
                // onChange, a tap on a list row produced nothing at all.
                Color.clear
                    .allowsHitTesting(false)
                    .onAppear { CacheboxHaptics.tap() }
            }
        }
    }
}

/// Gives a button a short tap under the finger. A `PrimitiveButtonStyle`, not a `ButtonStyle`,
/// because it takes hold of the action itself instead of watching for a press: watching failed in
/// every list on the way, measured rather than guessed - a tap on a list row produced nothing at
/// all, while the menus, whose style sits directly on the button, answered. The action is the one
/// thing that is certain to run.
struct CacheboxTapStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .onTapGesture {
                CacheboxHaptics.tap()
                configuration.trigger()
            }
    }
}
