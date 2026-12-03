import SwiftUI

/// Version of the running build: `1.0.0.<commits>`. `MARKETING_VERSION` gives `1.0.0`; the build phase
/// "Version aus Git" sets `CFBundleVersion` to the number of git commits and adds the build time (`ICBBuildTime`),
/// whether the build had uncommitted changes (`ICBUncommittedChanges`) and where it came from (`ICBGitBranch`,
/// `ICBGitCommit`, `ICBGitHubRepository`, used by `GitHubVersionCheck`).
enum AppVersion {
    private static var info: [String: Any] { Bundle.main.infoDictionary ?? [:] }

    /// "1.0.0.21".
    static var version: String {
        let short = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "\(short).\(build)"
    }

    /// The number in `CFBundleVersion`: how many commits the build was made from.
    static var buildNumber: Int? { Int(info["CFBundleVersion"] as? String ?? "") }

    /// The branch the build came from, e.g. `main`.
    static var branch: String? { text("ICBGitBranch") }

    /// The short commit the build came from, e.g. `8fdeb6b`.
    static var commit: String? { text("ICBGitCommit") }

    /// `owner/name` of the GitHub repository of the checkout; nothing without a GitHub remote.
    static var repository: String? { text("ICBGitHubRepository") }

    private static func text(_ key: String) -> String? {
        guard let value = info[key] as? String, !value.isEmpty else { return nil }
        return value
    }

    static var buildTime: Date? {
        (info["ICBBuildTime"] as? String).flatMap { try? Date($0, strategy: .iso8601) }
    }

    /// Built from a working copy with changes that are not committed yet, so the number is that of the last commit.
    static var hasUncommittedChanges: Bool {
        info["ICBUncommittedChanges"] as? Bool ?? false
    }
}

/// The foggy forest of the Cachebox splash screen (`splash-back`, Cachebox `Sprites.aboutback`), filling the whole
/// screen behind About and the navigation bar.
struct CacheboxSplashBackground: View {
    var body: some View {
        Image("SplashBack")
            .resizable()
            .scaledToFill()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

/// Mehr › Über (Cachebox `AboutView`: `splash-back` behind the logo and the version): the version and build time,
/// so that it is clear which build is running, and next to it the stand on GitHub (`GitHubVersionCheck`, asked in
/// the background): green when the build is ahead of GitHub, red when it is behind, black when it fits.
struct AboutView: View {
    private let github = GitHubVersionCheck.shared

    var body: some View {
        List {
            VStack(spacing: 4) {
                Image("ICacheBoxLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 300)
                    .accessibilityLabel("iCacheBox")
                Text("Cachebox für das iPhone")
                    .font(.subheadline)
                    .foregroundStyle(Color.black.opacity(0.62))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .accessibilityElement(children: .combine)
            .cacheboxPlainRow()
            LabeledContent("Version") {
                Text(AppVersion.version)
                    .monospacedDigit()
                    .foregroundStyle(github.state.color)
            }
            .cacheboxListRow(index: 1)
            LabeledContent("Erstellt", value: AppVersion.buildTime
                .map { $0.formatted(date: .numeric, time: .shortened) } ?? "unbekannt")
                .monospacedDigit()
                .cacheboxListRow(index: 2)
            Button {
                github.check(force: true)
            } label: {
                LabeledContent("Stand auf GitHub") {
                    HStack(spacing: 6) {
                        if case .checking = github.state {
                            ProgressView().controlSize(.small)
                        }
                        Text(github.state.summary)
                            .monospacedDigit()
                            .foregroundStyle(github.state.color)
                    }
                }
            }
            .buttonStyle(.plain)
            .cacheboxListRow(index: 3)
            if let branch = AppVersion.branch {
                LabeledContent("Gebaut aus", value: AppVersion.commit.map { "\(branch) · \($0)" } ?? branch)
                    .cacheboxListRow(index: 4)
            }
            CacheboxListText(github.state.explanation)
            if AppVersion.hasUncommittedChanges {
                CacheboxListText("Gebaut mit Änderungen, die noch nicht committet sind; die letzte Stelle der "
                                 + "Version ist die Zahl der Commits bis dahin.")
            }
        }
        .cacheboxPage { CacheboxSplashBackground() }
        .navigationTitle("Über")
        .task { github.check() }
    }
}

#Preview {
    NavigationStack { AboutView() }
}
