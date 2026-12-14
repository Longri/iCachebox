import CacheboxCore
import Foundation
import Observation

/// The lines of the solver of the selected cache (Cachebox `Solver2View`): the text the user wrote, what comes out
/// of each line, which line is selected, and the dialogs for changing one.
///
/// The text lives in the user's own data (`UserDatabase.solution`), not in the list: it is the user's work, the
/// same for the cache in every list, and it travels to their other devices with the iCloud sync. Cachebox keeps it
/// in the cache row of the list database.
///
/// It is written only when it really changed. Every write gets a fresh sync stamp that beats the other device's
/// copy, so saving an unchanged text - when the view goes away, say - would undo an edit made elsewhere.
@MainActor
@Observable
final class SolverModel {
    /// A line the editor is open for.
    struct Edit: Identifiable {
        let id = UUID()
        /// Where the line goes; the empty row at the end of the list has `lines.count` as its index.
        let index: Int
        let text: String
        let isNew: Bool
    }

    private(set) var code: String?
    /// The stored lines; the screen shows one empty row more for writing a new one.
    private(set) var lines: [String] = []
    private(set) var output = Solver.Output(lines: [], missingVariables: [])
    /// The row the menu works on (Cachebox `selectedIndex`).
    var selectedIndex: Int?
    var edit: Edit?
    var lineToDelete: Int?
    /// Said in an alert: why a menu entry did nothing.
    var message: String?

    /// What is in the database, to leave it alone when nothing changed.
    private var stored = ""
    private var coordinates: [String: Coordinate] = [:]
    private var database: UserDatabase?

    var rowCount: Int { lines.count + 1 }

    // MARK: - Loading

    /// Reads the lines of `code` from the database. The same cache again keeps the selection; a line that is being
    /// edited is never pulled away.
    func load(code: String?, database: UserDatabase?, coordinates: [String: Coordinate]) {
        self.database = database
        self.coordinates = coordinates
        guard edit == nil else { return }
        let text = code.flatMap { try? database?.userData(code: $0)?.solution?.value } ?? ""
        if code != self.code {
            selectedIndex = nil
            message = nil
        }
        self.code = code
        stored = text
        lines = Solver.lines(of: text)
        solve()
    }

    /// The coordinates `$CODE` can ask for change with the waypoints, so the lines are worked through again.
    func update(coordinates: [String: Coordinate]) {
        guard coordinates != self.coordinates else { return }
        self.coordinates = coordinates
        solve()
    }

    private var solver: Solver {
        let table = coordinates
        return Solver { table[$0.uppercased()] }
    }

    private func solve() {
        output = solver.solve(lines)
    }

    /// What `text` would give at row `index`, with the lines above it set - for the editor, while the user types.
    func preview(_ text: String, at index: Int) -> Solver.Line {
        let above = Array(lines.prefix(min(index, lines.count)))
        return solver.solve(above + [text]).lines.last ?? Solver.Line(text: text, result: "", kind: .empty, variable: nil)
    }

    /// The names that are set above row `index` and the ones that are used but never set - what the editor offers.
    func variables(above index: Int) -> [String] {
        var seen = Set<String>(), names: [String] = []
        for line in output.lines.prefix(min(index, lines.count)) {
            if let name = line.variable, seen.insert(name.lowercased()).inserted { names.append(name) }
        }
        return names
    }

    // MARK: - Changing

    func beginEdit(row: Int) {
        selectedIndex = row
        edit = Edit(index: row, text: row < lines.count ? lines[row] : "", isNew: row >= lines.count)
    }

    func beginInsert(before row: Int?) {
        let index = min(row ?? lines.count, lines.count)
        selectedIndex = index
        edit = Edit(index: index, text: "", isNew: true)
    }

    /// Takes the text of the editor (Cachebox `SolverView2.backListener`).
    func commit(_ edit: Edit, text: String) {
        defer { self.edit = nil }
        let text = text.trimmingCharacters(in: .newlines)
        if edit.isNew {
            guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            lines.insert(text, at: min(edit.index, lines.count))
        } else if lines.indices.contains(edit.index) {
            lines[edit.index] = text
        } else {
            guard !text.isEmpty else { return }
            lines.append(text)
        }
        finishChange()
    }

    func delete(row: Int) {
        guard lines.indices.contains(row) else { return }
        lines.remove(at: row)
        selectedIndex = lines.isEmpty ? nil : min(row, lines.count - 1)
        finishChange()
    }

    /// Puts `A=` for every missing variable at the top (Cachebox "Füge die fehlenden Variablen hinzu"), where
    /// they are set before anything uses them.
    func addMissingVariables() {
        guard !output.missingVariables.isEmpty else { return }
        lines.insert(contentsOf: output.missingVariables.map { "\($0)=" }, at: 0)
        selectedIndex = nil
        finishChange()
    }

    private func finishChange() {
        while lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeLast() }
        solve()
        save()
    }

    /// Writes the text if it differs from the one in the database.
    private func save() {
        guard let code, let database else { return }
        let text = Solver.text(of: lines)
        guard text != stored else { return }
        do {
            try database.setSolution(text, code: code)
            stored = text
        } catch {
            message = "Der Solver konnte nicht gespeichert werden: \(error.localizedDescription)"
        }
    }

    // MARK: - What the lines make

    /// The coordinate the selected row makes: its own result, or its and the next row's put together.
    var selectedCoordinate: Coordinate? {
        selectedIndex.flatMap { output.coordinate(atLine: $0) }
    }
}
