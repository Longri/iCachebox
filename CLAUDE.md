# iCacheBox

iOS-Umsetzung der Android-Geocaching-App Cachebox (github.com/Ging-Buh/cachebox, Java/libGDX).
Ansatz: nativer Neubau in Swift/SwiftUI. Mapsforge-Offlinekarten (`.map` + XML-RenderThemes) sind Pflicht
und werden durch einen eigenen Swift-Port von Mapsforge gerendert (CoreGraphics, Anzeige über MapKit).

## Struktur

- `Packages/Mapsforge/` – Swift Package (LGPL-3.0, Port von mapsforge 0.2x)
  - `MapsforgeCore` – Kartenleser: Header, Index-Cache, POIs/Wege, Mehrsprachigkeit (Port von `mapsforge-map-reader`)
  - `MapsforgeRender` – RenderTheme-Parser inkl. Stylemenü (`StyleMenu.swift`, Kategorien wie Cachebox),
    Render-Instruktionen, Label-Platzierung inkl. Kachel-Abhängigkeiten, CoreText-Text (auch entlang Pfaden),
    Mini-SVG-Renderer für Theme-Symbole, `TileRenderer` (`renderTile(…, labels:)` gibt die Labels heraus,
    statt sie in die Kachel zu zeichnen – mapsforge `DatabaseRenderer` mit `TileBasedLabelStore`;
    `MapElementContainer.render` zeichnet ein Label einzeln in ein Bild, `imageBounds` sagt vorher, wo es
    liegen wird, `withoutDuplicateCaptions` wirft Doppel an Kachelgrenzen weg; `rotatesWithMap` trennt
    Beschriftung, die sich mitdreht (Wegtexte, `lineSymbol`), von der aufrecht bleibenden, `inverts(at:)`
    dreht Wegtexte bei gedrehter Karte um, statt sie kopfüber zu zeigen, `screenBoundary(at:)` gibt den
    Kasten, wie er auf dem Schirm liegt, und `collisionFreeOrdered(…, rotation:)` prüft damit die Kollision
    im gedrehten Raum (ohne Drehung mapsforges Prüfung unverändert) – nicht in mapsforge, das alles in die
    Kachel zeichnet)
  - `mfdump` – Entwickler-CLI: `info`, `dump` (Tags einer Kachel), `render`, `grid` (Kachelraster, zufällige
    Reihenfolge), `bench`; Theme-Argument `pfad.xml#stil,+overlay,-overlay` wählt Stil/Overlays
  - `Resources/themes/` – interne Themes (default, osmarender) + Symbole/Patterns aus Cachebox
- `Packages/CacheboxCore/` – Swift Package (Apache-2.0, neu geschrieben; Cachebox nur als Funktionsvorlage, GPL!)
  - `Model.swift` (Geocache, Waypoint, CacheLog, Typen), `GPXParser.swift` (Groundspeak 1.0/1.0.1/1.0.2 in GPX 1.0/1.1,
    GSAK-Erweiterung, Wegpunkt-Zuordnung über `gsak:Parent` oder Präfix), `GPXImporter.swift` (GPX/ZIP, Wegpunktdateien
    zuletzt, Abbruch), `CacheDatabase.swift` (eine SQLite-Datei je Liste, Upsert behält Notiz/Favorit/Fund/korrigierte
    Koordinaten; Schema 2: Wegpunkte mit `clue`/`is_start`, `saveUserWaypoint`, `freeWaypointCode` wie Cachebox
    `createFreeGcCode`; `CacheDatabase(url:userDataURL:)` hängt die Nutzerdatenbank als `userdata` an und liest
    Fund, Favorit, Notiz, korrigierte Koordinaten und die eigenen Wegpunkte von dort – ohne Pfad eine leere
    In-Memory-DB, damit das SQL immer dasselbe ist), `CacheListStore.swift` (Listen anlegen/umbenennen/löschen),
    `ZipArchive.swift`, `SQLite.swift`,
    `CoordinateEntry.swift` (Logik der Koordinateneingabe = Cachebox `EditCoord`: Zellen je Ziffer, Formate Dec/Min/Sec/UTM,
    Fokus-Sprung `setNextFocus`/`focusStartLon`), `UTM.swift` (eigene Krüger-Reihe, Zonen/Bänder wie Cachebox
    `UTMConvert`), `CoordinateParser.swift` (`Coordinate(parsing:)` für Einfügen, wie `Coordinate.parseCoordinate`),
    `HeadingDamper.swift` (glättet Kompass-/Kursrichtungen für die ausgerichtete Karte; nicht in Cachebox),
    `ROT13.swift` (`rot13`/`String.rot13` wie Cachebox `UnitFormatter.Rot13`, für den Hinweis-Dialog;
    dazu `rot13KeepingBracketed` für die Hinweise der Webseite, die Text in eckigen Klammern unverschlüsselt
    lässt – das kennt Cachebox nicht),
    `HTMLText.swift` (liest das HTML der Logtexte ohne WebView: `HTMLText.blocks` gibt Blöcke – Absatz,
    Überschrift, Listenpunkt, Zitat, `<pre>`, Linie – aus `HTMLRun`s mit `HTMLStyle` (fett, kursiv,
    unterstrichen, durchgestrichen, Monospace, Größe, Farbe, Hintergrund, Link); `HTMLColor` kennt
    `#rgb`/`rgb()`/CSS-Namen, Luminanz, Kontrast und `readable(on:)`; Text ohne Markup kommt unverändert
    zurück (`looksLikeMarkup`); nicht in Cachebox)
  - `Sync/` – der Datenbestand für einen Abgleich über mehrere Geräte (nicht in Cachebox, das keinen kennt):
    `SyncStamp.swift` (`SyncStamp` = hybride logische Uhr nach Kulkarni u.a. 2014, Text
    `<12 hex ms>-<4 hex Zähler>-<Gerät>` und damit als Text sortierbar; `SyncClock` geht nie rückwärts und
    zieht bei `observe` einen fremden Stempel nach; `SyncDevice.id` = zwölf Hexziffern je Installation),
    `UserData.swift` (`Stamped<Value>` = Wert + Stempel, `CacheUserData` mit `merged(with:)` **je Feld**,
    `StoredWaypoint` mit `deletedAt` als Grabstein, `StoredSetting`, `SyncChange`),
    `UserDatabase.swift` (`Documents/UserData.db3`: Tabellen `cache_user_data`, `user_waypoints`,
    `settings`, `pending`, `sync_state`; jeder Schreiber vergibt einen frischen Stempel und legt einen
    `pending`-Eintrag an), `UserDatabase+Sync.swift` (`pendingChanges`/`clearPending`, `apply` für Cache,
    Wegpunkt und Einstellung, `purgeTombstones`; kein Transport),
    `UserDataMigration.swift` (zieht Notiz/Fund/Favorit/korrigierte Koordinaten und eigene Wegpunkte aus
    jeder Liste heraus, Flag `userDataMigrated` in deren `info`-Tabelle),
    `CloudRecords.swift` (die Form, die das alles in CloudKit annimmt: `CacheUserData`/`StoredWaypoint`/
    `StoredSetting` ↔ `CKRecord` mit dem Stempel je Feld **im** Record, `CloudChange`/`CloudUpload` als
    Sendable-Brücke zwischen Engine und Datenbank, `encodedSystemFields` für den Change-Tag des Servers;
    kein Netz und keine Engine, also testbar)
  - `Geocaching/` – Anmeldung an der Geocaching-API (OAuth 2.0 mit PKCE, RFC 7636): `GeocachingOAuth.swift`
    (Autorisierungs-URL, Callback lesen, Token- und Refresh-Anfrage, Antwort auswerten – alles ohne Netz und
    damit testbar), `GeocachingTokenStore.swift` (`GeocachingTokens`, Schlüsselbund, Speicher für Tests),
    `GeocachingAuthenticator.swift` (Actor: hält die Tokens, erneuert sie bei mehreren Wartenden nur einmal,
    wirft einen abgelehnten Refresh-Token weg), `GeocachingAPI.swift` (`GET /v1/users/me`, Wiederholung nach
    401, 429 = Ratelimit)
  - Trackables: `Trackable.swift` (`Trackable`, `TrackableLogType` mit den Logtyp-IDs von geocaching.com,
    `TrackableLog`, `trackableLogTypes(for:user:)` = Cachebox `Trackable.isLogTypePossible`),
    `TrackableDatabase.swift` (`Documents/Trackables.db3`, Schema 1, Tabellen `trackables`/`trackable_logs`;
    `in_inventory` setzt nur `replaceInventory`, eine gelesene Seite sagt darüber nichts),
    `TrackableLogDraft.swift` (ein Trackable-Log als Entwurf, wie beim Cache-Log),
    `DraftDatabase+Trackable.swift` (Schema 4: `trackable_drafts` und `draft_trackables` = was mit einem
    Cache-Log hinausgehen soll), `Geocaching/Web/GCWebTrackable.swift` (Parser für Inventar-JSON,
    Cache-Inventar, `track/details.aspx` samt Logs; Bildadressen gehen gegen den eingestellten Host),
    `Geocaching/Web/GCWebProvider+Trackable.swift` (Inventar, Suche über Code oder geheime Nummer,
    Loggen/Ändern/Löschen eines Trackable-Logs)
  - `Geocaching/Web/` – die Seiten, die die Webseite selbst benutzt (Endpunkte aus c:geo, Apache-2.0,
    Commit `5c2242e`, nachgesehen am 29.11.2026; kein Code übernommen): `GCWebSession.swift` (Actor mit den
    Sitzungs-Cookies im Schlüsselbund – `gspkauth` und der Rest des Satzes in `GCWebCookie.others`,
    `header` baut daraus die Kopfzeile –, `GCWebError` mit deutschen Texten, 3xx/401 = abgelaufen,
    403 = gesperrt, 429 = Ratelimit, `redirectLoop` nennt die letzten Adressen, keine Wiederholung),
    `GCWebHTTP.swift` (`GCWebURLSessionClient`: folgt Umleitungen selbst, höchstens fünf –
    `URLSession` folgt ihnen sonst still bis 16 und meldet dann „Zu viele HTTP-Umleitungen“; eigene
    `URLSession` ohne Cookie-Speicher, damit nur der mitgegebene Satz gilt, 303/POST → GET, Cookie fällt
    beim Sprung außerhalb von geocaching.com weg, Umleitung auf die Anmeldeseite endet als abgelaufene
    Sitzung), `GCWebParser.swift` (ohne Netz und damit testbar:
    `serverparameters/params` → Nutzer, `userToken` der Cache-Seite, `seek/geocache.logbook` → Logs samt
    `Images`, Listing-Bilder aus der Seite, numerische HTML-Entities in `plainText`), `GCWebProvider.swift`
    (Actor: Cache-Seite, dann Logbuch, dann Bilder laden; dazu `pocketQueries()`/`downloadPocketQuery`),
    `GCPocketQuery.swift` (`GCPocketQuery` = eine erzeugte Pocket Query, Parser für `pocket/default.aspx`
    – Tabelle `uxOfflinePQTable`, Download `pocket/downloadpq.ashx?g=…&src=web` wie c:geo
    `GCParser.searchPocketQueries`/`GCList.getDownloadUrl`; Spalten werden nicht wie dort über ihre Nummer,
    sondern über ihre Form gesucht), `GCWebSearch.swift` (`GCCacheSearch` = die Suche um einen Punkt mit
    allen Parametern der Webseite, `PlacedComparison` = Cachebox' Knopf `X/<=/=/>=`; dazu in `GCWebParser`
    `tokenURL`/`token` für `account/oauth/token` und `searchURL`/`searchPage` für
    `api/proxy/web/search/v2`, und `GCWebProvider.search` mit Seitenlauf, Radius-Abbruch und
    `SearchOutcome`; Endpunkte und Parameter aus c:geo `GCWebAPI.WebApiSearch`), `GCWebListing.swift`
    (`GCWebParser.Listing` = Kurz-/Langbeschreibung, Hinweis und Wegpunkte derselben Cache-Seite, die
    `fetch` ohnehin holt – also ohne zusätzliche Anfrage; `element(id:)` zählt die Verschachtelung, statt
    wie c:geo bis zum nächsten `</span>` zu lesen, die Wegpunkttabelle wird über die Form der Zellen
    gelesen, `waypointType` nimmt den `alt`-Text, sonst den Dateinamen des Symbols), `CacheImageStore.swift`
    (`Documents/Images/<GC-Code>/<sha256 der URL>.<Endung>`, `fileURL(cacheCode:fileName:)` für den Offline-Handler),
    `HTMLImages.swift` (liest die `<img>` einer Beschreibung, löst die Adressen auf, schreibt sie für die
    Offline-Anzeige auf `icb-image://` um; `CacheDatabase.noteDescriptionImages`), `CacheImageFetcher.swift`
    (lädt Bilder fremder Server **ohne** das geocaching.com-Cookie: nur https, keine privaten Adressen, 12 MB,
    Magic-Bytes-Prüfung)
  - `LogTemplate.swift` (Log-Vorlagen mit Platzhaltern `##date##` …, `LogTemplateKind`/`LogTemplateContext`,
    `LogTemplate.render`; nicht in Cachebox)
  - `Tracks/` – aufgezeichnete GPX-Tracks (Cachebox `TrackRecorder`/`Track`, nur als Funktionsvorlage):
    `Track.swift` (`Track` = Segmente aus `TrackPoint`s, Länge, Anstieg nur hinauf ab 10 m, Dauer, `TrackBounds`),
    `TrackRecorderLogic.swift` (`TrackFix` → `accept` gibt Punkt + „beginnt Segment“ oder nichts: Punktabstand
    1/3/5/10/20 m, Genauigkeit über 50 m wird übergangen, nach `pause`/`resume` beginnt das nächste Teilstück),
    `TrackFileWriter.swift` (GPX 1.0 mit Kopf und festem Ende; jeder Punkt wird vor das Ende geschrieben und mit
    `synchronize()` gesichert, die Datei ist also nach jedem Punkt gültig), `TrackFormat.swift` (Zahlen mit Punkt über
    Ganzzahlen, ISO-8601 UTC, Dateiname `Track_yyyy-MM-dd-HHmmss`), `TrackGPXReader.swift` (liest `trk/trkseg/trkpt`
    mit ele/time/course/speed, übersteht abgeschnittene Dateien; liest auch `rte`/`rtept` als ein Teilstück;
    `looksLikeTrack(at:)` = hat `<trk>`/`<rte>` und keine Groundspeak-Erweiterung, entscheidet, ob eine geteilte GPX
    zu den Tracks oder zu den Caches geht), `TrackStore.swift` (Dateien listen, umbenennen, löschen,
    `importTrack(from:)` kopiert eine fremde GPX byteweise in den Ordner, eindeutiger Name mit „ 2“, `TrackImportError`)
  - `Solver/` – der Solver (Cachebox `solver/*`, nur als Funktionsvorlage; eigener Parser, kein Code übernommen):
    `Solver.swift` (`Solver.solve(_:)` rechnet eine Liste von Zeilen und gibt je Zeile Ergebnis und Art – Wert,
    Fehler, fehlende Variablen – zurück, dazu `missingVariables` und `coordinate(atLine:)`; Tokenizer und
    rekursiver Abstieg: `=` nur am Zeilenanfang, Aneinanderreihen = Verketten, `:` füllt mit Nullen auf, dann
    `+ -`, `* /`, `^` von links nach rechts, einstelliges Minus; `$CODE` fragt einen `CoordinateLookup`),
    `SolverFunctions.swift` (`SolverFunction.all` mit Namen und Kurzformen wie Cachebox – Text, Zahlen,
    Koordinaten –, je mit eigener Beschreibung, Vorlage und Beispiel), `SolverNumber.swift` (Zahlen lesen und
    immer mit Punkt schreiben, Runden halbe aufwärts, `SolverError` mit „Fehler:“ davor), `SolverGeodesy.swift`
    (Schnittpunkt und Kreuzpeilung auf der Kugel mit Vektoren)
  - Tests mit erfundenen Testdaten unter `Tests/CacheboxCoreTests/Resources` (PQ-GPX, -wpts, ZIP, GPX 1.1);
    die Anmeldung zusätzlich einmal komplett über echtes HTTP gegen einen Test-Server im Test selbst
    (`GeocachingEndToEndTests.swift`, `TinyHTTPServer` auf 127.0.0.1)
- `App/` – iOS-App (Xcode-Projekt, synchronisierter Ordner `App/iCacheBox/`), `MKTileOverlay` mit Mapsforge-Kacheln
  - Fünf Knöpfe unten wie Cachebox (`ViewManager`/`GestureButton`/`CB_TabView`), kein `TabView` mehr:
    `MainButtons.swift` (`MainButton` mit `functions` = Cachebox `addAction`: Ansicht/Funktion, Default, Wischrichtung;
    `MainView` = die Ansichten; `MainButtonBar`, `MainButtonView` = Antippen zeigt die letzte Ansicht des Knopfs
    (`rememberLastAction`), Antippen des aktiven Knopfs öffnet `MainMenuView` (Kontextmenü der Ansicht + Funktionen,
    `compoundMenu`), Wischen führt die Funktion der Richtung aus, Langdruck zeigt nur die Funktionen), `MainActions.swift`
    (`AppState.perform`/`isEnabled`, Kontextmenüs je Ansicht, Teilen, Navigieren mit Apple Karten, `Torch`),
    `MenuEntry.swift` (ein Menümodell; `CacheboxMenu` = Popover im Cachebox-Stil mit Untermenüs, Einträge laufen nach
    dem Schließen, damit Sheets/Alerts erscheinen; `CacheboxMenuButton` = ⋯-Knöpfe in Toolbar/Karte mit demselben
    Menü statt System-`Menu`; `PopoverColor` färbt das Popover samt Pfeil über `UIPopoverPresentationController`).
    `CacheboxStyle.swift`: Farben der Tagesskin (`background`, `activity-back`, `dialog-*`/`menu-divider`-Grün,
    `listrec-first/-secend/-selected`), `CacheboxRowBox` (Zeilenkasten wie `ListViewItemBackground`),
    `cacheboxPage()` (plain `List` auf Grün, immer hell), `cacheboxListRow(index:)`, `cacheboxListDivider()`,
    `CacheboxListText` (Kopf-/Fußtexte als normale Zeilen, weil plain `List` Section-Header anheftet), `CacheboxDivider`.
    `RootView.MainScreen`: ZStack der Bereiche, einmal erzeugt bleiben sie (wie Tabs); Leiste verschwindet bei Tastatur.
    Darüber `CacheboxSlider.swift` wie Cachebox `Slider`/`QuickButtonList`: Leiste des gewählten Caches oben über
    allen Ansichten (`SliderBar`: letzte 5 Logs farbig, Typ-Icon, Name, `SizeDifficultyTerrain`, Entfernung; Tipp =
    Details, Langdruck = Details/Auf der Karte), Herunterziehen zeigt `QuickButtonRow` (in `QuickButtons.swift`:
    `QuickButton` = ein Zusatzknopf, `action` → `MainAction`, Icons `Assets.xcassets/CacheboxQuick`;
    `QuickButtonSettings` = Wahl und Reihenfolge, UserDefaults `slider.quickButtonList`, Standard = Cachebox
    `quickButtonList`; eingestellt in `QuickButtonsView.swift` = Mehr › Schnellzugriffe), weiter ziehen
    `SliderCacheInfo` (`VIEW_MODE_SLIDER`); Stopps `SliderStop`, Zusatzknöpfe gemerkt in UserDefaults
    `slider.quickButtons`. Breite per `GeometryReader` (am VStack gemessen hielt die Zusatzknopf-Zeile ihn breit);
    verdeckte Teile `allowsHitTesting(false)`, weil Clipping Treffer nicht begrenzt
    Bilder `Assets.xcassets/CacheboxButtons` (Tagesskin, Rand-Pixel entfernt). Zustand für die Menüs in `AppState`:
    `view`/`lastViews`, `details` (`SelectedCacheDetails` in `CacheDetailView.swift`: Details des gewählten Caches,
    Hinweis/Notiz/Löschen), `listUI` (`CacheListUI`: Suche, Sheets), `map` (`MapModel`), `compass`
  - Kompass: `CompassView.swift` wie Cachebox `CompassView` ohne Minikarte (Infokasten oben, Kompass unten,
    `CompassOptions` = `CompassShow…`-Einstellungen, UserDefaults `compass.show.*`), `SkyPosition.swift` (Sonne/Mond,
    Formeln von Astronomy Answers/suncalc), Bilder `Assets.xcassets/CacheboxCompass` (`CompassViewFrame`/`Scale`,
    `sonne`, `mond`) und `CacheboxInfo` (Sterne, Größen, `tb`, `FavPoi`); `SizeDifficultyTerrain` (Cachebox
    `SHOW_S_D_T`) liegt in `CachePresentation.swift` und wird auch von Liste, Slider und Info-Blase benutzt
  - Kacheln zeichnen: `MapsforgeOverlayRenderer.swift` – eigener `MKOverlayRenderer` statt `MKTileOverlayRenderer`
    (der ließ Kacheln bis zum Laden leer/schwarz): Kachel erst auf den Schirm, wenn gerendert, bis dahin die passende
    gecachte Kachel anderer Zoomstufen (nächste darüber vergrößert, bis 3 Stufen darunter verkleinert), sonst
    Theme-Hintergrund; Rendern im Hintergrund, neueste Anfrage zuerst, dann `setNeedsDisplay`. `TileCache` =
    LRU in zwei Stufen (volle Auflösung, verdrängte Kacheln halb aufgelöst nur als Ersatz). Beim Karten-/Theme-/
    Stilwechsel zeigt der neue Renderer die Kacheln des alten, bis die eigenen fertig sind. Kein PNG mehr.
    `MapScale.swift` (`MapScale`, UserDefaults `map.scale`) vergrößert die ganze Darstellung wie mapsforge
    `DisplayModel.userScaleFactor`: `draw` wählt die Zoomstufe um `log2(factor)` niedriger, `work` rendert die
    Kachel mit `contentScaleFactor × factor` Pixeln – sie wird also über `factor × 256 pt` gezeichnet und bleibt
    pixelgenau. `TileCache(screen:scale:)` teilt die Kachelzahl durch factor², damit der Speicher gleich bleibt.
    `overrideUserInterfaceStyle = .light` am `MKMapView`: MapKits Platzhalter-Raster ist im Dunkelmodus schwarz
  - Beschriftung in eigener Ebene (`MapLabelsView.mapScale` = derselbe Faktor, die Label-Bilder entstehen mit
    `displayScale × factor`, die Lage kommt ohnehin aus der Abbildung):
    `MapLabels.swift` – `MapLabelStore` (Labels je Kachel wie mapsforge
    `TileBasedLabelStore`, liegt als `CacheMapView.labelStore` beim Kartenfenster und wird beim Rendern gefüllt)
    und `MapLabelsView` (mapsforge `LabelLayer`): Die Kacheln werden ohne Labels gerendert
    (`TileRenderer.renderLabels = false`), die Ebene über der Karte sucht aus allen sichtbaren Kacheln die
    kollisionsfreien Labels (`withoutDuplicateCaptions` + `collisionFreeOrdered(…, rotation:)`, also im
    Bildschirmraum; neu gewählt, sobald sich die Karte um mehr als 2° weitergedreht hat), zeichnet jedes
    einmal in ein Bild und zeigt es in einem eigenen `CALayer`; bei jedem `mapViewDidChangeVisibleRegion`
    werden nur noch Positionen gesetzt (Abbildung absolute Mapsforge-Pixel → Viewpunkte aus drei von MapKit
    umgerechneten Punkten, gilt damit auch bei gedrehter Karte). Die Bilder entstehen auf einer eigenen
    Queue (`drawQueue`, wichtigstes zuerst, Übergabe in Häppchen von 16, `LabelGeneration` bricht Aufträge
    einer überholten Auswahl ab); die Lage steht schon vorher fest (`imageBounds`), die Reihenfolge über
    `zPosition` statt über `sublayers`, so dass ein neuer Satz nur die Differenz an Layern anfasst. Beim
    Zoomen bleiben die Labels der alten Stufe stehen, bis die neue gerendert ist (wie der Kachel-Cache beim
    Bild): `MapLabelStore.coverage` zählt die Kacheln, `onScreen` lässt dabei die weg, die `visibleMapRect`
    bei gedrehter Karte nur in den Ecken hat und MapKit nie zeichnet (Trennachsensatz gegen das wirkliche
    Sichtviereck, Randstreifen von 32 pt). Die Zoomstufe meldet der Renderer
    (`MapLabelStore.setZoom`) – aus der Kamera geraten lag sie zwischen zwei Stufen daneben, dann fehlten alle
    Labels. Die Ebene hängt unter MapKits `MKAnnotationContainerView` (`CacheMapView.placeLabelsBelowAnnotations`,
    Suche über den Klassennamen, der Container hat die Größe der Karte) – als Subview der Karte selbst läge sie
    über allem, was MapKit zeichnet, und die Namen liefen über Marker und Info-Blase. Bei gedrehter Karte bekommt jedes Label nur den Teil der
    Abbildung, der zu ihm passt: Namen von Orten, Bezirken und Punkten nur die Vergrößerung (sie bleiben
    waagerecht, ihr Kasten liegt in Bildschirmrichtung um den Ankerpunkt), Wegtexte und `lineSymbol` die ganze
    Drehung; ein Wegtext, der dabei kopfüber stünde, wird umgedreht neu gezeichnet (nur beim Überschreiten des
    rechten Winkels zum Weg)
  - Caches: `CacheListModel.swift` (Listen in `Documents/Lists`, Sortierung, Filter, Import), `CacheListView.swift`,
    `CacheListsView.swift`, `CacheFilterView.swift`, `ImportView.swift`, `CacheDetailView.swift`, `HintView.swift`
    (Hinweis-Dialog wie Cachebox `ShowHint`/`Hint`: ROT13 verschlüsselt, Knopf dekodiert), `HTMLView.swift`
    (WKWebView ohne JavaScript), `RichTextView.swift` (zeichnet `HTMLText`-Blöcke als `Text`/`AttributedString`,
    `RichTextCache` liest jeden Logtext nur einmal), `LocationModel.swift`, `CachePresentation.swift` (Cachetyp-/Wegpunkt-Icons
    aus Cachebox, `Assets.xcassets/Cachebox`, Namen wie die Sprites dort; Rechte noch ungeklärt, siehe UI-KONZEPT.md),
    `CacheAttributes.swift` (Attribut-Icons wie Cachebox `DescriptionViewControl`: zutreffende zuerst, dann nicht
    zutreffende, Tipp zeigt Text; `Assets.xcassets/Attributes` = `att_<Cachebox-Ordinal>_1/_0`, GC 71/72 → 68/71;
    fehlt ein `_0`-Icon, wird das `_1`-Icon durchgestrichen, Cachebox lässt es weg)
  - Wegpunkt als Ziel, Projektion und Messen (wie Cachebox `GlobalCore.setSelectedWaypoint`, `ProjectionCoordinate`,
    `MeasureCoordinate`): `AppState.selectedWaypoint`/`target` (`NavigationTarget` = Koordinate, Name, Code, Icon,
    Beschreibung; Cachebox `getSelectedCoordinate`), `selectWaypoint`/`refreshSelectedWaypoint`; Ziel wählen durch
    Tippen einer Wegpunktzeile (`CacheDetailView`), über `WaypointBubble` auf der Karte (`MapMarkers.swift`,
    roter Rahmen am Ziel) und im Knopf-Menü („Ziel: der Cache“). `ProjectionEditor.swift` (Richtung/Entfernung vom
    gewählten Wegpunkt, sonst vom Cache; `Coordinate.projected(bearing:distance:)` in `Geo.swift` = Cachebox
    `Coordinate.project`), `MeasureView.swift` (`MeasuredPositions` mittelt die Fixes und verwirft wie Cachebox
    `clearDiscordantValue` alle 10 Messungen Ausreißer > 3 m; `LocationModel.fixCount` zählt die Fixes, weil
    `coordinate` sich bei festem Ort nicht ändert). Kompass, Karte, Leiste, „Navigieren“ und Annäherung zielen auf
    `AppState.target`
  - Mein Parkplatz (wie Cachebox `ParkingMenu`): `ParkingPlace.swift` (Koordinate in UserDefaults `parking.*`,
    0/0 = keiner wie Cachebox `ParkingLatitude`/`ParkingLongitude`; Code „CBPark“, Name, Icon `bigMyParking`),
    `ParkingView.swift` (Sheet mit den drei Cachebox-Knöpfen `my-parking-set`/`-wp`/`-delete`,
    `Assets.xcassets/CacheboxParking`), `AppState.saveParking`/`selectParking`/`deleteParking`/`targetsParking`,
    `showParking` (Knopf-Funktion `MainAction.parking`). `NavigationTarget.cache` ist dafür optional: der Parkplatz
    ist ein Ziel ohne Cache (`isParking`) – Cachebox baut stattdessen einen Pseudo-Cache „CBPark“ und schiebt ihn
    oben in die Cacheliste (`CacheListChangedListeners`), was hier nicht geht, weil Caches aus der Listen-Datenbank
    kommen. Marker auf der Karte: `MapMarker.Content.parking` + `ParkingBubble`
  - Funktionsumfang (Cachebox `SettingsShowExpert`/`SettingsShowAll`, dort versteckt): `FeatureLevel.swift`
    (`standard`/`advanced`/`expert`, UserDefaults `settings.featureLevel`), `MenuEntry.level` +
    `[MenuEntry].shown(at:)` filtert die Menüs (auch Untermenüs und übrige Trennlinien), `MainAction.level` die
    Knopf-Funktionen; Einstellung in `SettingsView`. „Ansicht“ im Kompass-Menü bleibt auf jeder Stufe, sonst hätte
    der Knopf drei Punkte ohne Menü
  - Tracks aufzeichnen (wie Cachebox `TrackRecorder`/`ShowTracks`): `TrackModel.swift` (Phase idle/recording/paused,
    Einstellungen `tracks.distance`/`tracks.startWithApp`, sichtbare Tracks `tracks.visible`, offene Aufzeichnung
    `tracks.activeFile`; `handle(fix)` kommt aus `LocationModel.onPositionChanged` – das ist **ein** Schluss, den
    `AppState` für Annäherung und Track gemeinsam setzt), `TracksView.swift` (Navigations-Knopf nach links:
    Aufzeichnungsfeld, Liste, Menü je Zeile: zeigen/ein-/ausblenden/umbenennen/teilen/löschen), `MapTracks.swift`
    (`MKPolyline`s auf `.aboveLabels`, Abgleich je Track-ID und Version; die Kacheln liegen dafür bei
    `insertOverlay(at: 0, level: .aboveLabels)` – mit `addOverlay` wären sie nach einem Kartenwechsel über der Linie);
    `LocationModel.setBackgroundUpdates(_:showsIndicator:)` hält die Position im Hintergrund, solange aufgezeichnet wird
  - Solver (wie Cachebox `Solver2View`, nur der Solver 2 – der Solver 1 wird nicht gebaut): `SolverModel.swift`
    (Zeilen des gewählten Caches, `load` liest `UserDatabase.userData(code:)?.solution`, `save` schreibt **nur
    bei geändertem Text**, sonst bekäme jedes Ansehen einen frischen Stempel und überstimmte das andere
    Gerät; `preview` rechnet die Zeile im Editor mit den Zeilen darüber), `Solver2View.swift` (Liste im
    Tagesskin, Zeilen mit Ergebnis grün/rot/orange, Editor als Sheet mit einem `UITextField` – kein Smart-Quote –,
    Knöpfe für Zeichen, Funktionen, Variablen und `$`-Codes, Menü `AppState.solverEntries`).
    `MainView.solver2` liegt auf dem Werkzeug-Knopf (nach rechts wischen) neben den Entwürfen (`ToolsPage`);
    „Wegpunkt hinzufügen“ legt ein Final über `AppState.addFinalWaypoint(at:)` an und macht es nach dem
    Speichern zum Ziel (`WaypointEditRequest.selectsAfterSave`), „Kartenmittelpunkt“ ruft `showOnMap`
  - Wegpunkt anlegen/ändern (wie Cachebox `EditWaypoint`/`EditCoord`): `WaypointEditor.swift` (Sheet: Cache-Name,
    Koordinaten-Knopf gelb wie `CoordinateButton`, Langdruck Kopieren/Einfügen, Typ-„Spinner“ mit Auswahldialog, „Start“
    nur bei Station, Titel/Beschreibung/Hinweis, OK/Abbruch; `AppState.addWaypoint`/`addWaypointAtMapCenter`/
    `editWaypoint`/`saveWaypoint`/`deleteWaypoint`, `waypointRevision` lädt Details/Karte/Liste neu),
    `CoordinateEditor.swift` (liegt im selben Sheet über dem Editor; Formatknöpfe mit LED = `CacheboxToggleLabel`,
    Zellen per `WeightedRow` = Cachebox `addNext(view, weight)` – keine gemessene Breite, die schaukelte sich in UTM
    zu einer Layout-Endlosschleife auf; Zahlenfeld, Leertaste nur UTM, Zonenbuchstabe über verstecktes Textfeld)
  - Gewählter Cache: `AppState` (Auswahl je Liste, `mapFocus`; `CacheListModel.onOpen` stellt die Auswahl nach jedem
    Öffnen/Import wieder her), Leiste im `CacheboxSlider`, Zentrieren in `ContentView.swift`
    (`MapModel.focus`, wählt eine Karte, die den Ort abdeckt) und `MapsforgeMapView.swift` (`MapCenterRequest`)
  - Caches auf der Karte: `MapMarkers.swift` (`MapMarker` wie Cachebox `WayPointRenderInfo`, `MarkerImages` zeichnet
    Rahmen/Icon/Herz/`deact` je Zoomklasse wie `MapView.render`, `CacheBubble` = Info-Blase), Symbolwahl
    `mapIconName`/`smallMapIconName` in `CachePresentation.swift` (Cachebox `getMapIcon`/`getSmallMapIcon`,
    `Assets.xcassets/CacheboxMap` = `small1…7`, `star`); `MapsforgeMapView.Coordinator` gleicht Annotationen per ID ab,
    baut die Blase erst bei Auswahl, Tipp neben ein Symbol wählt das nächste (≤ 30 pt). Position: `CacheSummary.target`
    (korrigiert, sonst Final mit Koordinaten – `summaries()` holt `finalCoordinate`), auch für Listen-Entfernungen.
    Reihenfolge der Ebenen über `MKAnnotationView.zPriority` (`Coordinator.configure`): Wegpunkte 300 (Ziel 400),
    Caches 500 (gewählter 600), Parkplatz 800, eigene Position `.max` – darunter liegen Kacheln und Label-Ebene
  - Karte nach Kompass ausrichten (Cachebox `MapViewBase.setAlignToCompass`, Kartenmenü „AlignToCompass“):
    `MapModel.alignsToCompass` (UserDefaults `map.alignToCompass`, Cachebox `MapNorthOriented` umgekehrt), Eintrag in
    `AppState.mapEntries`; `MapsforgeMapView.alignsToHeading` → `Coordinator.alignToHeading` setzt
    `camera.heading` = `LocationModel.heading` ohne Animation (ab 0,5° Abweichung), auch in Free, um die Kartenmitte;
    solange an: Drehgeste und `MKCompassButton` aus (`CacheMapView.showsCompassButton`), aus → animiert nach Norden.
    Labels drehen mit (wie Cachebox). Nicht die rohe Richtung, sondern die gedämpfte (`HeadingDamper` in
    CacheboxCore): tote Zone 6° (Zittern bewegt die Karte gar nicht, dafür hinkt sie einer echten Drehung um bis zu
    6° hinterher) und Tiefpass mit 0,7 s Zeitkonstante; `setAligning(true)` setzt ihn zurück, damit die Karte beim
    Einschalten sofort springt. Solange ausgerichtet wird, zeigt auch der Positionspfeil die gedämpfte Richtung,
    sonst würde er vor der stillstehenden Karte zucken
  - Letzte Karte: `MapModel` merkt Karte/Theme/Stil/Overlays (Pfad relativ zum Quellordner, UserDefaults `map.*`),
    `MapCamera` Mitte + Kachel-Zoom; `CacheMapView.setCenter(_:zoomLevel:)` korrigiert, weil MapKit
    `setVisibleMapRect` in die Safe Area einpasst (auch `centerCoordinate`/`setCenter` meinen die Mitte der Safe Area)
  - Eigene Position und Kartenmodus (wie Cachebox `MapView`/`MapViewBase`): `LocationModel.swift` (Position, Tempo,
    Richtung wie `Locator`: unter 5 km/h Kompass = roter Pfeil, sonst GPS-Kurs = türkis; `headingOrientation` folgt
    dem Gerät), `MapPosition.swift` (`MapState` Free/GPS wie `btnMapState`, UserDefaults `map.state`;
    `OwnPositionView` = Pfeil + Genauigkeitskreis wie `renderPositionMarker`; `EdgeArrowsView` = Pfeile am Kartenrand,
    rot zum gewählten Cache wie `renderTargetArrow`, blau zur eigenen Position – nicht in Cachebox), `MapControls.swift`
    (`MapInfoPanel` wie Cachebox `MapInfoPanel`, `MapStateButton` mit LED, `MapFormat` = Cachebox-Zahlenformate),
    `CacheboxArrows.swift` (Pfeile der Skin als Vektoren nachgezeichnet), `Assets.xcassets/CacheboxUI` (Satellit,
    Karte, Kompassrose aus der Skin). Der Coordinator beobachtet `LocationModel` selbst (`withObservationTracking`),
    damit Kompass-Updates nicht `ContentView` samt tausender Marker neu berechnen; GPS zentriert ohne Animation,
    Pan mit einem Finger → Free, Zoomen/Drehen holt die Position zurück in die Mitte. Kompass, Maßstab (immer
    sichtbar) und Zoom-Knöpfe platziert `CacheMapView` selbst (`MKCompassButton`/`MKScaleView`), sonst lägen sie unter
    dem Infofeld; `freeArea` lässt den Streifen unten frei. `MapZoomButtons.swift` = Cachebox `ZoomButtons` als Vektoren
    (Farben aus `day-btn-zoom-*`, 70 × 46 pt je Hälfte), verblassen nach 13 s auf 40 % (Cachebox 25 %, Wunsch des Nutzers); Schritte auf ganze Stufen 6…21
    (`CacheMapView.zoomRange`), schnelle Tipps addieren sich (`ZoomStep`: MapKit meldet während der Animation noch die
    alte Region, `camera` aber schon das Ziel – deshalb vom Ruhezustand aus gerechnet). Keine Render-Statistik mehr auf
    der Karte (Performance mit `mfdump bench` messen)
  - Annäherung melden (Cachebox `SoundApproachDistance`/`switchViewApproach`, `GlobalLocationReceiver`):
    `ApproachNotifier.swift` (`ApproachOptions` = Distanz wie `approachDistanceArray` (0 = aus, Standard 50 m),
    Hintergrund, Kompass-Umschalten, UserDefaults `approach.*`; `ApproachNotifier.update` misst jeden Fix gegen
    `CacheSummary.target`, meldet einmal je Annäherung wie `approachSoundCompleted`, setzt beim Auswahlwechsel wie
    `resetApproach` zurück und – anders als Cachebox – auch beim Verlassen des Kreises (20 m Hysterese); statt
    `Approach.ogg` eine lokale `UNNotificationRequest` mit Systemton + `UINotificationFeedbackGenerator`,
    `willPresent` zeigt sie auch im Vordergrund), `SettingsView.swift` (Mehr › Einstellungen, grün wie die Liste),
    `AppState.checkApproach`/`updateApproachWatching`, `LocationModel.onPositionChanged`/`setBackgroundUpdates`
    (`allowsBackgroundLocationUpdates` + `pausesLocationUpdatesAutomatically = false` nur solange „Auch bei
    gesperrtem Bildschirm“ an ist; dafür `UIBackgroundModes` = `location` in der Info.plist)
  - Geocaching-Konto: `GeocachingAccount.swift` (Anmeldung über `ASWebAuthenticationSession` statt Cachebox'
    WebView, Zustand für die Ansichten, `AccountError`), `GeocachingKeys.swift` (liest Schlüssel und Secret aus
    `GeocachingKeys.plist` im Bundle, sonst aus der Info.plist; Vorlage `GeocachingKeys-Beispiel.plist`, die
    echte Datei steht in `.gitignore`), `AccountView.swift` (Mehr › Geocaching-Konto, `SignInButton`; der Abschnitt
    „Offizielle Schnittstelle" steht nur da, wenn `GeocachingAccount.isConfigured`, also ein Schlüssel
    hinterlegt ist);
    Rückleitung `icachebox://oauth` als `CFBundleURLTypes` in `iCacheBox-Info.plist`
  - Pocket Queries: `PocketQueryView.swift` (Mehr › Pocket Queries und als Fenster aus `ImportView`;
    `PocketQueryModel` holt die Liste und lädt eine Query, `AppState.lists.importFiles(…, removeAfterImport: true)`
    importiert die ZIP; Ziel „Liste je Pocket Query“ = eine Liste mit dem Namen der Query, sonst eine
    vorhandene Liste)
  - Caches herunterladen: `CacheDownloadView.swift` (Cachebox `ImportGCPosition` als Sheet im Tagesskin;
    `CacheDownloadModel` wählt den Mittelpunkt – Karte, sonst GPS –, sucht Orte mit `MKLocalSearch`, merkt
    Radius, Obergrenze und die drei Kästchen in UserDefaults `download.*` und schreibt über
    `CacheListModel.importCaches(_:into:)`), erreichbar aus dem Listen-Menü, dem ⋯-Menü und `ImportView`
  - Logs und Bilder von der Webseite: `GeocachingWebAccount.swift` (Schalter `geocaching.web.enabled`,
    Name, „Bilder gleich mitladen“), `GeocachingWebSignInView.swift` (`WKWebView` ohne eigenen Speicher,
    nimmt nach der Anmeldung nur das Cookie), `CacheRefresh.swift` (`AppState.refreshSelectedCache`:
    schreiben im Hintergrund, dann die Bilder nacheinander laden; Banner über der Ansicht; `write(_ listing:)`
    schreibt Beschreibung, Hinweis und Wegpunkte und sagt, was davon neu war),
    `CacheImages.swift` (`CacheImageCache` = NSCache + ImageIO-Vorschauen, `CacheImageThumbnail`,
    `CacheImageGallery` mit `ZoomScrollView` für Pinch und Doppeltipp)
  - Abgleich über iCloud: `CloudSync.swift` (`CKSyncEngine` auf der privaten Datenbank, Zone `UserData`;
    Delegate-Methoden `nonisolated`, weil `CKRecord` nicht zwischen Aktoren reisen kann – gelesen und
    gebaut wird er dort, wo er anfällt, herüber gehen nur `CloudChange`/`CloudUpload`; der Ausgang ist
    `pending` in der `UserDatabase`, nicht die Liste der Engine; Konflikt `serverRecordChanged` wird
    feldweise zusammengeführt und neu gesendet). Entitlement `App/iCacheBox.entitlements`
  - Kartendownload: `MapCatalog.swift` (Freizeitkarte-Repository-XML), `MapLibrary.swift` (Hintergrund-`URLSession`,
    MD5-Prüfung, Entpacken nach `Documents/Maps` bzw. `Documents/Themes`), `ZipArchive.swift`, `MapDownloadView.swift`
  - Version `1.0.0.<Commits>`: `MARKETING_VERSION` = 1.0.0, Build-Phase „Version aus Git“ (läuft nach der
    Info.plist-Verarbeitung, vor dem Signieren) setzt `CFBundleVersion` = `git rev-list --count HEAD` und schreibt
    `ICBBuildTime` (UTC) und `ICBUncommittedChanges`; dafür `ENABLE_USER_SCRIPT_SANDBOXING = NO` am App-Target.
    Dazu `ICBGitBranch`, `ICBGitCommit` und `ICBGitHubRepository` (aus `git remote get-url origin`).
    Angezeigt in Mehr › Über (`AboutView.swift`, `AppVersion`) und rechts in der Zeile „Über“. Nach einem Commit
    zählt der nächste Build eins weiter; ein Build mit nicht committeten Änderungen trägt noch die alte Zahl.
    Über wie Cachebox `AboutView`: `splash-back` als Hintergrund (`CacheboxUI/SplashBack`, `cacheboxPage { … }`),
    oben das Logo `CacheboxUI/ICacheBoxLogo` = Kopie von `Website/…/images/icachebox-logo.svg` ohne `<use>`
    (bei Änderungen nachziehen)
  - Ist der Build der neueste? `GitHubVersion.swift` (`GitHubVersionCheck`, nicht in Cachebox): fragt in einem
    `Task` die Zahl der Commits auf GitHub ab (`GET /repos/<owner>/<name>/commits?per_page=1`, die Seite
    `rel="last"` im `Link`-Kopf ist die Zahl der Commits – ohne Token, 60 Abfragen je Stunde) und vergleicht sie
    mit `CFBundleVersion`; Antwort eine Minute lang gehalten, `state` = idle/checking/ahead/current/behind/failed
    mit `color`, `summary` und `explanation`. Die Version steht grün (Build weiter als GitHub), schwarz (gleich)
    oder rot (GitHub weiter) – in Mehr › Über und in der Zeile „Über“; die Zeile „Stand auf GitHub“ nennt die
    Differenz und fragt bei einem Tipp erneut
  - `App/iCacheBox-Info.plist` wird mit der generierten Info.plist zusammengeführt (ATS-Ausnahme nur für
    `repository.freizeitkarte-osm.de`, der Katalog gibt es nur per HTTP; Dateien kommen per HTTPS;
    `UIBackgroundModes` = `location` für die Annäherungsmeldung bei gesperrtem Bildschirm)
- `TestData/` – Testdaten (nicht im Git):
  - `bremen.map`, `expected-bremen-tiles.json` aus `/Users/Shared/LongriShare/@Work/MapsforgeKit/resources/`
    (erzeugt mit mapsforge 0.21.0, Java-Referenz dort)
  - `Hamburg_oam.osm.map` – OpenAndroMaps V5 (ftp.gwdg.de/pub/misc/openstreetmap/openandromaps/mapsV5/germany/Hamburg.zip)
  - `elevate/` – Elevate 5.7 (openandromaps.org/wp-content/users/tobias/Elevate.zip); Tests dazu laufen nur, wenn vorhanden
  - `freizeitkarte-v5/` – Freizeitkarte-Theme (download.freizeitkarte-osm.de/android/2609/freizeitkarte-v5.zip), ebenso
- `docs/anleitung/README.md` – Anleitung (Markdown + `bilder/`), wird auch von der Website unter `/anleitung` gezeigt
- `App/BundledMaps/` – Ordnerreferenz, wird komplett ins App-Bundle kopiert; die App bietet alle `*.map` und
  Theme-XMLs in Unterordnern zur Auswahl an (Inhalt außer README nicht im Git)

## Befehle

```bash
cd Packages/Mapsforge && swift test                     # Leser-Referenztests + Rendertests
cd Packages/CacheboxCore && swift test                  # GPX-Parser, Import, Listen
cd Packages/Mapsforge && swift build -c release && .build/release/mfdump grid ../../TestData/bremen.map 17 68740 42648 4 3 /tmp/grid.png 1
cd App && xcodebuild -project iCacheBox.xcodeproj -scheme iCacheBox -configuration Release \
  -destination "platform=iOS Simulator,name=iPhone 17 Pro" -derivedDataPath ../.build/DerivedData build
```

Performance immer mit Release-Builds messen (Debug ist um Faktoren langsamer).

## Konventionen

- Port nah am Java-Original halten (gleiche Semantik, Klassennamen in Kommentaren nennen), damit Abgleich mit
  mapsforge möglich bleibt. Abweichungen bewusst und kommentiert.
- Leser-Änderungen müssen `ReferenceTileTests` bestehen (exakter Abgleich mit Java-Referenz, Toleranz 1e-9°).
- Koordinaten im Renderer: y nach unten, Einheit Punkte (Kachel = 256 pt); Gerätepixel nur über `scale`.
- Java-Quelle des eingebetteten mapsforge-Forks: `mapsforge/` im Cachebox-Repo.

## Stand (Prototyp, Nov. 2026)

Fertig: Kartenleser (verifiziert), RenderTheme v6 (Regeln, Negativ-Matcher, Cache, Stylemenü mit Stilen/Overlays),
area/line/circle/caption/pathText/symbol/lineSymbol, SVG-Symbole und -Patterns, Label-Kollision +
kachelübergreifende Labels, MapKit-App mit Karten-/Theme-/Stil-/Overlay-Auswahl.
OpenAndroMaps (Hamburg) + Elevate 5.7 laufen: alle ~500 Elevate-Ressourcen laden, Stile Wandern/Stadt/Rad/MTB
sichtbar getrennt, Mac @3x 10–41 ms/Kachel, Simulator @3x inkl. PNG ca. 70 ms.

Bewusste Abweichung: ohne Menü-Callback nimmt `RenderTheme.load` den Default-Stil des Stylemenüs
(mapsforge würde alle Kategorien zeichnen). An Kachelgrenzen behält – wie im Original – die zuerst gerenderte
Kachel ihre Labels, das Ergebnis hängt also von der Render-Reihenfolge ab. Theme-XML mit doppelten Attributen
(Freizeitkarte V5) lehnt `XMLParser` ab; `RenderTheme.load` versucht es dann ohne sie (`DuplicateAttributeRepair`).

Karten und Designs aus Dateien (seit 15.12.2026, nicht in Cachebox): `MapLibrary+Import.swift` nimmt eine `.map`, ein
ZIP mit Karten oder einem Design und die XML eines Designs an – über „Karte oder Design aus Datei …“ in Karten und
Themes, „Teilen › iCacheBox“ (`RootView.onOpenURL`) und den GPX-Import (`ImportView`). Was für eine Datei es ist, entscheidet
der Inhalt (`MapImportClassifier` in CacheboxCore: `.map` zuerst, dann GPX = Pocket Query, dann `<rendertheme`),
weil dieselbe ZIP-Endung Pocket Queries, Karten und Designs trägt. Die Dateien landen in `Documents/Maps` bzw.
`Themes` wie die Downloads, der Entpacker (`MapLibrary.unpack`) ist derselbe; eine Karte wird erst nach gelesenem
Kopf (`MapFile`) an ihren Platz gestellt, ein Ablehnen lässt nichts liegen. Kopiert wird in 4-MB-Schritten mit
Fortschritt, im Hintergrund-Task, mit `NSFileCoordinator` (iCloud Drive) und Prüfung des freien Platzes; Abbruch
über die Task-Abbruchprüfung (auch in `ZipArchive.extract`). Eine Datei, die wie ein Katalog-Eintrag heißt, bekommt
„ 2“ (nie überschreiben, sonst löscht „Löschen“ im Katalog die Datei des Nutzers); eine frühere eigene gleichen
Namens wird ersetzt. Die Liste „Aus Dateien importiert“ ist kein Eintrag in einer Datei, sondern ein Scan der
beiden Ordner nach allem, was keine Installation besitzt (`ownItems`). `MapLibrary.revision` stößt das Neulesen
der Quellen in `MapModel` an; eine unter demselben Namen ersetzte, gerade angezeigte Karte wird neu geladen.
Dabei einen alten Fehler behoben: Enthielt ein Design-ZIP lose Dateien *und* einen Ordner gleichen Namens wie das
Archiv (Elevate.zip), scheiterte das Einpacken (Verschieben in sich selbst). Im Simulator geprüft (per
`simctl openurl` auf Dateien im Dateispeicher): Design-ZIP (Elevate), Karten-ZIP und `.map` (Hamburg, 60 MB, auch
erneut: ersetzt), Datei ohne gültige Karte wird abgelehnt und hinterlässt nichts, Pocket-Query-ZIP geht weiter in
die Cacheliste, die Liste „Aus Dateien importiert“. Nicht geprüft: der Dateidialog selbst und der
Fortschritt/Abbruch (die Simulator-Steuerung stand nicht zur Verfügung, nur `simctl`), Löschen aus der Liste, „Auf
der Karte zeigen“, Neuladen einer ersetzten angezeigten Karte, iCloud-Dateien, mehrere GB große Karten,
macOS-ZIPs mit `__MACOSX` (nur im Test des Klassifizierers), echtes Gerät, iPad, VoiceOver.

Kartendownload (Mehr → Karten und Themes): Freizeitkarte-Katalog wie Cachebox `FZKDownload`, mit der ersten Karte
wird das Standard-Design geladen; Karten mit „FZK“ im Header-Kommentar wählen dieses Design automatisch.
Getestet im Simulator mit Bremen (10 MB). Nicht getestet: Pause/Fortsetzen, Neustart durch das System
bei Hintergrund-Downloads, ZIP64 (aktuelle Freizeitkarte-ZIPs sind < 4 GB).

GPX-Import und Listen (Caches-Tab): Import über Dateiauswahl, „Teilen › iCacheBox“ (Document Types in
`iCacheBox-Info.plist`) oder Mehr › GPX importieren; Fortschritt als Karte über den Tabs. Liste = SQLite-Datei wie eine
Cachebox-Datenbank (eigenes Schema, nicht Cachebox-kompatibel). Sortierung nach Entfernung (Standort, sonst gewählter
Cache), Name, Code, D, T, Datum, Favoritenpunkte; Filter: Status dreistufig, Typen (alle), D/T; Suche nach Name, Code,
Owner. Gewählter Cache: seit 12.11.2026 im Slider oben (siehe unten), Kontextmenü Details/Auf der Karte; die Karte springt bei neuer Auswahl dorthin (ohne Animation, sonst
verwirft MapKit Kachelanfragen) und wechselt bei Bedarf auf eine Karte, die den Ort abdeckt; ohne passende Karte
Hinweis. Website-Kachel „Cacheliste“ ist seit 11.11.2026 kein
„Coming Soon“ mehr. Im Simulator geprüft mit einer erfundenen 300-Cache-Pocket-Query und Testcaches in Hamburg/Harz;
Import-Benchmark (Mac, Release): 1000 Caches mit 5000 Logs 0,46 s, 5000 Caches 2,2 s, Liste laden 6 ms.
Nicht geprüft: echte geocaching.com-Dateien, Import auf echtem Gerät (Dateien in iCloud Drive), iPad.

Caches auf der Karte (seit 11.11.2026, Website-Kachel „Offline-Karte“ kein „Coming Soon“ mehr): alle Caches der
gefilterten Liste wie Cachebox `MapViewCacheList` – unter z13 kleine Sprites ohne Rahmen, z13–14 Rahmen 20 pt,
ab z15 32 pt; gewählter Cache immer groß mit rotem Rahmen und obenauf, dazu seine Wegpunkte; Final-/korrigierte
Position und „Solved“-Icon. Tipp öffnet MapKit-Callout mit `CacheBubble` (Auswählen, Info → Details). Beim Start
kommen Karte, Theme, Stil, Mitte und Zoom wieder; die gemerkte Auswahl verschiebt die Karte dann nicht.
Im Simulator geprüft (301 Caches, Lasttest 5117 Caches bei z9 alle sichtbar). Nicht geprüft: Flüssigkeit mit
tausenden sichtbaren Annotationen auf echtem Gerät. Nicht übernommen: Startwegpunkt von Multi/Mystery (Modell hat
keinen), Cachebox-Optionen „eigene Funde ausblenden“, „alle Wegpunkte“, „Originalposition“, Namen/D/T-Sterne an
den Symbolen, Distanzkreis.

Eigene Position, GPS/Free und Infofeld (seit 11.11.2026, wie Cachebox): Pfeil in Blickrichtung, Knopf GPS (grüne
LED, Karte folgt) / Free (LED aus, nach Verschieben mit einem Finger; Tipp springt zur Position), Infofeld mit
Kompass, Entfernung zum gewählten Cache, Tempo und Koordinaten der Kartenmitte, Pfeile am Rand zur Position und
zum Cache. Abweichungen: nur Free/GPS (WP, Lock, Car fehlen), Wählen eines Caches im GPS-Modus bewegt die Karte nicht,
„Auf der Karte“ schaltet auf Free; ohne Standort-Freigabe Free. Im Simulator geprüft (fester Ort und simulierte
Route, Zoomen/Drehen im GPS-Modus, Start im GPS-Modus, Hoch-/Querformat, Dunkelmodus, ohne Freigabe). Nicht geprüft:
echter Kompass (roter Pfeil, `headingOrientation` im Querformat), echtes Gerät, Akkuverbrauch mit
`kCLDistanceFilterNone`, VoiceOver.

Lizenz-Hinweis: Elevate ist CC BY-NC-SA 4.0 (kommerziell nur BY-ND) – nicht ungefragt in eine verteilte App packen;
OAM-Karten und Themes lädt in Cachebox der Nutzer selbst.

Knöpfe und Kompass (seit 11.11.2026, wie Cachebox; Website-Kachel „Kompass & Navigation“ kein „Coming Soon“ mehr):
Die Tab-Leiste ist durch die fünf Cachebox-Knöpfe ersetzt
(Bilder der Android-Version, Verhalten von `GestureButton`; Belegung siehe `MainButton.functions`, nicht gebaute
Funktionen ausgegraut). Kompass mit Infokasten (Name/Symbol des Ziels, Koordinaten + GC-Code, Wegpunktbeschreibung, eigene Position + Höhe,
Richtung zum Ziel, S/D/T mit Cachebox-Sternen, zuletzt gefunden, Attribute), Entfernung + Genauigkeit, Rose dreht mit
der Richtung, Pfeil rot/türkis wie auf der Karte, Sonne/Mond; Optionen über Knopf-Menü › Ansicht. Abweichungen:
keine Minikarte (erster Schritt) und keine Satellitenbalken (iOS liefert keine); Ziel = `AppState.target`
(gewählter Wegpunkt, sonst Cache); Kompass verkleinert sich unter das Entfernungsfeld statt es zu
überlappen; Querformat mit Kasten links (Cachebox nur Hochformat); Kontextmenü der Wegpunkte/Logs/Spoiler = das der
Beschreibung; Tag/Nacht und Beenden entfallen, „Mehr“ steht für About/Credits; die roten Menüpunkte
(`MENUFILTERED`) stehen nur auf dem Listenknopf, wenn ein Filter gesetzt ist – auf den anderen Knöpfen bleiben
sie gelb (Cachebox färbt auch den Navigationsknopf). Im Simulator geprüft (Antippen,
zweites Antippen, Wischen in alle Richtungen, Langdruck, Menüs mit Untermenüs, Hinweis/Notiz/Teilen/Kartendownload
aus dem Menü, Filter-Rot, Tastatur, Quer-/Hochformat, Dunkelmodus, Sonne/Mond mit Standort Sydney). Nicht geprüft:
echter Kompass, Taschenlampe (Simulator hat keine), Navigieren (öffnet Apple Karten), VoiceOver, iPad. Die Knopf-
und Kompassbilder sind Bitmaps (88 × 76 bzw. 400 px) und auf @3x leicht weich.

Cachebox-Optik für Liste und Menüs (seit 12.11.2026): Cacheliste auf Cachebox-Grün, Zeilen als Kästen mit dunklem
Rand abwechselnd weiß/hellgrau (Index ungerade = weiß wie Cachebox), gewählter Cache gelb statt Häkchen; alle
Knopf-Menüs und die ⋯-Menüs von Liste, Details und Karte als grünes `CacheboxMenu` (Titelleiste im Rahmen-Grün,
Einträge als Kästen, gelb beim Drücken, grüne Trennlinien). „Mehr“ ebenso: grüner Hintergrund, Einträge als Kästen,
grüne Linien statt Abschnitten. Liste, Mehr, Menüs und die Leiste des gewählten Caches bleiben im Dunkelmodus hell
(Tagesskin). Die Unterseiten von Mehr ebenso grün: Konto, GPX importieren (auch als Fenster aus der Liste),
Karten und Themes (auch als Fenster aus dem Navigationsknopf, wie Cachebox `FZKDownload`), Platzhalterseiten. Abweichungen: Cachebox-Menüs sind weiße Dialoge mit grünem Rahmen und Häkchen-
Kästchen rechts, hier grüne Popover mit Häkchen links; Titel-Menü der Liste (Listenwahl) und Kontextmenüs
(Langdruck auf Zeilen) bleiben System-Menüs; Details, Listen verwalten, Filter, Notiz und Willkommensseite folgen
weiter dem Dunkelmodus. Im Simulator
geprüft (hell/dunkel, Untermenü, Sortieren, ⋯ in Liste/Details/Karte, Wischaktionen). Nicht geprüft: echtes Gerät,
iPad (Popover statt Bildschirmrand), VoiceOver.

Slider, Zusatzknöpfe und Zoom-Knöpfe (seit 12.11.2026, wie Cachebox): Die Leiste des gewählten Caches sitzt oben über
allen Ansichten statt unten auf Liste/Karte/Entwürfe/Mehr; Herunterziehen zeigt die acht Zusatzknöpfe der
Cachebox-Grundbelegung (Schnell-Entwurf und Auto-Sortieren ausgegraut, Solver ebenso), weiter Ziehen die Cache-Info.
D/T/Größe als Cachebox-Icons in Leiste, Liste (Zeile unten über die ganze Breite), Info-Blase und Slider-Info.
Karte: Render-Statistik weg, Maßstab immer sichtbar (über MapKits „Rechtliches“), Zoom-Knöpfe unten rechts.
Abweichungen: Cachebox schreibt in der Leiste „2/2.5S Name“ und lässt die Info bis unten aufziehen, hier Icons und
Info nur so hoch wie nötig; Statusleisten-Bereich hell grün, im Dunkelmodus
schwarz. Im Simulator geprüft (Ziehen in alle Stufen und zurück, Antippen/Langdruck der Leiste, Hinweis/Logs über
Zusatzknöpfe, Log-Farben, Zoomen bis 6 und 21, schnelle Mehrfach-Tipps, Verblassen, Hoch-/Querformat und zurück,
hell/dunkel). Nicht geprüft: echtes Gerät, iPad, VoiceOver, sehr schmale Breiten (Zusatzknöpfe scrollen dann).

Zoomen ohne schwarze Kacheln (seit 11.11.2026, wie Cachebox): im Simulator geprüft mit künstlich auf 1,5 s
verlangsamtem Rendern (rein/raus über 3 Stufen, Theme-Wechsel, Dunkelmodus). Nicht geprüft: Speicher und
Flüssigkeit auf echtem Gerät (Cache bis ca. 150 MB bei @3x), iPad.

Wegpunkt anlegen (seit 13.11.2026, wie Cachebox `EditWaypoint`/`EditCoord`): Wegpunkte-Ansicht › Menü/⋯ „Wegpunkt
hinzufügen“ (dazu ein Knopf unter der Liste – nicht in Cachebox) und Kartenmenü „WP vom Kartenmittelpunkt“; neuer
Wegpunkt = Referenzpunkt an der Cache-Koordinate bzw. Kartenmitte, Titel = neuer Code (C0…), Koordinateneingabe
öffnet sofort. Eingabe: Fokus startet auf der ersten Nachkommastelle, springt nach der Breite auf die Nachkommastellen
der Länge, danach auf die Grad der Breite; UTM: Ost-, Nordwert, Zone, Buchstabe (Tastatur), dann wieder Ostwert.
Langdruck auf eine Wegpunkt-Zeile: Anzeigen, Ändern (mit Koordinateneingabe), Löschen (nur eigene). Abweichungen:
fokussierte Ziffer zusätzlich weiß umrandet, Minuten/Sekunden ≥ 60 und Breite > 90° ungültig, Rundung mit Übertrag
(Cachebox konnte „60.000“ zeigen), „Start“ nur für Stationen gespeichert, kein „Ausschneiden“, kein Nissan-CSV
(Doppeltipp Dec), neuer Wegpunkt wird nicht ausgewählt (keine Wegpunktauswahl), Projektion/Vom GPS ausgegraut.
Im Simulator geprüft (Min-Eingabe und Sprung, UTM hin/zurück, Zonenbuchstabe, ungültige Eingabe, Typwahl, Start,
Speichern, Anzeigen, Löschen, Karte zeigt den Wegpunkt, Kartenmittelpunkt, Migration einer Version-1-Liste).
Nicht geprüft: Einfügen aus der Zwischenablage im Simulator, Querformat, iPad, VoiceOver, echtes Gerät.

Karte nach Kompass ausrichten (seit 13.11.2026, wie Cachebox): Kartenmenü bzw. Ebenen-Menü „Nach Kompass ausrichten“
mit Häkchen, die Karte dreht mit der Richtung (Kompass im Stehen, GPS-Kurs in Bewegung), Pfeil zeigt nach oben.
Abweichung: der Car-Modus fehlt weiter (er dreht in Cachebox immer, unter 20 km/h ohne neue Richtung). Im Simulator geprüft (simulierte Route mit GPS-Kurs, Ein/Aus, Zurückdrehen nach Norden, Zoomen,
Neustart behält die Einstellung). Nicht geprüft: echter Kompass (Zittern, Querformat), echtes Gerät, Akku.
Seit 23.11.2026 gedämpft (nicht in Cachebox, Wunsch des Nutzers nach einem Video vom Wackeln unterwegs):
`HeadingDamper` (tote Zone 6°, Tiefpass 0,7 s) glättet Kompass bzw. GPS-Kurs, bevor die Karte und der
Positionspfeil ihm folgen. Geprüft mit sieben Tests in CacheboxCore (Zittern bewegt nichts, echte Drehung kommt
nach ~1 s an, kurzer Weg über Norden, Nachholen nach einer Pause). Nicht geprüft: echtes Gerät – der Simulator
hat kein Magnetometer, das Wackeln lässt sich dort nicht nachstellen.
Anleitung samt allen Screenshots am 13.11.2026 erneuert (Leiste oben, grüne Menüs, Zoom-Knöpfe, neu: Zusatzknöpfe,
Wegpunkt anlegen, Koordinateneingabe, gedrehte Karte).

Annäherung melden (seit 13.11.2026, wie Cachebox `SoundApproachDistance`): Mehr › Einstellungen › Annäherung mit
Entfernung (Cachebox-Stufen, Standard 50 m), „Auch bei gesperrtem Bildschirm“ und „Auf Kompass umschalten“
(Cachebox `switchViewApproach`). Unterschreitet das Ziel (gewählter Wegpunkt, sonst Cache) die Entfernung, kommt
einmal eine lokale Mitteilung mit Ton und Vibration (Name, GC-Code, Entfernung); Berechtigung wird gefragt, sobald
wirklich ein Ziel überwacht wird. Abweichungen: statt Cachebox-Sounds (GPL) der Systemton, keine
Lautstärke-Einstellung, Wiederholung nach Verlassen des Kreises (+20 m) statt nur bei neuer
Auswahl, Hintergrund nur solange die App läuft (iOS beendet sie im App-Umschalter; kein Region-Monitoring und kein
„Immer“-Standort, damit die App-Prüfung bei Apple einfach bleibt – `UIBackgroundModes` = `location` wie bei anderen
Navigations-Apps, abschaltbar und im Zwecktext erklärt). Im Simulator geprüft (Vordergrund, Hintergrund,
gesperrter Bildschirm, nur einmal pro Annäherung, erneut nach Entfernen, alle Stufen inkl. „Aus“, Auswahl eines
Caches im Umkreis bleibt still, Berechtigungsdialog). Nicht geprüft: echtes Gerät, Akkuverbrauch mit
Hintergrundverfolgung, verweigerte Mitteilungen (nur Vibration), iPad, VoiceOver.

Wegpunkt als Ziel, Projektion und „Vom GPS“ (seit 13.11.2026, wie Cachebox; Website-Wunsch „Multis besser
bearbeiten“ damit erledigt): Ein Tipp auf eine Wegpunktzeile macht sie zum Ziel (Fadenkreuz in der Zeile), die
oberste Zeile „Cache“ nimmt es zurück; auf der Karte geht es über die Wegpunkt-Blase („Als Ziel“), die auch
Beschreibung und Hinweis zeigt. Das Ziel gilt für Kompass (Symbol, Name, Koordinaten und Beschreibung des
Wegpunkts, neues Ansicht-Element „Wegpunktbeschreibung“ = Cachebox `CompassShowWpDesc`), Karte (roter Rahmen,
Randpfeil, Infofeld), Leiste, „Navigieren“ und Annäherung. „Projektion“ und „Vom GPS“ legen ab Funktionsumfang
„Erweitert“ neue Referenzpunkte an und wählen sie als Ziel (wie Cachebox ohne Editor, Kommentar „Projektion“ bzw.
„Gemessen“). Abweichungen: Cachebox wählt die Zeile aus und zeigt „Anzeigen/Ändern/Löschen“ nur für die gewählte –
hier stehen sie zusätzlich im Langdruck-Menü jeder Zeile; Wegpunkte ohne Koordinaten (unberechnetes Final) lassen
sich nicht als Ziel wählen; Projektion nur als `projection` (Kreis und Punkt-zu-Punkt nutzt Cachebox nur im Solver),
Systemtastatur statt `NumPad`, nur Meter; beim Messen keine Satellitenbalken, dafür die Genauigkeit; das Ziel wird
nicht über den App-Start hinweg gemerkt (wie Cachebox). Im Simulator geprüft (Ziel wählen in Liste und Karte,
zurück auf den Cache, Kompass/Leiste/Infofeld/Randpfeil folgen, Projektion von Station 1 aus (60°/100 m und
135°/250 m nachgerechnet), Messen mit festem Ort, Anlegen + Auswahl des neuen Punkts, Löschen des Ziels, Neustart).
Nicht geprüft: echtes Gerät, streuende Messungen unter freiem Himmel, iPad, VoiceOver, Querformat.

Funktionsumfang Standard/Erweitert/Expert (seit 13.11.2026, nicht in Cachebox sichtbar): Mehr › Einstellungen ›
Funktionsumfang blendet Menüeinträge stufenweise ein. Standard = Suchen (Liste, Filter, Import, Karte, Kompass,
Details, Hinweis, Notiz, Navigieren, Wegpunkte anlegen und als Ziel wählen, Nach Kompass ausrichten – seit
23.11.2026 auch hier, es ist nur ein Anzeigeschalter und steht in Cachebox ebenfalls im einfachen Kartenmenü –,
Parkplatz – seit 23.11.2026, eine Alltagsfunktion),
Erweitert = dazu Projektion, Vom GPS, WP vom Kartenmittelpunkt, Theme-Auswahl, Koordinaten kopieren, Im Browser
öffnen, Caches löschen, Aus der Liste löschen, Tracks/Trackables (ausgegraut), Expert = alles (Stil, Overlays,
Aktualisieren, Solver, Foto, Video, Sprachnotiz). Im Simulator geprüft (alle drei Stufen, Knopf- und ⋯-Menüs,
Wegpunkt-Knöpfe, Neustart behält die Stufe). Nicht geprüft: echtes Gerät, VoiceOver.
Anleitung samt Screenshots am 13.11.2026 erneut nachgezogen (Wegpunkt als Ziel, Projektion, Vom GPS,
Funktionsumfang, Kompass mit Wegpunkt, Wegpunkt-Blase auf der Karte).

Anmeldung an der Geocaching-API (seit 15.11.2026, bewusst anders als Cachebox): Cachebox holt den Schlüssel
über `gc-oauth.longri.de` – eine PHP-Seite, die den ganzen OAuth-Tanz auf dem Server macht und die Tokens in
die HTML schreibt, die der WebView anschließend wieder herausschneidet (`GcApiLogin.MyJavaScriptInterface`).
Dieser Umweg entfällt, iCacheBox macht den Fluss selbst. Der alte PHP-Code (`oAuth_Cachebox/index.php`) benutzte
OAuth 1.0a (`OAuth/mobileoauth.ashx`, HMAC-SHA1, RC4-verschleierter Token); Groundspeak hat das am 1.4.2024
abgeschaltet – die API läuft heute über OAuth 2.0 mit PKCE: Autorisierung
`https://www.geocaching.com/oauth/authorize.aspx` (`client_id`, `response_type=code`, `scope=*`, `redirect_uri`,
`state`, `code_challenge`, `code_challenge_method=S256`), Token `https://oauth.geocaching.com/token`
(`authorization_code` bzw. `refresh_token`, Formular-POST mit `client_secret`), API `https://api.groundspeak.com/v1/…`
mit `Authorization: bearer …`; Staging unter `staging.geocaching.com`/`oauth-staging.geocaching.com`/
`staging.api.groundspeak.com`. Tokens liegen im Schlüsselbund (`kSecAttrAccessibleAfterFirstUnlock`, damit auch
bei gesperrtem Bildschirm erneuert werden kann), das Zugriffstoken wird eine Minute vor Ablauf selbst erneuert,
der Refresh-Token hält laut Doku ein Jahr. **Es fehlt nur der Schlüssel:** Geocaching HQ hat für iOS keinen
vergeben (der Android-Key von Cachebox deckt iOS nicht ab, Lizenz §4.3), deshalb sagt die Anmeldung
„Kein Geocaching-API-Schlüssel hinterlegt“. Sobald er da ist, reicht `App/iCacheBox/GeocachingKeys.plist`
(Vorlage daneben) – und die bei HQ registrierte Redirect-URI muss zu `CFBundleURLTypes` passen.
Ist die registrierte URI dagegen eine `https`-Seite, die den Code nur weiterreicht (so arbeitet
`gc-oauth.longri.de` für das Android-Cachebox), bleibt sie als `RedirectURI` stehen – HQ vergleicht sie
Zeichen für Zeichen – und `CallbackScheme` sagt der App, auf welches Schema sie warten soll; die Seite muss
dann per `Location: icachebox://oauth?code=…&state=…` weiterleiten.
Geprüfte Sackgasse (23.11.2026): Der Android-Key aus dem alten PHP (ACB, `B024B47D-…`) taugt nicht zum Testen.
Am echten Autorisierungs-Endpunkt antwortet geocaching.com mit
`error=unauthorized_client&error_description=client_id+is+not+activated`. Der Schlüssel ist dort also bekannt,
aber abgeschaltet – daran ändert kein Eintrag in der Plist etwas, nur HQ kann ihn aktivieren. (Unangemeldet
lässt sich das nicht prüfen: ohne Sitzung leitet der Endpunkt jeden `client_id` gleich auf die Anmeldeseite um,
auch einen frei erfundenen.) Dazu passt, dass `gc-oauth.longri.de` keinen DNS-Eintrag mehr hat – die
API-Anmeldung des Android-Cachebox dürfte damit ebenfalls tot sein.
Geprüft: 83 Tests im Paket, darunter der RFC-7636-Testvektor für PKCE, Form-Kodierung (`%20` statt `+`),
State-Prüfung, abgelehnter Refresh-Token, acht gleichzeitige Anfragen lösen genau einen Refresh aus,
Schlüsselbund-Durchlauf, dazu der komplette Fluss über echtes HTTP gegen einen Test-Server im Test; im Simulator
der ganze Weg mit einem lokalen Testserver statt geocaching.com (Einwilligungsdialog, Autorisierungsseite,
Rückleitung, Token-Tausch mit PKCE-Prüfung durch den Server, Nutzerdaten, Neustart holt die Anmeldung aus dem
Schlüsselbund, Abmelden). Nicht geprüft: die echte Anmeldung bei geocaching.com (kein Schlüssel), echtes Gerät,
iPad, VoiceOver, Verhalten bei abgelaufenem Refresh-Token nach einem Jahr. Nicht übernommen: die
RC4-Verschleierung des Tokens (sie schützte nur den Weg über die Webseite) und der Proxy selbst.

Mein Parkplatz (seit 23.11.2026, wie Cachebox `ParkingMenu`; Website-Eintrag „Mein Parkplatz“ damit erledigt):
Cacheliste-Knopf (nach unten wischen) und Sonstiges-Knopf (nach rechts) öffnen den Dialog „Verwalte deinen
Parkplatz!“ mit den drei Cachebox-Knöpfen – Parkplatz vom GPS setzen, Setze Ziel auf Parkplatz, Parkplatz löschen
(die letzten beiden ausgegraut, solange keiner gesetzt ist). Der Parkplatz liegt in UserDefaults, überlebt den
Neustart und erscheint auf der Karte als `bigMyParking` mit Info-Blase („Als Ziel“); als Ziel gilt er für Kompass,
Leiste, Randpfeil, „Navigieren“ und Annäherung. Abweichungen: Cachebox baut einen Pseudo-Cache „CBPark“ und wählt
ihn als Cache aus – hier ist der Parkplatz ein Ziel ohne Cache (`NavigationTarget.cache` optional), steht nicht in
der Cacheliste, und die Leiste zeigt weiter den gewählten Cache (nur Pfeil und Entfernung gehen zum Parkplatz);
der Dialog zeigt zusätzlich Koordinaten und Entfernung und sagt es, wenn noch keine GPS-Position da ist (Cachebox
würde 0/0 speichern); das Ziel wird nicht über den App-Start hinweg gemerkt (wie beim Wegpunkt). Im Simulator
geprüft (setzen, als Ziel wählen, löschen, beide Knopf-Wege, Marker und Blase auf der Karte, Kompass und Leiste mit
und ohne gewählten Cache, Wegpunktzeile „Cache“ holt das Ziel zurück, Neustart behält den Parkplatz und setzt das
Ziel zurück). Nicht geprüft: Speichern ohne jede GPS-Position (der Simulator liefert den letzten Fix weiter),
echtes Gerät, iPad, VoiceOver, Querformat. Anleitung um den Abschnitt „Mein Parkplatz“ samt Screenshot ergänzt.

Geprüfte Sackgasse, Bewertungen (23.11.2026): GCVote war einmal gebaut (Client, Paket-Import zu 100 Caches,
Sternanzeige, Filter, Sortierung, Schema 3) und ist auf Wunsch wieder entfernt worden (Commit „Import, show and
filter GCVote ratings like Cachebox“ und sein Revert; der Code steht in der Historie von main, Commit `b810713`).
Grund: gcvote.com antwortet auf jede Anfrage mit „410 Gone“, der Spiegel `ssl.webpack.de/gcvote.com` antwortet gar
nicht. Der Nachfolger cachevote.org lebt (Express/nginx, laut Startseite ~239.000 Bewertungen), ist aber eine
Browser-Erweiterung für geocaching.com: Öffentlich erreichbar ist nur `https://cachevote.org/api/banner/<GC-Code>`,
und das liefert ein PNG (145 × 45) statt eines Wertes. Die Schnittstelle der Erweiterung ist undokumentiert, geht
pro Cache (bei einer PQ also 300 Anfragen) und gehört einem Hobbyprojekt – ohne Zusage des Betreibers nicht
benutzen. Vor einem neuen Anlauf also erst Fabian Schedler (Kontakt auf cachevote.org) nach einem Lese-Endpunkt
fragen, am besten als Stapel wie GCVotes `getVotes.php`. Bis dahin decken die Favoritenpunkte aus der GPX den
Zweck ab (werden angezeigt und sortiert). Hinweis für Listen, die den Umweg schon mitgemacht haben: Sie stehen auf
`user_version = 3` und haben drei ungenutzte Spalten (`gcvote_rating`, `gcvote_count`, `gcvote_own`); die Migration
überspringt sie, weil ihre Version über der erwarteten liegt.

Beschriftung in eigener Ebene (seit 23.11.2026, Schritt 1 zu aufrechten Labels bei gedrehter Karte; in ACB macht
das der alte Vektor-Renderer mit `TileGL_RotateDrawables`/`SortedRotateList`, die im heutigen Cachebox-Code nur
noch als Reste stehen – es rendert inzwischen Bitmap-Kacheln): Die Labels stecken nicht mehr in den Kacheln,
sondern im `MapLabelStore`, und `MapLabelsView` zeichnet sie über der Karte. Das Bild bleibt wie bisher, Labels
drehen und wachsen weiter mit der Karte; die Auswahl läuft aber über alle sichtbaren Kacheln statt Kachel für
Kachel, `TileDependencies` entfällt dabei. Messung im Simulator (Release, iPhone 18 Pro, Freizeitkarte Bremen):
Kollisionsprüfung über 750 Labels < 1 ms, ein Label in ein Bild zeichnen 0,1–0,25 ms, Positionen aller 400
sichtbaren Labels setzen 0,17–0,29 ms je Frame, Neuaufbau beim Eintreffen neuer Kacheln 1–19 ms (das erste
Füllen eines Bildschirms 43 ms) – der Neuaufbau läuft auf dem Hauptthread und ist damit der Posten, den Schritt 3
auslagern sollte. Abweichungen: Benachbarte Kacheln rechnen für dieselbe Fläche je eine eigene Beschriftung aus;
vorher verwarf die Kachelgrenzen-Logik eine davon, jetzt `withoutDuplicateCaptions` (gleicher Text, etwa eine
Kastenbreite auseinander; mapsforge löst das erst mit `MapDataStoreLabelStore`, der die Labels eines ganzen
Bereichs auf einmal liest). Beim Zoomen erscheinen Labels erst, wenn die Kachel der neuen Stufe gerendert ist
(vorher wurde die alte Kachel samt Beschriftung vergrößert gezeigt). Im Simulator geprüft (A/B gegen die alte
Darstellung an derselben Stelle, Ziehen, Zoomen per Geste, Drehen, Zoomstufen 13–19, Marker liegen über den
Labels, Karten-/Themewechsel leert den Store). Nicht geprüft: echtes Gerät, Speicherbedarf der Label-Bilder,
iPad, VoiceOver.

Aufrechte Labels bei gedrehter Karte (seit 24.11.2026, Schritt 2, wie ACB): Namen von Orten, Bezirken und
Punkten bleiben waagerecht und lesbar, wenn die Karte gedreht ist; Straßen- und Flussnamen drehen mit, werden
aber umgedreht gezeichnet, sobald sie kopfüber stünden (`MapElementContainer.inverts(at:)` wendet mapsforges
Regel aus `WayTextContainer.generatePath` auf die Richtung auf dem Bildschirm an statt auf die der Karte; ohne
Drehung kommt genau die alte Entscheidung heraus). Einbahnpfeile und andere `lineSymbol` drehen weiter mit dem
Weg mit. Geprüft mit acht Tests in MapsforgeRender (Richtungen, Umschlagpunkte bei ±90° zur Wegrichtung, feste
Orientierungen `right`/`left`, was mitdreht und was nicht) und im Simulator (Drehung in Schritten über 360°,
z13–z17, Zurückdrehen nach Norden über den Kompassknopf: Bild wie ohne Drehung). Messung: Während der Drehung
werden 1–6 Texte je Bild neu gezeichnet, das Setzen aller Positionen kostet dabei 0,4–2,8 ms statt 0,2 ms –
die Umschlagpunkte verteilen sich über die Drehung, es gibt also keinen Ruck. Abweichung: Die Kollisionskästen
liegen weiter im Kartenraster (wie in mapsforge), bei gedrehter Karte können waagerechte Namen deshalb etwas
überlappen – das richtet erst Schritt 3. Nicht geprüft: echtes Gerät, Drehung über den Kompass unterwegs
(Simulator hat kein Magnetometer), iPad, VoiceOver.

Kollision im Bildschirmraum, Bilder im Hintergrund, Labels beim Zoomen (seit 24.11.2026, Schritt 3): Die
Kollisionsprüfung vergleicht die Kästen jetzt so, wie sie auf dem Schirm liegen – ein waagerecht bleibender
Name behält seinen Kasten um den gedrehten Ankerpunkt, ein Wegtext bekommt den aufrechten Kasten um den
gedrehten; bei gedrehter Karte überlappen sich Namen damit nicht mehr. Die Auswahl wird neu getroffen, sobald
sich die Karte um mehr als 2° weitergedreht hat. Die Label-Bilder entstehen nicht mehr auf dem Hauptthread,
sondern auf einer eigenen Queue, wichtigstes zuerst; ihre Lage steht vorher fest, also werden nur noch
Bilder nachgereicht. Beim Zoomen bleibt die Beschriftung der alten Stufe stehen, bis die neue gerendert ist
(die Kacheln zeigt der Renderer so ebenfalls, vergrößert bzw. verkleinert) – der Schirm geht also nicht mehr
nackt. Messung im Simulator (Release, iPhone 18 Pro, Freizeitkarte Bremen, bis 1079 Labels in der Bremer
Innenstadt): Neuaufbau auf dem Hauptthread 0,2–4 ms je nach Dichte (bei ~330 Labels 0,35–0,9 ms; der erste
Bildschirm 1,5 ms statt 43 ms), Positionen setzen 0,004–0,99 ms je Bild (Median 0,15 ms), ein Label im
Hintergrund zeichnen Median 0,064 ms und p90 0,6 ms – ein voller Bildschirm füllt sich also in etwa einer
Zehntelsekunde, sichtbar von wichtig nach unwichtig. Abweichungen: Labels erscheinen beim Zoomen weiter
gestaffelt, sobald die erste Kachel der neuen Stufe da ist (ein Satz pro Stufe, kein Mischen zweier Stufen);
auf eine Kachel, die nur einen 32-pt-Streifen am Rand zeigt, wird nicht gewartet (MapKit zeichnet sie nicht
immer, dann hinge der Wechsel für immer – im Simulator genau so beobachtet); ein Label, das die Kollision
beim Drehen verliert und wiederkommt, wird neu gezeichnet (sein Bild wird nicht aufgehoben). Im Simulator
geprüft (Drehung in Schritten auf 45°, 90° und 180° bei z17, Zoomschritte mit und ohne Drehung, Rückfall auf
die alte Stufe bis zur letzten Kachel, Karte wieder nach Norden). Nicht geprüft: echtes Gerät, Speicherbedarf
bei über 1000 Label-Bildern, iPad, VoiceOver.

Kartendarstellung vergrößern (seit 24.11.2026, nicht in Cachebox – Wunsch des Nutzers; mapsforge kann es als
`DisplayModel.userScaleFactor`, Cachebox ruft den aber nie auf): Mehr › Einstellungen › Karte ›
Kartendarstellung (Normal, 125 %, 150 %, 200 %) zeichnet alles größer – Wege, Flächen, Symbole und Schrift.
Die Kachel behält ihre Zoomstufe und damit genau die Labels und den Detailgrad, die mapsforge für diese Stufe
wählt; sie wird nur mit `factor × displayScale` Pixeln gerendert und über `factor × 256 pt` gezeichnet. Damit
das aufgeht, muss die Kamera `log2(factor)` Stufen über der Kachelstufe stehen: die Zoomknöpfe rasten auf dieses
versetzte Raster ein (`CacheMapView.zoom(by:)`), und ein Wechsel der Einstellung setzt die Kamera absolut auf die
nächste ganze Kachelstufe plus Versatz – relativ zu verschieben reichte nicht, weil sie nach einer Zoomgeste
oder dem Wiederherstellen der letzten Sitzung zwischen den Stufen steht. Der Speicher bleibt gleich
(`TileCache(screen:scale:)` teilt die Kachelzahl durch factor²), das Rendern einer Kachel dauert factor² mal so
lange. Dabei ist ein Fehler aus Schritt 1 der Label-Ebene aufgefallen und behoben: `MapLabelsView` verglich
`version != self.version`, also die eigene Eigenschaft mit sich selbst – immer falsch. Neue Kacheln wurden
deshalb nie nachgelesen, solange Zoomstufe und Kachelsatz gleich blieben; nach einem Wechsel der Einstellung
(Store geleert, Kacheln neu gerendert) blieb die Karte dadurch völlig unbeschriftet. Jetzt `storeVersion !=
store.currentVersion`. Abweichungen: Cache-Marker, Infofeld und Leiste wachsen nicht mit (sie gehören nicht zur
Mapsforge-Darstellung); nur vier feste Stufen statt eines Reglers. Im Simulator geprüft (alle vier Stufen,
Umschalten hin und zurück, Neustart behält die Stufe, Zoomknöpfe, gedrehte Karte bei 200 %); nachgemessen, dass
der Abbildungsmaßstab nach einem Zoomschritt exakt dem Faktor entspricht (1,000000 / 1,250000-Verhältnis /
1,500000 / 2,000000), die Kacheln also pixelgenau liegen. Dabei ist nebenbei aufgefallen, dass MapKit dem
Renderer manchmal eine Stufe feiner meldet, als die Kamera steht (`zoomScale` = 2^(L+1−20) statt 2^(L−20)) – dann
wird die Kachel auf halber Größe gezeichnet und die Schrift ist entsprechend klein. Das ist älter als diese
Einstellung (die Formel `z = round(20 + log2(zoomScale))` ist bei Normal unverändert) und nicht behoben; der
Faktor wirkt sauber darauf, die Größe ist also immer factor-mal die von Normal. Nicht geprüft: echtes Gerät,
Akku- und Speicherverhalten bei 200 % über längere Zeit, iPad, VoiceOver, Querformat.
Anleitung und Website am 24.11.2026 nachgezogen: neuer Abschnitt „Karte größer zeichnen“ samt Screenshot
(`karte-gross.jpg`, `kartendarstellung.png`), der Absatz „Beschriftung bleibt lesbar“ ersetzt den alten Satz
„Beschriftungen drehen sich mit der Karte“ (seit Schritt 2 falsch), `karte-gedreht.jpg` neu aufgenommen (Namen
bleiben aufrecht), `funktionsumfang.png`/`annaeherung.png` erneuert (die Einstellungsseite hat jetzt den Abschnitt
„Karte“). Website: Kachel „Lesbar unterwegs“ auf /karten, Beschreibung der Offline-Karte auf /funktionen,
Stand-Datum. Beides nicht in der Cachebox-Checkliste, weil das heutige Cachebox Bitmap-Kacheln rendert und die
Vergrößerung dort gar nicht einstellbar ist.

Reihenfolge der Kartenebenen und Randpfeil beim Zoomen (seit 25.11.2026, Wunsch des Nutzers): Gezeichnet wird
jetzt in der Reihenfolge Kacheln → Beschriftung → Genauigkeitskreis → Wegpunkte → Caches → Parkplatz →
Positionspfeil. Neu daran: Wegpunkte liegen unter den Caches (Cachebox zeichnet sie darüber) und der Parkplatz
über allen Caches. Der Genauigkeitskreis lag kurzzeitig über dem Pfeil (so die erste Lesart der gewünschten
Reihenfolge), färbte ihn mit seinem durchscheinenden Blau aber ein – er bleibt deshalb wie in Cachebox unter
dem Pfeil. Dazu behoben: Der blaue Randpfeil zur eigenen Position zeigte beim
Hineinzoomen plötzlich genau in die Gegenrichtung. Schuld war `MKMapView.convert(_:toPointTo:)`, das laut Apple
nur für die sichtbare Region gilt – liegt der Punkt weit außerhalb, kippt das Ergebnis ab einer bestimmten
Zoomstufe punktsymmetrisch durch die Kartenmitte (in den Bildern des Nutzers exakt gespiegelt). Die neue
`MKMapView.screenPoint(of:in:)` nimmt MapKit nur noch den linearen Teil ab (drei Punkte um die Mitte, wie
`MapLabelsView.transform`) und rechnet die Lage selbst aus dem `MKMapPoint`; damit kann kein Vorzeichen mehr
kippen, egal wie weit der Punkt draußen liegt. Im Simulator geprüft (Parkplatz unter dem Positionspfeil,
Wegpunkt genau auf der Cache-Koordinate liegt hinter dem Cache-Symbol, Randpfeile bei allen Zoomstufen bis 21
und bei gedrehter Karte in die richtige Richtung). Nicht geprüft: das eigentliche Fehlerbild auf echtem Gerät –
im Simulator (iOS 27.2) liefert `convert` auch 29 000 pt außerhalb noch richtige Werte, der alte Code ließ sich
dort also nicht zum Kippen bringen; der Fix beseitigt die Abhängigkeit von undefiniertem Verhalten, muss aber
unterwegs gegengeprüft werden. Ebenfalls nicht geprüft: iPad, VoiceOver.
Anleitung um einen Absatz „Decken sich zwei Symbole“ ergänzt (Reihenfolge von unten nach oben) und „liegt
obenauf“ beim gewählten Cache auf „liegt über den anderen Caches“ gestellt – Parkplatz und Positionspfeil liegen
jetzt darüber. Keine neuen Screenshots nötig (die Reihenfolge sieht man nur, wenn sich Symbole decken, was in
keinem Bild der Anleitung vorkommt), an der Website nichts zu ändern: Der Funktionskatalog listet keine Ebene
und keine der Beschreibungen wird durch die Änderung falsch.

Beschriftung unter die Marker und die Info-Blase (seit 3.12.2026, Fehlerbild vom iPhone): Straßen- und Ortsnamen
standen über den Cache-Symbolen und quer über der geöffneten Info-Blase – die Reihenfolge vom 25.11.2026
(Kacheln → Beschriftung → Marker) galt also gar nicht. Grund: `MapLabelsView` war eine Subview des `MKMapView`,
und MapKit hält seine Annotationen samt Callout in einem `MKAnnotationContainerView` *innerhalb* seiner eigenen
`_MKMapContentView` – alles, was man dem Kartenfenster hinzufügt, liegt darüber (am Hierarchie-Abzug im
Simulator abgelesen, nicht geraten). Die Ebene hängt jetzt in derselben Superview wie dieser Container, direkt
darunter: über den Kacheln, unter jedem Marker und unter der Blase, die zu einem Annotation-View gehört. Der
Container hat die Größe der Karte, die Lage der Labels (Punkte im eigenen View, über drei von MapKit
umgerechnete Punkte) ändert sich dadurch nicht. Gefunden wird er über den Klassennamen (es gibt keine API
dafür); fehlt er – noch keine Annotation, oder ein MapKit, das sie anders verwaltet – bleibt die Ebene, wo sie
war. Im Simulator geprüft (Blase bleibt frei von Namen, Marker verdecken jetzt Namen, Drehen um 90° und zurück,
Zoomschritte, Blase an zwei verschiedenen Caches, Karte nach Norden). Nicht geprüft: echtes Gerät, iPad,
VoiceOver, ein MapKit, das seine Annotationen künftig anderswo hält (dann bleibt es beim alten Bild).

Logs und Bilder von geocaching.com holen (seit 3.12.2026, bewusst anders als Cachebox): Die offizielle
Schnittstelle bleibt ohne Schlüssel (siehe oben), deshalb kommen Logs und Bilder von denselben Seiten, die
die Webseite selbst benutzt – die Endpunkte stehen so in c:geo (Apache-2.0, Commit `5c2242e`). Das ist keine
dokumentierte Schnittstelle und von den Nutzungsbedingungen nicht gedeckt; im schlimmsten Fall sperrt
Groundspeak das Konto. Darum: Mehr › Einstellungen › geocaching.com ist im Auslieferungszustand aus und sagt
das in klaren Worten, und nichts läuft von allein – geladen wird nur auf „Logs aktualisieren“ im Menü eines
Caches. Angemeldet wird auf der Seite von geocaching.com selbst in einem `WKWebView`; iCacheBox fragt kein
Passwort, übernimmt nur das Sitzungs-Cookie `gspkauth` und legt es in den Schlüsselbund (Cachebox tat das
für die alte OAuth-1.0a-Anmeldung über `gc-oauth.longri.de` ähnlich, siehe oben). Geholt werden die neuesten
35 Logs (c:geo `NUMBER_OF_LOGS`) mit Fundzahl, Favoritenpunkt und ihren Bildern sowie die Bilder des
Listings (Cachebox: Spoiler). Gespeichert wird in der Listendatenbank (Schema 4: Tabelle `images`, Logs mit
`find_count`/`favorite_point`; die Migration ist jetzt idempotent und holt Listen der Versionen 1, 2 und 3
ab); `mergeLogs` löscht nie etwas, alte Logs bleiben also stehen, und `replaceLogImages` fasst nur die
Bilder der gerade geholten Logs an. Die Bilder liegen unter `Documents/Images/<GC-Code>/`, einzeln geladen
oder gleich mit („Bilder gleich mitladen“). Angezeigt werden sie als Vorschau im Log und im Reiter
„Spoiler“, ein Tipp öffnet die Galerie (`CacheImages.swift`): wischen, Pinch-Zoom bis 8×, Doppeltipp auf 3×
und zurück, Titel und Beschreibung unten, Teilen. Abweichungen: Cachebox holt dasselbe über die offizielle
API (mit Schlüssel) und kennt den Umweg über die Webseite nicht; kein Loggen, kein Hochladen, kein
Aktualisieren ganzer Listen, kein Hintergrundlauf; der Reiter „Spoiler“ zeigt die Listing-Bilder statt
Cachebox' eigener Spoiler-Verwaltung. Geprüft: 119 Tests im Paket (Parser gegen erfundene Fixtures,
Sitzung, Zusammenführen der Logs, Bildspeicher) und im Simulator der ganze Weg gegen einen lokalen
Testserver statt geocaching.com – Aktualisieren („5 Logs geladen, 5 neu, 5 Bilder, 5 heruntergeladen“),
Vorschauen, Galerie mit Wischen und Pinch-Zoom hinein und heraus, Spoiler-Reiter, Neustart, Migration einer
Version-2-Liste. Nicht geprüft: die echte Anmeldung bei geocaching.com und echte Cache-Seiten (dafür müsste
ein Konto benutzt werden, siehe oben), der Doppeltipp (zwei Tipps lassen sich über die Simulator-Steuerung
nicht schnell genug hintereinander schicken), Premium-Caches, sehr viele Bilder, echtes Gerät, iPad,
VoiceOver.

Hinweis verschlüsselt mit ROT13 (seit 3.12.2026, wie Cachebox `ShowHint`/`Hint`): Der Hinweis stand bisher im
Klartext in einem System-Alert; jetzt kommt er wie in Cachebox ROT13-verschlüsselt und der Knopf macht ihn lesbar.
`rot13` liegt in CacheboxCore (`ROT13.swift`, wie `UnitFormatter.Rot13`: nur ASCII-Buchstaben, alles andere bleibt,
zweimal angewandt kommt der Text zurück), der Dialog in `HintView.swift` – ein Sheet im Tagesskin wie `ParkingView`,
nur so hoch wie der Hinweis (gemessen mit `onGeometryChange`, gedeckelt bei 260 pt, darüber scrollt er; zweiter
Stopp `.large`). Abweichungen: Cachebox beschriftet den Knopf immer „Dekodieren“, auch wenn der Text schon lesbar
ist und ein Tipp ihn wieder verschlüsselt – hier sagt die Beschriftung, was der Tipp tut („Dekodieren“/„Kodieren“);
Cachebox ist ein `ButtonDialog` in der Bildschirmmitte, hier ein Sheet von unten; die Hinweise der Wegpunkte
(Liste, Karten-Blase, Kompass) bleiben im Klartext, wie in Cachebox. Geprüft: vier Tests in CacheboxCore
(Alphabet, Umlaute/Ziffern/Koordinaten bleiben, zweimal gibt den Text zurück, leerer Text) und im Simulator
(Glühbirne in den Details und „Hinweis“ im Knopf-Menü, Dekodieren und zurück, Ziehen auf den großen Stopp,
Schließen, erneutes Öffnen kommt wieder verschlüsselt). Nicht geprüft: sehr langer Hinweis (Scrollen), echtes
Gerät, iPad, VoiceOver, Querformat.

Pocket Queries laden und Anmeldung im Konto (seit 3.12.2026, wie Cachebox `ImportDialog` „Pocket Query“, nur
ohne API): Mehr › Pocket Queries (und im Importfenster „Pocket Queries von geocaching.com …“) zeigt die
erzeugten Pocket Queries des Kontos; ein Tipp holt die ZIP und importiert sie gleich. Geladen wird über
dieselbe Sitzung wie Logs und Bilder – die Liste steht auf `pocket/default.aspx` (Tabelle `uxOfflinePQTable`),
die Datei kommt von `pocket/downloadpq.ashx?g=…&src=web` (Endpunkte aus c:geo `GCParser.searchPocketQueries`
und `GCList.getDownloadUrl`, Commit `5c2242e`; kein Code übernommen). Ziel ist wahlweise „Liste je Pocket
Query“ (eine Liste mit dem Namen der Query, ein zweites Laden aktualisiert sie) oder eine vorhandene Liste.
Der Schalter heißt jetzt „Pocket Queries, Logs und Bilder“ und steht zusätzlich in Mehr › Geocaching-Konto:
Die Seite zeigt oben die Anmeldung über die Webseite (an/aus, Anmelden/Abmelden, Name und Mitgliedschaft) und
darunter nur noch einen Hinweis auf den fehlenden API-Schlüssel statt eines Knopfes, der nichts tut; ebenso
fällt der tote „Mit Geocaching.com anmelden“-Knopf auf der Willkommensseite weg („Los geht's“ statt zweier
Knöpfe). Abweichungen: Cachebox holt Pocket Queries über die offizielle API und kennt den Umweg über die
Webseite nicht; Queries, die nie erzeugt wurden (`pqRepeater`), stehen nicht in der Liste, weil es dafür nichts
zu laden gibt; die Vorschau einer Query auf der Karte (c:geo `searchByPocketQuery`) fehlt; kein Löschen und
kein Anlegen von Queries. Dabei behoben: `GCWebParser.plainText` ließ numerische HTML-Entities stehen
(`Harz &#8211; Runde`), jetzt werden `&#…;` und `&#x…;` aufgelöst – das betrifft auch die Titel der
Listing-Bilder. Geprüft: 134 Tests im Paket, darunter elf neue (Tabelle lesen, zusätzliche Spalte, leere
Tabelle, geänderte Seite stoppt mit `parserChanged`, Entities, Download-Adresse, Dateiname, Sortierung,
Antwort ohne ZIP-Kennung wird abgelehnt), und im Simulator der ganze Weg gegen einen lokalen Testserver statt
geocaching.com: einschalten, anmelden, Liste mit zwei Queries, Laden und Import („3 neue Caches, 3 Wegpunkte,
2 Logs“), neue Liste „Harz – Runde“ ist danach geöffnet, Neustart hält die Anmeldung, Fenster aus dem Import,
abgeschalteter Server zeigt „Keine Verbindung zu geocaching.com“. Nicht geprüft: echte Pocket Queries bei
geocaching.com (dafür müsste ein Konto benutzt werden, siehe oben), sehr große Queries (1000 Caches, die ZIP
liegt beim Laden ganz im Speicher), Basic-Konto ohne Queries, iPad, VoiceOver, echtes Gerät.

Ist die installierte App die neueste? (seit 3.12.2026, nicht in Cachebox – Wunsch des Nutzers: beim Testen auf
dem iPhone war nie sicher, ob der aktuelle Build drauf ist): Die Build-Nummer ist die Zahl der Commits, also
fragt die App GitHub nach der Zahl der Commits auf dem Standardzweig und färbt die Version danach – grün, wenn
der Build weiter ist als GitHub (eigener Zweig oder noch nicht gepusht), schwarz bei Gleichstand, rot, wenn auf
GitHub mehr Commits liegen. Die Abfrage läuft in einem `Task` beim Erscheinen von Mehr bzw. Über, die Oberfläche
wartet nie darauf; eine Antwort wird eine Minute gehalten, ein Tipp auf „Stand auf GitHub“ fragt sofort neu.
Abweichungen: Verglichen werden nur Zahlen, nicht die Commits selbst – ein Zweig, der zwei Commits voraus ist,
während auf GitHub zwei andere liegen, sieht aus wie Gleichstand (für ein Ein-Personen-Projekt mit
Fast-Forward-Merges reicht das); der Standardzweig wird nicht benannt (GitHub nimmt ihn ohne `sha`); ohne
GitHub-Remote im Checkout bleibt die Zeile leer. Geprüft: der Parser des `Link`-Kopfs gegen die echte Antwort
und fünf Fälle (kein `rel="last"`, nur `prev`/`first`, Unsinn), im Simulator alle vier Zustände gegen das echte
GitHub (2 voraus grün, aktuell schwarz, 8 zurück rot, unbekanntes Repository – die beiden mittleren mit von Hand
gesetzter `CFBundleVersion` in der installierten App), Farbe in Mehr und in Über, erneutes Fragen per Tipp.
Nicht geprüft: Verhalten ohne Netz und bei erreichtem Abfragelimit (403), echtes Gerät, iPad, VoiceOver.
Anleitung um „Ist das die neueste Version?“ ergänzt.

Umleitungen selbst verfolgen und den ganzen Cookie-Satz übernehmen (seit 3.12.2026, nach einem Fehlerbericht
vom iPhone): „Logs aktualisieren“ endete auf dem Gerät mit „Keine Verbindung zu geocaching.com (Zu viele
HTTP-Umleitungen)“. Zwei echte Fehler dahinter, beide behoben: (1) `URLSession` folgte den Umleitungen von
sich aus bis zur sechzehnten – der Zweig `3xx → sessionExpired` in `GCWebSession.data(for:)` war damit tot und
ein Rückwurf auf die Anmeldeseite kam als `NSURLErrorHTTPTooManyRedirects` heraus statt als „bitte neu
anmelden“. Jetzt stoppt `GCWebURLSessionClient` jede Umleitung (Delegate gibt `nil` zurück) und folgt ihr
selbst, höchstens fünfmal; danach `GCWebError.redirectLoop` mit den letzten drei Adressen im Text, damit ein
erneuter Fehler unterwegs sagt, wohin die Seite schickt. (2) Von der Anmeldung wurde nur `gspkauth`
übernommen – geocaching.com setzt dabei mehr als ein Cookie, und mit dem Sitzungs-Cookie allein schickt die
Seite den Besucher im Kreis. `GCWebSignInView` nimmt jetzt den ganzen Satz der Seite (`GCWebCookie.others`,
`belongs(domain:to:)`), `header` baut daraus die Kopfzeile; alte Schlüsselbund-Einträge ohne `others` lesen
sich weiter (eigenes `init(from:)`). Die eigene `URLSession` hat keinen Cookie-Speicher, es gilt also genau
der mitgegebene Satz. **Nicht bewiesen** ist damit die Ursache auf der echten Seite: Nachstellen hieße, das
Konto des Nutzers zu benutzen, und das ist nicht geschehen; anonym per `curl` kommt keine Schleife zustande
(abgemeldet antwortet geocaching.com mit 200 und der Anmeldeseite, eine Cache-Seite leitet immer einmal auf
die Adresse mit Namen um). Eine erste Vermutung – `URLSession` ersetze den selbst gesetzten `Cookie`-Kopf
beim Folgen aus ihrem eigenen Speicher – ist durch eine eingebaute Probe widerlegt worden: der alte Code
schickte das Cookie auch nach der Umleitung mit. Geprüft: 147 Tests in CacheboxCore (13 neue zu Umleitung,
Cookie-Satz und Anmeldeseite, darunter vier über echtes HTTP gegen `TinyHTTPServer` – Sitzung übersteht die
301 auf die Adresse mit Namen, Umleitung auf die Anmeldeseite = abgelaufen, Kreis stoppt nach fünf Sprüngen),
und im Simulator gegen einen lokalen Testserver, der das Verhalten des Geräts nachbaut (jede Cache-Adresse
301 auf die Adresse mit Namen, geschützte Seiten verlangen beide Cookies): mit `gspkauth` allein steht jetzt
„Die Anmeldung bei geocaching.com ist abgelaufen – bitte neu anmelden“ statt der Umleitungsmeldung, mit dem
ganzen Satz läuft Anmelden („Angemeldet als Testerin, Premium“) und „Logs aktualisieren“ durch die 301
hindurch („5 Logs geladen, 5 neu, 5 Bilder, 5 heruntergeladen“). Nicht geprüft: das echte geocaching.com
(kein Konto benutzt), ob der Fehler auf dem iPhone damit wirklich weg ist, iPad, VoiceOver.

Fehlersuche am Gerät: Meldung nennt die Stelle, Cookie-Namen sichtbar (seit 3.12.2026): Der Umleitungsfix
oben hat den Fehler auf dem iPhone nicht beseitigt – statt „Zu viele HTTP-Umleitungen“ steht dort jetzt „Die
Anmeldung ist abgelaufen“, und ein erneutes Anmelden hilft nicht. Was fehlt, sind Daten vom Gerät, denn
nachstellen lässt sich das nur mit einem echten Konto. Also: `GCWebError.sessionExpired` trägt einen Text, der
sagt, wo es auffiel – der Weg der Umleitung (`/geocache/GCB157 →302 /account/signin`), „Anmeldeseite statt
<Pfad>“ bei Status 200, oder „params: nicht angemeldet“, wenn schon die Kennung des Kontos verneint wird. Damit
unterscheidet die nächste Meldung die drei Fälle, die bisher gleich aussahen. Dazu zeigt Mehr ›
Geocaching-Konto unter „Sitzung“ die **Namen** der übernommenen Cookies (nie ihren Inhalt): steht da nur
`gspkauth`, hat die Anmeldeseite nicht mehr hergegeben, und die zweite Hälfte des Fixes oben läuft ins Leere.
Außerdem wirft ein Bounce die Anmeldung nicht mehr weg: `GeocachingWebAccount.handle` fragt erst `params`, ob
die Sitzung wirklich tot ist – vorher meldete die App nach jedem fehlgeschlagenen Abruf ab, und der Nutzer
meldete sich umsonst neu an. Geprüft: 147 Tests (zwei davon prüfen jetzt, dass die Meldung den Weg nennt) und
im Simulator gegen den Testserver (Sitzung zeigt „gspkauth, CGID“; ein Server, der eine dritte Zutat verlangt,
führt zu „… abgelaufen – bitte neu anmelden. (/geocache/GCB157 →302 /account/signin)“). Damit ließ sich die
Ursache dann am echten Dienst ablesen (nächster Absatz).

Ursache gefunden: `decrypt=y` und das weggeworfene `Set-Cookie` (seit 3.12.2026): Der Mitschnitt einer echten
Sitzung zeigte die Schleife im Klartext – `/geocache/GCB157?decrypt=y` →301 auf die Adresse mit Namen, die
rendert (107 kB) und mit 302 auf **sich selbst** zeigt, fünfmal, bis der Lauf aufgibt. Zwei Fehler dahinter:
(1) `decrypt=y`, von c:geo übernommen, damit ein verschlüsselter Hinweis lesbar ankommt. Angemeldet schickt
geocaching.com damit im Kreis (anonym antwortet dieselbe Adresse mit 200). Gebraucht wird der Parameter hier
gar nicht: von der Cache-Seite liest `GCWebProvider` nur `userToken`, Listing-Bilder und Galeriezahl, der
Hinweis kommt aus der GPX und wird selbst dekodiert (`ROT13.swift`). `GCWebParser.cachePageURL` hängt ihn
nicht mehr an. (2) Der Client hat bewusst keinen Cookie-Speicher – also kam nie an, was eine Umleitungsantwort
setzt, und eine Seite, die etwas setzt und auf sich selbst zeigt, sah es nie. `GCWebURLSessionClient.merging`
faltet das `Set-Cookie` einer Antwort jetzt in den nächsten Schritt des Laufs (nur innerhalb eines Laufs, nur
auf derselben Seite, nichts wird gespeichert, in der Konsole stehen nur die Namen). Welcher der beiden allein
gereicht hätte, ist nicht ausprobiert worden – das hätte weitere Läufe mit dem Konto des Nutzers gekostet.
Geprüft: 153 Tests in CacheboxCore (6 neue: Cookie übernehmen, neuer Wert ersetzt den alten, abgelaufenes
Cookie fällt weg, fremder Host bekommt nichts, Cache-Adresse ohne `decrypt`, und ein Testserver, der setzt und
auf sich selbst zeigt – ohne den Fix endet der genau wie das Gerät, sechsmal dieselbe Adresse), und einmal
gegen das echte geocaching.com im Simulator mit dem Konto des Nutzers: Cache-Seite 301 → 200 (105 kB),
Logbuch 200, 63 Antworten, keine einzige Fehlerzeile, Bilder laden. Der Mitschnitt bestätigt nebenbei (2) –
die 301 setzt `gspkauth, Culture`, der nächste Schritt geht mit 12 statt 11 Cookies hinaus. Nicht geprüft:
ob der Fehler auf dem iPhone selbst damit weg ist, iPad, VoiceOver.

HTML in den Logtexten (seit 3.12.2026, nicht in Cachebox): Auf dem Gerät standen in den Logs die rohen Tags
(„<p>Gefunden! …</p>“). Die offizielle API gibt Logtexte als Klartext heraus – deshalb zeigt Cachebox sie in
einem schlichten `EditTextField` –, die Logbuch-Seite dagegen liefert HTML, so wie der Browser es bekommt.
Jetzt liest `HTMLText` (CacheboxCore) die Tags und `RichTextView` zeichnet sie: Absätze und `<br>`, fett,
kursiv, unterstrichen, durchgestrichen, Monospace, Größen (`<font size>`, `font-size` in px/pt/em/%),
Farben und Hintergrundfarben (`<font color>`, `style="color: …"`, `#rgb`, `rgb()`, CSS-Namen), Links
(relative Adressen auf geocaching.com ergänzt), Listen mit Punkt bzw. Nummer, Zitate, `<hr>`, `<img>` als
antippbarer Hinweis („Bild“ oder sein `alt`), benannte und numerische Entities. Kein WebView je Log: 35
`WKWebView` in einer Liste wären viel zu schwer, deshalb `Text` mit `AttributedString`; die Beschreibung
bleibt beim WebView (`HTMLView`), die kann Bilder und Tabellen. Eine Farbe aus dem Log wird gegen den
Untergrund geprüft und nur so weit aufgehellt bzw. abgedunkelt, bis sie sich abhebt (`HTMLColor.readable`,
Kontrast 3,5 nach WCAG): Schwarz, das auf der weißen Seite von geocaching.com gut aussieht, bliebe im
Dunkelmodus sonst unsichtbar; steht der Text auf einer eigenen Hintergrundfarbe, gilt die als Untergrund.
Abweichungen: Cachebox kennt das Problem nicht (Klartext aus der API) und hat deshalb auch keine Vorlage;
Text ohne jedes Markup geht unangetastet durch, mit seinen eigenen Zeilenumbrüchen, und ein Text mit nur
Inline-Tags behält sie ebenfalls (erst `<p>`/`<br>`/`<li>` schalten auf HTML-Regeln, wo ein Umbruch im
Quelltext nur Leerraum ist); Bilder im Logtext werden nicht geladen, sondern als Link gezeigt (die Bilder
*zum* Log kommen ohnehin aus dem Logbuch); Tabellen werden zu Absätzen mit Abstand statt zu Spalten;
`<script>`, `<style>` und Kommentare fallen weg; die Schriftgröße ist auf das Halbe bis Dreifache begrenzt,
damit ein Log die Zeile nicht sprengt. Geprüft: 18 Tests in CacheboxCore (Absätze, `<br>`, die üblichen
Tags, Farben in allen Schreibweisen, Größen, Links, `<img>`, Listen, Überschriften, Zitat, Linie, Entities,
kaputtes Markup, `<script>`, Klartext bleibt Klartext, „5 < 6“ ist kein Tag, `readable` hebt ab und lässt
Gutes in Ruhe) und im Simulator an sechs eigens in die Liste geschriebenen Logs (Absätze, Zeilenumbrüche,
Farben samt Schwarz und gelbem Hintergrund, Größen, Listen/Zitat/Linie/Link, Klartext) in Hell und Dunkel.
Nicht geprüft: echte Logs von geocaching.com (dafür müsste wieder das Konto des Nutzers laufen), sehr lange
Logs mit vielen Tags, verschachtelte Listen, iPad, VoiceOver, echtes Gerät.

Caches um einen Punkt herum laden (seit 3.12.2026, wie Cachebox `ImportGCPosition` „Import über Position“, nur
ohne API): Cacheliste-Menü bzw. ⋯ „Caches herunterladen …“ (und im Importfenster) öffnet den Cachebox-Dialog:
Koordinaten-Knopf gelb, darunter Vom GPS / Von Karte / Ort (Ortssuche über `MKLocalSearch` statt Cachebox'
Nominatim), Radius mit −/+, Max. Caches, Titel, Owner, „veröffentlicht“ mit dem Cachebox-Knopf `X → <= → = → >=`
und Datum, Zielliste und die drei Kästchen Nur verfügbare / Keine eigenen / Keine Funde. Gesucht wird über
dieselbe Sitzung wie Logs und Pocket Queries: `GET /account/oauth/token` holt ein kurzlebiges Bearer-Token
(80 % der Laufzeit gehalten, wie c:geo), damit fragt `GET /api/proxy/web/search/v2` seitenweise (100 je Seite)
nach `origin`/`dorigin`, `sort=distance`, `ct`/`cs`, `sd`/`sa`, `ho`/`hf`, `fp`, `d`/`t`, `cn`, `hb`,
`pbd`/`pad`/`psd`+`ped` (Endpunkte und Parameternamen aus c:geo `GCWebAPI.WebApiSearch`, Apache-2.0, Commit
`5c2242e`; kein Code übernommen). Die Treffer kommen ohne Beschreibung, Hinweis, Wegpunkte und Logs – die holt
weiter „Logs aktualisieren“ beim einzelnen Cache. Geschrieben wird mit `CacheDatabase.upsert`, ein zweiter Lauf
hält also Notiz, Favorit, Fund und korrigierte Koordinaten. Abweichungen: Cachebox holt dasselbe über die
offizielle API (mit Schlüssel) und kennt den Umweg über die Webseite nicht; der Radius wird nicht serverseitig
gesetzt, sondern die nach Entfernung sortierte Liste bricht beim ersten Cache außerhalb ab; „Keine eigenen“ und
„Keine Funde“ wirken nur für Premium-Konten (steht im Dialog), Premium-Caches ohne Koordinaten werden gezählt
und übersprungen statt mit 0/0 gespeichert; kein Cachebox-Feld „Kategorie“ (es gibt keine Kategorien), keine
Typen-/Größen-/D/T-Auswahl im Dialog (die Parameter stehen in `GCCacheSearch`, die Oberfläche bietet sie noch
nicht); `properties=callernote` wird nicht mitgeschickt, weil die eigene Notiz hier nicht gelesen wird (die
Suche in c:geo fragt sie mit). Geprüft: 195 Tests in CacheboxCore (Parameter, Seitenlauf, Token einmal holen
und nach 401 erneuern, Radius-Abbruch, Premium-Zählung, Parser gegen erfundene Fixtures, dazu der ganze Weg
über echtes HTTP gegen `TinyHTTPServer`), und im Simulator gegen einen lokalen Testserver statt
geocaching.com: Vom GPS („43 Caches geladen, 43 neu, 4 nur für Premium-Mitglieder übersprungen“), Ort „Harz“
(Mittelpunkt wandert, 0 Treffer im Radius), Von Karte (übernimmt genau die Kartenmitte), Titel + Keine Funde
(genau die zwei erwarteten Treffer, zweiter Lauf meldet 0 neu), neue Liste „Karte“ wird angelegt und geöffnet,
`pbd` mit dem Tagesversatz auf der Leitung, Token nach einem Neustart neu geholt. Nicht geprüft: die echte
Suche bei geocaching.com (dafür müsste das Konto des Nutzers laufen), der Owner-Filter und die Datumswahl nur
in den Tests, nicht im Simulator, sehr große Ergebnisse (1000 Caches), Basic-Konto, iPad, VoiceOver, echtes
Gerät.

Beschreibung, Hinweis und Wegpunkte nachladen (seit 3.12.2026, nicht in Cachebox – Wunsch des Nutzers nach
dem Positions-Import): Ein Cache aus der Suche hat nur die Übersicht – keine Beschreibung, keinen Hinweis,
keine Wegpunkte, denn `api/proxy/web/search/v2` gibt sie nicht heraus. Jetzt sagt die Beschreibungs-Ansicht
das selbst: Ist keine da, steht dort der Kasten „Beschreibung fehlt noch“ samt Knopf „Jetzt nachladen“, der
dieselbe Aktualisierung startet, die bisher nur die Logs holte. Geholt wird nichts von allein, der Nutzer
tippt. Gelesen wird die Cache-Seite, die `GCWebProvider.fetch` für den `userToken` und die Listing-Bilder
ohnehin lädt – die Aktualisierung kostet also **keine** zusätzliche Anfrage, es bleibt bei zwei je Cache
(im Testlauf bestätigt: nur `/geocache/<Code>` und `/seek/geocache.logbook`). Weil die Aktualisierung jetzt
mehr holt als Logs, heißt sie überall „Cache aktualisieren“ statt „Logs aktualisieren“, und die Meldung sagt
es: „3 Logs geladen, 3 neu, dazu Beschreibung, Hinweis und 3 Wegpunkte“. Nichts wird kaputtgeschrieben:
Ein leerer Teil der Seite ersetzt keinen vorhandenen, `Listing.isEmpty` hält eine geänderte Seite davon ab,
ein gespeichertes Listing zu leeren, `CacheDatabase.upsert(_ waypoint:)` lässt eigene Wegpunkte in Ruhe, und
ein zweiter Lauf meldet nur noch „3 Logs geladen“ (nichts Neues, keine doppelten Wegpunkte).
Mit derselben Seite kommen auch die Listing-Bilder (Reiter „Spoiler“) und über das Logbuch die Logbilder –
das tat die Aktualisierung schon seit dem 3.12., der Kasten sagt es jetzt auch („zusammen mit den Logs und
den Bildern des Listings“). Im Simulator nachgestellt mit zwei Spoiler-Links auf der erfundenen Cache-Seite
und einem Bild am ersten Log: „3 Logs geladen, 3 neu, dazu Beschreibung, Hinweis und 3 Wegpunkte, 3 Bilder,
3 heruntergeladen“, beide Spoiler mit Titel im Reiter, Hinweis da.
Dabei behoben: Der Banner der letzten Aktualisierung blieb beim Wechsel auf einen anderen Cache stehen und
meldete dessen Ergebnis für den neuen Cache; `AppState.select` wirft `cacheRefresh.message`/`errorMessage`
jetzt weg, sobald ein anderer Cache gewählt wird.
Abweichungen: Cachebox holt all das über die offizielle API und kennt den Kasten nicht (dort fehlt nie etwas,
weil es keinen Import ohne Beschreibung gibt); die Beschreibung kommt als HTML in den WebView, die Wegpunkte
ohne eigene Nummerierung; „Persönliche Notiz“ und Trackables bleiben außen vor. Der Hinweis kommt von der
Seite ROT13-verschlüsselt, weil die Adresse bewusst **kein** `decrypt=y` trägt (das schickt eine angemeldete
Sitzung im Kreis, siehe oben) – dekodiert wird er mit `rot13KeepingBracketed`, denn geocaching.com lässt Text
in eckigen Klammern unverschlüsselt stehen; **nicht bewiesen** ist diese Regel an einer echten Cache-Seite,
sie steht nur in den erfundenen Fixtures (am echten Dienst nachsehen hieße wieder, das Konto des Nutzers zu
benutzen). Geprüft: 208 Tests in CacheboxCore, darunter 13 neue (beide Beschreibungen samt verschachtelter
Tags, Hinweis dekodieren, Wegpunkte mit Typ/Koordinate/Notiz, Typ aus dem Symbol, Code aus dem Präfix, Seite
ohne Listing, leeres Element, `<divx>` ist kein `<div>`, dazu ROT13 mit Klammern), und im Simulator gegen
einen lokalen Testserver statt geocaching.com: Cache ohne Beschreibung zeigt den Kasten, „Jetzt nachladen“
holt alles, die Beschreibung erscheint mit Fettdruck und Liste, die Glühbirne wird grün, der Hinweis-Dialog
zeigt „Hagre qrz qevggra Fgrva …“ und dekodiert zu „Unter dem dritten Stein von links, hinter der [Bank].“,
die Wegpunkte stehen mit Parkplatz-Notiz und Finale ohne Koordinaten in der Liste, ein zweiter Lauf ändert
nichts. Nicht geprüft: eine echte Cache-Seite (kein Konto benutzt), Premium-Caches, sehr lange Listings,
Wegpunkttabellen mit anderem Aufbau, iPad, VoiceOver, echtes Gerät.

Favoritenpunkte und ganze Liste aktualisieren (seit 3.12.2026, nicht in Cachebox – Wunsch des Nutzers):
Die Punktzahl stand bisher nur da, wo eine GPX sie mitbrachte; Caches aus **Caches herunterladen** hatten
keine. Jetzt holt Cacheliste-Menü bzw. ⋯ „Liste aktualisieren …“ sie für viele Caches auf einmal
(`ListRefresh.swift`, `ListRefreshView.swift`): Dialog im Tagesskin mit „Angezeigte“ (was Suche und Filter
übrig lassen) oder „Ganze Liste“, Zahl der Caches und geschätzter Dauer (1,5 s je Cache), danach Balken,
„12 von 27“, der Cache in Arbeit und die Restzeit aus dem bisherigen Tempo; „Abbruch“ hält nach dem Cache in
Arbeit an, Geholtes bleibt gespeichert. Gelesen wird **eine** Seite je Cache (`GCWebProvider.fetchPage`, ohne
Logbuch – ein Lauf über 300 Caches kostete sonst 600 Anfragen für Logs, die keiner wollte), mit 250 ms Pause
dazwischen und strikt nacheinander; ein Lauf stoppt bei abgelaufener Sitzung, 403, 429 oder fünf Fehlern
hintereinander, Premium-Caches werden gezählt und übersprungen. Gespeichert wird alles, was auf der Seite
steht – das war die Bedingung des Nutzers, nie wegen einer zweiten Angabe noch einmal anfragen zu müssen:
`GCWebParser.Overview` (`GCWebOverview.swift`) liest Name, Typ, Größe, D/T, Owner, Versteckdatum,
Favoritenpunkte, deaktiviert/archiviert, gefunden, Koordinaten samt der auf geocaching.com korrigierten und
die dortige persönliche Notiz; Beschreibung, Hinweis, Wegpunkte und Spoilerbilder kommen wie bisher aus
`Listing`. Die Marken sind die Element-IDs und Dateinamen von geocaching.com aus c:geo `GCConstants`
(Apache-2.0, Commit `5c2242e`; kein Code übernommen) statt der sichtbaren Wörter, weil die Seite in der
Sprache des Kontos kommt. Dazu Filter „Favoritenpunkte: mindestens …“ (Stufen 1…500, `CacheFilter`) und die
Sortierung nach Favoritenpunkten gab es schon. Nichts vom Nutzer geht verloren: jedes Feld von `Overview` ist
optional, was die Seite nicht hergab, wird nicht geschrieben; `upsert` behält Notiz, Favoritenmarke, Fund und
korrigierte Koordinaten; eigene Wegpunkte bleiben; die Notiz von geocaching.com füllt nur eine leere.
Abweichungen: Cachebox aktualisiert eine Liste über die offizielle API in Paketen zu 50 GC-Codes – ohne
Schlüssel gibt es keine Sammelabfrage (c:geo hat auch keine), deshalb eine Anfrage je Cache; Trackables
(die Seite nennt nur die guid), Attribute (kommen mit GPX und Suche) und der eigene Favoritenpunkt werden
bewusst nicht gelesen; Logs und Bilddateien bleiben beim einzelnen „Cache aktualisieren“; kein Lauf im
Hintergrund. Dabei behoben: `favorite-value` steht auf der Seite mit Nullbreiten-Leerzeichen, geschrieben als
Entity `&#8203;142&#8203;` – der Regex nach c:geo-Art (`\D*(\d+)\D*`) griff dann nicht, weil die Ziffern der
Entity das `\D*` brechen; jetzt wird der Inhalt des Spans genommen, durch `plainText` geschickt und auf
Ziffern reduziert. Ebenfalls behoben: „Fertig“ schloss den Dialog nur, beim nächsten Öffnen stand noch das
Ergebnis des letzten Laufs da (`ListRefresh.clear`). Geprüft: 222 Tests in CacheboxCore (12 neue zum
Overview-Parser, darunter die Punktzahl in allen vier Schreibweisen samt Tausenderpunkt), und im Simulator
gegen einen lokalen Testserver statt geocaching.com: Lauf über 301 Caches (genau 301 Anfragen
`/geocache/…`, keine einzige ans Logbuch), Lauf über die 27 angezeigten („27 Caches geladen, 27 geändert“),
Punktzahlen in der Datenbank und in den Zeilen (x399, x383 …), Sortierung nach Favoritenpunkten, Filter
„mindestens 300“ zeigt die erwarteten 10 von 301, Abbruch nach 5 Sekunden („39 von 301 Caches geladen,
12 geändert, abgebrochen“), Dialog danach wieder im Startzustand. Nicht geprüft: echte Cache-Seiten von
geocaching.com (dafür müsste das Konto des Nutzers laufen – die Marken des Overview-Parsers sind also nur
gegen erfundene Fixtures belegt), eine Liste mit mehreren tausend Caches (Dauer, Akku), Verhalten bei
Ratelimit und Netzabriss unterwegs, iPad, VoiceOver, echtes Gerät.

Log schreiben, speichern und hochladen (seit 4.12.2026, Ablauf wie Cachebox, Upload wie c:geo): Das Menü des
Werkzeug-Knopfs (und ⋯ in der Entwurfsliste) bietet für den gewählten Cache die Logtypen an – Gefunden,
Nicht gefunden, Wartung nötig, Notiz, dazu Aktiviert/Deaktiviert/Wartung durchgeführt, wenn der Cache dem
angemeldeten Konto gehört (Cachebox `EditDraft`, Owner-Logtypen). Der Editor (`LogEditor.swift`) ist der
Tagesskin-Dialog mit Typ, Datum, Fundzahl, Favoritenpunkt (nur Premium) und Logtext; unten stehen wie in
Cachebox **Speichern** (bleibt als Entwurf liegen) und **Hochladen** (speichert und schickt gleich los) –
Cachebox heißt das `OK` / `GCLog`. Der Schnell-Entwurf (Zusatzknopf im Slider, Cachebox `ShowQuickDraft`)
legt mit einem Tipp „Gefunden“ oder „Nicht gefunden“ ohne Text an. Die Entwürfe liegen in einer eigenen
Datenbank (`Documents/Drafts.db3`, `DraftDatabase.swift`, Schema 1 – Cachebox hat dafür ebenfalls eine
eigene Datei, Tabelle `Fieldnotes`) und überleben alles; die Liste (`LogDraftsView.swift`) zeigt Typ-Icon,
Uhr (wartet) bzw. Wolke (hochgeladen), Herz beim Favoritenpunkt, Cache, Datum und Text, das Zeilenmenü
bietet Bearbeiten, Hochladen, Als (nicht) hochgeladen markieren, Log im Browser öffnen, Cache wählen,
Löschen. Ein Fund zählt wie in Cachebox: die Fundzahl des neuen Logs ist `drafts.foundCount + 1`, solange
der Cache noch nicht gefunden ist, der Cache wird beim Speichern als gefunden markiert und beim Löschen des
Entwurfs wieder zurückgesetzt.
Hochgeladen wird über dieselbe Sitzung wie Logs, Bilder und Pocket Queries: `GET /api/auth/csrf` holt das
Token, dann geht `POST /api/live/v1/trpc/web.logs.createGeocacheLog?batch=1` mit `CSRF-Token`-Kopf und dem
tRPC-Rumpf hinaus, die Antwort nennt den `logReferenceCode` (`GL…`); Endpunkte, Parameter und die Logtyp-IDs
aus c:geo `GCLogAPI`/`GCWebAPI` (Apache-2.0, Commit `5c2242e`; kein Code übernommen). Das gepostete Log wird
gleich in die Listendatenbank geschrieben (`mergeLogs`), steht also sofort beim Cache. Abweichungen:
Cachebox lädt über die offizielle API (`POST /v1/logs`, mit Schlüssel) und kennt den Umweg über die Webseite
nicht; **Entwürfe selbst lassen sich nicht hochladen** – Cachebox benutzt dafür `POST /v1/logdrafts`, die
Webseite hat nichts Entsprechendes und c:geo auch nicht, deshalb gibt es stattdessen „Als Datei exportieren“
(`geocache_visits.txt` mit BOM im Garmin-Format wie Cachebox `createGeoCacheVisits`, das geocaching.com
unter „Drafts › Upload“ selbst einliest). Weiter: das Datum geht als **12:00 UTC des gewählten Tages**
hinaus, damit ein spät abends geschriebenes Log nicht auf den Vortag rutscht (Cachebox und c:geo schicken
die Ortszeit); der Favoritenpunkt wird nur für Premium-Konten mitgeschickt (wie c:geo); kein Loggen von
Trackables, keine Bilder zum Log (die Endpunkte stehen als Kommentar in `GCWebLog.swift`), kein
Logtyp-Abgleich mit der Seite vor dem Senden (`availableLogTypes` ist gebaut, der Editor nimmt die Liste
aus `LogType.userTypes`), kein Hintergrundlauf; ein Log ohne Text wird schon in der App abgewiesen
(`GCWebError.logIncomplete`, es geht keine Anfrage hinaus), geocaching.com nähme es ohnehin nicht an.
Geprüft: 252 Tests im Paket, darunter 34 neue (Logtyp-IDs hin und zurück, Datum 12:00 UTC auch bei Morgen-
und Abend-Eingabe, Rumpf im Batch-Wrapper, Basic-Konto ohne `usedFavoritePoint`, CSRF-Parser, Logtypen von
der Seite, Antwort mit `GL…`, abgelehntes Log, Antwort anderer Form stoppt, Entwurfs-Datenbank mit Anlegen/
Ändern/Löschen/Markieren, Feldnotiz-Zeile mit Anführungszeichen, dazu der ganze Weg über echtes HTTP gegen
`TinyHTTPServer` mit Cookie-, Bearer- und CSRF-Prüfung), und im Simulator der ganze Weg gegen einen lokalen
Testserver statt geocaching.com: Log schreiben und nur speichern (keine einzige Anfrage), aus dem Zeilenmenü
hochladen („Log für GCB157 hochgeladen“, Uhr wird Wolke, Log steht beim Cache mit `GL01001`),
Schnell-Entwurf aus dem Slider (Fundzahl #1, Cache wird gefunden, Zähler auf 1), leerer Entwurf wird vor der
Anfrage abgewiesen, Bearbeiten mit Text und Favoritenpunkt, „Logs hochladen“ (`usedFavoritePoint` kommt als
`true` an), als nicht hochgeladen markieren, Export als `geocache_visits.txt` (BOM, eine Zeile, nur die
wartenden). Nicht geprüft: das echte geocaching.com (dafür müsste das Konto des Nutzers ein Log schreiben –
das ist nicht geschehen, die Endpunkte sind also nur gegen den Testserver belegt), ein abgelehntes Log am
echten Dienst (schon geloggt, Typ nicht erlaubt, keine Favoritenpunkte mehr), Event- und Webcam-Caches,
sehr lange Logtexte, iPad, VoiceOver, echtes Gerät.

Datenbestand für den Geräteabgleich (seit 9.12.2026, Schritt 1 von „Sync über iPhone/iPad/Mac"; nicht in
Cachebox, das keinen Abgleich kennt): Was der Nutzer selbst sagt, liegt nicht mehr in der Liste, sondern in
`Documents/UserData.db3` – Notiz, Fund, Favorit, korrigierte Koordinaten, ein Feld für die Lösung (noch ohne
Oberfläche), die eigenen Wegpunkte und geräteübergreifende Einstellungen. Das behebt schon ohne Cloud zwei
Fehler: Derselbe Cache in zwei Listen hatte zwei Notizen, und das Löschen einer Liste nahm die eigene Arbeit
mit. Der Rest (Listing, Logs, Attribute, Bilder) bleibt in der Liste, weil geocaching.com ihn wieder hergibt,
und wird nie abgeglichen. Gelesen wird beides in einer Abfrage: `CacheDatabase` hängt die Nutzerdatenbank als
`userdata` an, `COALESCE(u.found, c.found)` lässt die Aussage des Nutzers über die des Imports gewinnen,
`waypoints` vereinigt beide Tabellen, und ein eigener Wegpunkt verdeckt den gleichnamigen des Listings (das tat
vorher `WHERE user_created = 0` im Upsert). Drei Dinge, die sich später nicht nachrüsten lassen, sind jetzt
drin: **Identität** – eigene Wegpunkte und Entwürfe haben eine UUID statt des hochgezählten Codes (`C0`) bzw.
der Zeilennummer, die zwei Geräte beide vergeben würden; **Grabsteine** – Löschen setzt `deleted_at`, statt die
Zeile zu entfernen, sonst spielt das andere Gerät den Wegpunkt beim nächsten Abgleich wieder ein; **Stempel je
Feld** – `SyncStamp` ist eine hybride logische Uhr, keine Wanduhr (ein Gerät mit falsch gestellter Uhr würde
sonst jeden Konflikt gewinnen oder nie einen), und `CacheUserData.merged` entscheidet Feld für Feld, so dass
eine auf dem iPhone geschriebene Notiz und ein auf dem iPad gesetzter Fund beide überleben. Die Migration läuft
bei jedem Start über die Listen, die ihr Flag noch nicht tragen (eine aus einem Backup wird so mitgenommen),
nimmt nur echte Aussagen mit (eine leere Notiz oder „nicht gefunden" ist keine) und lässt bei demselben Cache
in zwei Listen die zuletzt geänderte gewinnen. **Es gibt noch keinen Transport** – `pendingChanges` sammelt,
was zu senden wäre, `apply` nimmt entgegen, dazwischen ist nichts; CloudKit über `CKSyncEngine` ist als
nächster Schritt vorgesehen. Geprüft: 276 Tests im Paket, davon 24 neue (Uhr geht bei zurückgestellter
Gerätezeit nicht rückwärts und übersteht den Neustart, die Textform sortiert wie die Stempel, zwei Geräte ändern
verschiedene Felder desselben Caches und beides bleibt, der ältere Wert gewinnt auch dann nicht, wenn er später
ankommt, eine Löschung reist und wird von einer älteren Kopie nicht rückgängig gemacht, eine neuere Änderung
holt sie dagegen zurück, Empfangenes landet nicht im Ausgang, ein veralteter Stempel räumt den Ausgang nicht,
Migration aus zwei Listen ohne doppelte Wegpunkte, Entwürfe von Schema 1), und im Simulator der ganze Weg mit
einer von Hand gebauten Liste im alten Format: Migration beim Start (Notiz, Fund, Favorit und korrigierte
Koordinaten in der neuen Datei, Wegpunkte mit UUID heraus aus der Liste, Listing-Wegpunkt blieb), die Liste zeigt
Fund und Favorit aus der neuen Quelle, der Multi zählt beide Wegpunkte, die Detailansicht zeigt „Station 1 ·
Start · eigener" neben dem Parkplatz aus dem Listing, Löschen hinterlässt den Grabstein und aktualisiert den
Ausgang. Nicht geprüft: echtes Gerät, iPad, VoiceOver, die Dauer der Migration bei einer Liste mit tausenden
Caches, und der Abgleich selbst – es gibt noch keinen.

Abgleich über iCloud (seit 9.12.2026, Schritt 2 von „Sync über iPhone/iPad/Mac"; nicht in Cachebox):
`CKSyncEngine` (iOS 17) trägt das, was Schritt 1 vorbereitet hat, in die **private** iCloud-Datenbank des
Nutzers – Mehr › Einstellungen › Abgleich über iCloud, im Auslieferungszustand aus. Die Engine hält
Change-Tokens, Wiederholungen, Bündelung und Back-off; was entschieden wird, bleibt in `UserDatabase`,
also ohne Netz prüfbar. Der Ausgang ist die eigene `pending`-Tabelle und nicht die Liste der Engine: die
liegt in einem Blob, der bei einer Neuinstallation weg ist, unsere steht neben den Daten, von denen sie
redet. Fehlt der Engine-Stand, geht einmal alles hoch (`markEverythingPending`). Jedes Feld trägt seinen
Stempel **im** Record mit – CloudKit gibt ganze Records heraus, und ohne die Stempel könnte die
Gegenseite nur fragen „welcher Record ist neuer" und würde die Notiz wegwerfen, die das andere Gerät eine
Minute nach dem Fund geschrieben hat. Was der Server zuletzt über einen Record sagte, steht in
`cloud_records` (Schema 2 der Nutzerdatenbank): ohne diese Systemfelder käme jedes zweite Speichern
desselben Dings als Konflikt zurück. Kommt doch einer (`serverRecordChanged`), wird die Fassung des
Servers feldweise eingemischt und auf seinem Record neu gesendet. Abmelden, Kontowechsel oder eine
gelöschte Zone werfen nur das Wissen über den Server weg (`forgetCloudState`), nie die Daten des Nutzers.
Nichts von den Caches geht hoch – kein Listing, keine Logs, keine Bilder, nur was der Nutzer selbst gesagt
hat. Das Entitlement steht in `App/iCacheBox.entitlements` (iCloud mit Container
`iCloud.de.longri.icachebox` – der Name steht **nur** dort, `CKContainer.default()` nimmt ihn sich –, dazu
Push für die stillen Weckrufe der Engine), und der Container ist am 9.12.2026 angelegt worden: das Profil
`iOS Team Provisioning Profile: de.longri.icachebox` (Team F2US4NE4MH, 365 Tage) führt
`com.apple.developer.icloud-container-identifiers`, `icloud-services` und `aps-environment`, der
Gerätebuild signiert damit durch. Weil ein CloudKit-Container **nie wieder gelöscht werden kann**, heißt
die App seit demselben Tag `de.longri.icachebox` statt `de.cachebox.prototype` – ein Name, der bleiben
kann. Die Umbenennung macht die App für iOS zu einer **neuen** App: eigener Dateibereich (Listen, Karten,
Bilder, `UserData.db3`), eigener Schlüsselbund-Zugriff (die Anmeldung bei geocaching.com muss einmal neu
gemacht werden, die Service-Namen `de.team-cachebox.icachebox.geocaching` bleiben, nur die Access-Group
wandert mit der App-ID), eigene Standort- und Mitteilungsfreigabe; eine installierte alte Fassung bleibt
daneben stehen und muss von Hand gelöscht werden. Geprüft: 292 Tests
im Paket, davon 16 neue (alle Felder hin und zurück, ein nie gesetztes Feld bleibt ungesetzt, eine
zurückgenommene Korrektur reist als Stempel ohne Wert, ein Wert ohne Stempel wird verworfen, Wegpunkt
samt UUID und Grabstein, unbekannter Record-Typ wird in Ruhe gelassen, Systemfelder behalten die
Record-Identität, ein Upload wird darauf gebaut, ein Record-Name findet seine Tabelle allein, **zwei
Geräte treffen sich durch echte CKRecords hindurch und behalten beide Felder**, Empfangenes geht nicht
zurück, eine Löschung vom Server räumt auch die Systemfelder, der Ausgang wird nach Record-Name geleert
und nur mit passendem Stempel, Abmelden behält Daten und Uhr), und im Simulator die Oberfläche:
Abschnitt da, Schalter an, „Stand: Nicht bei iCloud angemeldet", „4 Änderungen noch nicht übertragen"
(genau die vier `pending`-Zeilen der Migration), „Jetzt abgleichen" ohne Absturz. Auf dem iPhone 15 Plus
des Nutzers läuft bis hierher alles: Einschalten meldet „Container iCloud.de.longri.icachebox, Konto da",
„Zone UserData wird angelegt", „kein Stand vom Server, alles wird einmal hochgeladen", „bereit, 0 offen" –
das Entitlement greift also auf echter Hardware und der Erstlauf-Pfad stimmt. Am 10.12.2026 ist dort
auch das Hochladen gelaufen: eine importierte Liste mit vier Caches, an denen etwas vom Nutzer stand,
ging nach der Migration als vier Records hinaus – „geht hoch: GC7KKKH, GCB7A67, GC8BYR6, GCAP62Y",
danach „gesendet:" mit denselben vier, also vom Server angenommen (Records in einer Zone, die es nicht
gibt, würde CloudKit ablehnen – die Zone steht damit mit). Am selben Tag auch die Gegenrichtung, und
zwar ohne zweites Gerät: die App wurde vom iPhone gelöscht und neu installiert, womit die
Nutzerdatenbank leer war („Abgleich aus, Datenbank da, 0 offen"). Nach dem Einschalten kamen alle vier
Records zurück, und die vom Gerät geholte `UserData.db3` zeigt sie auch wirklich geschrieben – vier
Caches als gefunden, `pending` leer (Empfangenes geht nicht zurück), vier Zeilen in `cloud_records`
(die Systemfelder des Servers sind gemerkt), und die Stempel tragen die Geräte-ID der **alten**
Installation: ein Wert behält seinen Erzeuger, auch wenn das Gerät sich neu kennenlernt.
Am 10.12.2026 kam das iPad mini dazu (der Entwicklermodus musste dort erst eingeschaltet werden;
im Profil des Teams stand es schon): Einschalten des Abgleichs, und alle vier Records waren da –
dieselben vier Caches als gefunden, `pending` leer, vier Zeilen in `cloud_records`, und die Stempel
tragen weiterhin die Geräte-ID des iPhones, von dem die Aussagen stammen. **Zwei echte Geräte halten
damit denselben Bestand.** Am selben Abend dann der Fall, für den die
Stempel je Feld überhaupt gebaut sind: dieselbe Liste auf beiden Geräten, am Cache GC8BYR6 eine Notiz
vom iPhone und der Favorit vom iPad. Danach steht auf **beiden** Geräten dasselbe – Notiz „Test" mit
dem Stempel `…-8953e3d56acd` (iPhone), Favorit mit `…-1cc9ff5e020e` (iPad). Zwei Urheber, ein Record,
nichts überschrieben. Dazu lief beim Import auf beiden Geräten der Konfliktpfad zum ersten Mal in echt
(vier `serverRecordChanged` hintereinander, zusammengeführt und neu gesendet) – und er beruhigt sich,
kein Ping-Pong zwischen den Geräten.

**Dabei gefunden: die App hat sich nie für stille Mitteilungen angemeldet.** `CKSyncEngine` legt ihre
Subscription selbst an, aber ohne `registerForRemoteNotifications` und `remote-notification` in den
Hintergrundmodi kommt kein Weckruf an; ein Gerät holte also nur, wenn es selbst etwas tat. Mit einem
Gerät allein sieht das genau wie ein funktionierender Abgleich aus – erst zwei nebeneinander zeigten
es: Das iPhone schrieb Notiz und Favorit, beides lag auf dem Server, das iPad fragte nie. Beides ist
nachgerüstet, Erfolg und Misserfolg der Anmeldung stehen im Log („für stille Mitteilungen angemeldet
(32 Byte Token)"). Danach kam die Änderung des iPads beim iPhone an, ohne dass dort jemand etwas
angestoßen hätte.

**Dabei ebenfalls gefunden – vom Nutzer, nicht durch Nachsehen in der Datenbank:** Was ankam, wurde
geschrieben und blieb unsichtbar. `receive()` setzte nur `lastSync`; Liste, Leiste und Detailansicht
behalten aber, was sie beim Aufbau gelesen haben. Fund, Favorit und Notiz stehen alle in den Zeilen
der Liste, der Abgleich lieferte also vollständig und zeigte am letzten Zentimeter nichts. `CloudSync`
ruft jetzt nach jedem geschriebenen Satz `onRemoteChange` auf, und `AppState` tut daraufhin dieselben
drei Dinge wie jeder andere Schreibweg: `loadCaches()`, `refreshSelection()`, `waypointRevision += 1`.
Danach erscheint eine Änderung des einen Geräts auf dem anderen, ohne dass dort jemand etwas antippt
(am 10.12.2026 so beobachtet); auch eine **zurückgenommene** Favoritenmarkierung reist richtig, beide
Datenbanken standen hinterher zeichengleich.

**Nicht geklärt ist dagegen**, warum „Jetzt abgleichen" die Daten vorher nicht fand: `fetchChanges()`
lief sauber durch und kam leer zurück, obwohl auf dem Server Neueres lag; erst „Von vorn abgleichen"
holte es. Verdacht: Ohne Push-Registrierung kam auch die Subscription der Engine nicht zustande, und
der Change-Token blieb stehen. Nachgewiesen ist das nicht – seit der Nachrüstung ist der Fall nicht
wieder aufgetreten. Im Simulator geht davon gar nichts: dort wird
ad-hoc signiert und `CODE_SIGNING_ALLOWED` ist aus, die App trägt also keine Entitlements (nachgesehen:
der Gerätebuild hat sie, der Simulator-Build nicht), und ein iCloud-Konto ist dort ohnehin nicht
angemeldet. Ebenfalls offen: die stillen Push-Nachrichten, das erste Hochladen eines großen Datenbestands,
Verhalten bei vollem iCloud-Speicher, iPad, VoiceOver. Für die erste echte Runde gut zu wissen:
`CKSyncEngine` legt die Record-Typen im Development-Umfeld beim ersten Speichern selbst an; in Production
müssen sie später über die CloudKit-Konsole freigegeben werden.

Dabei gefunden und behoben (10.12.2026): Der erste echte Download kam an und wurde dann **still
weggeworfen** – „cannot start a transaction within a transaction". `CloudSync.receive` legt eine
Transaktion um die ganze Ladung, damit ein Fehler in der Mitte nichts halb Geschriebenes hinterlässt,
und jedes `apply` bringt seine eigene mit; SQLite kennt keine verschachtelten Transaktionen. Der
Change-Token der Engine war da schon weiter, diese vier Records wären also nie wiedergekommen – ohne
Absturz und ohne ein Wort in der Oberfläche. `SQLiteConnection.transaction` nimmt jetzt einen
`SAVEPOINT`, wenn schon eine Transaktion läuft; die äußerste schließt für alle ab, ein Fehler innen
nimmt nur seinen eigenen Teil zurück. Zwei Tests dagegen (beide scheitern am alten Code, mit genau der
Meldung vom Gerät). Dazu hat `reset()` endlich einen Knopf bekommen – Mehr › Einstellungen › Abgleich
über iCloud › „Von vorn abgleichen" –, der nur das Wissen über den Server wegwirft und alles neu holt;
die Methode gab es seit dem 9.12.2026, erreichbar war sie nicht. So kam die verlorene Ladung zurück.

Was die App in die Konsole sagt (seit 9.12.2026): `CloudSync.log` schreibt jede Station des Abgleichs mit
`print` – beim Start eine Zeile, ob der Abgleich an oder aus ist (sie allein unterscheidet „der Nutzer hat
ihn nie eingeschaltet" von „er ist an und bleibt still", was von außen gleich aussieht), dann Container
und Konto, die Zone und ihre Bestätigung durch den Server, was hochgeht und was ankommt, Konflikte,
abgelehnte Records mit Fehlercode. Nur Record-Namen (GC-Codes, Wegpunkt-UUIDs, Einstellungsschlüssel) und
Zahlen, nie der Inhalt einer Notiz. Gelesen wird das auf einem angeschlossenen Gerät mit
`xcrun devicectl device process launch --device <UDID> --console --terminate-existing de.longri.icachebox`;
`log stream --device-name` gibt es in heutigem macOS nicht mehr. Dafür bittet `iCacheBoxApp.init` um
Zeilenpufferung (`setvbuf(stdout, nil, _IOLBF, 0)`): an einer Konsole ist stdout eine Pipe, die C-Bibliothek
puffert dann in Blöcken von Kilobytes, und kurze Diagnosezeilen bleiben minutenlang darin stehen – beim
ersten Versuch kam deshalb keine einzige an und beim Beenden der App waren sie ganz weg.

Rückmeldung auf den Finger (seit 10.12.2026, nicht in Cachebox): Die Stand-Zeile unter „Abgleich über
iCloud" blitzt grün auf, sobald ein Lauf etwas abgeschlossen hat, und Knöpfe auf allen Cachebox-Seiten
geben einen Stoß und dimmen, solange der Finger liegt. Das Blitzen hängt an einem Zähler in `CloudSync`
(`pulse`, erhöht bei „von Hand fertig", nach `start()` und nach jedem empfangenen Satz), nicht an
`lastSync` – „Von vorn abgleichen" setzt keine neue Abgleichzeit und wäre sonst stumm geblieben.
Schnell herein (0,1 s), langsam heraus (0,65 s): ein symmetrisches Blinken wirkt hektisch.
**Dabei gefunden: die Haptik hat nie funktioniert, in keiner Taste.** Erst hieß es „zu schwach", und die
Stärke wurde erhöht – falsch geraten, es kam gar nichts an. Gemessen statt vermutet: Die App schrieb
mit, ob der Knopf-Stil gebaut wird und wie oft ein Stoß ausgelöst wurde; heraus kam „Stil gebaut: ja,
Stöße: 0" bei zehn Drücken. `makeBody` eines `ButtonStyle` ist kein View-Body – SwiftUI ruft es um jeden
Druck neu auf, ein dort geschriebenes `onChange` ist jedes Mal ein neuer Handler ohne Vorzustand und
schweigt für immer. Genau daran scheiterte zuerst `sensoryFeedback`; die Ursache war richtig vermutet
und dann mit `onChange` wortwörtlich wiederholt. Der Inhalt sitzt jetzt in einer eigenen View
(`CacheboxTapStyle.Pressable`), die ihre Identität über die Neuaufbauten behält. Zweiter, unabhängiger
Fehler: Die fünf Hauptknöpfe lösten Haptik nur im Langdruck-Zweig aus, ein normaler Tipp hat seit jeher
nicht geantwortet. Ausgelöst wird über `UIImpactFeedbackGenerator` (`CacheboxHaptics`), nicht über
SwiftUI. Der Stil hängt an `cacheboxPage()`, gilt also für die grünen Seiten, nicht für jeden Knopf der
App – global gesetzt hätte er jedem Standardknopf sein Aussehen genommen.
Methodisch gelernt: Die Konsole über `devicectl --console` ist als Zeuge untauglich, die Verbindung
bricht nach Minuten ab („The connection was invalidated"), und alles danach ist verloren – ein erster
Mitschnitt mit null Haptik-Zeilen führte deshalb zu dem falschen Schluss, der Code laufe nicht. Eine
Diagnose mit eigenem Schalter kann außerdem selbst der Grund für ihr Schweigen sein. Belastbar war erst
eine Zähldatei im Dokumentordner, die `devicectl device copy from` jederzeit holt.
Stärke einstellbar (Mehr › Einstellungen › Rückmeldung › „Haptik der Knöpfe"): Aus, Niedrig, Mittel,
Stark; die Wahl löst gleich einen Stoß dieser Stärke aus, sonst wählt man blind. Der Picker hing zuerst
an einem selbstgebauten Binding auf UserDefaults – das schreibt den Wert, sagt SwiftUI aber nichts, die
Zeile wurde nie neu gebaut und zeigte weiter „Mittel". Jetzt `@AppStorage`.
Der Weg über `ButtonStyle` war von Anfang an der falsche und hat vier Runden gekostet: Er beobachtet
einen Druck (`isPressed`), und dieser Druck kommt in einer `List` nie an – gemessen mit einer
`print`-Zeile und `simctl launch --console-pty`, wo die Konsole anders als bei `devicectl` nicht
abreißt: Ein Tipp auf eine Listenzeile ergab **null** Zeilen, während die Menüs, die ihren Stil direkt
am Knopf tragen, antworteten. Weder ein anderer Auslöser (`onChange` → `onAppear`-Overlay) noch eine
andere Reihenfolge der Modifier half. `CacheboxTapStyle` ist deshalb jetzt ein `PrimitiveButtonStyle`:
Er fasst die Aktion selbst an (`configuration.trigger()`), statt auf einen Druck zu warten – das Einzige,
was sicher läuft. Gemessen: fünf Tipps über Hauptknopf, Menü, Untermenü, Dialog und Listenzeile ergaben
genau fünf Stöße, keiner doppelt (die Spezialstile `CacheboxRowStyle` und `CacheboxButtonStyle` tragen
ihre eigene Erkennung über ein `onAppear`-Overlay und kommen sich damit nicht ins Gehege).
Die Zeilen auf „Mehr" sind `NavigationLink`s und damit gar keine Knöpfe – kein Stil erreicht sie. Eine
Geste darüberzulegen ist keine Lösung: ausprobiert, und die Zeilen gingen überhaupt nicht mehr auf, weil
die Geste die Navigation verschluckte (im Simulator gesehen, bevor es ausgeliefert wurde). Der Stoß
hängt dort am Erscheinen der Zielseite (`cacheboxArrival`).
Stumm blieben außerdem drei Ecken, jede aus eigenem Grund: der Zurück-Pfeil im Untermenü trug
`.buttonStyle(.plain)`, die Dialogknöpfe (Parkplatz, „Abbruch") tragen `CacheboxButtonStyle`, und eine
Wischgeste über einen Hauptknopf ist gar kein Knopfdruck – sie führt eine Funktion aus, ohne je durch
einen Button zu laufen. Statt das Muster in jedem Stil zu wiederholen (und dabei jedes Mal einen zu
vergessen), liegt es jetzt in `CacheboxPressed`, in das jeder Cachebox-Stil seinen Inhalt wickelt;
ein ausgegrauter Menüeintrag bleibt still.
Geprüft auf dem iPhone 15 Plus: zehn Drücke, zehn ausgelöste Stöße, vom Nutzer als spürbar bestätigt;
vorher null bei zehn Drücken. Im Simulator geprüft: alle vier Stufen im Menü, „Stark" bleibt in der
Zeile stehen, nach dem Beenden steht `haptics.strength = heavy` in den Einstellungen; die getauschten
Stile ändern nichts am Aussehen (Menü, Untermenü mit schwarzem Zurück-Pfeil, Parkplatz-Dialog mit
„Abbruch"). Zwei Stellen sind gar keine Knöpfe und haben ihren Stoß deshalb direkt: eine Zeile der Cacheliste
(`onTapGesture`) und die Auswahl eines Caches auf der Karte (`mapView(_:didSelect:)` – das ist MapKit,
da ist kein SwiftUI im Spiel). Beim Marker ist nachgesehen, dass die App nirgends selbst eine Annotation
auswählt außer beim Tipp neben ein Symbol, sonst käme ein Stoß ohne Fingerdruck.
Nicht geprüft: Knöpfe außerhalb der Cachebox-Seiten, Menüs und Dialoge (Kompass, Detailansicht
– dort greift der Stil nur, wo `cacheboxPage`/`cacheboxListRow` oder einer der Spezialstile gesetzt ist;
global gesetzt nähme ein eigener Stil jedem Systemknopf sein Aussehen), das grüne Aufblitzen am Gerät
(nur im Code belegt), ob sich die vier Stufen
in der Hand wirklich unterscheiden (der Simulator hat keine Taptic Engine), iPad (hat ebenfalls keine,
dort wirken nur Dimmen und Blitzen), Verhalten bei abgeschalteter Systemhaptik oder im
Energiesparmodus, VoiceOver.

Schnellzugriffe einstellen (seit 11.12.2026, wie Cachebox `SettingsItem_QuickButton`): Mehr › Schnellzugriffe war
bis hierher eine Platzhalterseite; jetzt wählt der Nutzer dort, welche Zusatzknöpfe über dem Slider stehen und in
welcher Reihenfolge. Oben zeigt die Seite die Leiste so, wie sie beim Herunterziehen aussieht (`QuickButtonRow`
mit `isPreview`, keine Taps, nichts ausgegraut), darunter die gewählten Knöpfe mit je zwei Pfeilen und einem roten
Minus, dann die übrigen zum Anhängen, zuletzt „Cachebox-Grundbelegung“. Zur Wahl stehen die acht Knöpfe der
Cachebox-Grundbelegung und dazu Cacheliste, Beschreibung, Karte, Kompass, Entwürfe, Wegpunkt hinzufügen, Filter,
Parkplatz, Taschenlampe, Logs hochladen, Tracks, Trackables, Solver 2, Foto, Video und Sprachnotiz; was es noch
nicht gibt, steht mit „noch nicht gebaut“ dabei. Dafür drei neue `MainAction`s – `filter` (zeigt erst die
Cacheliste, weil das Filter-Sheet zu ihr gehört), `addWaypoint` und `uploadDrafts` –, die nur als Zusatzknopf
auftauchen; die Menüs erreichen dieselben Stellen über ihre eigenen Einträge. Die fehlenden Icons sind aus
Cachebox' `UI_IconPack.spp.atlas` geschnitten (48 × 48, als @2x abgelegt wie die vorhandenen; das Verfahren gegen
`hintIcon` gegengeprüft, das schon im Katalog lag). `QuickButton`, `QuickButtonSettings` und `QuickButtonRow`
liegen jetzt in `QuickButtons.swift` statt im Slider. Abweichungen: Cachebox hat eine Liste mit vier Knöpfen
daneben (hoch, runter, löschen, hinzufügen) und muss erst eine Zeile auswählen – hier trägt jede Zeile ihre
eigenen Knöpfe und die Hinzufügbaren stehen als eigene Gruppe darunter statt in einem Menü; Cachebox speichert
die Ordinale seines `Action`-Enums ("1,15,14,19,12,23,2,13"), hier stehen die Namen in der Einstellung, damit
eine neue Aktion niemandem die Belegung verschiebt; der letzte Knopf lässt sich nicht entfernen (eine leere
Leiste wäre nur ein grünes Band); was zur Wahl steht, filtert der Funktionsumfang (Cachebox bietet immer alles).
Dabei gelernt: `.disabled` grau färben muss die Seite selbst – `CacheboxTapStyle` ist ein `PrimitiveButtonStyle`,
und so einer wird von SwiftUI nicht gedimmt; der Reset-Knopf und das Minus der letzten Zeile sahen sonst
benutzbar aus und taten nichts. Im Simulator geprüft (Grundbelegung sichtbar, Karte hinzufügen und als Knopf
auslösen – die Karte kommt –, Hinweis nach vorn schieben, Spoiler entfernen, Neustart behält die Wahl, bis auf
einen Knopf leeren – das Minus wird grau –, Expert zeigt die ganze Liste, Grundbelegung setzt zurück und der
Knopf wird grau, Vorschau und Leiste gleichen sich). Nicht geprüft: echtes Gerät, iPad, VoiceOver, Querformat,
sehr viele Knöpfe (die Leiste scrollt dann), Haptik der neuen Knöpfe in der Hand.
Anleitung um „Die Zusatzknöpfe selbst wählen“ samt Screenshot (`schnellzugriffe.png`) ergänzt, der Hinweis auf
die Grundbelegung in „Der gewählte Cache und die Zusatzknöpfe“ nachgezogen und „eine eigene Auswahl der
Zusatzknöpfe“ aus „Noch nicht enthalten“ gestrichen. Website: `bedienung-04` („Zusatzknöpfe selbst belegen“) im
Funktionskatalog auf erledigt, Stand-Datum auf den 11.12.2026.

Bilder zum Log, Log ändern und zurücknehmen (seit 11.12.2026; Bilder kennt Cachebox über die offizielle API,
Ändern und Löschen eines geposteten Logs kann es gar nicht): Unter dem Logtext steht jetzt **Bilder** –
**Wählen** öffnet den `PhotosPicker` (bis zu acht auf einmal, ohne Berechtigungsdialog), **Kamera** den
`UIImagePickerController`, wo es eine gibt. Die Bilder liegen beim Entwurf unter
`Documents/LogImages/<Entwurfs-UUID>/` (`LogImageStore`, Tabelle `draft_images`, Schema 3 der
Entwurfsdatenbank) und gehen erst mit dem Log hinaus, also auch ohne Netz. Ein Tipp öffnet den Bilddialog
mit Titel und Beschreibung (auf geocaching.com der Text unter dem Bild) und „Bild entfernen"; ist es schon
oben, nimmt das Entfernen es auch dort weg. Der Knopf zählt nur, was noch wartet („Hochladen (+2 Bilder)"),
ein zweiter Lauf verspricht also nichts doppelt.
Der Weg hinaus ist der von c:geo (`GCLogAPI`/`GCWebAPI`, Apache-2.0, master HEAD
`6743fb9fa47eea8fd4aa1bdf1e3e571cf5f144d2`, nachgesehen am 11.12.2026; kein Code übernommen): erst das Log
(`web.logs.createGeocacheLog`), dann je Bild ein `POST /api/live/v1/logs/<GL…>/images` als multipart (Teil
`image`), und der Bildtext hinterher als eigener `PUT /api/live/v1/images/<GL…>/<guid>/replace` – mit den
Bytes zusammen geschickt läuft der Server in eine Zeitüberschreitung (so steht es in c:geo). Gelöscht wird
ein Bild mit `web.images.delete` (Schlüssel `refCode` + `guid`). Ein Entwurf, der schon ein `GL…` trägt,
wird **umgeschrieben** statt neu angelegt (`web.logs.updateGeocacheLog`); dabei müssen die guids der Bilder
mitgeschickt werden, sonst nimmt der Server sie vom Log. „Log auf geocaching.com löschen" im Zeilenmenü
ruft `web.logs.deleteGeocacheLog` (Grund „Vom Logschreiber gelöscht."), setzt den Entwurf wieder auf
wartend, vergisst die guids seiner Bilder und nimmt das Log samt seinen Bildern aus der Listendatenbank –
`mergeLogs` löscht ja nie, ohne `CacheDatabase.deleteLog(id:cacheCode:)` stünde es für immer beim Cache.
Abweichungen: Jedes Bild wird vorher auf 1600 px Kantenlänge gebracht und als JPEG (0,8) gepackt, über 5 MB
noch einmal mit 0,5 – Cachebox und c:geo schicken das Original; der MIME-Typ kommt aus den ersten Bytes
(c:geo schreibt immer `image/jpeg`); die Bilddateien bleiben **lokal** und gehen bewusst nicht in den
iCloud-Abgleich (sie sind groß, und auf geocaching.com liegen sie ohnehin); die Feldnotiz-Datei
(`geocache_visits.txt`) kann keine Bilder mitnehmen, das Format hat kein Feld dafür; keine Trackables im
Log, kein Hochladen im Hintergrund, keine Textvorlagen. Dabei behoben: Der Banner der letzten Aktion blieb
beim Wechsel des Caches stehen, und die Bildzahl in der Entwurfszeile hinkte hinterher, bis die Liste neu
gelesen wurde (`setImageCount`).
Geprüft: 323 Tests in CacheboxCore, davon 29 neue (Adressen, multipart-Rumpf, Dateinamen-Härtung,
MIME-Erkennung, Bildtext mit Umlauten, Antwort mit guid, abgelehntes Bild, Rümpfe für Ändern und Löschen,
`refCode` gegen `referenceCode`, Entwurfsbilder in der Datenbank, ein Log mit seinen Bildern aus der Liste
nehmen, dazu vier Läufe über echtes HTTP gegen `TinyHTTPServer`), und im Simulator der ganze Weg gegen
einen lokalen Testserver statt geocaching.com: zwei Bilder wählen, Titel setzen, hochladen (genau ein
`createGeocacheLog`, je Bild ein `images`-POST, der `replace` nur für das mit Titel; die empfangenen
Dateien sind echte JPEGs, 1600 px lang), Text ändern und erneut hochladen (nur `updateGeocacheLog`, beide
guids kommen mit, kein zweites Log, keine Bilder noch einmal), Bild aus dem Dialog entfernen
(`web.images.delete` geht hinaus), Log löschen (`deleteGeocacheLog`; das Log und sein Bild sind danach auch
in der Listendatenbank weg, der Entwurf wartet wieder, der Knopf sagt wieder „Hochladen (+1 Bild)"),
Entwurf ohne Text wird vor jeder Anfrage abgewiesen.
Nicht geprüft: **das echte geocaching.com – es wurde in dieser Sitzung nicht angefasst und kein Konto
benutzt**, die Endpunkte sind also nur gegen den Testserver und gegen c:geos Quelltext belegt; die Kamera
(der Simulator hat keine); ein abgelehntes Bild am echten Dienst (zu groß, zu viele, Basic-Konto); sehr
viele oder sehr große Bilder an einem Log; Verhalten bei Netzabriss mitten im Bild-Upload; iPad, VoiceOver,
echtes Gerät.
Anleitung um „Bilder zum Log" und „Ein Log noch einmal ändern" samt Screenshot (`log-bilder.png`) ergänzt,
`entwuerfe.png` neu aufgenommen (Bildsymbol mit Zahl in der Zeile). Website: `loggen-08` („Bilder zum Log
hochladen, mit Titel und Beschreibung") und das neue `loggen-09` („Hochgeladenes Log ändern oder auf
geocaching.com löschen") auf erledigt, Trackables stehen als `loggen-10` weiter offen.

Trackables holen und loggen (seit 12.12.2026, Ablauf wie Cachebox `ShowTrackableList`/`TB_Details`/`TB_Log`,
Endpunkte wie c:geo): Der Cacheliste-Knopf nach rechts gewischt zeigt das eigene Inventar
(`TrackableListView.swift`), ein Tipp die Details (`TrackableDetailView.swift`) mit Ziel, Beschreibung,
Logs und der geheimen Nummer, das Menü die Logtypen, die gerade möglich sind. Geloggt wird im
Tagesskin-Dialog (`TrackableLogEditor.swift`) mit **Speichern** (Entwurf) und **Hochladen** – dieselben
zwei Knöpfe wie beim Cache-Log, Cachebox hat dafür den Radioknopf „Direkt loggen"/„Nur Entwurf". Dazu
**Alle: Notiz/Besucht/Abgelegt** für das ganze Inventar (einzelne abwählbar, einer nach dem anderen mit
250 ms Pause), **TB suchen** über Code oder geheime Nummer, und im Cache-Log-Editor der Abschnitt
**Deine Trackables** (`LogEditorTrackables.swift`): Nichts/Besucht/Abgelegt je Trackable geht als
`trackables`-Feld **mit** dem Cache-Log hinaus, ohne zweite Anfrage. Die Entwürfe stehen in einem eigenen
Abschnitt der Entwurfsliste mit demselben Menü wie Cache-Entwürfe (Hochladen, Ändern, Als (nicht)
hochgeladen markieren, Log im Browser öffnen, Log auf geocaching.com löschen, Löschen).
Gelesen wird über dieselbe Sitzung wie Logs und Pocket Queries: `GET /api/proxy/trackables` (eigenes
Inventar, bringt die geheimen Nummern gleich mit), `GET /api/proxy/web/v1/trackables/geocache/<GC>` (was
im Cache liegen soll – `CacheRefresh` holt das mit, eine Anfrage mehr je Cache),
`GET /track/details.aspx?tracker=<TB… oder geheime Nummer>` (Details und Logs, alte ASP.NET-IDs),
`POST …/trpc/web.logs.createTrackableLog|updateTrackableLog|deleteTrackableLog` mit CSRF-Token wie beim
Cache-Log (Endpunkte, Parameter und Logtyp-IDs aus c:geo `GCLogAPI`/`GCWebAPI`, Apache-2.0, master HEAD
`6743fb9fa47eea8fd4aa1bdf1e3e571cf5f144d2`, nachgesehen am 12.12.2026; kein Code übernommen).
Abweichungen: Cachebox holt all das über die offizielle API (mit Schlüssel) und kennt den Umweg über die
Webseite nicht; kein Loggen von Trackables, die man nicht trägt, ohne geheime Nummer (die Webseite
verlangt sie – mit dem Code allein geht nur Ansehen); keine Bilder zum Trackable-Log; die geheime Nummer
bleibt lokal und geht nicht in den iCloud-Abgleich; Trackables reisen nicht mit der Liste, sondern liegen
in einer eigenen Datei (`Trackables.db3`), weil sie zu keiner Liste gehören; kein Lauf im Hintergrund.
Dabei behoben: Die Bildadressen der Seite wurden starr gegen `https://www.geocaching.com` aufgelöst – ein
Testserver blieb damit kein Testserver, das Symbol kam vom echten Dienst; jetzt gegen
`GCWebSession.Addresses.web`. Ebenso stand die Überschrift des Kastens im Text („Current GoalNach Island
reisen."), weil `<h3>` mitgelesen wurde (`withoutHeading`). Und `upsert` nahm `in_inventory` aus jeder
gelesenen Seite, womit ein Trackable nach „Aktualisieren" aus dem Inventar fiel.
In der Oberfläche dabei gelernt: Ein `Group`, der nichts rendert, ist kein View – das `.task` daran läuft
nie. Der Abschnitt „Deine Trackables" blieb deshalb beim ersten Lauf leer (jetzt ein `VStack`).
Geprüft: 36 Tests in den beiden neuen Suiten (Parser für Inventar, Cache-Inventar, Detailseite samt Logs,
Logtyp-Regeln von Cachebox, Rümpfe für Anlegen/Ändern/Löschen, Datenbank mit Inventar, Grabstein und
Entwürfen, Bildadressen gegen den eingestellten Host), die ganze Paket-Suite läuft durch, und im Simulator
der ganze Weg gegen einen lokalen Testserver statt geocaching.com: Inventar laden („2 Trackables im
Inventar", genau zwei Anfragen), Details mit Ziel, Beschreibung, Besitzer, Reiseweg und zwei Logs,
„Besucht" hochladen (ein `createTrackableLog` mit `logType: 75`, Cache und geheimer Nummer), der Entwurf
steht danach in der Entwurfsliste, „Alle: Besucht" schreibt genau zwei Logs mit den richtigen Nummern,
und ein Cache-Log nimmt das gewählte Trackable als `trackables: [{TB1ABCD, 75}]` mit.
Nicht geprüft: **das echte geocaching.com – es wurde nicht angefasst und kein Konto benutzt**, die
Endpunkte sind also nur gegen den Testserver und gegen c:geos Quelltext belegt; „TB suchen" nur in den
Tests, nicht im Simulator; ein Trackable, das jemand anderem gehört; abgelehnte Logs am echten Dienst;
sehr große Inventare; iPad, VoiceOver, echtes Gerät.

Alles zur offiziellen Schnittstelle aus der Oberfläche genommen (seit 12.12.2026, Wunsch des Nutzers; der
Code bleibt vollständig stehen): Solange kein Schlüssel hinterlegt ist (`GeocachingAccount.isConfigured`
= false), zeigt die App nichts mehr davon. Mehr › Geocaching-Konto endet nach der Anmeldung über die
Webseite – der Abschnitt „Offizielle Schnittstelle" samt Trennlinie wird gar nicht mehr gebaut; vorher stand
dort „Kein API-Schlüssel" und ein Absatz, der erklärte, warum es keinen gibt. Die Texte in Mehr ›
Einstellungen › geocaching.com und im Dialog „Liste aktualisieren" nennen den fehlenden Schlüssel nicht mehr
als Grund, sondern sagen nur noch, woher die Daten kommen („Pocket Queries, Logs und Bilder kommen von
denselben Seiten, die die Webseite selbst benutzt …") bzw. dass geocaching.com dafür keine Sammelabfrage hat.
Die Willkommensseite hielt sich schon vorher daran (`if state.account.isConfigured` um den `SignInButton`).
Dabei hat das Herunterziehen auf der Kontoseite etwas zu tun bekommen: ohne Schlüssel liest es die Sitzung
der Webseite neu, statt `refreshUser()` zu rufen, das ohne Authenticator sofort zurückkommt. Nichts ist
gelöscht – OAuth-Fluss mit PKCE, `GeocachingAuthenticator`, `GeocachingAPI`, `SignInButton` und der Abschnitt
selbst stehen unverändert da. Geprüft im Simulator ohne Schlüssel (Kontoseite endet nach „Abmelden löscht die
Sitzung nur auf diesem Gerät.", Einstellungen und Listen-Dialog ohne das Wort Schlüssel) und einmal mit einem
erfundenen Schlüssel in `GeocachingKeys.plist`: der Abschnitt ist wieder da und zeigt „Mit Geocaching.com
anmelden". Der Knopf wurde **nicht** angetippt – es ging keine Anfrage an geocaching.com hinaus, und die
Plist ist danach wieder gelöscht worden. Dabei gefunden und behoben: Die Karte fragte nur das
offizielle Konto, wer der Nutzer ist (`ContentView.markers`) – ohne Schlüssel also nie jemanden, und kein
Cache wurde je als eigener gezeichnet. Sie fällt jetzt auf die Anmeldung über die Webseite zurück, wie
`MoreView.accountStatus` es schon tat; im Simulator nachgesehen, dass der Cache der angemeldeten „Testerin"
den Stern bekommt (`mapIconName(isOwn:)`) statt seines Typ-Symbols. Nicht geprüft: echtes Gerät, iPad,
VoiceOver, und wie die Seite mit einem echten, von HQ angenommenen Schlüssel aussieht (es gibt keinen).
Anleitung nachgezogen: der Absatz „Unter **Offizielle Schnittstelle** steht, warum es den API-Schlüssel nicht
gibt" ist weg, die drei anderen Stellen nennen den Schlüssel nicht mehr, und beide Screenshots
(`geocaching-konto.png`, `einstellungen-geocaching.png`) sind neu aufgenommen – der alte zeigte noch „Logs
und Bilder laden" statt „Pocket Queries, Logs und Bilder". Dabei zwei veraltete Stellen berichtigt:
„Aktualisieren über die API" steht nicht mehr in der Expert-Liste (den Menüeintrag gibt es nicht mehr), und
„eine ganze Liste auf einmal aktualisieren geht damit noch nicht, und ob ein Cache inzwischen archiviert
wurde, erfährst du so auch nicht" stimmt seit „Liste aktualisieren" nicht mehr. An der Website ist nichts
geändert: ihr Funktionskatalog vergleicht mit Cachebox für Android und führt die API-Funktionen zu Recht
als offen.

Beschreibungsbilder und Bilder für die ganze Liste vorladen (seit 14.12.2026, nicht in Cachebox – Wunsch des
Nutzers; Website `cacheliste-22`, „Touren offline vorbereiten“): Im Dialog „Liste aktualisieren“ lädt der Schalter
„Bilder mitladen“ (UserDefaults `listRefresh.images`, Standard aus) zusätzlich Spoilerbilder und die Bilder aus
der Beschreibung (`CacheImageKind.description`, höchstens 60 je Cache); „Cache aktualisieren“ holt die
Beschreibungsbilder ebenfalls mit. Die Beschreibung zeigt sie danach offline: `CacheDetailView` schreibt die
`src` über `HTMLImages.offline` auf `icb-image://<GC-Code>/<Datei>` um, `HTMLView.CachedImageHandler`
(`WKURLSchemeHandler`) liest sie aus `Documents/Images`; was nicht geladen ist, bleibt bei der Originaladresse.
**Sicherheitsentscheidung:** `GCWebSession.data(for:)` schickt das Sitzungs-Cookie an jede Adresse, Beschreibungsbilder
liegen aber auf Servern, die der Owner wählt – deshalb laufen sie über `CacheImageFetcher` (eigene
`URLSession`, kein Cookie-Speicher, nur https, localhost/.local/private IPv4/IPv6-Literale gesperrt, Umleitungen
werden gegen dieselbe Regel geprüft). Der Lauf stoppt bei abgelaufener Sitzung, 403 oder 429, zählt
nicht geladene Bilder und meldet sie. Abweichung: Cachebox lädt Spoiler nur über die API; der GPX-Import selbst lädt nichts
vor (er hat keine Sitzung). Geprüft: 375 Tests im Paket (HTML-Parser, Adressregeln, Fetcher über echtes HTTP
gegen `TinyHTTPServer`: kein Cookie, 404, zu groß, kein Bild, Umleitung ins private Netz), und im Simulator
gegen einen lokalen Fake-Server statt geocaching.com (temporäre `GeocachingKeys.plist` mit `WebBaseURL`, danach
gelöscht): Lauf über zwei Caches mit Bildern – „2 Caches geladen, 2 geändert, 4 Bilder, 2 Bilder nicht
geladen“; der Spoiler kam über die Sitzung (der Fake-Server sah das Cookie), von den zwei Beschreibungsbildern
kam das öffentliche (Wikimedia, 224 KB) auf die Platte – der Fake-Server sah dafür keine Anfrage –, das
unerreichbare `.invalid` zählt als nicht geladen, und eine Beschreibung mit einer unerreichbaren
Bildadresse zeigt das Bild aus `Documents/Images`. Nicht geprüft: echtes geocaching.com, sehr große
Listen (Dauer, Speicher), Bilder in Premium-Caches, iPad, VoiceOver, echtes Gerät.

Log-Vorlagen (seit 14.12.2026, nicht in Cachebox; Website `loggen-07`): Mehr › Einstellungen › Loggen ›
Log-Vorlagen – je ein Text für Gefunden, Nicht gefunden und Sonstiges, mit den Platzhaltern `##date##`,
`##time##`, `##datetime##`, `##finds##`, `##owner##`, `##cache##`, `##code##`, `##user##` (unbekannte und
einzelne `##` bleiben stehen). Ein neues Log (auch der Schnell-Entwurf) beginnt mit der ausgefüllten Vorlage;
im Editor holt „Vorlage“ sie nachträglich herein (ersetzt einen leeren Text, hängt sonst an). Gespeichert wird
in der `settings`-Tabelle der `UserDatabase` (`logTemplate.<found|notFound|other>`), reist also mit dem
iCloud-Abgleich. Geprüft: Tests zu `LogTemplate.render` (Groß-/Kleinschreibung, unbekannte Platzhalter,
`###owner###`), im Simulator Einstellungsseite, vorausgefülltes Log und Vorlagen-Menü. Nicht geprüft: Tippen
in den Editoren der Einstellungsseite (der Simulator verweigert das Einfügen, die Texte kamen per SQLite in die
Datenbank), Schnell-Entwurf mit Vorlage, Abgleich der Vorlagen über iCloud, iPad, VoiceOver, echtes Gerät.
Anleitung (neuer Abschnitt „Log-Vorlagen“, `log-vorlagen.png`, `liste-aktualisieren.png` erneuert) und Website
nachgezogen.

Solver 2 (seit 14.12.2026, wie Cachebox `Solver2View`; Website `solver-01`/`solver-02`): Ein Cache hat eine Liste
von Zeilen, jede mit Formel und Ergebnis. Erreichbar ab Funktionsumfang „Expert“ über den Werkzeug-Knopf (nach
rechts), den Zusatzknopf und das Menü des Cache-Knopfs; Menü wie Cachebox: Zeile ändern/hinzufügen/löschen,
Wegpunkt hinzufügen (ein Final, wird Ziel), Kartenmittelpunkt festlegen, fehlende Variablen einfügen. Der Text
liegt in `CacheUserData.solution` (Nutzerdatenbank, reist mit dem iCloud-Abgleich). **Der Solver 1 ist bewusst
nicht gebaut** (Wunsch des Nutzers): seine grauen Platzhalter sind weg, `MainAction.solver` und `QuickButton.solver`
gibt es nicht mehr; eine gespeicherte Zusatzknopf-Liste mit `solver` liest sich als `solver2`, und die
Cachebox-Grundbelegung der Zusatzknöpfe endet damit auf Solver 2 statt auf Solver 1. Die Engine ist neu
geschrieben, nicht aus Cachebox' Java portiert (GPL, und der dortige Parser arbeitet mit Platzhaltern im Text);
Verhalten gegen eine gestutzte, übersetzte Kopie des Cachebox-Solvers verglichen (Vorrang, Verketten, `:`,
`^`, jede Funktion – alle Abweichungen stehen unten und sind gewollt). Abweichungen: Minus vor einer Zahl geht
(`-A`, `3--2`, `2^-1`), Division durch Null ist ein Fehler, eine Zahl behält ihre Ziffern (`007`, `1.50`),
Zahlen immer mit Punkt (Cachebox' `Round` schreibt mit dem Komma der Gerätesprache), `Pi()` funktioniert,
`PhoneCode("1")` ist 0, kein 32-Bit-Überlauf, `^` von links nach rechts, Schnittpunkte auf der Kugel statt in
der Ebene, `fehlt:`/`Fehler:` deutsch, ein offenes Anführungszeichen ist ein Fehler, Kommentarregel einheitlich
(`#` außerhalb von Anführungszeichen), `$CODE=` wird abgelehnt (Cachebox ändert so Wegpunkte), geschweifte
Anführungszeichen zählen als gerade. Statt des Formel-Dialogs `SolverDialog2` mit Seiten gibt es einen
Editor mit einer Zeile und Knöpfen. Geprüft: 39 Tests (Vorrang, Verketten, Fehlerweitergabe, jede Funktion unter
jedem Namen, Kreuzpeilung gegen das Beispiel der Aviation Formulary, `ReverseWherIgo` an zwei von Hand
gerechneten Fällen, ein ganzes Mystery) und im Simulator (Liste mit Wert/Fehler/fehlt, Editor mit Live-Ergebnis,
Funktionsliste, Einfügen an der Schreibmarke samt Leerzeichen, Wegpunkt hinzufügen aus zwei Zeilen mit Ziel,
Kartenmittelpunkt, fehlende Variablen, Neustart; die Lösung wird beim bloßen Ansehen nicht neu geschrieben).
Nicht geprüft: Tippen mit der Tastatur (der Simulator verweigert Texteingabe, die Zeilen kamen per SQLite),
Löschen per Wischen, Abgleich der Zeilen über iCloud zwischen zwei Geräten, `ReverseWherIgo`/`Crossbearing`
gegen echte Mysteries, echtes Gerät, iPad, VoiceOver, Querformat.

Tracks aufzeichnen (seit 14.12.2026, wie Cachebox `TrackRecorder`/`ShowTracks`; Website `tracks-01` und `tracks-04`):
Der Navigations-Knopf (nach links wischen, ab Funktionsumfang „Erweitert“) öffnet die Trackliste mit dem Feld
„Aufzeichnung starten“; läuft eine, stehen dort Uhr, Länge, Punkte, **Pause/Fortsetzen** und **Beenden**, dasselbe im
Kartenmenü „Track aufzeichnen“. Punktabstand 1/3/5/10/20 m (Standard 3, Cachebox `trackDistanceArray`) und „Mit der
App starten“ (Cachebox `TrackRecorderStartup`) stehen in Mehr › Einstellungen › Tracks. Die Datei heißt wie dort
`Track_yyyy-MM-dd-HHmmss.gpx` und liegt in `Documents/Tracks`. Auf der Karte ist der laufende Track blau, fertige
haben sechs Farben nach Namen; ein Tipp auf eine Zeile bietet Auf der Karte zeigen (zoomt auf den ganzen Track),
Ein-/Ausblenden, Umbenennen, Teilen, Löschen. Abweichungen von Cachebox, alle gewollt: (1) **Gültiges GPX nach jedem
Punkt** – Kopf plus festes Ende, jeder Punkt wird davor geschrieben und mit `synchronize()` gesichert (Cachebox
schreibt auch vor das Ende; ob und wann es sichert, ist nicht nachgesehen). Ein Abbruch durch iOS kostet so keinen Punkt, und eine
offene Aufzeichnung (`tracks.activeFile`) wird beim nächsten Start geschlossen, sichtbar gemacht und gemeldet, **nicht**
fortgesetzt. (2) **Pause beginnt ein neues `<trkseg>`**, damit weder Linie noch Länge über die Lücke gehen. (3) Schon
die **erste** gute Position wird geschrieben (Cachebox merkt sie nur als Bezug). (4) Positionen mit Genauigkeit über
50 m oder negativer Genauigkeit werden übergangen. (5) Der **Anstieg** zählt nur hinauf und ab 10 m (Cachebox: beide
Richtungen, 25 m). (6) „Speichern“ aus `tracks-04` ist Teilen, „Entfernen“ ist Ausblenden – Cachebox' Entladen eines
geladenen Tracks gibt es nicht, weil es kein Laden gibt. Im Hintergrund (`allowsBackgroundLocationUpdates` +
`showsBackgroundLocationIndicator`, nur solange wirklich aufgezeichnet wird, nicht in der Pause) läuft sie weiter; der
Zwecktext von `NSLocationWhenInUseUsageDescription` nennt das Aufzeichnen. Zwei Fallen: der Schluss
`location.onPositionChanged` ist nur einer – wer ihn setzt, überschreibt den anderen Nutzer; und `addOverlay` legt neue
Kachel-Overlays über die Track-Linien (siehe oben). Nicht gebaut: Tracks **erzeugen** (`tracks-03`: Punkt zu
Punkt, Projektion, Kreis); Laden steht im nächsten Absatz. Dateien sind in der Dateien-App **nicht** zu sehen
(kein `UIFileSharingEnabled`, bewusst – es würde den ganzen Dokumentordner samt Datenbanken freigeben); herauskommen sie
über „Teilen“. Geprüft: 17 Tests in CacheboxCore (Zahlen- und Zeitformat, Dateiname, gültiges GPX nach jedem Punkt,
Pause als Segment, abgeschnittene Datei, doppelte Dateinamen, GPX 1.1 lesen, Punktabstand, Genauigkeit, Anstieg,
Umbenennen/Löschen) und im Simulator mit einer simulierten Route (8 m/s) auf der Bremer Karte: Start, Pause,
Fortsetzen, Beenden, Start mit der App, Linie wächst live und liegt über Kacheln und Beschriftung, auch nach einem
Wechsel der Kartendarstellung, Liste, Umbenennen, Löschen (Datei weg), Einstellungsseite, **App mitten in der
Aufzeichnung beendet** (Datei gültig, 70 Punkte, ein Segment) und Meldung beim Neustart. Nicht geprüft: **echtes Gerät**
(echtes GPS-Zittern, Akku, ob iOS die Aufzeichnung im Hintergrund wirklich am Leben lässt, Sperrbildschirm), iPad,
VoiceOver, Teilen-Dialog (nur im Code), Hintergrundbetrieb im Simulator, sehr lange Tracks (tausende Punkte: die Liste
liest beim Öffnen alle Dateien, `TrackModel.reload`), Standard-Funktionsumfang (Tracks ist „Erweitert“), Dunkelmodus.
Anleitung um „Tracks aufzeichnen“ samt zwei Screenshots (`tracks.png`, `karte-track.jpg`) ergänzt; Website:
`tracks-01`/`tracks-04` auf erledigt, `tracks-02`/`-03` offen.

GPX-Tracks laden (seit 14.12.2026, wie Cachebox `ShowTracks` „Track laden“; Website `tracks-02`): Die Trackliste hat
den Knopf „GPX-Track laden …“ (auch im ⋯-Menü; `TrackModel.showsImporter`, Dateiauswahl über `.fileImporter`, mehrere
Dateien), und „Teilen › iCacheBox“ schickt eine GPX, die einen Track und keine Caches enthält, dorthin statt in die
Cacheliste (`RootView.onOpenURL` über `TrackGPXReader.looksLikeTrack`; auch die Dateiauswahl in `ImportView` sortiert so).
Geladen wird eine **Kopie** in `Documents/Tracks` (byteweise, Erweiterungen anderer Apps bleiben), ein vergebener Name
bekommt „ 2“, der Track wird gleich auf der Karte eingeschaltet; eine Datei ohne Weg wird mit Meldung abgelehnt, die
übrigen laden trotzdem. Gelesen werden `trk` mit mehreren `trkseg` und Routen (`rte`) – Planer geben meist Routen
aus; einzelne Wegpunkte nicht. „Automatisch beim Start“ (Cachebox: Track beim Start laden) ist `tracks.visible`: Was
eingeschaltet ist, kommt wieder. **Dabei einen Fehler aus dem Aufzeichnen gefunden und behoben:** `TrackModel.reload()` lief nur im
`.task` von `TracksView`, die erst entsteht, wenn man die Liste öffnet – eingeschaltete Tracks fehlten nach dem Start
also auf der Karte, bis man die Trackliste einmal aufgerufen hatte (im Simulator beim ersten Aufzeichnungstest nicht
aufgefallen, weil die Liste dort schon offen war). `RootView` lädt jetzt beim Start. Abweichungen: kein eigener Ordner für
geladene Tracks (Cachebox kennt einen), keine Sortierung nach Datum (die Liste ist nach Name sortiert, neue Aufnahmen
stehen oben, weil ihr Name das Datum trägt), kein Entladen ohne Datei (Ausblenden genügt), kein Aufteilen eines Tracks.
Geprüft: sechs neue Tests in CacheboxCore (Kopie unverändert, Name nie überschrieben, Datei ohne Track/ohne XML, Name
gehärtet, Track- von Cache-Dateien unterschieden, Route als Track; 437 Tests) und im Simulator: Datei über „Öffnen in
iCacheBox“ geteilt (121 Punkte, 2,5 km, 2:00, Startzeit richtig), Route-Datei mit zwei Punkten, Neustart – alle
eingeschalteten Tracks sind ohne Öffnen der Liste auf der Karte, der Dateidialog öffnet sich. Nicht geprüft: **die
Auswahl einer Datei im Dateidialog** (der Simulator hat keine Dateien dafür; der Zugriff auf Dateien anderer Apps
(`startAccessingSecurityScopedResource`) ist also nur im Code belegt), Dateien aus iCloud Drive, das Sortieren in der Dateiauswahl des GPX-Imports (nur im Code), sehr große Tracks
(zehntausende Punkte: sie werden ganz gelesen und gezeichnet), Tracks mit Zeitzonen-Zeitstempeln außer `Z`,
iPad, VoiceOver, echtes Gerät. Anleitung (Abschnitt „GPX-Tracks laden“, `tracks.png` neu) und Website
(`tracks-02` erledigt) nachgezogen.

Offen (Phase 2): die Zoomstufe des Renderers aus der Kamera statt aus MapKits `zoomScale` (siehe oben),
Minikarte im Kompass, Theme-ZIPs direkt lesen, mehrere Karten gleichzeitig (MultiMapDataStore), Hillshading,
Nachtmodus, Kachel-Cache auf Platte, Pixel-Vergleich gegen Java-AWT-Rendering, SVG `<use>`/Gradienten/`<pattern>` (betrifft z. B.
Elevates `s_mall.svg`), Test auf echtem Gerät.
