import Foundation

/// A point in time that two devices can compare (a hybrid logical clock, Kulkarni et al. 2014).
///
/// Not in Cachebox, which has no sync at all. When the same field was changed on two devices, the newer
/// change wins - and "newer" has to mean something across devices. A plain wall clock will not do: a phone
/// whose clock runs a minute fast would win every conflict until the other device catches up, and one whose
/// clock is behind would never win. A flat battery or a wrong time zone is enough to cause that.
///
/// So this clock never goes backwards. A new stamp is the later of the wall clock and the last stamp this
/// device has seen - its own, or one that came in with a change from another device - and a counter
/// separates the stamps of one millisecond. The device id breaks the final tie, so two devices never make
/// the same stamp. Comparing stamps is then always decidable, even if every clock involved is wrong.
public struct SyncStamp: Hashable, Comparable, Codable, Sendable {
    /// Milliseconds since 1970, but only as a starting point: the clock pushes this forward when it must.
    public let millis: Int64
    /// Separates the stamps that fall into the same millisecond.
    public let counter: Int
    /// Which device made the stamp (`SyncDevice.id`); the last tiebreaker.
    public let device: String

    public init(millis: Int64, counter: Int = 0, device: String) {
        self.millis = millis
        self.counter = counter
        self.device = device
    }

    public static func < (a: Self, b: Self) -> Bool {
        if a.millis != b.millis { return a.millis < b.millis }
        if a.counter != b.counter { return a.counter < b.counter }
        return a.device < b.device
    }

    /// How a stamp is stored and sent: `<12 hex millis>-<4 hex counter>-<device>`.
    ///
    /// Fixed widths, so that sorting the text sorts the stamps - SQLite can then do `MAX(stamp)` and
    /// `stamp > ?` on the column without knowing what a stamp is. 12 hex digits of milliseconds reach the
    /// year 10889, 4 hex digits allow 65536 changes inside one millisecond.
    public var text: String {
        String(format: "%012llx-%04x-", millis, min(counter, 0xFFFF)) + device
    }

    public init?(text: String) {
        let parts = text.split(separator: "-", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 3, let millis = Int64(parts[0], radix: 16), let counter = Int(parts[1], radix: 16),
              !parts[2].isEmpty else { return nil }
        self.init(millis: millis, counter: counter, device: String(parts[2]))
    }

    /// The stamp before every other one, for "never synced yet".
    public static let distantPast = SyncStamp(millis: 0, counter: 0, device: "")

    public var date: Date { Date(timeIntervalSince1970: Double(millis) / 1000) }
}

/// Hands out stamps that never repeat and never go backwards.
///
/// Not thread-safe, like the databases it belongs to: one clock per database instance. The database keeps
/// the last stamp, so that the clock still knows it after a restart - otherwise a device whose clock was
/// set back would hand out stamps it has already used.
public final class SyncClock {
    private let device: String
    private var last: SyncStamp
    /// Called with every stamp handed out or seen, so the owner can store it.
    private let store: (SyncStamp) -> Void
    /// The wall clock, injectable for the tests.
    private let wallClock: () -> Date

    public init(device: String = SyncDevice.id, last: SyncStamp? = nil,
                wallClock: @escaping () -> Date = Date.init, store: @escaping (SyncStamp) -> Void = { _ in }) {
        self.device = device
        self.last = last ?? SyncStamp(millis: 0, device: device)
        self.wallClock = wallClock
        self.store = store
    }

    /// The stamp for a change made right now.
    @discardableResult
    public func now() -> SyncStamp {
        let wall = Int64(wallClock().timeIntervalSince1970 * 1000)
        let stamp: SyncStamp = wall > last.millis
            ? SyncStamp(millis: wall, counter: 0, device: device)
            : SyncStamp(millis: last.millis, counter: last.counter + 1, device: device)
        last = stamp
        store(stamp)
        return stamp
    }

    /// Takes note of a stamp that came in with a change from another device, so that the next own stamp
    /// lies after it. Without this the two devices could keep overwriting each other with stamps that
    /// never catch up.
    public func observe(_ stamp: SyncStamp) {
        guard stamp > last else { return }
        last = SyncStamp(millis: stamp.millis, counter: stamp.counter, device: device)
        store(last)
    }

    public var lastStamp: SyncStamp { last }

    /// A clock that keeps its last stamp in the user defaults, for a database that has nowhere of its own
    /// to put it - the draft database is opened fresh for every write and would otherwise start over each
    /// time. Its own clock, separate from the user database's: stamps are only ever compared with stamps
    /// of the same thing, so two clocks on one device do no harm.
    public static func shared(device: String = SyncDevice.id, defaults: UserDefaults = .standard) -> SyncClock {
        let key = "sync.clock"
        return SyncClock(device: device,
                         last: defaults.string(forKey: key).flatMap { SyncStamp(text: $0) },
                         wallClock: Date.init) { defaults.set($0.text, forKey: key) }
    }
}

/// This device's own id: twelve hex digits, made once and kept in the user defaults.
///
/// It is not a serial number of the hardware - it names this installation, and a fresh install is a new
/// device. That is what the sync needs it for: to break ties between stamps and to tell its own changes
/// from the ones that came back from the cloud.
public enum SyncDevice {
    static let defaultsKey = "sync.deviceID"

    public static let id: String = id(in: .standard)

    /// The id in a given store, for the tests.
    public static func id(in defaults: UserDefaults) -> String {
        if let stored = defaults.string(forKey: defaultsKey), stored.count == 12 { return stored }
        let fresh = String(format: "%012llx", UInt64.random(in: 0...0xFFFF_FFFF_FFFF))
        defaults.set(fresh, forKey: defaultsKey)
        return fresh
    }
}
