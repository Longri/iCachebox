import CacheboxCore
import SwiftUI

/// The solver of the selected cache (Cachebox `Solver2View`, main button 4): one box per line with the formula and,
/// below it, what comes out of it. A tap changes the line, the menu (the ⋯ button, or a tap on the shown button)
/// adds, deletes, turns the result into a waypoint, centres the map on it, or inserts the missing variables.
///
/// Deviations from Cachebox: the editor is one text line with buttons for the signs, the functions, the variables
/// and the waypoint codes, not Cachebox's formula builder with its pages (`SolverDialog2`); a row has swipe actions
/// for the two most-used menu entries; the missing variables are announced above the list. The text is stored with
/// the user's other data, see `SolverModel`. There is no Solver 1, the editor of the whole text - one list of lines
/// does everything it did.
struct Solver2View: View {
    @Environment(AppState.self) private var state

    private var model: SolverModel { state.solver }

    var body: some View {
        @Bindable var model = state.solver
        NavigationStack {
            Group {
                if let cache = state.selectedCache {
                    list(cache)
                } else {
                    ContentUnavailableView("Kein Cache gewählt", systemImage: "function",
                                           description: Text("Der Solver gehört zu einem Cache. Wähle erst einen in der Cacheliste."))
                        .foregroundStyle(Color(white: 0.2))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.cacheboxBackground)
                }
            }
            .navigationTitle("Solver 2")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    CacheboxMenuButton {
                        ViewContextMenu(title: "Solver 2", entries: state.solverEntries)
                    } label: {
                        Label("Aktionen", systemImage: "ellipsis.circle")
                    }
                    .disabled(state.selectedCache == nil)
                }
            }
            .toolbarBackground(Color.cacheboxFrame, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .environment(\.colorScheme, .light)
        }
        // the lines are read again with another cache, and when what `$CODE` can ask for changed (a waypoint was
        // added or changed, another device sent something)
        .task(id: Key(code: state.selectedCache?.code, revision: state.waypointRevision, list: state.lists.currentName)) {
            model.load(code: state.selectedCache?.code, database: state.lists.userData,
                       coordinates: state.solverCoordinates)
        }
        .sheet(item: $model.edit) { edit in
            SolverLineEditor(edit: edit)
        }
        .alert("Zeile löschen", isPresented: Binding(get: { model.lineToDelete != nil },
                                                    set: { if !$0 { model.lineToDelete = nil } })) {
            Button("Löschen", role: .destructive) {
                if let row = model.lineToDelete { model.delete(row: row) }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text(model.lineToDelete.flatMap { model.lines.indices.contains($0) ? model.lines[$0] : nil } ?? "")
        }
        .alert("Solver", isPresented: Binding(get: { model.message != nil },
                                              set: { if !$0 { model.message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.message ?? "")
        }
    }

    private struct Key: Equatable {
        let code: String?
        let revision: Int
        let list: String?
    }

    // MARK: - The list

    private func list(_ cache: CacheSummary) -> some View {
        List {
            CacheboxListText("\(cache.name) · \(cache.code)")
            if !model.output.missingVariables.isEmpty {
                CacheboxListText("Fehlt noch: " + model.output.missingVariables.joined(separator: ", ")
                                 + " – das Menü fügt sie ein.")
            }
            ForEach(0..<model.rowCount, id: \.self) { row in
                Button {
                    model.beginEdit(row: row)
                } label: {
                    SolverRow(line: row < model.lines.count ? model.output.lines[safe: row] : nil,
                              text: row < model.lines.count ? model.lines[row] : "")
                }
                .buttonStyle(.plain)
                .cacheboxListRow(index: row, isSelected: model.selectedIndex == row)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    if row < model.lines.count {
                        Button("Löschen", systemImage: "trash", role: .destructive) { model.lineToDelete = row }
                    }
                }
                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                    Button("Zeile davor", systemImage: "text.insert") { model.beginInsert(before: row) }
                        .tint(.cacheboxFrame)
                }
            }
            if model.lines.isEmpty {
                CacheboxListText("Eine Zeile ist eine Formel, zum Beispiel A=3 oder \"N 53° 0\" A \".\" 5. "
                                 + "Tippe auf die leere Zeile, um zu beginnen.")
            }
        }
        .cacheboxPage()
        .scrollDismissesKeyboard(.interactively)
    }
}

/// One line: the formula, and the result below it.
private struct SolverRow: View {
    let line: Solver.Line?
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text.isEmpty ? " " : text)
                .font(.callout.monospaced())
                .foregroundStyle(Color(white: 0.12))
            if let line, !line.result.isEmpty {
                Text(line.result)
                    .font(.callout.monospaced().weight(.semibold))
                    .foregroundStyle(color(line.kind))
            } else if text.isEmpty {
                Text("neue Zeile …")
                    .font(.footnote)
                    .foregroundStyle(Color(white: 0.45))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func color(_ kind: Solver.Line.Kind) -> Color {
        switch kind {
        case .error: Color(red: 0.75, green: 0.1, blue: 0.1)
        case .missing: Color(red: 0.72, green: 0.38, blue: 0.0)
        default: Color(red: 0.05, green: 0.35, blue: 0.1)
        }
    }
}

// MARK: - Menu and actions

extension AppState {
    /// Where `$CODE` finds a coordinate: the caches of the open list and the waypoints of the selected cache.
    var solverCoordinates: [String: Coordinate] {
        var table: [String: Coordinate] = [:]
        for cache in lists.caches where cache.coordinate.isValid {
            table[cache.code.uppercased()] = cache.coordinate
        }
        for waypoint in selectedDetails?.waypoints ?? [] {
            if let coordinate = waypoint.coordinate, coordinate.isValid { table[waypoint.code.uppercased()] = coordinate }
        }
        return table
    }

    /// Cachebox `Solver2View.getContextMenu`: change, add and delete a line, the result as a waypoint or as the centre
    /// of the map, and the missing variables.
    var solverEntries: [MenuEntry] {
        let model = solver
        let row = model.selectedIndex
        let hasLine = row.map { $0 < model.lines.count } ?? false
        let hasCoordinate = model.selectedCoordinate != nil
        return [
            MenuEntry("Zeile ändern", systemImage: "pencil", isDisabled: row == nil) { [weak self] in
                if let row = self?.solver.selectedIndex { self?.solver.beginEdit(row: row) }
            },
            MenuEntry("Zeile hinzufügen", systemImage: "plus") { [weak self] in
                self?.solver.beginInsert(before: self?.solver.selectedIndex)
            },
            MenuEntry("Zeile löschen", systemImage: "trash", isDisabled: !hasLine, role: .destructive) { [weak self] in
                self?.solver.lineToDelete = self?.solver.selectedIndex
            },
            .divider("result"),
            MenuEntry("Wegpunkt hinzufügen", systemImage: "mappin.and.ellipse", isDisabled: row == nil) { [weak self] in
                self?.addSolverWaypoint()
            },
            MenuEntry("Kartenmittelpunkt festlegen", systemImage: "scope", isDisabled: row == nil || !hasCoordinate,
                      runsImmediately: true) { [weak self] in
                self?.showSolverResultOnMap()
            },
            .divider("variables"),
            MenuEntry("Füge die fehlenden Variablen hinzu", systemImage: "text.badge.plus",
                      isDisabled: model.output.missingVariables.isEmpty, runsImmediately: true) { [weak self] in
                self?.solver.addMissingVariables()
            },
        ]
    }

    /// Cachebox `SetAsWaypoint`: a final of the selected cache at the coordinate the line makes, opened in the
    /// waypoint editor for the title and the rest, and then chosen as the target.
    func addSolverWaypoint() {
        guard let coordinate = solver.selectedCoordinate else {
            solver.message = "Diese Zeile ergibt keine Koordinate. Eine Koordinate in zwei Zeilen "
                + "(Breite oben, Länge darunter) wird von der oberen Zeile aus gefunden."
            return
        }
        addFinalWaypoint(at: coordinate)
    }

    /// Cachebox `SetAsMapCenter`.
    func showSolverResultOnMap() {
        guard let coordinate = solver.selectedCoordinate else {
            solver.message = "Diese Zeile ergibt keine Koordinate."
            return
        }
        showOnMap(coordinate)
    }
}

// MARK: - Editor

/// Changes one line (Cachebox `SolverDialog2`, in a simpler form): a text line, what it gives right below while the
/// user types, and buttons that put signs, functions, variables or waypoint codes into the text.
private struct SolverLineEditor: View {
    let edit: SolverModel.Edit

    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @State private var handle = SolverFieldHandle()
    @State private var choosesFunction = false

    init(edit: SolverModel.Edit) {
        self.edit = edit
        _text = State(initialValue: edit.text)
    }

    private var model: SolverModel { state.solver }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    field
                    result
                    insertBar
                }
                .padding(12)
            }
            .scrollDismissesKeyboard(.interactively)
            buttons
        }
        .background(Color.cacheboxActivity)
        .environment(\.colorScheme, .light)   // Cachebox day skin
        .presentationDetents([.large])
        .sheet(isPresented: $choosesFunction) {
            SolverFunctionPicker { function in
                choosesFunction = false
                // the call with its brackets, the cursor between them
                handle.insert("\(function.name)()", caretBack: function.parameters.isEmpty ? 0 : 1, separated: true)
            }
        }
    }

    /// Title bar like a Cachebox dialog (`dialog-title`).
    private var header: some View {
        Text(edit.isNew ? "Zeile hinzufügen" : "Zeile ändern")
            .font(.headline)
            .foregroundStyle(Color.black)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Color.cacheboxFrame)
            .accessibilityAddTraits(.isHeader)
    }

    private var field: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Formel")
                .font(.footnote)
                .foregroundStyle(Color.black.opacity(0.62))
            SolverTextField(text: $text, handle: handle)
                .frame(height: 24)
                .padding(10)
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

    /// What the line gives, worked out with the lines above it.
    private var result: some View {
        let line = model.preview(text, at: edit.index)
        return VStack(alignment: .leading, spacing: 4) {
            Text("Ergebnis")
                .font(.footnote)
                .foregroundStyle(Color.black.opacity(0.62))
            Text(line.result.isEmpty ? "–" : line.result)
                .font(.body.monospaced().weight(.semibold))
                .foregroundStyle(color(line.kind))
                .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                .textSelection(.enabled)
        }
    }

    private func color(_ kind: Solver.Line.Kind) -> Color {
        switch kind {
        case .error: Color(red: 0.75, green: 0.1, blue: 0.1)
        case .missing: Color(red: 0.72, green: 0.38, blue: 0.0)
        default: Color(red: 0.05, green: 0.35, blue: 0.1)
        }
    }

    // MARK: Buttons that write into the text

    private var insertBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(["\"", "(", ")", ";", "=", "+", "-", "*", "/", "^", ":", "#"], id: \.self) { sign in
                        Button { insertSign(sign) } label: {
                            Text(sign)
                                .font(.title3.monospaced().weight(.semibold))
                                .foregroundStyle(Color(white: 0.08))
                                .frame(minWidth: 40, minHeight: 40)
                        }
                        .buttonStyle(CacheboxButtonStyle())
                    }
                }
            }
            HStack(spacing: 8) {
                insertButton("Funktion", systemImage: "function") { choosesFunction = true }
                variableMenu
                waypointMenu
            }
        }
    }

    private func insertSign(_ sign: String) {
        // a quote comes as a pair, with the cursor between
        sign == "\"" ? handle.insert("\"\"", caretBack: 1) : handle.insert(sign)
    }

    private func insertButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color(white: 0.08))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(CacheboxButtonStyle())
    }

    /// The variables set above this line and those that are missing.
    @ViewBuilder
    private var variableMenu: some View {
        let names = model.variables(above: edit.index)
        let missing = model.output.missingVariables.filter { name in !names.contains { $0.caseInsensitiveCompare(name) == .orderedSame } }
        Menu {
            ForEach(names, id: \.self) { name in
                Button(name) { handle.insert(name, separated: true) }
            }
            if !missing.isEmpty {
                Section("Noch nicht gesetzt") {
                    ForEach(missing, id: \.self) { name in
                        Button(name) { handle.insert(name, separated: true) }
                    }
                }
            }
        } label: {
            Label("Variable", systemImage: "x.squareroot")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color(white: 0.08))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background { CacheboxButtonFace() }
        }
        .disabled(names.isEmpty && missing.isEmpty)
        .opacity(names.isEmpty && missing.isEmpty ? 0.5 : 1)
    }

    /// `$CODE` of the cache and of its waypoints.
    private var waypointMenu: some View {
        let codes = [state.selectedCache?.code].compactMap { $0 }
            + (state.selectedDetails?.waypoints ?? []).filter { $0.coordinate?.isValid == true }.map(\.code)
        return Menu {
            ForEach(codes, id: \.self) { code in
                Button("$\(code)") { handle.insert("$\(code)", separated: true) }
            }
        } label: {
            Label("Wegpunkt", systemImage: "mappin")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color(white: 0.08))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background { CacheboxButtonFace() }
        }
        .disabled(codes.isEmpty)
        .opacity(codes.isEmpty ? 0.5 : 1)
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            Button {
                model.commit(edit, text: text)
                dismiss()
            } label: {
                Text("OK")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color(white: 0.08))
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(CacheboxButtonStyle())
            Button {
                model.edit = nil
                dismiss()
            } label: {
                Text("Abbruch")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color(white: 0.08))
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(CacheboxButtonStyle())
        }
        .padding(12)
        .background(Color.cacheboxActivity)
    }
}

// MARK: - The functions

/// All functions in Cachebox's three groups, with what each does; a tap puts it into the line.
private struct SolverFunctionPicker: View {
    let choose: (SolverFunction) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(SolverFunction.Category.allCases, id: \.self) { category in
                    Section(category.rawValue) {
                        ForEach(SolverFunction.functions(in: category)) { function in
                            Button { choose(function) } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(function.template)
                                        .font(.callout.monospaced().weight(.semibold))
                                        .foregroundStyle(Color(white: 0.08))
                                    Text(function.summary)
                                        .font(.footnote)
                                        .foregroundStyle(Color(white: 0.3))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Funktion")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
            }
        }
        .environment(\.colorScheme, .light)
    }
}

// MARK: - The text field

/// Puts text at the cursor of a `SolverTextField`.
final class SolverFieldHandle {
    fileprivate weak var field: UITextField?

    /// Writes `text` at the cursor, or over the selection, and moves the cursor `caretBack` places to the left.
    @MainActor
    func insert(_ text: String, caretBack: Int = 0, separated: Bool = false) {
        guard let field else { return }
        if !field.isFirstResponder { field.becomeFirstResponder() }
        // a word next to a word would be one word (`4Length`): a space keeps them apart
        if separated, let end = field.selectedTextRange?.start,
           let before = field.position(from: end, offset: -1),
           let last = field.text(in: field.textRange(from: before, to: end)!)?.first,
           last.isLetter || last.isNumber || last == ")" || last == "\"" {
            field.insertText(" ")
        }
        field.insertText(text)
        if caretBack > 0, let end = field.selectedTextRange?.end,
           let position = field.position(from: end, offset: -caretBack) {
            field.selectedTextRange = field.textRange(from: position, to: position)
        }
        field.sendActions(for: .editingChanged)
    }
}

/// A single line of monospaced text without the helpers of the keyboard: no capital letters, no autocorrection, and
/// - the point of it - no typographic quotes and dashes, which would turn the `"` of a formula into `“`.
private struct SolverTextField: UIViewRepresentable {
    @Binding var text: String
    let handle: SolverFieldHandle

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.font = UIFont.monospacedSystemFont(ofSize: 17, weight: .regular)
        field.textColor = .black
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.smartQuotesType = .no
        field.smartDashesType = .no
        field.smartInsertDeleteType = .no
        field.spellCheckingType = .no
        field.returnKeyType = .done
        field.clearButtonMode = .whileEditing
        field.placeholder = "A=3  oder  \"N 53° 0\" A"
        field.text = text
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        handle.field = field
        DispatchQueue.main.async { field.becomeFirstResponder() }
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        if field.text != text { field.text = text }
        handle.field = field
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: SolverTextField
        init(_ parent: SolverTextField) { self.parent = parent }

        @objc func changed(_ field: UITextField) { parent.text = field.text ?? "" }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            field.resignFirstResponder()
            return true
        }
    }
}
