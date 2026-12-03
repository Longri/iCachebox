# iCachebox – Geocaching-Connector ohne offizielle Partner-API

## 1. Ausgangssituation und Ziel

Groundspeak hat den früheren Partner-API-Zugang für Cachebox 2025 entzogen. Laut der vorliegenden Korrespondenz war eine Wiederherstellung unwahrscheinlich; inzwischen meldet der Projektentwickler eine endgültige Absage. Der Wortlaut dieser letzten Absage liegt nicht vor. Die Gründe für den ursprünglichen Entzug sind nicht bekannt.

Ziel ist eine modular aufgebaute Datenversorgung für iCachebox, die nicht zwingend von der offiziellen GC Live API abhängt. Als technische Referenz dient das öffentliche Android-Projekt c:geo. Dieses Dokument ist eine Entwicklungsgrundlage, keine Zusicherung einer funktionierenden oder genehmigten Web-Anbindung.

## 2. Erkenntnisse aus der bisherigen Recherche

c:geo kombiniert nach der bisherigen Quellcodeanalyse Website-Sitzungen, Cookies, OAuth-Token, interne JSON-Web-Endpunkte und HTML-Parsing. Die Klasse GCWebAPI bezeichnet ihre Schnittstelle ausdrücklich als nicht identisch mit der offiziellen GC Live API. OAuth allein bedeutet daher nicht, dass ein offizieller Partnerzugang vorliegt.

Im Code findet sich ein Hinweis auf ein Gentlemen's Agreement mit Groundspeak und eine Identifikation als c:geo. Inhalt, Reichweite und heutige Gültigkeit dieser Vereinbarung sind nicht unabhängig bestätigt. Eine mögliche Sonderregelung ist nicht auf iCachebox übertragbar.

**Verifikationsstatus:** Die folgenden Angaben stammen aus der vorangegangenen Recherche im Gespräch. Für dieses Dokument wurde kein neuer Live-Test durchgeführt, kein Commit festgeschrieben und kein vollständiger Build erstellt. Die verlinkten Dateien und Endpunkte sind vor der Implementierung erneut am konkreten Commit zu überprüfen.

## 3. Quellcode-Referenzen

Repository: https://github.com/cgeo/cgeo

Basispfad: https://github.com/cgeo/cgeo/tree/master/main/src/main/java/cgeo/geocaching/connector/gc

| Datei | Untersuchungsgegenstand |
|---|---|
| [GCConnector.java](https://github.com/cgeo/cgeo/blob/master/main/src/main/java/cgeo/geocaching/connector/gc/GCConnector.java) | Öffentliche Connector-Funktionen und Aufrufketten |
| [GCLogin.java](https://github.com/cgeo/cgeo/blob/master/main/src/main/java/cgeo/geocaching/connector/gc/GCLogin.java) | Anmeldung, Cookies, Mitgliedschaft, Sitzungsprüfung |
| [GCAuthAPI.java](https://github.com/cgeo/cgeo/blob/master/main/src/main/java/cgeo/geocaching/connector/gc/GCAuthAPI.java) | OAuth und authentifizierte HTTP-Anfragen |
| [GCWebAPI.java](https://github.com/cgeo/cgeo/blob/master/main/src/main/java/cgeo/geocaching/connector/gc/GCWebAPI.java) | JSON-Suche, weitere Web-Funktionen |
| [GCParser.java](https://github.com/cgeo/cgeo/blob/master/main/src/main/java/cgeo/geocaching/connector/gc/GCParser.java) | Cache-Details, Logs, HTML- und JSON-Auswertung |
| [GCConstants.java](https://github.com/cgeo/cgeo/blob/master/main/src/main/java/cgeo/geocaching/connector/gc/GCConstants.java) | Konstanten und Parsing-Muster |
| [GCMap.java](https://github.com/cgeo/cgeo/blob/master/main/src/main/java/cgeo/geocaching/connector/gc/GCMap.java) | Kartensuche; Pfad und aktuelle Zuständigkeit prüfen |
| [GCLoggingManager.java](https://github.com/cgeo/cgeo/blob/master/main/src/main/java/cgeo/geocaching/connector/gc/GCLoggingManager.java) | Log-Upload; nachrangig |
| [Network.java](https://github.com/cgeo/cgeo/blob/master/main/src/main/java/cgeo/geocaching/network/Network.java) | HTTP-Transport und Fehlerbehandlung |

Die Links zeigen auf einen veränderlichen Branch. Vor Entwicklungsbeginn Commit-SHA, Datum, tatsächliche Dateipfade, Methoden, Aufrufketten und Abhängigkeiten dokumentieren. Auch Tests und Testressourcen des Repositorys untersuchen.

## 4. Technische Funktionsbereiche

### 4.1 Anmeldung und Sitzungsverwaltung

Referenz: GCLogin, GCAuthAPI, Network.

Die bisherige Analyse ergab Website-Anmeldung, Cookie-Verwaltung, CSRF-Verifikation, Benutzer- und Mitgliedschaftserkennung sowie eine manuelle Anmeldung über Android-WebView. Eine lokal angesetzte Cookie-Laufzeit von 90 Tagen ist keine serverseitige Gültigkeitsgarantie. OAuth-Token werden verwaltet und bei authentifizierten Anfragen verwendet.

Für eine genehmigte Web-Anbindung sind Login- und Logout-Lebenszyklus, Token-Ablauf, Session-Isolation, Mitgliedschaft, sichere Speicherung und erneute Anmeldung zu spezifizieren. Keine Passwörter, Cookies oder Token protokollieren. Keine fremden Client-Identitäten übernehmen. Keine Umgehung von CAPTCHA, Zugriffssperren, Mitgliedschaftsgrenzen oder sonstigen Schutzmaßnahmen.

### 4.2 Suche

In der bisherigen Analyse identifizierter interner Web-Endpunkt (Referenz, keine öffentliche API-Spezifikation):

`https://www.geocaching.com/api/proxy/web/search/v2`

Referenz: GCWebAPI, insbesondere WebApiSearch. Untersuchte Suchfunktionen: Koordinaten, Kartenausschnitt, Typ, Größe, Owner, D/T, Attribute, Fundstatus, eigene Caches, Archivstatus, Premiumstatus, Versteckdatum und Sortierung. Die tatsächliche Unterstützung und Semantik jedes Filters ist am festgeschriebenen Commit zu prüfen.

Anforderungen: Bounding Box und Umkreissuche, Pagination, Abbruch, Deduplizierung, unvollständige Treffer kennzeichnen, Suchergebnis nicht mit vollständigen Cache-Details verwechseln.

### 4.3 Cache-Details

Referenz: GCParser und GCConstants. c:geo verwendet unter anderem HTML-Parsing. Relevante Felder:

- GC-Code, GUID bzw. interne ID soweit verfügbar, Name, Owner, Typ, Größe.
- Koordinaten, D/T, Versteckdatum, Status, Premiumkennzeichen.
- Kurz- und Langbeschreibung, Hint, Attribute, Favoritenpunkte, Logstatistik.
- Wegpunkte, Spoiler- und Listingbilder, Trackables.
- Persönliche Notizen und korrigierte Koordinaten: konkrete Verfügbarkeit gesondert prüfen.

HTML und JSON in getrennten Parsern verarbeiten. Fehlende Felder nicht als leere Werte interpretieren. HTML für die Darstellung sanitizen; externe Ressourcen nicht unkontrolliert laden. Status wie nicht gefunden, archiviert, nicht veröffentlicht und nicht zugänglich unterscheiden.

### 4.4 Logs

In der bisherigen Analyse identifizierter separater JSON-Endpunkt:

`https://www.geocaching.com/seek/geocache.logbook`

Referenz: GCParser, Methoden getLogs(), loadLogs(), mergeAndStoreLogEntries() (Namen am Zielcommit prüfen).

Untersuchte Kategorien: alle Logs, eigene Logs, Freunde, Owner. Relevante Daten: Log-ID, Typ, Benutzername und ID, Datum, Text, Fundzahl und gegebenenfalls Koordinaten. Logbilder und Pagination gesondert prüfen. Die c:geo-Dokumentation nennt 35 aktuelle Logs als Standard; dies ist keine nachgewiesene Servergrenze.

Anforderungen: Merge anhand stabiler Log-ID und Provider, chronologische Sortierung, keine Löschung lokaler Logs aufgrund einer verkürzten Serverliste, Offline-Entwürfe separat halten, Bearbeitungen berücksichtigen.

### 4.5 Weitere Funktionen

Trackable-Inventar, Trackables im Cache, Favoritenpunkte und D/T-Matrix wurden in der bisherigen Analyse als weitere Web-API-Funktionen identifiziert. Konkrete Verträge und Datenmodelle sind noch zu untersuchen. Log-Upload, Trackable-Aktionen und Änderungen persönlicher Daten sind getrennte Schreibfunktionen und nicht Bestandteil des ersten MVP.

## 5. Architekturvorschlag

Die bestehende iCachebox-Architektur wurde für dieses Dokument nicht untersucht. Die folgende Java-Struktur ist ein Vorschlag, kein bereits abgestimmtes Refactoring. Plattformneutralen Kern anstreben; insbesondere Android-, LibGDX- und gegebenenfalls iOS-spezifische Abhängigkeiten getrennt halten.

```text
icb-geocaching-connector/
  api/             Provider-Interfaces, DTOs, Capabilities
  model/           Cache, Log, Waypoint, Trackable
  service/         Aktualisierung, Merge, Fehlerbehandlung
  provider/gpx/    GPX und Pocket Queries
  provider/okapi/  Opencaching
  provider/gcweb/  optional, nur nach geklärter Genehmigung
  provider/gclive/ optional, falls später autorisiert
  transport/       HTTP-Abstraktion
  session/         sichere Sitzungsverwaltung
  parser/          HTML- und JSON-Parser
  tests/           Fixtures, Unit- und Integrationstests
```

```java
public interface GeocacheProvider {
    String id();
    Set<ProviderCapability> capabilities();
    SearchPage search(SearchCriteria criteria);
    Optional<Geocache> loadCache(String geocode);
    LogPage loadLogs(String geocode, LogQuery query);
}
```

Die Typen sind Entwurfsskizzen, noch nicht implementiert. Capabilities beispielsweise SEARCH, DETAILS, LOGS, OWN_LOGS, FRIEND_LOGS, WAYPOINTS, CORRECTED_COORDINATES, PERSONAL_NOTES, TRACKABLES, IMAGES, POST_LOG, GPX_IMPORT. Nicht unterstützte Funktionen explizit deaktivieren. Netzwerkoperationen abbrechbar und außerhalb des UI-Threads ausführen.

### Datenhaltung und Merge

- Primärschlüssel aus Provider und externem Code bzw. stabiler ID.
- Herkunft, Abrufzeit, Aktualisierungszeit und Vollständigkeit speichern.
- Suchtreffer dürfen vollständige Beschreibungen nicht überschreiben.
- Persönliche Koordinaten, Notizen und Offline-Logs getrennt von öffentlichen Daten halten.
- Transaktionale Updates, idempotenter Import, eindeutige Log-IDs.
- Keine zentrale Sammlung oder Weiterverteilung fremder Kontodaten ohne passende Rechte.

### Bibliotheken als Ausgangspunkt

c:geo nutzt nach bisheriger Analyse unter anderem Jsoup, Jackson, OkHttp, Apache Commons und RxJava. Für iCachebox zunächst vorhandene Bibliotheken und Plattformkompatibilität prüfen. Keine Versionen ungeprüft festlegen. Android-spezifische Klassen nicht direkt in den plattformneutralen Kern übernehmen.

## 6. Fehlerbehandlung und Betrieb

Typisierte Fehler: AUTH_REQUIRED, SESSION_EXPIRED, FORBIDDEN, MEMBERSHIP_REQUIRED, NOT_FOUND, RATE_LIMITED, NETWORK_ERROR, PARSER_CHANGED, PROVIDER_UNAVAILABLE, UNSUPPORTED.

HTTP 401/403 nicht durch wiederholte automatische Anmeldeversuche oder alternative Identitäten umgehen. Bei 429 Retry-After respektieren und Abrufe begrenzen. Bei Strukturänderungen Parser kontrolliert fehlschlagen lassen, vorhandene Daten erhalten und Provider gegebenenfalls deaktivieren. Keine unbegrenzten Hintergrundabfragen. Diagnoseprotokolle ohne Geheimnisse und persönliche Inhalte.

Historischer Fehlerbericht: https://github.com/cgeo/cgeo/issues/16977 (403 bei OAuth-Token-Abfrage laut bisheriger Recherche; erneut prüfen).

## 7. Lizenz und Zugriffsrechte

c:geo: https://github.com/cgeo/cgeo/blob/master/LICENSE

Nach bisheriger Recherche Apache License 2.0. Übernahme und Veränderung von Code grundsätzlich möglich, auch in nicht vollständig quelloffenen Projekten. Bei Weitergabe Lizenztext und erforderliche Urheberrechts- und NOTICE-Hinweise erhalten, geänderte Dateien kennzeichnen, Drittbibliotheken separat prüfen. Die Lizenz am ausgewählten Commit und gegebenenfalls abweichende Dateilizenzen überprüfen.

Die Code-Lizenz gewährt keine Nutzungsrechte an Groundspeak-Daten, Marken oder internen Schnittstellen.

Groundspeak Terms of Use: https://www.geocaching.com/policies/en/terms-of-use/

Die bisherige Recherche verwies auf Abschnitt 2.4 der Fassung vom 4. März 2026 und Einschränkungen automatisierter Abrufe, Scraping und undokumentierter Funktionen. Aktuelle Fassung und konkrete Genehmigungen vor produktiver Nutzung prüfen. Eine Ablehnung der Partner-API ist keine Genehmigung für Web-Scraping. Risiken: Kontosperren, Schnittstellenänderungen, vertragsrechtliche Folgen. Keine Identifikation als c:geo oder Nutzung seiner etwaigen Sonderrechte.

Hintergrunddiskussion: https://github.com/cgeo/cgeo/discussions/9814

## 8. Sofort umsetzbare Alternativen

### GPX und Pocket Queries

Offizielle Hilfe: https://www.geocaching.com/help/index.php?id=12&pg=kb.printer.friendly

Nach bisheriger Recherche: einzelne GPX-Dateien enthalten bis zu 20 Logs, Pocket Queries typischerweise 5 Logs je Cache und bis zu 1000 Caches je Query. Einzel-GPX auch für Basic-Mitglieder, Pocket Queries für Premium. Aktuelle Limits und Mitgliedschaftsregeln vor Umsetzung prüfen.

Import von GPX und ZIP, Groundspeak-XML-Erweiterungen, Wegpunktdateien, Attribute, Logs, Status, Beschreibung und Hint. Sichere XML-Verarbeitung ohne externe Entitäten, ZIP-Größenlimits, keine Pfadtraversierung. Wiederholte Importe müssen bestehende Daten aktualisieren statt duplizieren. Benutzerinitiierter Import aus rechtmäßig erhaltenen Dateien; keine automatische Weiterverteilung.

### Opencaching OKAPI

- https://www.opencaching.de/okapi/
- https://wiki.opencaching.de/index.php/OKAPI

Dokumentierte Schnittstelle für Opencaching-Daten. Authentifizierung, Lizenz, Limits und Funktionen anhand der offiziellen Dokumentation implementieren. Kein Ersatz für Groundspeak-GC-Daten, aber eigenständiger Provider.

## 9. Implementierungsplan

1. Bestehendes iCachebox-Projekt untersuchen: Build, Plattformen, Datenbank, Modelle, bisherige API-Aufrufstellen, GPX-Import und UI.
2. c:geo-Commit festschreiben, Lizenz und Abhängigkeiten inventarisieren, relevante Aufrufketten und Tests dokumentieren.
3. Provider-Interface und Datenmodelle mit bestehendem Projekt abstimmen. Capability-Matrix erstellen.
4. GPX-Provider und Merge-Logik implementieren, vorhandenen Import wiederverwenden. OKAPI optional ergänzen.
5. HTML-/JSON-Parser anhand rechtmäßig verfügbarer, anonymisierter Fixtures untersuchen und testen; keine Live-Abfragen als Voraussetzung.
6. Für eine Web-Anbindung Zugriffserlaubnis und zulässige Funktionen klären. Erst dann konkrete HTTP-Verträge, Parameter, Antwortschemas, Authentifizierung und Limits anhand genehmigter Tests verifizieren.
7. Optionalen Web-Provider hinter Feature-Flag integrieren; standardmäßig deaktiviert bis Freigabe. Kein Rückgriff auf fremde Client-Identitäten.
8. UI, Offline-Verhalten, Fehlerzustände, Datenschutz und Lizenzhinweise prüfen. Schreibfunktionen separat planen.

## 10. Test- und Abnahmekriterien

| Test | Erwartung |
|---|---|
| Wiederholter GPX-Import | Keine Duplikate |
| Suchtreffer nach Detailimport | Vollständige Details bleiben erhalten |
| Log-Merge | Stabile IDs, lokale Entwürfe bleiben erhalten |
| Fehlende JSON-Felder | Kein Datenverlust |
| Geändertes HTML | Kontrollierter Parserfehler |
| Abgelaufene Sitzung | Benutzer erhält verständlichen Hinweis |
| 403 / 429 | Kein Umgehungsversuch; kontrollierter Stopp bzw. Wartezeit |
| Offline-Modus | Vorhandene Daten bleiben nutzbar |
| Zwei Benutzer | Keine Vermischung von Sessions oder persönlichen Daten |
| Premium-Beschränkung | Kein Zugriff auf nicht freigegebene Inhalte |
| Bösartige XML-/ZIP-Datei | Sicherer Abbruch |
| Provider deaktiviert | Restliche Anwendung bleibt funktionsfähig |

Unit-Tests mit synthetischen Fixtures, Mock-HTTP-Server und Regressionstests. Live-Integrationstests nur für genehmigte Schnittstellen. Testdaten und Logs dürfen keine Zugangsdaten enthalten.

## 11. Offene Punkte und Grenzen

- Endgültiger Absagetext und Gründe des API-Entzugs fehlen.
- Keine bestätigte Erlaubnis zur Nutzung der internen Web-Schnittstellen durch iCachebox.
- c:geo-Commit, aktuelle Dateipfade, konkrete HTTP-Methoden, Parameter, Token-Lebenszyklus, JSON-Schemas, Pagination und serverseitige Limits nicht abschließend verifiziert.
- Keine Live-Anmeldung, kein Live-Download, kein Build und keine Implementierung in diesem Dokument.
- Keine Prüfung des bestehenden iCachebox-Quellcodes oder der Plattformanforderungen.
- Architektur und Modulname sind Vorschläge, keine verbindlichen Projektentscheidungen.

## 12. Arbeitsauftrag für eine spätere Codex-Sitzung

Lies dieses Dokument und untersuche zunächst das vorhandene iCachebox-Projekt. Verändere noch keine Dateien, bevor die bestehenden Modelle, Provider, Build-Konfiguration und Importfunktionen identifiziert sind. Prüfe die öffentlichen c:geo-Quellen an einem festgeschriebenen Commit und erstelle eine nachvollziehbare Zuordnung der relevanten Funktionen, Abhängigkeiten und Tests. Unterscheide belegte Fakten von Annahmen. Erstelle anschließend einen konkreten Integrationsplan und implementiere zuerst den unabhängigen Provider-Kern sowie rechtmäßig nutzbare Importquellen. Verwende für Parser- und Netzwerkentwicklung lokale Fixtures und Mock-Server. Aktiviere einen Groundspeak-Web-Provider erst bei geklärter Zugriffsberechtigung. Erhalte vorhandene Daten, persönliche Notizen und Offline-Funktionen. Dokumentiere alle Änderungen, Lizenzhinweise, Tests und offenen Fragen.
