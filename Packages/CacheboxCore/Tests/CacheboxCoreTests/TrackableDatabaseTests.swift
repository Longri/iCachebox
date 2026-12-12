import Foundation
import Testing
@testable import CacheboxCore

// Everything below is made up; nothing here talks to geocaching.com.

@Suite struct TrackableDatabaseTests {
    private func database() throws -> TrackableDatabase {
        let folder = URL(filePath: NSTemporaryDirectory()).appending(path: UUID().uuidString)
        return try TrackableDatabase(url: folder.appending(path: "Trackables.db3"))
    }

    private func drafts() throws -> DraftDatabase {
        let folder = URL(filePath: NSTemporaryDirectory()).appending(path: UUID().uuidString)
        return try DraftDatabase(url: folder.appending(path: "Drafts.db3"))
    }

    // MARK: - Trackables

    @Test func writesAndReadsATrackable() throws {
        let db = try database()
        try db.upsert(Trackable(code: "TB1ABCD", name: "Bär", cacheCode: "GCB157", type: "Travel Bug",
                                owner: "Ottilie", goal: "Nach Island"))
        let found = try #require(try db.trackable(code: "tb1abcd"))
        #expect(found.name == "Bär")
        #expect(found.owner == "Ottilie")
        #expect(try db.trackables(cacheCode: "GCB157").map(\.code) == ["TB1ABCD"])
        #expect(try db.trackable(code: "TB9ZZZZ") == nil)
    }

    /// The two sources know different things: a cache's list gives code and name, the trackable's page
    /// gives everything but the number under the tag, and only the inventory carries that number. So
    /// nothing a newcomer does not know may wipe what is already there.
    @Test func anEmptyFieldNeverOverwritesAFilledOne() throws {
        let db = try database()
        try db.upsert(Trackable(code: "TB1ABCD", name: "Bär", trackingCode: "GEHEIM1",
                                owner: "Ottilie", goal: "Nach Island"))
        // what a cache's list knows: code and name, nothing else
        try db.upsert(Trackable(code: "TB1ABCD", name: "Bär", cacheCode: "GCB157"))
        let found = try #require(try db.trackable(code: "TB1ABCD"))
        #expect(found.trackingCode == "GEHEIM1")
        #expect(found.goal == "Nach Island")
        #expect(found.owner == "Ottilie")
        #expect(found.cacheCode == "GCB157")
    }

    @Test func replacingTheInventoryLeavesTheRestAlone() throws {
        let db = try database()
        try db.upsert(Trackable(code: "TB1ABCD", name: "Bär", trackingCode: "GEHEIM1",
                                isInInventory: true))
        try db.upsert(Trackable(code: "TB2EFGH", name: "Münze", cacheCode: "GCB157"))

        try db.replaceInventory([Trackable(code: "TB3IJKL", name: "Neuling", trackingCode: "GEHEIM3")])
        #expect(try db.inventory().map(\.code) == ["TB3IJKL"])
        // the one that left the pocket stays known, with the number the user once typed
        let old = try #require(try db.trackable(code: "TB1ABCD"))
        #expect(!old.isInInventory)
        #expect(old.trackingCode == "GEHEIM1")
        // and what lies in a cache is none of the inventory's business
        #expect(try db.trackables(cacheCode: "GCB157").map(\.code) == ["TB2EFGH"])
    }

    @Test func replacingACachesContentsTakesTheGoneOnesOut() throws {
        let db = try database()
        try db.replaceCacheInventory([Trackable(code: "TB1ABCD", name: "Bär"),
                                      Trackable(code: "TB2EFGH", name: "Münze")], cacheCode: "GCB157")
        #expect(try db.trackables(cacheCode: "GCB157").count == 2)
        try db.replaceCacheInventory([Trackable(code: "TB1ABCD", name: "Bär")], cacheCode: "GCB157")
        #expect(try db.trackables(cacheCode: "GCB157").map(\.code) == ["TB1ABCD"])
        // the one that was taken out is still known, it just lies nowhere now
        #expect(try #require(try db.trackable(code: "TB2EFGH")).cacheCode.isEmpty)
    }

    @Test func keepsTheLogsOfATrackable() throws {
        let db = try database()
        let logs = [TrackableLog(id: "TL00001", trackableCode: "TB1ABCD", type: .retrieved,
                                 date: Date(timeIntervalSince1970: 1_700_000_000), author: "Testerin",
                                 text: "Mitgenommen", cacheCode: "GCB157", cacheName: "Im Wald"),
                    TrackableLog(id: "TL00002", trackableCode: "TB1ABCD", type: .discovered,
                                 date: Date(timeIntervalSince1970: 1_600_000_000), author: "Wanderer")]
        try db.replaceLogs(logs, trackableCode: "TB1ABCD")
        let read = try db.logs(trackableCode: "TB1ABCD")
        #expect(read.map(\.id) == ["TL00001", "TL00002"])        // newest first
        #expect(read[0].type == .retrieved)
        #expect(read[0].cacheName == "Im Wald")

        try db.replaceLogs([logs[1]], trackableCode: "TB1ABCD")
        #expect(try db.logs(trackableCode: "TB1ABCD").map(\.id) == ["TL00002"])
    }

    @Test func keepsTheNumberTheUserTyped() throws {
        let db = try database()
        try db.upsert(Trackable(code: "TB1ABCD", name: "Bär"))
        try db.setTrackingCode(" geheim1 ", for: "tb1abcd")
        #expect(try #require(try db.trackable(code: "TB1ABCD")).trackingCode == "GEHEIM1")
    }

    @Test func deletingATrackableTakesItsLogsAlong() throws {
        let db = try database()
        try db.upsert(Trackable(code: "TB1ABCD", name: "Bär"))
        try db.replaceLogs([TrackableLog(id: "TL1", trackableCode: "TB1ABCD", type: .note, date: Date())],
                           trackableCode: "TB1ABCD")
        try db.delete(code: "TB1ABCD")
        #expect(try db.trackable(code: "TB1ABCD") == nil)
        #expect(try db.logs(trackableCode: "TB1ABCD").isEmpty)
    }

    // MARK: - Drafts

    @Test func writesReadsAndDeletesATrackableDraft() throws {
        let db = try drafts()
        let saved = try db.save(TrackableLogDraft(trackableCode: "TB1ABCD", trackableName: "Bär",
                                                  trackingCode: "GEHEIM1", type: .discovered,
                                                  text: "Gesehen!"))
        #expect(saved.id != 0)
        #expect(!saved.uuid.isEmpty)
        #expect(try db.trackableDrafts().map(\.trackableCode) == ["TB1ABCD"])
        #expect(try db.pendingTrackableCount() == 1)

        var changed = saved
        changed.text = "Doch etwas mehr."
        try db.save(changed)
        #expect(try #require(try db.trackableDraft(id: saved.id)).text == "Doch etwas mehr.")
        #expect(try db.trackableDrafts().count == 1)             // changed, not written twice

        try db.setTrackableUploaded(true, id: saved.id, reference: "TL00009")
        let uploaded = try #require(try db.trackableDraft(id: saved.id))
        #expect(uploaded.isUploaded)
        #expect(uploaded.logReference == "TL00009")
        #expect(uploaded.logURL?.absoluteString == "https://coord.info/TL00009")
        #expect(try db.pendingTrackableCount() == 0)

        try db.deleteTrackableDraft(id: saved.id)
        #expect(try db.trackableDrafts().isEmpty)
        // the cache drafts are untouched by all of this
        #expect(try db.drafts().isEmpty)
    }

    @Test func aDraftSaysWhatIsStillMissing() {
        var draft = TrackableLogDraft(trackableCode: "TB1ABCD", type: .discovered)
        #expect(draft.missing == "Der Text fehlt.")
        draft.text = "Gesehen!"
        #expect(draft.missing == "Die Nummer unter dem Anhänger fehlt.")
        draft.trackingCode = "GEHEIM1"
        #expect(draft.missing == nil)

        draft.type = .dropped
        draft.trackingCode = ""
        #expect(draft.missing == "Der Cache fehlt.")
        draft.cacheCode = "GCB157"
        #expect(draft.missing == nil)
    }

    @Test func keepsWhatACacheLogDoesWithTheInventory() throws {
        let db = try drafts()
        let draft = try db.save(LogDraft(cacheCode: "GCB157", cacheName: "Im Wald", type: .found,
                                         text: "Gefunden"))
        try db.setDraftTrackables([.init(code: "TB1ABCD", name: "Bär", action: .visited),
                                   .init(code: "TB2EFGH", name: "Münze", action: .dropped)],
                                  of: draft.uuid)
        let chosen = try db.draftTrackables(of: draft.uuid)
        #expect(chosen.map(\.code) == ["TB1ABCD", "TB2EFGH"])
        #expect(chosen[0].action == .visited)
        #expect(chosen[1].action == .dropped)

        // choosing again replaces the lot, it does not add to it
        try db.setDraftTrackables([.init(code: "TB1ABCD", name: "Bär", action: .dropped)], of: draft.uuid)
        #expect(try db.draftTrackables(of: draft.uuid).map(\.action) == [.dropped])
        try db.setDraftTrackables([], of: draft.uuid)
        #expect(try db.draftTrackables(of: draft.uuid).isEmpty)
    }

    /// A database written by the version before this one has to come along, with its drafts.
    @Test func aDraftDatabaseOfTheVersionBeforeComesAlong() throws {
        let folder = URL(filePath: NSTemporaryDirectory()).appending(path: UUID().uuidString)
        let url = folder.appending(path: "Drafts.db3")
        let first = try drafts()
        _ = first
        let db = try DraftDatabase(url: url)
        try db.save(LogDraft(cacheCode: "GCTEST1", text: "Alt"))
        // opening it again runs the migration a second time and must change nothing
        let again = try DraftDatabase(url: url)
        #expect(try again.drafts().count == 1)
        #expect(try again.trackableDrafts().isEmpty)
        try again.save(TrackableLogDraft(trackableCode: "TB1ABCD", text: "Neu"))
        #expect(try again.trackableDrafts().count == 1)
    }

    /// Reading a trackable's page tells nothing about whether the user carries it - so it must not take
    /// it out of the inventory (that is what happened on the first run in the simulator).
    @Test func readingThePageKeepsItInTheInventory() throws {
        let database = try database()
        try database.replaceInventory([Trackable(code: "TB1ABCD", name: "B\u{00e4}r",
                                                 trackingCode: "AB12CD", isInInventory: true)])
        #expect(try database.inventory().count == 1)

        // what `trackable(tracker:)` brings back: everything off the page, inventory flag unset
        try database.upsert(Trackable(code: "TB1ABCD", name: "B\u{00e4}r", owner: "Ottilie",
                                      goal: "Nach Island"))
        let inventory = try database.inventory()
        #expect(inventory.count == 1)
        #expect(inventory.first?.owner == "Ottilie")
        #expect(inventory.first?.trackingCode == "AB12CD")

        // and the inventory itself still decides: gone from it means gone
        try database.replaceInventory([])
        #expect(try database.inventory().isEmpty)
        #expect(try database.trackable(code: "TB1ABCD") != nil)
    }
}
