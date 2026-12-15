import Foundation
import Testing
@testable import CacheboxCore

/// Which files count as maps, themes or cache data (`MapImportClassifier`).
struct MapImportKindTests {
    private let theme = "<?xml version=\"1.0\"?>\n<!-- licence -->\n<rendertheme xmlns=\"http://mapsforge.org/renderTheme\" version=\"5\"></rendertheme>"

    /// Writes a ZIP with stored (uncompressed) entries; `ZipArchive` does not check the CRC.
    private func zip(_ files: [(String, String)]) throws -> URL {
        var out = Data()
        var directory = Data()
        func le<T: FixedWidthInteger>(_ value: T) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
        for (name, text) in files {
            let nameData = Data(name.utf8), body = Data(text.utf8)
            let offset = UInt32(out.count)
            out += le(UInt32(0x0403_4b50)) + le(UInt16(20)) + le(UInt16(0)) + le(UInt16(0)) + le(UInt32(0))
            out += le(UInt32(0)) + le(UInt32(body.count)) + le(UInt32(body.count))
            out += le(UInt16(nameData.count)) + le(UInt16(0)) + nameData + body
            directory += le(UInt32(0x0201_4b50)) + le(UInt16(20)) + le(UInt16(20)) + le(UInt16(0)) + le(UInt16(0))
            directory += le(UInt32(0)) + le(UInt32(0)) + le(UInt32(body.count)) + le(UInt32(body.count))
            directory += le(UInt16(nameData.count)) + le(UInt16(0)) + le(UInt16(0)) + le(UInt16(0)) + le(UInt16(0))
            directory += le(UInt32(0)) + le(offset) + nameData
        }
        let start = UInt32(out.count)
        out += directory
        out += le(UInt32(0x0605_4b50)) + le(UInt16(0)) + le(UInt16(0)) + le(UInt16(files.count)) + le(UInt16(files.count))
        out += le(UInt32(directory.count)) + le(start) + le(UInt16(0))
        let url = FileManager.default.temporaryDirectory.appending(path: "test-\(UUID().uuidString).zip")
        try out.write(to: url)
        return url
    }

    private func file(_ name: String, _ text: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: name)
        try Data(text.utf8).write(to: url)
        return url
    }

    @Test func mapByExtension() throws {
        #expect(MapImportClassifier.kind(of: try file("Hamburg.MAP", "x")) == .map)
    }

    @Test func themeXMLIsRecognisedByItsRoot() throws {
        #expect(MapImportClassifier.kind(of: try file("Elevate.xml", theme)) == .theme)
        #expect(MapImportClassifier.kind(of: try file("other.xml", "<gpx version=\"1.0\"/>")) == .unknown)
    }

    @Test func zipWithMapIsAMap() throws {
        let url = try zip([("Hamburg.map", "m"), ("Hamburg.poi", "p")])
        #expect(MapImportClassifier.kind(of: url) == .map)
    }

    @Test func zipWithGPXIsCaches() throws {
        let url = try zip([("12345.gpx", "<gpx/>"), ("12345-wpts.gpx", "<gpx/>")])
        #expect(MapImportClassifier.kind(of: url) == .caches)
    }

    @Test func zipWithThemeIsATheme() throws {
        let url = try zip([("Elevate/Elevate.xml", theme), ("Elevate/symbols/a.svg", "<svg/>")])
        #expect(MapImportClassifier.kind(of: url) == .theme)
    }

    @Test func zipWithOtherXMLIsUnknown() throws {
        #expect(MapImportClassifier.kind(of: try zip([("settings.xml", "<a/>")])) == .unknown)
        #expect(MapImportClassifier.kind(of: try zip([("readme.txt", "hi")])) == .unknown)
    }

    @Test func macOSLeftoversDoNotCount() throws {
        // the only .map is a resource fork copy; the real content is a theme
        let url = try zip([("__MACOSX/x/._a.map", "j"), ("t/t.xml", theme), (".DS_Store", "j")])
        #expect(MapImportClassifier.kind(of: url) == .theme)
        #expect(MapImportClassifier.isJunk("__MACOSX/a/._b.xml"))
        #expect(MapImportClassifier.isJunk("a/.DS_Store"))
        #expect(!MapImportClassifier.isJunk("a/b.xml"))
    }

    @Test func notAZip() throws {
        #expect(MapImportClassifier.kind(of: try file("broken.zip", "not a zip")) == .unknown)
        #expect(MapImportClassifier.kind(of: try file("notes.txt", "x")) == .unknown)
    }

    @Test func themeMarkerAfterLongLicence() throws {
        let long = "<!--" + String(repeating: "x", count: 30_000) + "-->\n<rendertheme/>"
        #expect(MapImportClassifier.kind(of: try file("t.xml", long)) == .theme)
    }
}
