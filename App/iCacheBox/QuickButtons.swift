import SwiftUI

// The quick buttons above the slider bar (Cachebox `QuickButtonList`, `QuickButtonItem`). Which ones are shown and
// in which order is the user's choice, as in Cachebox (`SettingsItem_QuickButton`, setting `quickButtonList`);
// the page for it is `QuickButtonsView`.

/// A quick button (Cachebox `Action` in the `QuickButtonList`).
///
/// Deviation from Cachebox: it keeps the list as the ordinals of its `Action` enum ("1,15,14,19,12,23,2,13"), so
/// inserting an action there renumbers everybody's buttons. Here the names are written out.
enum QuickButton: String, CaseIterable, Identifiable {
    case cacheList, description, waypoints, logs, spoiler, map, compass, drafts
    case hint, notes, quickDraft, addWaypoint, filter, parking, torch, uploadDrafts
    case autoResort, tracks, trackables, solver2, photo, video, voiceNote

    var id: Self { self }

    /// Sprite of the Cachebox day skin (`Assets.xcassets/CacheboxQuick`, `Action.action.getIcon()`). The torch
    /// shows whether it burns (Cachebox `SwitchTorch.getIcon`); for that `imageName(isTorchOn:)`.
    var imageName: String {
        switch self {
        case .cacheList: "cacheListIcon"
        case .description: "docIcon"
        case .waypoints: "waypointListIcon"
        case .logs: "listIcon"
        case .spoiler: "imagesIcon"
        case .map: "map"
        case .compass: "compass"
        case .drafts: "fieldnoteListIcon"
        case .hint: "hintIcon"
        case .notes: "userdata"
        case .quickDraft: "FieldNote"
        case .addWaypoint: "add-wp"
        case .filter: "filter"
        case .parking: "bigMyParking"
        case .torch: "TORCHOFF"
        case .uploadDrafts: "UPLOADFIELDNOTE"
        case .autoResort: "autoSortOffIcon"
        case .tracks: "trackListIcon"
        case .trackables: "tbListIcon"
        case .solver2: "solver-icon-2"
        case .photo: "log10icon"
        case .video: "videoIcon"
        case .voiceNote: "voiceRecIcon"
        }
    }

    func imageName(isTorchOn: Bool) -> String {
        self == .torch && isTorchOn ? "TORCHON" : imageName
    }

    /// What the button does; `nil` while it is not built (auto-resort needs a resorting list).
    var action: MainAction? {
        switch self {
        case .cacheList: .show(.cacheList)
        case .description: .show(.description)
        case .waypoints: .show(.waypoints)
        case .logs: .show(.logs)
        case .spoiler: .show(.spoiler)
        case .map: .show(.map)
        case .compass: .show(.compass)
        case .drafts: .show(.drafts)
        case .hint: .hint
        case .notes: .notes
        case .quickDraft: .quickDraft
        case .addWaypoint: .addWaypoint
        case .filter: .filter
        case .parking: .parking
        case .torch: .torch
        case .uploadDrafts: .uploadDrafts
        case .autoResort: nil
        case .tracks: .tracks
        case .trackables: .show(.trackables)
        case .solver2: .show(.solver2)
        case .photo: .photo
        case .video: .video
        case .voiceNote: .voiceNote
        }
    }

    var title: String { action?.title ?? "Automatisch sortieren" }

    /// False while the function behind the button is still missing; the settings page says so, instead of
    /// leaving the user to wonder why the button never answers.
    var isBuilt: Bool {
        switch self {
        case .autoResort, .tracks, .photo, .video, .voiceNote: false
        default: true
        }
    }

    /// From which "Funktionsumfang" on the button is offered (Cachebox offers every action).
    var level: FeatureLevel { action?.level ?? .expert }
}

/// Which quick buttons are shown and in which order (Cachebox setting `quickButtonList`).
@Observable
final class QuickButtonSettings {
    /// The Cachebox default `quickButtonList = "1,15,14,19,12,23,2,13"`; its last button is the editor of the whole
    /// solver text (Solver 1), which this app does not have - the list of lines (Solver 2) stands in its place.
    static let standard: [QuickButton] = [.waypoints, .hint, .spoiler, .quickDraft,
                                          .autoResort, .notes, .logs, .solver2]
    private static let key = "slider.quickButtonList"

    private(set) var buttons: [QuickButton]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        buttons = Self.parse(defaults.string(forKey: Self.key))
    }

    /// The saved list, the Cachebox default where nothing is saved. Names the app no longer knows are dropped,
    /// and a doubled name is kept once.
    private static func parse(_ value: String?) -> [QuickButton] {
        guard let value else { return standard }
        var seen = Set<QuickButton>()
        // "solver" was the placeholder of Solver 1; whoever kept the Cachebox default now gets Solver 2
        let list = value.split(separator: ",").compactMap { QuickButton(rawValue: $0 == "solver" ? "solver2" : String($0)) }
            .filter { seen.insert($0).inserted }
        // an empty list would leave an empty band under the bar; the user cannot get there, see `remove`
        return list.isEmpty ? standard : list
    }

    private func save() {
        defaults.set(buttons.map(\.rawValue).joined(separator: ","), forKey: Self.key)
    }

    var isStandard: Bool { buttons == Self.standard }

    /// The buttons that are not in the list yet, in the order of the enum (Cachebox `showSelect`).
    var available: [QuickButton] {
        QuickButton.allCases.filter { !buttons.contains($0) }
    }

    func add(_ button: QuickButton) {
        guard !buttons.contains(button) else { return }
        buttons.append(button)
        save()
    }

    /// Takes the button out; the last one stays, so that pulling the bar down always shows something.
    func remove(_ button: QuickButton) {
        guard buttons.count > 1, let index = buttons.firstIndex(of: button) else { return }
        buttons.remove(at: index)
        save()
    }

    /// Cachebox `MoveableList.moveItem`: one place up or down, wrapping around at the ends.
    func move(_ button: QuickButton, by offset: Int) {
        guard let index = buttons.firstIndex(of: button) else { return }
        var target = index + offset
        if target < 0 { target = buttons.count - 1 }
        if target >= buttons.count { target = 0 }
        buttons.remove(at: index)
        buttons.insert(button, at: target)
        save()
    }

    func reset() {
        buttons = Self.standard
        save()
    }
}

// MARK: - The row

/// Cachebox `QuickButtonList`: a row of square buttons on the `button-list-back` band; they fill the width up to a
/// size and scroll sideways when there are too many for it.
struct QuickButtonRow: View {
    let width: CGFloat
    /// A sample on the settings page: nothing greyed out and no taps.
    var isPreview = false
    @Environment(AppState.self) private var state

    private static let spacing: CGFloat = 4
    private static let padding: CGFloat = 4

    /// Button size for the width: all buttons side by side, 40 to 54 pt.
    static func buttonSize(width: CGFloat, count: Int) -> CGFloat {
        guard count > 0 else { return 44 }
        let count = CGFloat(count)
        let fitting = ((width - 2 * padding - (count - 1) * spacing) / count).rounded(.down)
        return min(54, max(40, fitting))
    }

    static func height(width: CGFloat, count: Int) -> CGFloat {
        buttonSize(width: width, count: count) + 2 * padding
    }

    /// The buttons need more than the width (with the Cachebox eight only below about 360 pt).
    private static func scrolls(width: CGFloat, count: Int) -> Bool {
        let size = buttonSize(width: width, count: count)
        let count = CGFloat(count)
        return count * size + (count - 1) * spacing + 2 * padding > width
    }

    private var shown: [QuickButton] { state.quickButtons.buttons }

    var body: some View {
        let count = shown.count
        // a scroll view only where needed: it holds touches back a moment before the buttons get them
        if Self.scrolls(width: width, count: count) {
            ScrollView(.horizontal) { buttons }
                .scrollIndicators(.hidden)
                .row(width: width, count: count)
        } else {
            // maxWidth, not the measured width: on the settings page the sample would otherwise stay a few
            // points short until the first measurement arrives
            buttons
                .frame(maxWidth: .infinity)
                .row(width: width, count: count)
        }
    }

    private var buttons: some View {
        let size = Self.buttonSize(width: width, count: shown.count)
        return HStack(spacing: Self.spacing) {
            ForEach(shown) { button in
                let enabled = isPreview ? true : (button.action.map(state.isEnabled) ?? false)
                Button {
                    if let action = button.action { state.perform(action) }
                } label: {
                    Image(button.imageName(isTorchOn: state.isTorchOn))
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .padding(size * 0.15)   // Cachebox: the icon at 70 % of the button
                        .opacity(enabled ? 1 : 0.25)
                        .frame(width: size, height: size)
                }
                .buttonStyle(CacheboxButtonStyle(cornerRadius: 8))
                .disabled(!enabled)
                .accessibilityLabel(button.title)
            }
        }
        .padding(Self.padding)
        .allowsHitTesting(!isPreview)
    }
}

private extension View {
    /// Height and background of the quick button row.
    func row(width: CGFloat, count: Int) -> some View {
        self
            .frame(height: QuickButtonRow.height(width: width, count: count))
            .background {
                Image("button-list-back")
                    .resizable()
                    .ignoresSafeArea(edges: .horizontal)
                    .accessibilityHidden(true)
            }
    }
}
