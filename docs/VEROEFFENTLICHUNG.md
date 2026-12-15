# iCacheBox – Veröffentlichung und Premium-Paket

Stand: 15.12.2026, Build 1.0.0 (Prototyp). **Keine Rechtsberatung, keine Steuerberatung.** Die Apple-Regeln stammen aus der
Recherche vom 16.10.2026 (siehe `UI-KONZEPT.md`) und aus dem Wissen des Assistenten – vor dem Einreichen die aktuellen
App Store Review Guidelines noch einmal lesen.

**Kurzfassung:** Technisch ist die App weit. Einreichen kann man sie heute trotzdem nicht: Es gibt vier Dinge, die Apple
oder Dritte zum Ablehnen oder Abschalten bringen (Abschnitt 1), und ein paar Pflichtdateien, die fehlen (Abschnitt 2).
Die größte Frage ist nicht Technik, sondern ob die Anbindung an geocaching.com über die Webseite tragbar ist – und sie wird
mit einem Bezahlteil riskanter, nicht sicherer.

---

## 1. Blocker (so nicht einreichbar)

| # | Problem | Befund | Was zu tun ist |
|---|---|---|---|
| 1 | **Karten im App-Bundle** | `App/BundledMaps/` enthält heute `Hamburg_oam.osm.map` (59 MB), `bremen.map` (14 MB) und `elevate/`. Der ganze Ordner wird ins Bundle kopiert. OpenAndroMaps: Bündeln nur mit schriftlicher Erlaubnis. Elevate: CC BY-NC-SA 4.0 – **nicht kommerziell**, und eine App mit Kauf ist kommerziell. | Vor dem Archivieren den Ordner leeren (nur `README.md` bleibt) oder aus dem Target nehmen. Nutzer laden Karten über „Karten und Themes“ (Freizeitkarte). Prüfen, dass die App mit leerem Ordner sauber startet (Willkommensseite → Kartendownload), denn das sieht der Prüfer. Elevate/OAM nur verlinken. |
| 2 | **Fremde Bilder und Namen** | Skin, Hauptknöpfe, Kompass, Zusatzknöpfe, Cachetyp-/Attribut-Icons und das Logo stammen aus Cachebox für Android (`UI-KONZEPT.md`: „Rechte vor einer Veröffentlichung klären“ – noch offen). Die Cachetyp-Icons sind außerdem nahe an denen von Groundspeak. Das App-Icon ist das Cachebox-Logo mit dem Aufdruck **„TEST VERSION“** und „iOS“. | (a) Schriftliche Zustimmung der Cachebox-Urheber (Ging-Buh u. a.; waren Sie Mitautor? Dann helfen Ihre eigenen Rechte, reichen aber für fremde Beiträge nicht) **oder** alles ersetzen. (b) Cachetyp-Icons mit Groundspeak klären oder eigene zeichnen. (c) Neues Icon ohne Banner. (d) Der Name „Cachebox“ im Namen: mit den Urhebern abstimmen. |
| 3 | **Zugriff auf geocaching.com über die Webseite** | Pocket Queries, Suche, Logs, Log-Upload, Trackables laufen über Seiten und Endpunkte, die die Webseite selbst benutzt (aus c:geo übernommen). Das ist laut `CLAUDE.md` selbst „von den Nutzungsbedingungen nicht gedeckt“; im schlimmsten Fall wird das Konto des Nutzers gesperrt. Betrifft Guideline **5.2.2** (man muss die Erlaubnis des Dienstes haben und sie auf Verlangen nachweisen), **5.2.1** (Marke „Geocaching“, fremde Inhalte) und die Frage in App Store Connect nach Rechten an Drittinhalten. | Das ist der wahrscheinlichste Ablehnungs- und Abschaltgrund. Drei Wege: (A) **v1 ohne diese Funktionen** (Schalter in den Einstellungen und alle Menüs dazu aus dem Release-Build nehmen; die App bleibt ein Offline-Cachebox mit GPX-Import, Karte, Kompass, Tracks, Solver, Entwürfen als `geocache_visits.txt`). (B) Mit Groundspeak sprechen (Partnerprogramm/API-Key; die Anfrage ist laut `UI-KONZEPT.md` noch offen). (C) Wissentlich mit Risiko einreichen – dann nichts davon bezahlpflichtig machen (Abschnitt 4) und keine Marke im Namen/Text. Empfehlung: **A für v1**, B parallel, die Webfunktionen später nachrüsten. |
| 4 | **Datenschutzerklärung und Impressum** | **Seit 15.12.2026 geschrieben** (`Website/src/main/resources/legal/datenschutz.md` und `impressum.md`, Seiten `/datenschutz` und `/impressum`, Links in der Fußzeile). Name, Anschrift und E-Mail stehen **nicht** im öffentlichen Repository, sondern in der `.env` auf dem Server: `LEGAL_NAME`, `LEGAL_STREET`, `LEGAL_CITY`, `LEGAL_EMAIL` (optional `LEGAL_PHONE`). | Angaben in die `.env` eintragen, Website neu ausliefern (`Website/deploy.sh`), Datenschutz-URL in App Store Connect eintragen, Link in „Mehr › Über“ ergänzen. Den Text vorher lesen und gegen die Wirklichkeit prüfen (Logdauer des Servers, Hosting-Vertrag, Wortlaut zu Käufen). Wird die GitHub-Versionsabfrage nicht aus dem Release-Build genommen, muss sie in die Erklärung. |

### Entscheidung vom 15.12.2026: v1 mit den geocaching.com-Webfunktionen (Weg C, wissentlich mit Risiko)

Wenn die Webfunktionen drin bleiben, gilt zusätzlich:

- **Ehrlich einreichen.** Die Frage in App Store Connect nach Rechten an Drittinhalten wahrheitsgemäß beantworten, die Funktionen in den Prüfer-Hinweisen offen
  nennen (Anmeldung über die Webseite, Schalter ist im Auslieferungszustand aus) und nicht vor der Prüfung verstecken (2.3.1 – versteckte Funktionen sind ein
  eigener Ablehnungsgrund und kann zum Entzug des Kontos führen). Verlangt Apple einen Nachweis der Erlaubnis (5.2.2), gibt es keinen – dann kommt die
  Ablehnung, und man steht wieder bei Weg A.
- **Fallback vorbereiten:** Die Webfunktionen in **einem** Schalter bündeln (z. B. Build-Flag `WEB_FEATURES`), damit sich eine Fassung ohne sie in einem Tag
  bauen und einreichen lässt – sowohl für die Ablehnung als auch für ein späteres Verlangen von Groundspeak. Kein Nachladen von Code vom Server (2.5.2).
- **Nichts davon bezahlpflichtig machen** (siehe Abschnitt 4), auch nicht „Premium-Komfort“ darum herum.
- **Keine Marke:** „Geocaching“ nicht im App-Namen, Untertitel oder Icon; im Text nur beschreibend („für Geocaching“), dazu der Hinweis „Nicht mit Groundspeak
  verbunden, nicht von ihr unterstützt“. Keine Cachetyp-Icons von Groundspeak (Blocker 2).
- **Der Nutzer trägt das Kontorisiko** (Sperrung seines geocaching.com-Kontos): Der Hinweistext in „Einstellungen › geocaching.com“ bleibt bestehen und gehört auch in
  die Store-Beschreibung. Der Schalter bleibt standardmäßig aus.
- **Geringe Last:** Die Läufe sind schon gedrosselt (250 ms, nacheinander, Abbruch bei 403/429); das beibehalten und die Grenzen nicht lockern.
- **Mit Groundspeak sprechen bleibt der sauberste Weg** (iOS-Schlüssel/Partnerprogramm); eine Zusage würde Blocker 3 auflösen.

### Karten: Download statt Bundle – auch in einer bezahlten App

- **Freizeitkarte (FZK):** In-App-Download ist erlaubt und in einer App mit Kauf möglich. Die Karten sind nach der Seite des Projekts frei nutzbar, die Seite lädt
  App-Entwickler ausdrücklich ein, den Katalog zu benutzen; Bedingungen sind Namensnennung (CC BY 3.0) und OSM-Attribution (ODbL). Beides sichtbar in der App führen.
  Die **Karten selbst nicht als Pro-Inhalt verkaufen** (Kartendaten bleiben frei zugänglich); verkauft werden nur eigene Funktionen.
- **mapsforge.org** (ODbL): möglich über den Spiegel Esslingen, aber nicht als Massendownload der Hauptseite.
- **OpenAndroMaps und Elevate:** **nicht** in die App einbauen, weder bündeln noch Links direkt auf die Dateien setzen (laut Betreiber verboten bzw. nur mit schriftlicher
  Erlaubnis; Elevate ist nicht kommerziell). Erlaubt bleibt: Link auf die Webseite des Anbieters und **„Karte/Theme aus Dateien importieren“**, damit der Nutzer selbst
  geladene Dateien einbringt. Diesen Import gibt es **noch nicht** (nur Download aus dem Katalog) – für v1 sinnvoll nachzurüsten.

### Cachebox-Autor

Sie haben Cachebox für Android entwickelt und gestaltet und stehen im Play Store unter Ihrem Namen. Das klärt die **Herkunft der eigenen Entwürfe** (Logo, Skin, Knöpfe)
weitgehend. Offen bleiben: (1) Teile, die **Dritte** beigetragen haben (Mitentwickler, z. B. Ging-Buh als heutiger Betreuer; GPL-Köpfe im Code verlangen die Zustimmung
aller Urheber, wenn der Code selbst genutzt würde – der Swift-Neubau tut das nicht), (2) die **Cachetyp- und Attribut-Icons**, die von Groundspeak stammen oder ihnen
nachempfunden sind, (3) Schrift `micross.ttf`. Praktisch: Skin und Logo mit eigener Urheberschaft nutzen, Groundspeak-nahe Icons und fremde Beiträge ersetzen oder
schriftlich freigeben lassen. Das App-Icon selbst (mit „TEST VERSION“) bleibt zu ersetzen.

## 2. Vor dem Einreichen (Technik und Pflichtdateien)

1. **`PrivacyInfo.xcprivacy` anlegen** – gibt es im Projekt nicht, ist Pflicht. Der Code benutzt: `UserDefaults` (Grund `CA92.1`),
   Dateizeitstempel (`C617.1`, in Track-/Bildspeicher), freien Speicher (`E174.1`). Tracking: keines, kein Tracking-Domain-Eintrag.
   Erhobene Daten für das Datenschutz-Etikett: Standort (nur auf dem Gerät, nicht an uns), bei iCloud-Abgleich Nutzerinhalte
   (liegen in der privaten iCloud des Nutzers). Prüfen, dass kein Swift-Paket eine eigene Pflichtdatei braucht (es sind nur eigene Pakete).
2. **CloudKit-Schema in Production veröffentlichen.** Bisher gilt Development (`CKSyncEngine` legt die Record-Typen dort selbst an). App-Store-Builds
   sprechen mit Production: In der CloudKit-Konsole des Containers `iCloud.de.longri.icachebox` das Development-Schema nach Production
   bereitstellen. Sonst schlägt der Abgleich für jeden Store-Nutzer still fehl. **Das lässt sich nicht zurücknehmen** – zuerst alle
   Record-Typen und Felder so festlegen, wie sie bleiben sollen.
3. **`aps-environment`** steht in `iCacheBox.entitlements` auf `development`. Beim Export für den App Store setzt Xcode `production`; am fertigen
   Archiv mit `codesign -d --entitlements :- iCacheBox.app` nachsehen.
4. **`ITSAppUsesNonExemptEncryption = NO`** in die Info.plist (die App nutzt nur Apples Verschlüsselung/HTTPS), sonst fragt Connect bei jedem Build.
5. **Hintergrund-Ortung (`UIBackgroundModes = location`)** und **ATS-Ausnahme** für `repository.freizeitkarte-osm.de` (nur HTTP) in den
   Prüfer-Hinweisen erklären (2.5.4, ATS-Frage). Der Zwecktext der Ortung nennt Annäherung und Track schon.
6. **iPad:** Die App meldet iPhone und iPad (`TARGETED_DEVICE_FAMILY = 1,2`), das Layout ist laut `CLAUDE.md` nie geprüft. Entweder auf dem iPad mini
   durchtesten (Karte, Slider, Menüs, Sheets) – dann auch 13-Zoll-Screenshots – oder für v1 auf **nur iPhone** stellen. Empfehlung: erst iPhone.
7. **Versionsabfrage gegen GitHub** (`GitHubVersionCheck`, „Stand auf GitHub“ in Mehr/Über) hat für Store-Nutzer keinen Sinn und sendet Anfragen
   an Dritte: im Release-Build ausblenden (Datenschutz!). Ebenso die Git-Zeilen (`ICBGitBranch` …) in Über.
8. **Texte mit „Android“ / Play Store** (2.3.10): im App-Code nur Kommentare und die Katalog-URL, die Anleitung und die Website erwähnen aber
   „Cachebox für Android“ – in App-Store-Text, Screenshots und Anleitung nicht als Plattformvergleich verwenden.
9. **Kartenattribution:** „© OpenStreetMap-Mitwirkende“ steht nur in der Katalogansicht (`MapCatalog.attribution`). Auf der Karte selbst
   gut sichtbar einblenden (ODbL verlangt es) und die Karten-/Theme-Lizenzen (FZK CC BY 3.0, mapsforge LGPL) unter „Über › Lizenzen“ aufführen.
10. **Lizenzen:** `Packages/Mapsforge` steht unter LGPL-3.0; das gilt auch in der App – Quelltext bleibt öffentlich, in „Über“ Lizenztext und Link
    zum Quelltext. Der Verzicht auf die Relink-Pflicht beim mapsforge-Fork im Cachebox-Repo ist laut `UI-KONZEPT.md` **nicht geprüft** → klären.
    Das Repo ist öffentlich (die GitHub-Abfrage der App arbeitet ohne Token): Wer will, baut die App selbst mit allem freigeschaltet. Das ist bei
    Apache-2.0 hinnehmbar, soll aber bewusst sein (Abschnitt 4).
11. **Lokalisierung:** Die Oberfläche ist deutsch geschrieben (`Text("…")` im Quelltext, kein String-Katalog). Ohne Englisch ist die Zielgruppe
    deutschsprachig; für den App Store einen Titel/Text zumindest auf Deutsch und Englisch führen. Ein `.xcstrings`-Katalog ist später nachrüstbar.
12. **Test-/Debug-Reste:** `CloudSync.log` und andere `print`-Zeilen gehen in die Konsole (nur Namen, keine Inhalte) – für Release prüfen. Keine
    `GeocachingKeys.plist` mit Schlüsseln ins Archiv (liegt in `.gitignore`).
13. **Prüfer-Zugang (2.1):** Der Prüfer braucht kein geocaching.com-Konto, wenn alles Wesentliche ohne läuft. In die Hinweise: Link auf eine Beispiel-GPX
    (Teilen › iCacheBox), Kartendownload braucht kein Konto, Beschreibung der Hintergrund-Ortung.
14. **Selbsttest vor dem Einreichen:** Release-Build auf iPhone und (falls aktiv) iPad, neue Installation mit leerem Bundle, Karte laden, GPX importieren, Tracks,
    Dunkelmodus, Hoch-/Querformat, VoiceOver-Grundlauf, kein Absturz bei verweigerter Standort-/Mitteilungsfreigabe.
    Danach **TestFlight** (intern, dann extern ein paar Tage) – ein externer Test braucht ebenfalls die App-Prüfung (Beta App Review).

## 3. App Store Connect – was Sie tun müssen

1. **Apple Developer Program** ist bezahlt (Team `F2US4NE4MH`, 99 USD/Jahr). Es muss aktiv bleiben, sonst verschwindet die App aus dem Store.
2. **Verträge, Steuern, Bank** (Connect › Vereinbarungen): „Vereinbarung für kostenpflichtige Apps“ annehmen, Bankverbindung und Steuerformulare ausfüllen –
   erst dann können Käufe ausgezahlt werden (kostenlose Apps brauchen das nicht).
3. **EU-Händlerstatus (DSA):** Wer kostenpflichtige Inhalte anbietet, ist „Trader“. Name, Anschrift, Telefon und E-Mail werden dann im App Store **öffentlich**
   angezeigt. Eine Geschäftsadresse/Postfach und eine eigene Mailadresse verwenden, nicht die private.
4. **Small Business Program** beantragen (15 % statt 30 % Provision bei unter 1 Mio. USD Jahresumsatz).
5. **App anlegen:** Bundle-ID `de.longri.icachebox`, Name (prüfen, ob „iCacheBox“ frei ist), Untertitel, Beschreibung, Schlüsselwörter, Kategorie (Navigation oder
   Reisen), Support-URL, Datenschutz-URL, Marketing-URL (Website), Copyright, Altersfreigabe (Fragebogen; UGC-Logs von geocaching.com können eine höhere
   Einstufung auslösen), Exportvorschriften, Inhaltsrechte (siehe Blocker 3).
6. **Screenshots:** iPhone 6,9" (und 6,5" je nach Anforderung), bei iPad-Support 13". Die Anleitung hat brauchbare Aufnahmen, die aber das Cachebox-Skin und
   „Android“-nahe Begriffe zeigen können – neu aufnehmen, ohne Fremdmarken.
7. **Datenschutz-Etikett** („App Privacy“) passend zu `PrivacyInfo.xcprivacy` ausfüllen.
8. **In-App-Käufe** (falls Premium): Produkt(e) anlegen, Referenzname, Preisstufe, Anzeigename, Beschreibung, Screenshot der Kaufseite, in der Version mit
   einreichen.
9. **Build hochladen:** Xcode › Product › Archive › Distribute App › App Store Connect (Signierung „Automatic“ mit dem Distribution-Profil). `MARKETING_VERSION`
   1.0.0; die Build-Nummer kommt aus der Zahl der Commits (`CFBundleVersion`) und steigt von selbst – sie muss pro Version eindeutig sein.
10. **Prüfer-Hinweise** schreiben (Abschnitt 2, Punkt 5 und 13), dann **Zur Prüfung einreichen**. Erste Prüfung dauert meist 1–2 Tage; Ablehnungen kommen mit Begründung.
11. **Nach der Freigabe:** Support-Mail beantworten, Abstürze unter „TestFlight/Absturzberichte“ ansehen, Updates über denselben Weg.

## 4. Premium-Vorschlag

### Randbedingungen, die das Modell bestimmen
- **Apple verlangt In-App-Kauf** (Guideline 3.1.1) für freigeschaltete Funktionen – kein PayPal, keine Website-Kasse in der App.
- **Nichts bezahlpflichtig machen, was von geocaching.com lebt** (Pocket Queries, Suche, Logs/Bilder holen, Log-Upload, Trackables). Das Geld für Zugriff auf
  Daten, deren Nutzung die Nutzungsbedingungen des Dienstes nicht decken, verschärft Blocker 3 deutlich (5.2.2) und kann Groundspeak zum Einschreiten bringen.
- **Die kostenlose Stufe muss voll brauchbar bleiben:** GPX-Import, Listen, Filter, Karte mit Freizeitkarte-Download, Kompass, Navigieren, Wegpunkte, Hinweis, Notiz,
  Parkplatz, Entwürfe. Sonst bewertet die Zielgruppe die App schlecht, und die Cachebox-Fans sind kostenlose Software gewohnt.
- **Das Repo ist öffentlich unter Apache-2.0:** Eine Sperre im Quelltext hält niemanden auf, der selbst baut. Das ist hinnehmbar, wenn man den Kauf als „bequem und
  unterstützt die Entwicklung“ verkauft statt als Kopierschutz. Wer es anders will, müsste den App-Teil schließen (anderes Lizenzmodell) – das ist eine
  Grundsatzentscheidung, nicht nur eine Preisfrage.

### Vorschlag: „iCacheBox Pro“ – einmaliger Kauf, ohne Abo
Ein nicht verbrauchbares Produkt (`de.longri.icachebox.pro`), **StoreKit 2**, mit „Käufe wiederherstellen“-Knopf (Pflicht) und Familienfreigabe. Preis: 4,99 € bis 9,99 €.

| Frei | Pro (alles selbst gebaut, ohne Drittdienst) |
|---|---|
| GPX/PQ-ZIP-Import, mehrere Listen, Filter, Suche, Sortierung | **Abgleich über iCloud** zwischen iPhone/iPad |
| Karte (Mapsforge), Kartendownload, Zoom, Kompass-Ausrichtung | **Solver 2** |
| Kompass, Navigieren, Wegpunkt als Ziel, Parkplatz, Annäherung (im Vordergrund) | **Tracks** aufzeichnen und laden |
| Cache-Details, Hinweis (ROT13), Notiz, Fund markieren | **Kartendarstellung vergrößern** (125 – 200 %) |
| Log-Entwürfe schreiben und als Datei exportieren | **Log-Vorlagen**, Schnellzugriffe frei belegen, Annäherung bei gesperrtem Bildschirm |
| Wegpunkte anlegen/ändern, Projektion, Messen | Spätere Ausbauten (Minikarte, Hillshading, Nachtmodus) |

Begründung der Aufteilung: Abgleich, Solver und Tracks sind die Funktionen, die Aufwand und laufende Kosten haben (iCloud-Abgleich), nicht grundlegend sind und die Fans ohnehin
als „Extras“ sehen. Wer nur Caches suchen will, kommt ohne Pro aus. **Bereits Erstelltes bleibt bei Nicht-Kauf erhalten:** Tracks bleiben les- und teilbar, Solver-Zeilen
sichtbar, nur das Neue sperrt – nie Daten wegnehmen.

**Alternative ohne Sperre:** ein **Trinkgeld-Kauf** (verbrauchbarer Kauf „Entwicklung unterstützen“, 2,99 / 4,99 / 9,99 €). Er schaltet nichts frei, ist rechtlich und für die
Prüfung am einfachsten und passt zur Cachebox-Kultur; er bringt aber meist deutlich weniger. Beides lässt sich verbinden (Pro-Kauf plus Trinkgeld-Stufe).

### Rechnung: wie viele Käufe decken den Entwicklerzugang?
Annahme Deutschland, 19 % MwSt., Small Business Program (15 % Provision); andere Länder weichen ab. Netto bei Apple-Auszahlung:

| Preis | nach MwSt. | nach 15 % Provision | Käufe für 99 USD (≈ 95 €) im Jahr |
|---|---|---|---|
| 4,99 € | 4,19 € | ≈ 3,56 € | ≈ 27 |
| 7,99 € | 6,71 € | ≈ 5,71 € | ≈ 17 |
| 9,99 € | 8,39 € | ≈ 7,14 € | ≈ 14 |

Der Entwicklerzugang ist also mit wenigen Dutzend Käufen im Jahr bezahlt – ein bescheidenes Ziel, das ein kleiner Nutzerkreis erreichen kann. Einnahmen sind
steuerpflichtig (Gewerbeanmeldung bzw. Anzeige beim Finanzamt klären, evtl. Kleinunternehmerregelung, Umsatzsteuer auf Apples Auszahlung) – dazu einen Steuerberater fragen.

### Umsetzung im Code (nicht heute, nur der Plan)
1. `ProStore` (`@Observable`, StoreKit 2): `Product.products(for:)`, `purchase()`, `Transaction.currentEntitlements`, `Transaction.updates` beobachten, `AppStore.sync()`
   für „Käufe wiederherstellen“; Status in `AppState`.
2. **Eigene Sperre, nicht in `FeatureLevel`.** `FeatureLevel` (Standard/Erweitert/Expert) steuert die Menge der Menüs, nicht die Bezahlung; beides zu mischen verwirrt Nutzer.
   Stattdessen `MenuEntry.requiresPro`/`MainAction.requiresPro`, geprüft in `AppState.isEnabled`/`perform`: Ohne Pro öffnet der Tipp die Kaufseite statt der Funktion.
3. Kaufseite (`ProView`): Was enthalten ist, Preis aus dem Store, „Kaufen“, „Käufe wiederherstellen“, Link zu Datenschutz/Nutzungsbedingungen. Keine Druck-Texte.
4. `.storekit`-Konfigurationsdatei, damit Kauf, Wiederherstellen und Rückerstattung im Simulator testbar sind; danach Sandbox-Test auf dem Gerät.
5. Der iCloud-Abgleich bleibt für Nutzer, die ihn schon eingeschaltet haben, nach einem Ablauf nicht stumm: Schalter zeigt „Pro nötig“, Daten bleiben lokal erhalten.

## 5. Reihenfolge-Vorschlag

1. Entscheidung Blocker 3 (v1 ohne Webzugriffe oder mit Risiko) und Blocker 2 (Rechte klären/Assets ersetzen) – davon hängt alles ab.
2. Bundle leeren, Icon ersetzen, Datenschutz/Impressum, `PrivacyInfo.xcprivacy`, Exportschlüssel, GitHub-Abfrage in Release aus.
3. iPad entscheiden, Release-Build testen, CloudKit-Schema festschreiben und nach Production bringen.
4. (Optional) Pro-Kauf bauen und im Simulator/Sandbox testen.
5. App Store Connect einrichten (Verträge, DSA-Händlerangaben, Small Business Program), TestFlight, dann Einreichen.
