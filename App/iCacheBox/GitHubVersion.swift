import Foundation
import SwiftUI

/// Is the build that is running the newest one? Not in Cachebox - it answers the question "do I have the current
/// build on the phone?" while testing.
///
/// The build number is the number of git commits (`CFBundleVersion`, written by the build phase "Version aus Git"),
/// so it can be compared with the number of commits GitHub has. That number comes from the REST API without a
/// token: `GET /repos/<owner>/<name>/commits?per_page=1` answers with a `Link` header whose `rel="last"` page is
/// the number of commits, because every page holds exactly one. Unauthenticated that is 60 requests an hour per
/// address, plenty for looking at the page now and then; a result is kept for a minute.
///
/// The question is asked in a `Task`, never on the way to the screen: the views show `state` and redraw when the
/// answer arrives.
@MainActor
@Observable
final class GitHubVersionCheck {
    enum State: Equatable {
        case idle
        case checking
        /// The build holds commits that are not on GitHub (an own branch, or nothing pushed yet).
        case ahead(Int)
        /// Build number and GitHub are the same.
        case current
        /// GitHub holds commits the build does not have: the build on the phone is old.
        case behind(Int)
        case failed(String)
    }

    static let shared = GitHubVersionCheck()

    private(set) var state: State = .idle
    /// How long an answer is kept before GitHub is asked again.
    private static let freshness: TimeInterval = 60
    private let session: URLSession
    private var checkedAt: Date?
    private var running: Task<Void, Never>?

    init(session: URLSession = .shared) {
        self.session = session
    }

    /// Asks GitHub in the background. Returns at once; a fresh answer or a running request is kept.
    func check(force: Bool = false) {
        guard running == nil else { return }
        if !force, let checkedAt, Date.now.timeIntervalSince(checkedAt) < Self.freshness { return }
        guard let repository = AppVersion.repository, !repository.isEmpty else {
            state = .failed("Dieser Build weiß nichts von einem GitHub-Repository.")
            return
        }
        guard let build = AppVersion.buildNumber else {
            state = .failed("Dieser Build hat keine Commit-Zahl.")
            return
        }
        state = .checking
        let session = session
        running = Task { [weak self] in
            let next: State
            do {
                let remote = try await Self.commitCount(of: repository, session: session)
                if build > remote {
                    next = .ahead(build - remote)
                } else if build < remote {
                    next = .behind(remote - build)
                } else {
                    next = .current
                }
            } catch let error as GitHubVersionError {
                next = .failed(error.message)
            } catch {
                next = .failed("GitHub ist nicht erreichbar.")
            }
            guard let self else { return }
            self.running = nil
            guard !Task.isCancelled else { return }
            self.state = next
            self.checkedAt = .now
        }
    }

    /// Number of commits on the repository's default branch.
    nonisolated static func commitCount(of repository: String, session: URLSession) async throws -> Int {
        guard let url = URL(string: "https://api.github.com/repos/\(repository)/commits?per_page=1") else {
            throw GitHubVersionError("Mit dem Repository-Namen „\(repository)“ fange ich nichts an.")
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("iCacheBox", forHTTPHeaderField: "User-Agent")   // GitHub insists on a User-Agent
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GitHubVersionError("GitHub antwortet nicht wie erwartet.")
        }
        switch http.statusCode {
        case 200: break
        case 403, 429: throw GitHubVersionError("GitHub lässt gerade keine weitere Abfrage zu (Limit).")
        case 404: throw GitHubVersionError("GitHub kennt „\(repository)“ nicht.")
        default: throw GitHubVersionError("GitHub antwortet mit \(http.statusCode).")
        }
        if let link = http.value(forHTTPHeaderField: "Link"), let last = lastPage(of: link) {
            return last
        }
        // No Link header: everything fits on the one page, so there is at most one commit.
        return ((try? JSONSerialization.jsonObject(with: data)) as? [Any])?.count ?? 0
    }

    /// `<https://api.github.com/repositories/1/commits?per_page=1&page=58>; rel="last"` → 58.
    nonisolated static func lastPage(of link: String) -> Int? {
        for part in link.split(separator: ",") {
            let fields = part.split(separator: ";")
            guard fields.count > 1,
                  fields.dropFirst().contains(where: { $0.replacingOccurrences(of: " ", with: "")
                      .contains("rel=\"last\"") }),
                  let open = fields[0].firstIndex(of: "<"), let close = fields[0].lastIndex(of: ">"),
                  open < close,
                  let components = URLComponents(string: String(fields[0][fields[0].index(after: open)..<close])),
                  let page = components.queryItems?.last(where: { $0.name == "page" })?.value,
                  let number = Int(page)
            else { continue }
            return number
        }
        return nil
    }
}

struct GitHubVersionError: Error {
    let message: String
    init(_ message: String) { self.message = message }
}

extension GitHubVersionCheck.State {
    /// Green when the build is ahead of GitHub, red when it is behind, the normal colour otherwise.
    var color: Color {
        switch self {
        case .ahead: Color(red: 0, green: 0.42, blue: 0.08)
        case .behind: Color(red: 0.74, green: 0.05, blue: 0.05)
        case .idle, .checking, .current, .failed: .primary
        }
    }

    /// Short word for the row, e.g. "2 voraus".
    var summary: String {
        switch self {
        case .idle: "–"
        case .checking: "frage nach …"
        case .ahead(let count): "\(count) voraus"
        case .current: "aktuell"
        case .behind(let count): "\(count) zurück"
        case .failed: "unbekannt"
        }
    }

    /// The whole sentence under the rows.
    var explanation: String {
        switch self {
        case .idle:
            "Der Stand auf GitHub ist noch nicht abgefragt."
        case .checking:
            "Die Zahl der Commits auf GitHub wird im Hintergrund geholt."
        case .ahead(let count):
            "Dieser Build hat \(count) Commit\(count == 1 ? "" : "s") mehr als GitHub – er ist neuer als das, "
                + "was gepusht ist."
        case .current:
            "Dieser Build hat genauso viele Commits wie GitHub – du testest den aktuellen Stand."
        case .behind(let count):
            "Auf GitHub liegen \(count) Commit\(count == 1 ? "" : "s") mehr – dieser Build ist nicht der aktuelle."
        case .failed(let message):
            message
        }
    }
}
