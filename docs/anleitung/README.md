# iCacheBox – Anleitung

iCacheBox ist Cachebox für das iPhone: deine Geocaches und Offline-Karten auf dem Gerät, auch dort, wo es kein Netz gibt.
Diese Anleitung beschreibt den aktuellen Prototyp (Stand Dezember 2026). Was noch fehlt, steht am Ende.

## Überblick

![Kompass mit den fünf Knöpfen](bilder/kompass.png)

Unten sitzen wie in Cachebox fünf Knöpfe. Jeder gehört zu einem Bereich mit mehreren Ansichten:

| Knopf | Ansichten und Funktionen |
| --- | --- |
| **Cacheliste** (Stapel) | Die Caches der geöffneten Liste, sortiert nach Entfernung; Import und Listen. Außerdem **Teilen** des gewählten Caches, der **Parkplatz** und – nach rechts gewischt – dein **Trackable**-Inventar. |
| **Cache** (Dose) | Alles zum gewählten Cache: **Beschreibung**, **Wegpunkte**, **Logs**, **Spoiler**, dazu **Hinweis**, **Notizen** und **Im Browser öffnen**. |
| **Navigation** (N-Pfeil) | **Karte** und **Kompass**, **Tracks** (nach links wischen), **Navigieren** mit Apple Karten und **Karten und Themes** (Download). |
| **Werkzeuge** (Schraubenschlüssel) | **Logs schreiben** und die **Entwürfe** dazu, den **Solver**; Foto, Video und Sprachnotiz folgen noch. |
| **Sonstiges** (Zahnrad) | **Mehr**: Geocaching-Konto, GPX-Import, Pocket Queries, Karten und Themes, **Schnellzugriffe**, **Einstellungen**, **Hilfe** (noch leer), **Willkommensseite zeigen** und **Über** (Version und Build-Zeit); außerdem die **Taschenlampe** und der **Parkplatz**. |

Der gewählte Cache steht oben als Leiste über jeder Ansicht. Ziehst du sie herunter, erscheinen darüber die
**Zusatzknöpfe** (mehr dazu im Abschnitt „Der gewählte Cache und die Zusatzknöpfe“).

Die Menüs sehen aus wie in Cachebox: ein grüner Kasten mit Titel, die Einträge als helle Felder, ein Häkchen
vor dem, was eingeschaltet ist. Ein Pfeil `>` rechts öffnet ein Untermenü, `<` oben links führt zurück.

## Die fünf Knöpfe

![Menü des Navigations-Knopfs](bilder/menue.png)

Die Knöpfe funktionieren wie in Cachebox:

- **Antippen** zeigt die Ansicht des Knopfs, und zwar die, die du dort zuletzt hattest. Beim ersten Mal ist das die
  Grundansicht (Cacheliste, Beschreibung, Karte, Mehr). Der Werkzeuge-Knopf hat keine Grundansicht und öffnet gleich
  sein Menü.
- Der Knopf der gezeigten Ansicht ist **gelb**. Tippst du ihn noch einmal an, öffnet sich sein **Menü**: oben die
  Funktionen der gezeigten Ansicht (zum Beispiel Sortieren und Filter bei der Liste, „Ansicht“ beim Kompass),
  darunter alle Ansichten und Funktionen des Knopfs. Drei Punkte unten rechts im Knopf zeigen, dass die Ansicht
  eigene Funktionen hat; rot sind sie, solange ein Filter gesetzt ist.
- **Wischen** über einen Knopf springt direkt zu einer Funktion, ohne Menü. Welche Richtung wohin führt, steht als
  kleiner Pfeil im Menü, zum Beispiel beim Navigations-Knopf: nach oben **Karte**, nach rechts **Kompass**, nach
  unten **Navigieren**.
- **Lange drücken** öffnet das Menü mit allen Funktionen des Knopfs, egal welche Ansicht gerade zu sehen ist.

Ist ein Filter in der Cacheliste gesetzt, ist der Cacheliste-Knopf **rot**. Ausgegraute Einträge im Menü gibt es
noch nicht (siehe „Noch nicht enthalten“). Wie viel in den Menüs steht, bestimmt der **Funktionsumfang**
(siehe unten): im voreingestellten „Standard“ fehlen selten gebrauchte Einträge wie „Tracks“ ganz.

Während du tippst (Suche, Import), verschwinden die Knöpfe hinter der Tastatur.

## Erste Schritte

1. Lade eine GPX-Datei oder Pocket Query auf dein iPhone, zum Beispiel aus einer Mail oder über die Dateien-App.
2. Öffne die **Cacheliste** und tippe auf **GPX importieren**. iCacheBox legt dabei deine erste Liste
   „Meine Caches“ an.
3. Erlaube beim ersten Mal den Zugriff auf deinen Standort. Dann sortiert die App die Caches nach Entfernung und zeigt
   Richtung und Abstand zu jedem Cache.
4. Lade unter **Sonstiges › Karten und Themes** (oder im Menü des Navigations-Knopfs) eine Offline-Karte deiner
   Gegend.

Die **Willkommensseite**, die beim ersten Start erscheint, holst du unter **Sonstiges › Mehr › Willkommensseite zeigen**
jederzeit zurück.

## Caches importieren

![Importieren](bilder/import.png)

iCacheBox liest GPX-Dateien, wie sie geocaching.com, GSAK, c:geo und Opencaching erzeugen
(GPX 1.0 und 1.1 mit Groundspeak-Erweiterung), und Pocket Queries als ZIP-Datei.

So importierst du:

1. Tippe in der **Cacheliste** oben rechts auf **⋯ › GPX importieren** (dasselbe steht im Menü des
   Cacheliste-Knopfs) oder gehe zu **Sonstiges › GPX importieren**.
2. Wähle unter **Importieren in** die Liste, in die die Caches sollen: die geöffnete, eine andere oder eine
   **Neue Liste** mit eigenem Namen.
3. Tippe auf **Dateien wählen** und wähle eine oder mehrere Dateien aus. Mehrere Dateien auf einmal sind kein
   Problem.

Oben erscheint dann eine Anzeige mit dem Fortschritt, am Ende mit einer Zusammenfassung, zum Beispiel
„301 neue Caches, 159 Wegpunkte, 780 Logs“. Mit **Abbrechen** hältst du einen langen Import an; was bis dahin
gelesen ist, bleibt in der Liste. Nach dem Import ist die Zielliste geöffnet.

**Schneller Weg:** Eine GPX- oder ZIP-Datei lässt sich auch direkt aus Dateien, Mail oder Safari öffnen:
**Teilen › iCacheBox**. Sie landet dann in der geöffneten Liste.

**Pocket Queries:** Eine Pocket Query besteht aus zwei Dateien, den Caches (`1234567.gpx`) und den zusätzlichen
Wegpunkten (`1234567-wpts.gpx`). Importiere einfach die ZIP-Datei; iCacheBox ordnet Parkplätze, Stationen und
Finals ihren Caches zu.

**Erneut importieren:** Importierst du einen Cache, der schon in der Liste ist, aktualisiert iCacheBox ihn mit den
neuen Daten (Beschreibung, Status, Logs). Erhalten bleiben deine Notiz, deine Favoriten-Markierung, korrigierte
Koordinaten und die Markierung „gefunden“. Eine leere Beschreibung in der neuen Datei überschreibt die alte nicht.

### Pocket Queries direkt von geocaching.com holen

![Pocket Queries](bilder/pocket-queries.png)

Hast du den Zugriff auf geocaching.com eingeschaltet und dich angemeldet (siehe „Dein geocaching.com-Konto“),
musst du die ZIP-Datei nicht mehr selbst herunterladen und weiterreichen. **Sonstiges › Pocket Queries** zeigt
die Pocket Queries deines Kontos, die geocaching.com schon erzeugt hat – dieselben, die auf der Webseite zum
Herunterladen bereitliegen. Zu jeder stehen die Zahl der Caches, wann sie erzeugt wurde und wie lange sie noch
bereitliegt (geocaching.com hält sie sieben Tage).

Ein Tipp auf eine Zeile holt die ZIP-Datei und importiert sie gleich. Wohin, sagt **Importieren in** oben:

- **Liste je Pocket Query** (Voreinstellung) legt für jede Query eine Liste mit ihrem Namen an. Lädst du
  dieselbe Query später wieder, wird dieselbe Liste aktualisiert.
- Oder du wählst die geöffnete oder eine andere Liste; dann landet alles dort.

Denselben Weg gibt es im Importfenster unter **Pocket Queries von geocaching.com …**. Pocket Queries anlegen
und erzeugen lassen kannst du weiter nur auf geocaching.com selbst, und nur als Premium-Mitglied.

### Caches um einen Punkt herunterladen

![Caches herunterladen](bilder/caches-herunterladen.png)

Für eine schnelle Runde brauchst du keine Pocket Query: **Caches herunterladen …** im Menü der Cacheliste
(oder im ⋯-Menü, oder im Importfenster) sucht Caches rund um einen Punkt – wie der Dialog „Import über
Position“ in Cachebox. Auch dafür muss der Zugriff auf geocaching.com eingeschaltet und angemeldet sein.

Oben steht der Mittelpunkt. Woher er kommt, sagen die drei Knöpfe darunter:

- **Vom GPS** – deine jetzige Position.
- **Von Karte** – der Mittelpunkt der Karte, so wie du sie zuletzt verschoben hast.
- **Ort** – ein Feld für einen Namen; **Suchen** daneben zeigt die Treffer, ein Tipp darauf setzt den
  Mittelpunkt.

Ein Tipp auf den gelben Koordinaten-Knopf öffnet wie überall die Koordinateneingabe, du kannst den Punkt also
auch von Hand eintippen.

Darunter stellst du ein, was geholt wird:

- **Radius** in Kilometern, mit **−** und **+** in Schritten. Gesucht wird von innen nach außen; am Rand des
  Radius hört iCacheBox auf.
- **Max. Caches** – die Obergrenze. Sie schützt dich davor, in einer Großstadt tausende Dosen zu laden.
- **Titel** und **Owner** – nur Caches, deren Name das Wort enthält bzw. die diesem Owner gehören.
- **veröffentlicht** – der Knopf links schaltet durch **X** (egal), **<=** (vorher), **=** (genau an dem Tag)
  und **>=** (danach); daneben wählst du das Datum.
- **Liste** – wohin die Caches sollen. Steht dort ein noch unbekannter Name, wird die Liste angelegt und
  danach geöffnet.
- **Nur verfügbare** lässt deaktivierte und archivierte Caches weg. **Keine eigenen** und **Keine Funde**
  blenden deine eigenen Dosen und deine Funde aus – das kann geocaching.com nur für Premium-Mitglieder, der
  Dialog sagt es dir.

**Suchen** holt die Treffer und schreibt sie in die Liste; darunter steht danach, wie viele es waren und wie
viele davon neu sind. Vorhandene Caches werden aktualisiert, deine Notiz, Favoriten, Fund-Markierungen und
korrigierten Koordinaten bleiben wie beim GPX-Import erhalten. Premium-Caches, die geocaching.com dir ohne
Koordinaten schickt, werden gezählt und übersprungen.

Was so geladen wird, ist eine Übersicht: Name, Typ, Größe, D/T, Owner, Favoritenpunkte und Position.
**Beschreibung, Hinweis, Wegpunkte und Logs sind nicht dabei** – die holt **Cache aktualisieren** beim
einzelnen Cache. Du musst dir das nicht merken: Öffnest du die Beschreibung eines solchen Caches, sagt
iCacheBox es dir dort und bietet einen Knopf an (siehe „Fehlende Beschreibung nachladen“).

## Listen verwalten

![Listen wechseln](bilder/listenmenue.png)

Wie in Cachebox ist jede Liste eine eigene Datenbank, zum Beispiel eine für zu Hause und eine für den Urlaub.

- **Liste wechseln:** Tippe in der **Cacheliste** auf den Namen der Liste oben in der Mitte und wähle eine andere.
  iCacheBox merkt sich je Liste den zuletzt gewählten Cache.
- **Listen verwalten:** Im selben Menü öffnet **Listen verwalten** die Übersicht mit Anzahl der Caches,
  Speicherbedarf und letztem Import.
- **Neue Liste:** In der Übersicht mit **+**.
- **Umbenennen oder löschen:** Eine Liste nach links wischen oder lange drücken. Löschen entfernt die Liste mit
  allen Caches, Notizen und Markierungen; das lässt sich nicht rückgängig machen.

![Listen verwalten](bilder/listen.png)

## Die Cacheliste

![Cacheliste](bilder/liste.png)

Jede Zeile zeigt:

- links das Symbol des Cache-Typs wie in Cachebox (bei korrigierten Koordinaten in der „gelösten“ Variante),
  darauf ein Smiley für gefunden, ein Herz für Favorit und ein Verbotszeichen, wenn der Cache deaktiviert ist, bzw.
  ein Leitkegel, wenn er archiviert ist;
- den Namen (rot, wenn der Cache nicht verfügbar ist, durchgestrichen, wenn er archiviert ist);
- den GC-Code und, falls vorhanden, die Zahl der zusätzlichen Wegpunkte;
- rechts die Entfernung und einen Pfeil in Richtung des Caches;
- unten über die ganze Breite wie in Cachebox die Größe als Buchstabe und Balken (M = Micro, S = Small,
  R = Regular, L = Large, V = virtuell, O = andere), Schwierigkeit (D) und Gelände (T) als Sterne, dazu
  Trackables und Favoritenpunkte, falls vorhanden.

Der gewählte Cache ist gelb hinterlegt.

Über der Liste steht, wie viele Caches du siehst, zum Beispiel „200 von 301 Caches · nach Entfernung“.

**Cache wählen:** Antippen wählt den Cache und öffnet seine Details. Nach rechts wischen zeigt ihn auf der Karte,
nach links wischen markiert ihn als Favorit. Langes Drücken bietet außerdem **Als gefunden markieren**.

**Suchen:** Das Suchfeld findet Caches nach Name, GC-Code oder Owner.

**Sortieren:** Unter **⋯ › Sortieren** stehen Entfernung, Name, GC-Code, Schwierigkeit, Gelände, Neueste zuerst
und Favoritenpunkte zur Wahl. Ohne Standort misst iCacheBox die Entfernung vom gewählten Cache aus; der Pfeil ist
dann grau.

**Filtern:** Das Filtersymbol oben links öffnet den Filter. Es ist gefüllt, solange ein Filter aktiv ist.

![Filter](bilder/filter.png)

- **Vorlagen:** „Alle Caches“ oder „Noch zu finden“ (nicht gefunden, verfügbar, nicht archiviert).
- **Status:** Für Gefunden, Deaktiviert, Archiviert und Favoriten jeweils „Alle“, „Nur“ oder „Ohne“.
- **Schwierigkeit und Gelände:** Bereich von 1 bis 5.
- **Favoritenpunkte:** Mindestzahl in Stufen von 1 bis 500. Caches, deren Punktzahl iCacheBox nicht kennt,
  zählen als 0 und fallen heraus, sobald du eine Mindestzahl einstellst – die Zahlen holst du dir mit
  **Liste aktualisieren** (siehe unten).
- **Typen:** Nur die angehakten Cache-Typen; ohne Auswahl alle.

**Aufräumen:** Unter **⋯ › Caches löschen** entfernst du alle gefundenen, alle archivierten oder alle gerade
angezeigten Caches aus der Liste. Ein erneuter Import holt sie zurück.

## Der gewählte Cache und die Zusatzknöpfe

![Leiste heruntergezogen: Zusatzknöpfe und Cache-Info](bilder/slider.png)

Wie in Cachebox gibt es immer einen gewählten Cache, mit dem du gerade unterwegs bist. Er steht oben als Leiste über
jeder Ansicht:

- links fünf schmale Felder für seine **letzten fünf Logs**, das neueste zuerst: grün für gefunden (oder Wartung durch
  den Owner), rot für nicht gefunden, gelb für „Wartung nötig“ oder „Archivierung nötig“, leer für andere Logs oder
  wenn es keine gibt;
- Typ-Symbol und Name, darunter Größe, Schwierigkeit und Gelände als Symbole wie in der Cacheliste;
- rechts mit Standort die Entfernung und ein Pfeil in seine Richtung.

Mit der Leiste machst du Folgendes:

- **Antippen** öffnet seine Details.
- **Lange drücken** bietet **Details** und **Auf der Karte**.
- **Herunterziehen** zeigt darüber die **Zusatzknöpfe** für den schnellen Griff. In der Grundeinstellung sind es
  die acht von Cachebox: Wegpunkte, Hinweis, Spoiler, Schnell-Entwurf, automatisch sortieren, Notizen, Logs und
  Solver 2 (Cachebox steht an dieser Stelle der Solver 1, den es hier nicht gibt); welche es sind, bestimmst du selbst (siehe „Die Zusatzknöpfe selbst wählen“).
  Der **Schnell-Entwurf** legt mit einem Tipp ein Log an (siehe „Logs schreiben und hochladen“).
  Ausgegraute Knöpfe gibt es noch nicht; der Hinweis ist grau, wenn der Cache keinen hat.
- **Weiter herunterziehen** klappt unter den Zusatzknöpfen alles Wichtige zum Cache auf: Owner und Versteckdatum,
  Koordinaten, GC-Code, wann er zuletzt gefunden wurde, Größe, Schwierigkeit und Gelände, Trackables,
  Favoritenpunkte und die Attribute (Tippen zeigt den Text).
- **Hochschieben** blendet das wieder aus. Ob die Zusatzknöpfe zu sehen sind, merkt sich iCacheBox bis zum nächsten
  Start.

**Auf der Karte** ist der gewählte Cache immer eingezeichnet; wählst du einen anderen, springt die Karte zu ihm
(siehe „Offline-Karten“).

iCacheBox merkt sich je Liste den zuletzt gewählten Cache, auch nach einem Neustart. Wechselst du die Liste, ist
deren zuletzt gewählter Cache wieder gewählt; in einer neuen Liste ist zunächst keiner gewählt und die Leiste zeigt
„Kein Cache gewählt“.

### Die Zusatzknöpfe selbst wählen

![Mehr › Schnellzugriffe](bilder/schnellzugriffe.png)

Unter **Mehr › Schnellzugriffe** stellst du ein, welche Knöpfe in der Leiste stehen und in welcher Reihenfolge –
wie in den Einstellungen von Cachebox.

Oben siehst du die Leiste so, wie sie beim Herunterziehen aussehen wird. Darunter stehen unter **In der Leiste**
die gewählten Knöpfe:

- die **Pfeile** schieben einen Knopf nach vorn oder nach hinten; am Ende der Leiste geht es vorn weiter;
- das **rote Minus** nimmt ihn heraus. Der letzte Knopf bleibt stehen, damit die Leiste nicht leer ist.

Unter **Hinzufügen** stehen die übrigen Knöpfe; ein Tipp hängt einen davon hinten an die Leiste an. Zur Wahl
stehen die Ansichten (Cacheliste, Beschreibung, Wegpunkte, Logs, Spoiler, Karte, Kompass, Entwürfe) und die
Funktionen Hinweis, Notizen, Schnell-Entwurf, Wegpunkt hinzufügen, Filter, Parkplatz, Taschenlampe, Logs
hochladen, Tracks, Trackables und Solver 2. Was noch nicht gebaut ist, steht mit dem Vermerk „noch nicht gebaut“ dabei und bleibt in der Leiste
ausgegraut. Wie viel zur Wahl steht, hängt vom **Funktionsumfang** ab (siehe dort).

**Cachebox-Grundbelegung** ganz unten setzt die acht Knöpfe zurück, mit denen Cachebox startet.

Je mehr Knöpfe du wählst, desto kleiner werden sie; passen sie nicht mehr nebeneinander, lässt sich die Leiste
seitlich schieben. Die Wahl bleibt über den Neustart hinweg erhalten.

## Cache-Details

![Cache-Details](bilder/details.png)

Der **Cache**-Knopf zeigt den gewählten Cache. Oben schaltest du um zwischen den Ansichten; dasselbe geht über das
Menü des Knopfs oder per Wischen (nach rechts Wegpunkte, nach unten Logs):

- **Beschreibung:** Typ, Owner, Schwierigkeit und Gelände, Größe, Koordinaten, Versteckdatum, Region,
  Favoritenpunkte, die Trackables im Cache (ein Tipp öffnet das Trackable, siehe „Trackables“),
  die Attribute als Symbole (durchgestrichen = trifft nicht zu, Tippen zeigt den Text)
  und die Beschreibung des Owners. Links in der Beschreibung öffnen Safari.
- **Wegpunkte:** Der Cache selbst und alle zusätzlichen Wegpunkte mit Typ, Koordinaten, Beschreibung, Hinweis und
  Entfernung. Wegpunkte mit verborgenen Koordinaten sind als solche markiert und ausgegraut. Ein Tipp auf eine Zeile
  macht sie zum **Ziel** (siehe unten); eigene Wegpunkte legst du hier an.
- **Logs:** Die Logs aus der GPX-Datei, die neuesten zuerst. Mit **Cache aktualisieren** holst du die neuesten
  Logs samt Bildern direkt von geocaching.com (siehe unten).
- **Spoiler:** Die Bilder, die der Owner ins Listing gestellt hat. Sie kommen mit demselben **Cache aktualisieren**.

Die Glühbirne oben rechts zeigt den **Hinweis**. Er steht wie in Cachebox zunächst verschlüsselt da (ROT13, jeder
Buchstabe um 13 Stellen verschoben), damit du beim Blick aufs Display nicht versehentlich die Lösung liest;
**Dekodieren** macht ihn lesbar, **Kodieren** verschlüsselt ihn wieder. Unter **⋯** – und genauso im Menü des Cache-Knopfs – findest du
außerdem: auf der Karte zeigen, als gefunden markieren, Favorit, **Notiz bearbeiten** (deine eigene Notiz, die beim
nächsten Import erhalten bleibt), Koordinaten kopieren, im Browser öffnen und den Cache aus der Liste löschen.
Hinweis und Notiz erreichst du über den Cache-Knopf auch von jeder anderen Ansicht aus (lange drücken, oder nach links
wischen für die Notiz).

### Dein geocaching.com-Konto

![Geocaching-Konto](bilder/geocaching-konto.png)

Unter **Sonstiges › Geocaching-Konto** richtest du die Verbindung zu geocaching.com ein. Sie ist die
Voraussetzung für die Pocket Queries (siehe „Caches importieren“) und für die Logs und Bilder.

Lies den Hinweis, bevor du den Schalter **Zugriff auf geocaching.com** umlegst. Pocket Queries, Logs und
Bilder kommen von denselben Seiten, die die Webseite selbst benutzt. Das ist keine dokumentierte Schnittstelle und von den
Nutzungsbedingungen nicht gedeckt – im schlimmsten Fall sperrt Groundspeak dein Konto. Entscheiden sollst du
das, nicht die App: Der Schalter ist aus, solange du ihn nicht umlegst, und von allein lädt iCacheBox nie
etwas. Derselbe Schalter steht auch in **Sonstiges › Einstellungen › geocaching.com**.

Danach meldest du dich an. **Bei geocaching.com anmelden** öffnet die Anmeldeseite von geocaching.com in einem
Fenster. Dein Passwort tippst du dort auf der Seite selbst ein; iCacheBox fragt nicht danach und speichert es
auch nicht. Übernommen wird nur das Sitzungs-Cookie, und das liegt im Schlüsselbund des iPhones. **Abmelden**
wirft es wieder weg.

### Logs und Bilder von geocaching.com laden

![Einstellungen für geocaching.com](bilder/einstellungen-geocaching.png)

In der GPX-Datei stehen nur die Logs, die beim Export dabei waren – Bilder gar keine. Die neuesten Logs und
ihre Bilder kann iCacheBox direkt von geocaching.com nachholen, sobald der Zugriff eingeschaltet ist und du
angemeldet bist (siehe oben).

**Bilder gleich mitladen** in **Sonstiges › Einstellungen › geocaching.com** holt die Bilder zusammen mit den
Logs. Schaltest du es aus, kommt ein Bild erst auf das Gerät, wenn du es öffnest – praktisch, wenn du unterwegs
sparsam mit dem Mobilfunk umgehen willst. Das gilt für **Cache aktualisieren**; für eine ganze Liste auf
einmal gibt es im Dialog **Liste aktualisieren** den eigenen Schalter **Bilder mitladen** (siehe unten).

#### Cache aktualisieren

![Logs mit Bildern](bilder/logs-bilder.png)

Im Menü des Cache-Knopfs und unter **⋯** steht jetzt **Cache aktualisieren**. Ein Tipp darauf holt die
35 neuesten Logs des gewählten Caches, die Bilder dazu und – falls sie noch fehlen – Beschreibung, Hinweis
und Wegpunkte; eine Zeile oben meldet, was dabei herauskam, etwa „5 Logs geladen, 5 neu, dazu Beschreibung,
Hinweis und 3 Wegpunkte, 5 Bilder, 5 heruntergeladen“. Nichts davon passiert im Hintergrund – jeder Cache,
den du aktualisieren willst, braucht diesen einen Tipp.

Deine eigenen Sachen bleiben dabei unangetastet: selbst angelegte Wegpunkte, Notiz, Favorit, Fund-Markierung
und korrigierte Koordinaten. Und was die Seite nicht hergibt, überschreibt auch nichts – eine Beschreibung
aus der GPX-Datei bleibt stehen, wenn geocaching.com gerade keine liefert.

#### Fehlende Beschreibung nachladen

![Beschreibung fehlt noch](bilder/beschreibung-fehlt.png)

Caches, die du über **Caches herunterladen** geholt hast, haben nur die Übersicht – keine Beschreibung,
keinen Hinweis, keine Wegpunkte. Öffnest du bei so einem Cache den Reiter **Beschr.**, steht dort statt der
Beschreibung der Hinweis **Beschreibung fehlt noch** und darunter der Knopf **Jetzt nachladen**. Ein Tipp
darauf macht genau dasselbe wie **Cache aktualisieren**: Beschreibung, Hinweis, Wegpunkte, die neuesten
Logs und die Bilder des Listings (Reiter **Spoiler**) kommen auf einmal, und der Kasten verschwindet.
Bist du nicht angemeldet oder ist der Schalter aus, sagt der Kasten das und der Knopf bleibt grau.

Die Logs zeigen danach auch, wie viele Funde die Loggerin hat und ob sie einen Favoritenpunkt vergeben hat
(blaue Schleife). Was schon da ist, bleibt: geocaching.com liefert nur die neuesten 35 Logs, ältere aus der
GPX-Datei wirft iCacheBox nicht weg.

Geschrieben werden Logs auf geocaching.com in einem kleinen Editor, und was dabei herauskommt, ist HTML.
iCacheBox zeigt es so, wie es gemeint war: Absätze und Zeilenumbrüche, **fett**, *kursiv*, unterstrichen,
durchgestrichen, Aufzählungen, Zitate und Links – und auch Farben und Schriftgrößen, wenn jemand sie gesetzt
hat. Eine Farbe, die sich vom Hintergrund kaum abheben würde, wird dabei so weit aufgehellt oder abgedunkelt,
dass du den Text lesen kannst; im Dunkelmodus bleibt also auch ein schwarz geschriebenes Log sichtbar. Ein
Bild mitten im Logtext wird nicht geladen, sondern als antippbarer Hinweis gezeigt – die Bilder *zum* Log
stehen ohnehin darunter.

#### Ganze Liste aktualisieren

![Liste aktualisieren](bilder/liste-aktualisieren.png)

Favoritenpunkte stehen zwar in einer Pocket Query, veralten aber – und Caches, die du über **Caches
herunterladen** geholt hast, haben weder Beschreibung noch Hinweis. **⋯ › Liste aktualisieren** holt das für
viele Caches auf einmal: Du wählst, ob nur die gerade **angezeigten** Caches (also das, was Suche und Filter
übrig lassen) oder die **ganze Liste** geholt werden, siehst, wie viele das sind und wie lange es etwa
dauert, und startest mit **Aktualisieren**.

Geholt und gespeichert wird alles, was auf der Seite eines Caches steht: Favoritenpunkte, Status
(deaktiviert, archiviert), Typ, Größe, Schwierigkeit und Gelände, Owner, Versteckdatum, Koordinaten
(auch die auf geocaching.com korrigierten), ob du ihn gefunden hast, deine dort hinterlegte Notiz,
Beschreibung, Hinweis, Wegpunkte und die Spoilerbilder. Ein zweiter Durchlauf für dieselben Angaben ist also
nicht nötig; nur die Logs bleiben beim einzelnen **Cache aktualisieren**, die Bilddateien holt auf Wunsch
**Bilder mitladen** (siehe unten).

Während es läuft, zeigt ein Balken „97 von 301“, den Cache, der gerade geholt wird, und die verbleibende
Zeit. **Abbruch** hält an – was bis dahin geholt wurde, ist schon gespeichert. Am Ende steht eine Zeile wie
„301 Caches geladen, 46 geändert“.

**Bilder mitladen** holt zusätzlich die Spoilerbilder und die Bilder aus der Beschreibung auf das iPhone,
damit sich die Caches später ohne Netz lesen lassen – genau das Richtige für eine Tour im Funkloch, die du
zu Hause im WLAN vorbereitest. Jedes Bild ist eine eigene Anfrage und braucht Platz, der Lauf dauert damit
deutlich länger; die Schätzung im Dialog nennt es („… plus Bilder“). Am Ende steht die Zahl der geladenen
Bilder in der Zeile, und was nicht kam (ein Bild, das es nicht mehr gibt, oder ein Server, der nicht
antwortet), wird gezählt: „2 Bilder nicht geladen“. Die Wahl bleibt für den nächsten Lauf stehen.

Die Bilder aus der Beschreibung kommen von den Seiten, auf die der Owner sie gelegt hat – oft nicht
geocaching.com. Deshalb gehen dafür **keine** Zugangsdaten hinaus: iCacheBox holt sie ohne dein
geocaching.com-Cookie, nur über `https`, nur von öffentlichen Adressen und nicht mehr als 12 MB je Bild
(höchstens 60 je Cache). Danach zeigt die Beschreibung sie vom Gerät, auch ohne Netz.

Ein Hinweis zur Geduld: geocaching.com hat dafür keine Sammelabfrage, jeder Cache ist eine eigene
Anfrage. Darum lässt iCacheBox zwischen zwei Anfragen eine Pause, rechne also mit etwa einer
Sekunde pro Cache. Für eine 300er-Liste sind das ein paar Minuten – lass das lieber zu Hause im WLAN laufen
als unterwegs, und aktualisiere unterwegs nur das, was du wirklich brauchst (zum Beispiel mit der Suche oder
einem Filter auf „Angezeigte“ eingegrenzt).

#### Bilder ansehen

![Ein Bild in der Galerie](bilder/bild.png)

Ein Tipp auf eine Vorschau zeigt das Bild groß:

- **Wischen** blättert zum nächsten Bild, die Punkte unten zeigen, wo du bist.
- **Auseinanderziehen** vergrößert bis auf das Achtfache, **Zusammenziehen** wieder heraus; im vergrößerten
  Bild schiebst du den Ausschnitt mit einem Finger.
- **Doppeltippen** vergrößert auf die getippte Stelle und wieder zurück auf das ganze Bild.
- **Einmal tippen** blendet Leisten und Bildunterschrift aus, damit nur noch das Bild zu sehen ist.
- Oben rechts **teilst** du das Bild, **Fertig** schließt die Galerie.

#### Spoilerbilder

![Spoilerbilder](bilder/spoiler.png)

Die Bilder aus dem Listing landen in der Ansicht **Spoiler**, mit dem Titel, den der Owner ihnen gegeben hat.
Auch sie öffnen sich mit einem Tipp.

Einmal geholt, liegen alle Bilder auf dem iPhone und sind auch ohne Netz da – auch die Bilder in der
Beschreibung des Caches, die der Owner mitten in den Text gesetzt hat. Fehlt eines, weil es nie geladen
wurde, zeigt die Beschreibung die Lücke, solange du kein Netz hast; **Cache aktualisieren** oder **Liste
aktualisieren** mit **Bilder mitladen** holt es nach.

### Wegpunkt als Ziel wählen

![Wegpunkte mit Station 1 als Ziel](bilder/wegpunkte.png)

Bei einem Multi läufst du nicht zu den Cache-Koordinaten, sondern von Station zu Station. Darum lässt sich – wie in
Cachebox – ein **Wegpunkt als Ziel** wählen:

- In der Ansicht **Wegpunkte** auf die Zeile des Wegpunkts tippen. Das **Fadenkreuz** rechts zeigt, welcher Punkt
  gerade das Ziel ist. Ein Tipp auf die oberste Zeile **Cache** nimmt das Ziel wieder zurück auf den Cache
  (im Knopf-Menü heißt derselbe Eintrag „Ziel: der Cache“).
- Auf der **Karte** auf das Symbol des Wegpunkts tippen und in der Blase **Als Ziel** wählen. Das Ziel hat auf der
  Karte denselben **roten Rahmen** wie der gewählte Cache.
- Wegpunkte ohne Koordinaten – etwa ein Final, das erst noch berechnet werden muss – sind ausgegraut und lassen sich
  nicht als Ziel wählen.

Entfernung und Pfeil in der Leiste oben, der Kompass, die Pfeile am Kartenrand, „Navigieren“ und die Benachrichtigung
bei Annäherung beziehen sich danach auf diesen Wegpunkt. Im Kompass stehen Symbol, Name und Koordinaten des
Wegpunkts, darunter seine **Beschreibung** und sein Hinweis; den GC-Code des Caches zeigt er weiter mit an.
Wählst du einen anderen Cache, ist wieder dieser selbst das Ziel.

### Wegpunkte anlegen und ändern

![Wegpunkt anlegen](bilder/wegpunkt.png)

Für Multis und Mysteries legst du wie in Cachebox eigene Wegpunkte an:

- In der Ansicht **Wegpunkte** auf **Wegpunkt hinzufügen** tippen (dasselbe steht unter **⋯** und im Menü des
  Cache-Knopfs). Der neue Wegpunkt beginnt an der Koordinate des Caches.
- Auf der **Karte** im Menü **WP vom Kartenmittelpunkt** wählen. Der neue Wegpunkt liegt dann in der Mitte des
  Kartenausschnitts.
- **Lange drücken** auf einen Wegpunkt bietet **Anzeigen**, **Ändern**, **Als Ziel wählen** und – bei eigenen
  Wegpunkten – **Löschen**.

Im Fenster stehen oben der Cache und der gelbe **Koordinaten-Knopf**, darunter der **Typ** (Referenzpunkt, Station,
Parkplatz, Final …; bei einer Station zusätzlich „Start“), **Titel**, **Beschreibung** und **Hinweis**. Der Titel ist
anfangs ein neuer Code wie „C0B119“. Langes Drücken auf den Koordinaten-Knopf kopiert die Koordinaten oder fügt
welche aus der Zwischenablage ein. **OK** speichert, **Abbruch** verwirft.

![Koordinaten eingeben](bilder/koordinaten.png)

**Koordinaten eingeben:** Bei einem neuen Wegpunkt öffnet sich die Eingabe sofort, sonst mit einem Tipp auf den
Koordinaten-Knopf. Oben wählst du das Format: **Dec** (Grad), **Min** (Grad und Minuten), **Sec** (Grad, Minuten,
Sekunden) oder **UTM**. Jede Ziffer hat ein eigenes Feld; die grüne Ziffer ist die, die du gerade eingibst. Wie in
Cachebox beginnt die Eingabe bei den Nachkommastellen der Breite, springt danach zu denen der Länge und dann zu den
Grad – so tippst du bei einer Station in der Nähe meist nur die letzten Stellen. Ein Tipp auf **N/S** oder **E/W**
wechselt die Halbkugel, ein Tipp auf eine Ziffer springt dorthin. Bei UTM kommen Ostwert, Nordwert, Zone und der
Zonenbuchstabe (über die Tastatur) nacheinander.

### Projektion und „Vom GPS“

![Projektion](bilder/projektion.png)

Diese beiden Wege stehen ab dem Funktionsumfang **Erweitert** in der Ansicht **Wegpunkte** und im Knopf-Menü:

**Projektion** legt einen Wegpunkt an, der eine bestimmte Strecke in eine bestimmte Richtung vom Startpunkt entfernt
liegt – so steht es oft im Listing („von Station 1 aus 250 Meter Richtung 135°“). Startpunkt ist der gewählte
Wegpunkt, sonst der Cache; der gelbe Knopf oben zeigt ihn und lässt ihn mit einem Tipp ändern. Darunter gibst du
**Richtung** in Grad (0 = Norden) und **Entfernung** in Metern ein; das Ergebnis steht sofort darunter. **OK** legt
daraus einen Referenzpunkt an und macht ihn zum Ziel.

![Position messen](bilder/vom-gps.png)

**Vom GPS** misst deine eigene Position über mehrere Ortungen und mittelt sie – gedacht für den Moment, in dem du an
der Dose stehst und die Koordinaten festhalten willst. Oben stehen die Zahl der Messungen und die Genauigkeit,
darunter die gemittelte Koordinate; die Zeichnung zeigt, wie stark die Messungen streuen (die Kreise sind 2 und
4 Meter). Wie in Cachebox verwirft iCacheBox nach jeder zehnten Messung Ausreißer, die mehr als drei Meter vom
Mittelwert abweichen. Leg das iPhone hin, warte, bis sich die Koordinate beruhigt, und tippe dann **OK**.

## Logs schreiben und hochladen

![Log schreiben](bilder/log.png)

Einen Cache gefunden? Dann schreib dein Log gleich unterwegs – mit oder ohne Netz.

Wähl den Cache und öffne das Menü des **Werkzeuge**-Knopfs. Oben stehen die Logtypen: **Gefunden**,
**Nicht gefunden**, **Wartung nötig** und **Notiz**. Gehört der Cache dir selbst, kommen **Aktiviert**,
**Deaktiviert** und **Wartung durchgeführt** dazu.

Im Dialog stellst du ein:

- den **Typ** – du kannst ihn hier noch ändern,
- das **Datum** – vorgegeben ist heute,
- die **Fundzahl**: Bei einem Cache, den du noch nicht gefunden hattest, zählt iCacheBox eins hoch und
  schreibt „#12 - Found it!“ vor dein Log, wie Cachebox. Mit **−** und **+** stellst du die Zahl gerade,
  wenn sie nicht stimmt; auf **ohne** steht sie, wenn gar keine Nummer vor dem Log stehen soll.
- den **Favoritenpunkt** – nur, wenn dein Konto Premium ist,
- den **Logtext**.

Unten hast du die Wahl:

- **Speichern** legt das Log als **Entwurf** ab. Es bleibt auf dem iPhone, bis du es hochlädst – genau
  richtig, wenn du im Wald kein Netz hast.
- **Hochladen** speichert es und schickt es gleich zu geocaching.com.

Ein **Gefunden**-Log markiert den Cache in der Liste als gefunden, auch wenn es noch als Entwurf liegt.
Löschst du den Entwurf wieder, nimmt iCacheBox den Fund zurück.

### Log-Vorlagen

![Log-Vorlagen](bilder/log-vorlagen.png)

Wer jeden Fund gleich beginnt, schreibt ihn nicht jedes Mal neu. Unter **Sonstiges › Einstellungen › Loggen ›
Log-Vorlagen** steht für **Gefunden**, **Nicht gefunden** und **Notiz und Sonstiges** (Wartung, Aktiviert,
Deaktiviert …) je ein Text, mit dem ein neues Log beginnt. Darin darfst du Platzhalter benutzen:

| Platzhalter | wird zu |
|---|---|
| `##date##` | dem Datum des Logs |
| `##time##` | der Uhrzeit jetzt |
| `##datetime##` | Datum und Uhrzeit |
| `##finds##` | der Fundzahl dieses Funds |
| `##owner##` | dem Owner des Caches |
| `##cache##` | dem Namen des Caches |
| `##code##` | dem GC-Code |
| `##user##` | deinem Namen auf geocaching.com |

Unter jedem Feld steht **So sieht es aus** – die Vorlage mit Beispielwerten. Was kein Platzhalter ist, bleibt
wie getippt; ein Text ohne Inhalt heißt: Das Log beginnt leer. Auch der **Schnell-Entwurf** nimmt die Vorlage
gleich mit.

Im Log selbst holt **Vorlage** über dem Text eine Vorlage nachträglich herein, zum Beispiel wenn aus einem Fund
doch ein „Nicht gefunden“ wird: Ist der Text leer, ersetzt sie ihn, sonst hängt sie sich in einer neuen Zeile
an. Das Menü zeigt nur die Vorlagen, die du ausgefüllt hast. Die Vorlagen gehören zu den Dingen, die der
iCloud-Abgleich auf deine anderen Geräte bringt.

### Bilder zum Log

![Bilder zum Log](bilder/log-bilder.png)

Unter dem Logtext steht **Bilder**. **Wählen** öffnet deine Fotos (bis zu acht auf einmal), **Kamera**
nimmt gleich eines auf. Die Bilder liegen beim Entwurf auf dem iPhone und gehen erst mit dem Log hinaus –
auch das funktioniert also ohne Netz.

Ein Tipp auf ein Bild öffnet es: Dort gibst du ihm **Titel** und **Beschreibung**, die auf geocaching.com
unter dem Bild stehen, oder nimmst es mit **Bild entfernen** wieder weg. Ist es schon hochgeladen, sagt
der Dialog das, und beim Entfernen verschwindet es auch auf geocaching.com.

Der Knopf unten sagt, was noch wartet: **Hochladen (+2 Bilder)**. Jedes Bild wird vorher auf 1600 Pixel
Kantenlänge gebracht und als JPEG gepackt – das spart unterwegs Daten, und geocaching.com nimmt sonst
ohnehin nichts über 5 MB an.

### Ein Log noch einmal ändern

Lädst du einen Entwurf hoch, der schon ein Log auf geocaching.com ist (er trägt die Wolke), schreibt
iCacheBox **dasselbe Log um**, statt ein zweites anzulegen – Text, Typ, Datum und Favoritenpunkt kommen
neu, die Bilder bleiben daran. So korrigierst du einen Tippfehler, ohne dass zwei Logs am Cache stehen.

Mit **Log auf geocaching.com löschen** aus dem Zeilenmenü nimmst du es ganz zurück. Der Entwurf bleibt
dabei liegen und wartet wieder – du kannst ihn also in Ruhe neu schreiben und noch einmal hochladen. Beim
Cache verschwindet das gelöschte Log samt seinen Bildern.

### Schnell-Entwurf

Zieh die Leiste des gewählten Caches herunter und tippe auf den Knopf mit dem Smiley. Ein Tipp auf
**Gefunden** oder **Nicht gefunden** legt den Entwurf ohne Text an – der Moment an der Dose ist kurz, den
Text schreibst du später.

### Die Entwürfe

![Entwürfe](bilder/entwuerfe.png)

Im Menü des Werkzeuge-Knopfs steht **Entwürfe**. Die Liste zeigt jeden Entwurf mit Typ-Symbol, Cache, Datum
und Text. Rechts steht, woran du bist:

- eine **Uhr**: wartet noch,
- eine **Wolke mit Haken**: ist hochgeladen,
- eine **blaue Schleife**: mit Favoritenpunkt (dasselbe Zeichen wie in der Cacheliste),
- ein **Bildsymbol mit Zahl**: so viele Bilder hängen daran.

Ein Tipp auf die Zeile öffnet ihr Menü – **Bearbeiten**, **Hochladen**, **Als (nicht) hochgeladen
markieren**, **Log im Browser öffnen**, **Log auf geocaching.com löschen**, **Cache wählen** und
**Löschen**. **Löschen** nimmt nur den Entwurf vom iPhone; was schon auf geocaching.com steht, bleibt
dort stehen.

Über **⋯** oben rechts lädst du mit **Logs hochladen** alle wartenden auf einmal hoch, ältestes zuerst.
Geht dabei etwas schief – abgelaufene Anmeldung, kein Netz –, hält der Lauf an und sagt, woran es lag;
was schon durch ist, bleibt hochgeladen.

Dafür muss **Pocket Queries, Logs und Bilder** in den Einstellungen an und dein Konto angemeldet sein
(siehe „Dein geocaching.com-Konto“). Ein Log ohne Text nimmt geocaching.com nicht an; iCacheBox sagt dir
das, bevor es überhaupt losschickt.

### Ohne Konto: als Datei exportieren

**Als Datei exportieren …** schreibt alle wartenden Entwürfe in eine `geocache_visits.txt` – das Format, das
Garmin-Geräte schreiben und das geocaching.com unter **Drafts › Upload** selbst einliest. Du kannst die
Datei teilen, in Dateien sichern oder dir selbst schicken und deine Logs dann am Rechner hochladen.

Bilder kann die Datei nicht mitnehmen – die gehen nur mit **Hochladen** hinaus.

## Trackables

![Trackables](bilder/trackables.png)

Travelbugs und Geocoins reisen von Cache zu Cache. Der **Cacheliste**-Knopf nach rechts gewischt (oder ein
Zusatzknopf, siehe „Die Zusatzknöpfe selbst wählen“) zeigt **dein Inventar** – alles, was du gerade bei dir
trägst.

Dafür muss **Pocket Queries, Logs und Bilder** in den Einstellungen an und dein Konto angemeldet sein (siehe
„Dein geocaching.com-Konto“). Ohne Anmeldung bleiben die Einträge im Menü grau.

### Dein Inventar

**⋯ › Inventar aktualisieren** holt die Liste von geocaching.com. Jede Zeile zeigt Bild, Name, Code und wo das
Trackable gerade steckt; ein Schlüssel am Rand heißt, dass iCacheBox die geheime Nummer kennt und dich beim
Loggen nicht danach fragt. Eine Uhr heißt, dass noch ein Entwurf dazu wartet.

**⋯ › TB suchen** findet ein fremdes Trackable – gib den öffentlichen Code (`TB…`) oder die geheime Nummer vom
Anhänger ein. Mit der geheimen Nummer kannst du es anschließend auch loggen, mit dem Code allein nur ansehen und
als entdeckt melden.

### Was ein Trackable erzählt

![Ein Trackable](bilder/trackable-details.png)

Ein Tipp auf eine Zeile öffnet die Details: Typ, Besitzer, Startort, seit wann es unterwegs ist, wie weit es
gereist ist, dazu **Ziel** und **Beschreibung** des Besitzers und die letzten Logs. **Aktualisieren** holt alles
neu. Kennt iCacheBox die geheime Nummer noch nicht, kannst du sie hier eintragen – sie bleibt auf dem iPhone und
geht nur mit deinen eigenen Logs hinaus.

### Loggen

Das Menü in den Details bietet genau die Logtypen an, die für dich gerade möglich sind – wie in Cachebox hängt
das davon ab, wem das Trackable gehört, wo es steckt und ob du es gerade trägst:

- **Entdeckt:** Du hast es gesehen und die Nummer notiert, es bleibt aber liegen.
- **Mitgenommen:** Du nimmst es aus einem Cache; danach steht es in deinem Inventar.
- **Abgelegt:** Du legst es in den gewählten Cache.
- **Besucht:** Es war mit dir am Cache, bleibt aber bei dir.
- **Notiz**, **Als fehlend melden**, **In die Sammlung** / **Ins Inventar**: wie auf der Webseite.

Der Editor sieht aus wie der für Cache-Logs: Datum, Text, und unten **Speichern** (bleibt als Entwurf liegen,
auch ohne Netz) oder **Hochladen** (speichert und schickt gleich los). Die Entwürfe stehen unter **Entwürfe** in
einem eigenen Abschnitt; dort lädst du sie später hoch, markierst sie von Hand oder löschst sie wieder. Ein schon
hochgeladenes Log lässt sich **ändern** oder **auf geocaching.com löschen** – genau wie bei Cache-Logs.

**Alle auf einmal:** **⋯ › Alle: Notiz**, **Alle: Besucht** oder **Alle: Abgelegt** schreibt denselben Text für
dein ganzes Inventar. Du siehst vorher, welche Trackables mitgehen, und kannst einzelne abwählen. Sie gehen
nacheinander hinaus, mit kleiner Pause dazwischen; geht etwas schief, hält der Lauf an und sagt, wie viele durch
sind.

### Mit dem Cache-Log zusammen

Am einfachsten geht es beim Loggen des Caches selbst: Unter dem Logtext steht **Deine Trackables** mit
**Nichts / Besucht / Abgelegt** je Trackable. Was du hier wählst, geht **mit** dem Cache-Log hinaus – ohne
weitere Anfrage und ohne zweiten Entwurf.

### Trackables im Cache

Welche Trackables in einem Cache liegen sollen, steht in der **Beschreibung**. Ein Tipp öffnet das Trackable,
und von dort meldest du es als entdeckt oder nimmst es mit. Diese Liste kommt mit **Cache aktualisieren**.

## Offline-Karten

![Karten und Themes](bilder/karten.png)

iCacheBox zeichnet Mapsforge-Karten direkt auf dem iPhone, ganz ohne Netz.

**Karten laden:** Unter **Sonstiges › Karten und Themes** oder im Menü des Navigations-Knopfs stehen die Freizeitkarten des Freizeitkarte-OSM-Projekts für
ganz Europa. Tippe auf den Pfeil neben einer Region. Große Karten (ab 100 MB) fragen vorher nach und zeigen den
nötigen Speicherplatz. Der Download läuft weiter, wenn du die App verlässt; der Stopp-Knopf hält ihn an, das
Abspielsymbol setzt ihn fort. Mit der ersten Karte lädt iCacheBox das passende Design „Standard-Design V5“ mit.

**Karten und Designs aus Dateien:** Hast du eine Karte schon als Datei – etwa von OpenAndroMaps –, brauchst du den
Katalog nicht. Oben in **Karten und Themes** steht **Karte oder Design aus Datei …**; wähle eine Mapsforge-Karte
(`.map`), ein ZIP mit Karten oder einem Design oder die XML-Datei eines Designs, auch mehrere auf einmal. Dasselbe
geht mit **Teilen › iCacheBox** aus der Dateien-App, Mail, AirDrop oder Safari. Ein ZIP wird am Inhalt erkannt:
Mit einer `.map` ist es eine Karte, mit GPX-Dateien eine Pocket Query (die kommt wie bisher in die Cacheliste),
mit einem Render-Theme ein Design. Beim Import zeigt eine Karte den Fortschritt; **Auf der Karte zeigen** stellt
das Neue gleich ein. Was aus Dateien kam, steht unter **Aus Dateien importiert** und lässt sich dort löschen. Eine
Datei, die keine gültige Karte ist, wird abgelehnt. Heißt eine Datei wie eine Karte aus dem Katalog, bekommt sie
einen eigenen Namen („… 2“); eine früher importierte Karte gleichen Namens wird dagegen ersetzt – so lässt sich
eine neue Ausgabe einspielen.

**Karte anzeigen:** Der Navigations-Knopf zeigt die **Karte**. Über das Ebenen-Symbol unter dem GPS-Knopf – oder im
Menü des Navigations-Knopfs, wenn die Karte zu sehen ist – wählst du die Karte, das Theme und den Stil, schaltest
**Nach Kompass ausrichten** ein (siehe unten) oder legst einen Wegpunkt in der Kartenmitte an.
Freizeitkarten bekommen automatisch ihr Design.

**Zoomen und Maßstab:** Neben dem Zoomen mit zwei Fingern gibt es wie in Cachebox unten rechts zwei Knöpfe: links
heraus, rechts hinein. Jeder Tipp geht genau eine Zoomstufe weiter (von 6 bis 21), auch mehrere Tipps schnell
hintereinander. Nach 13 Sekunden ohne Berührung werden die Knöpfe blass, mit der nächsten Berührung der Karte kommen
sie zurück; sie funktionieren aber auch blass. An der kleinsten und größten Stufe ist der jeweilige Knopf
ausgegraut. Unten links steht immer der **Maßstab**.

Beim nächsten Start zeigt die Karte wieder dieselbe Karte mit demselben Design, Stil und Ausschnitt wie beim
letzten Mal.

![Karte bei 150 Prozent](bilder/karte-gross.jpg)

**Karte größer zeichnen:** Ist dir die Karte zu klein oder die Schrift zu fein, stell unter
**Sonstiges › Mehr › Einstellungen › Karte › Kartendarstellung** 125 %, 150 % oder 200 % ein. Dann zeichnet
iCacheBox alles entsprechend größer – Wege, Flächen, Symbole und Schrift. Das ist kein Hineinzoomen: Die Karte
behält ihre Zoomstufe und damit genau die Beschriftungen und den Detailgrad, die zu dieser Stufe gehören; sie
zeigt nur einen kleineren Ausschnitt. Beim Umschalten springt die Karte auf eine ganze Zoomstufe. Mehr Speicher
braucht sie dafür nicht; das Zeichnen einer Kachel dauert aber länger, bei 200 % etwa viermal so lange. Die
Cache-Symbole, das Infofeld und die Leiste oben bleiben gleich groß – die Einstellung gilt nur für die Karte
selbst. In Cachebox für Android gibt es sie nicht.

![Caches auf der Karte mit Info-Blase](bilder/karte-cache.jpg)

**Caches auf der Karte:** Alle Caches der geöffneten Liste stehen mit ihren Cachebox-Symbolen auf der Karte; ein
Filter der Liste gilt auch hier. Ab Zoomstufe 15 sind die Symbole groß, bei 13 und 14 kleiner, weiter draußen
zeigen kleine Symbole nur noch die Art des Caches. Gefundene Caches erscheinen als Smiley, nicht verfügbare und
archivierte rot durchgestrichen, Favoriten mit Herz. Hat ein Cache korrigierte Koordinaten oder einen Final-Wegpunkt
mit Koordinaten (etwa einen gelösten Mystery), steht er dort und bekommt das „gelöst“-Symbol; die Entfernung in der
Liste zählt dann ebenfalls bis dorthin.

**Gewählter Cache:** Er hat einen roten Rahmen, ist immer groß und liegt über den anderen Caches. Dazu kommen seine
zusätzlichen Wegpunkte (Parkplatz, Stationen, Final), soweit sie Koordinaten haben. Ist einer davon das **Ziel**,
trägt auch er den roten Rahmen.

**Decken sich zwei Symbole,** liegt von unten nach oben: die Beschriftung der Karte, die Wegpunkte, die Caches, dein
Parkplatz und ganz oben der Pfeil deiner eigenen Position. Ein Wegpunkt genau auf der Cache-Koordinate verschwindet
also hinter dem Cache, und du selbst bleibst immer zu sehen.

**Info-Blase:** Ein Tipp auf einen Cache – oder knapp daneben – öffnet seine Info-Blase: Art, GC-Code, Owner (bei
Events auch das Datum), Koordinaten, mit Standort die Entfernung und darunter Größe, Schwierigkeit und Gelände als
Symbole.
**Auswählen** macht ihn zum gewählten Cache, der Info-Knopf öffnet seine Details.

![Wegpunkt auf der Karte mit „Als Ziel“](bilder/karte-wegpunkt.jpg)

**Wegpunkte auf der Karte:** Ein Tipp auf einen Wegpunkt zeigt Code und Typ, die Koordinaten, die Entfernung und
seine Beschreibung samt Hinweis. **Als Ziel** macht ihn zum Navigationsziel; ist er es schon, steht dort nur „Ziel“.

Die Karte springt zum Cache, wenn du einen anderen Cache wählst oder **Auf der Karte** nutzt: in der Liste nach
rechts wischen, lange auf einen Cache oder die Leiste drücken oder im Cache-Menü **⋯ › Auf Karte zeigen**. Im
GPS-Modus (siehe unten) bleibt die Karte beim Wählen bei dir; nur **Auf der Karte** schaltet auf Free und zeigt den
Cache. Deckt die eingestellte Karte den Ort nicht ab, nimmt iCacheBox von selbst eine andere vorhandene Karte, die
ihn abdeckt. Gibt es keine, steht der Cache auf leerem Grund und ein Hinweis erscheint; die passende Karte lädst du
dann unter **Sonstiges › Karten und Themes**.

### Eigene Position, GPS und Free

![Karte im GPS-Modus mit Infofeld](bilder/karte-gps.jpg)

**Eigene Position:** Ein Pfeil zeigt, wo du bist und wohin du schaust. Rot heißt: die Richtung kommt vom Kompass
(im Stehen und unter 5 km/h). Türkis heißt: sie kommt von GPS, also aus deiner Bewegungsrichtung. Ist die Ortung
ungenau, liegt ein blauer Kreis um den Pfeil, so groß wie die Ungenauigkeit.

**GPS und Free:** Der grüne Knopf oben rechts zeigt, ob die Karte dir folgt.

- **GPS** mit grüner Leuchte: Die Karte hält deine Position in der Mitte, auch beim Zoomen und Drehen.
- **Free** ohne Leuchte: Die Karte bleibt, wo du sie hinschiebst. Sobald du die Karte im GPS-Modus mit einem Finger
  verschiebst, schaltet der Knopf auf Free.
- **Free antippen** springt zu deiner Position und schaltet wieder auf GPS.

Beim nächsten Start ist der zuletzt gewählte Modus wieder eingestellt. Ohne Standort-Freigabe bleibt der Knopf auf
Free; ein Tipp darauf sagt, wo du die Freigabe erteilst.

**Infofeld:** Links neben dem Knopf stehen wie in Cachebox die wichtigsten Werte:

- ein **Kompass**, dessen Pfeil zum gewählten Cache zeigt (gedreht wie das iPhone in deiner Hand),
- die **Entfernung** zum gewählten Cache und darunter deine **Geschwindigkeit**,
- die **Koordinaten** der Kartenmitte. Das Symbol daneben sagt, woher sie kommen: Satellit für deine Position (GPS),
  Karte für die Mitte des Ausschnitts (Free).

### Karte drehen

![Karte nach Kompass ausgerichtet](bilder/karte-gedreht.jpg)

Normalerweise ist Norden oben. Mit **Nach Kompass ausrichten** im Menü der Karte (Navigations-Knopf bei offener
Karte antippen oder das Ebenen-Symbol) dreht sich die Karte wie in Cachebox mit dir: Was vor dir liegt, ist oben,
und dein Pfeil zeigt immer nach oben. Die Richtung kommt wie beim Pfeil im Stehen vom Kompass und in Bewegung aus
GPS. Wo Norden ist, zeigt dann der Kompass im Infofeld. Ein Häkchen im Menü zeigt, dass die Ausrichtung an ist;
noch einmal antippen dreht die Karte zurück nach Norden. Die Einstellung bleibt auch nach einem Neustart.

Damit die Karte unterwegs ruhig bleibt, folgt sie der Richtung gedämpft: Das Zittern des Kompasses – ein paar Grad
hin und her – bewegt sie gar nicht, eine echte Drehung ist nach etwa einer Sekunde übernommen. Die Karte hängt
dadurch bis zu ein paar Grad hinter der Wirklichkeit, was man nicht sieht. Der Kompass selbst zeigt weiter die
ungedämpfte Richtung.

Die Drehung funktioniert in GPS und Free; die Karte dreht sich um ihre Mitte. Solange sie eingeschaltet ist, lässt
sich die Karte nicht mit zwei Fingern drehen. Ohne Ausrichtung kannst du die Karte jederzeit mit zwei Fingern drehen;
dann erscheint oben rechts eine kleine Kompassnadel, ein Tipp darauf stellt Norden wieder nach oben.

**Beschriftung bleibt lesbar:** Namen von Orten, Stadtteilen und einzelnen Punkten bleiben waagerecht stehen, egal
wie weit die Karte gedreht ist – wie im alten Cachebox. Straßen- und Flussnamen folgen weiter ihrer Straße, werden
aber umgedreht gezeichnet, sobald sie sonst kopfüber stünden; Einbahnpfeile und ähnliche Symbole drehen ganz mit.
Welche Namen nebeneinander Platz haben, entscheidet iCacheBox dabei für den Bildschirm, nicht für die Karte, so
dass sie sich auch bei gedrehter Karte nicht überlappen.

**Pfeile am Kartenrand:** Liegt deine Position außerhalb des sichtbaren Ausschnitts, zeigt ein **blauer Pfeil** am
Rand in ihre Richtung; ein Tipp darauf springt zu dir und schaltet auf GPS. Ein **roter Pfeil** zeigt wie in
Cachebox zum gewählten Cache, wenn er nicht zu sehen ist; ein Tipp darauf zeigt den Cache.

**Löschen:** Unter **Auf diesem Gerät** hat jede Karte und jedes Design einen roten Mülleimer. Vor dem Löschen
fragt die App nach und zeigt, wie viel Speicher frei wird.

**Quellenangabe:** Karten: FZK-Projekt (CC BY 3.0) · Kartendaten © OpenStreetMap-Mitwirkende (ODbL) ·
Höhenlinien: sonny.4lima.de.

## Kompass

Den Kompass erreichst du über den Navigations-Knopf: nach rechts wischen oder antippen und **Kompass** wählen. Er
sieht aus wie in Cachebox (Bild ganz oben):

- **Oben** steht das Ziel: Symbol und Name, seine Koordinaten und der GC-Code, darunter deine
  eigene Position und die Höhe, die Größe als Buchstabe und Balken, Schwierigkeit (D) und Gelände (T) als Sterne,
  wann der Cache zuletzt gefunden wurde und seine Attribute. Passt nicht alles hin, lässt sich der Kasten scrollen.
  Ist ein **Wegpunkt** das Ziel, stehen oben sein Symbol, sein Name und seine Koordinaten, dazu „Wegpunkt von …“ und
  seine Beschreibung.
- **Darunter** die **Entfernung** zum Ziel und rechts daneben die Genauigkeit deiner Position.
- **Der Kompass** dreht sich mit dem iPhone, sodass N immer nach Norden zeigt. Der Pfeil zeigt zum Ziel. Wie auf der
  Karte ist er **rot**, solange die Richtung vom Kompass kommt (im Stehen und langsam), und **türkis**, wenn sie aus
  deiner Bewegungsrichtung (GPS) kommt.

![Kompass mit einem Wegpunkt als Ziel](bilder/kompass-wegpunkt.png)

Ziel ist der gewählte Cache, bei korrigierten Koordinaten oder einem Final mit Koordinaten dieser Ort – derselbe,
den die Karte zeigt. Hast du einen **Wegpunkt als Ziel** gewählt (siehe „Wegpunkt als Ziel wählen“), gilt dieser.

**Ansicht anpassen:** Tippe bei offenem Kompass auf den Navigations-Knopf und wähle **Ansicht**. Dort schaltest du
jedes Element einzeln an oder aus: Name, Symbol, Attribute, GC-Code, Koordinaten, **Wegpunktbeschreibung**, eigene
Position und Höhe, Sonne und Mond, Richtung zum Ziel (in Grad), Größe/Schwierigkeit/Gelände und „Zuletzt gefunden“. Die Wahl bleibt
gespeichert. **Sonne und Mond** stehen dann am Rand des Kompasses in ihrer Himmelsrichtung, solange sie über dem
Horizont sind – praktisch, wenn der Kompass zwischen Gebäuden spinnt.

**Navigieren:** Nach unten wischen über den Navigations-Knopf (oder **Navigieren** im Menü) öffnet Apple Karten mit
einer Route zum Ziel – also zum gewählten Wegpunkt, sonst zum Cache.

Im Querformat steht der Kasten links neben dem Kompass.

## Tracks aufzeichnen

![Die Trackliste](bilder/tracks.png)

iCacheBox kann deinen Weg als **GPX-Track** aufzeichnen und GPX-Tracks von anderen Apps **laden** – wie Cachebox, nur
mit ein paar Unterschieden (siehe unten).
Die Liste der Tracks öffnest du über den **Navigations**-Knopf (nach links wischen oder im Menü **Tracks**). Sie
erscheint ab dem Funktionsumfang **Erweitert**.

- **Aufzeichnung starten** beginnt einen neuen Track. Oben läuft die Uhr, darunter stehen die Länge und die Zahl
  der Punkte.
- **Pause** hält die Aufzeichnung an, **Fortsetzen** macht weiter, **Beenden** schließt den Track ab. Dasselbe steht auf der
  Karte im Menü **Track aufzeichnen** (Ebenen-Symbol unter dem GPS-Knopf).
- Ein Track ohne einen einzigen Punkt wird beim Beenden nicht gespeichert; die App sagt es.

![Der aufgezeichnete Weg auf der Karte](bilder/karte-track.jpg)

Der Weg, den du gerade aufnimmst, ist auf der **Karte** blau; fertige Tracks haben je eine eigene Farbe. Die Linie
liegt über der Karte samt Beschriftung, aber unter den Symbolen der Caches und Wegpunkte.

**Einstellungen** (Mehr › Einstellungen › Tracks):

- **Punktabstand** (1, 3, 5, 10 oder 20 m): Ein Punkt kommt in den Track, wenn du dich mindestens so weit vom letzten
  entfernt hast. Positionen, die ungenauer als 50 m sind, werden übergangen. Eine neue Wahl gilt ab der nächsten
  Aufzeichnung.
- **Mit der App starten:** beginnt beim Start von iCacheBox von selbst eine Aufzeichnung.

**Im Hintergrund:** Die Aufzeichnung läuft weiter, wenn du eine andere App öffnest oder den Bildschirm sperrst; iOS
zeigt dann die blaue Standortanzeige. Das kostet Akku. Beendet iOS die App (oder wirfst du sie aus dem App-Umschalter),
ist die Aufzeichnung nicht verloren: Die Datei ist nach **jedem** Punkt vollständig, und beim nächsten Start meldet
iCacheBox, dass die Aufzeichnung unterbrochen wurde. Sie wird nicht fortgesetzt; ein neuer Track beginnt nur, wenn du
ihn startest.

**GPX-Tracks laden:** Tracks von anderen Apps, Wanderportalen oder Freunden holst du auf zwei Wegen herein:

- In der Trackliste **GPX-Track laden …** (oder im ⋯-Menü) öffnet die Dateiauswahl; du kannst mehrere Dateien auf einmal
  wählen.
- In der Dateien-App, in Mail oder in Safari **Teilen › iCacheBox** (oder „Öffnen in iCacheBox“) auf einer GPX-Datei.
  Enthält die Datei einen Track und keine Caches, landet sie in der Trackliste und nicht in der Cacheliste.
  (Auch die Dateiauswahl beim GPX-Import sortiert Tracks von Caches.)

iCacheBox legt eine **Kopie** in seinem Track-Ordner an; die Datei bleibt, wie sie war. Hat schon ein Track den
Namen, bekommt der neue ein „ 2“. Der Track ist danach gleich **auf der Karte eingeschaltet**. Gelesen werden
`trk`-Tracks mit mehreren Teilstücken und auch **Routen** (`rte`), wie Planer sie ausgeben; einzelne Wegpunkte ohne Weg
nicht. Eine Datei ohne Track oder Route lehnt die App mit einer Meldung ab, die anderen Dateien lädt sie trotzdem.

Die eingeschalteten Tracks stehen beim **nächsten Start** wieder auf der Karte, ohne dass du die Trackliste öffnest –
das ist das „automatisch laden“ von Cachebox. Was du ausblendest, bleibt aus.

**Die Trackliste:** Ein Tipp auf eine Zeile öffnet ein Menü:

- **Auf der Karte zeigen** springt zum Track und zoomt so, dass er ganz zu sehen ist.
- **Auf der Karte anzeigen** blendet ihn ein oder aus (das Auge in der Zeile). Die Datei bleibt liegen.
- **Umbenennen**, **Teilen** (die GPX-Datei geht an eine andere App) und **Löschen** (nach Rückfrage, nicht rückgängig zu
  machen). Nach links wischen löscht, nach rechts zeigt den Track auf der Karte.

Jeder Track ist eine GPX-Datei namens `Track_<Datum>-<Uhrzeit>.gpx`, wie in Cachebox. Aus der App heraus kommst du
über **Teilen** an sie (zum Beispiel in die Dateien-App oder per AirDrop); der Ordner selbst ist in der Dateien-App
nicht zu sehen.

Unterschiede zu Cachebox:

- Nach einer **Pause** beginnt ein neues Teilstück des Tracks, es gibt also keine gerade Linie über die Lücke.
- Auch die **erste** Position kommt in den Track.
- Der **Anstieg** zählt nur, was du hinaufgestiegen bist, und erst ab 10 m Unterschied (Cachebox: beide Richtungen, 25 m).
- Ungenaue Positionen (über 50 m) werden übergangen.
- Geladene Tracks gelten wie aufgezeichnete: Sie liegen im selben Ordner und stehen in derselben Liste, sortiert nach
  Name. Ein eigener Ordner für geladene Tracks, den Cachebox einstellt, fehlt.
- Tracks **erzeugen** (Punkt zu Punkt, Projektion, Kreis) gibt es noch nicht.

## Mein Parkplatz

![Mein Parkplatz](bilder/parkplatz.png)

Damit du dein Auto wiederfindest, merkt sich iCacheBox einen **Parkplatz** – wie Cachebox. Den Dialog öffnest du
über den **Cacheliste**-Knopf (nach unten wischen) oder den **Sonstiges**-Knopf (nach rechts wischen); in beiden
Menüs steht er als **Parkplatz**. Er hat drei Knöpfe:

- **Parkplatz vom GPS setzen:** speichert deine jetzige Position als Parkplatz. Ein schon gesetzter Parkplatz wird
  dabei überschrieben. Ohne GPS-Position passiert nichts, der Dialog sagt es dir.
- **Setze Ziel auf Parkplatz:** macht den Parkplatz zum **Ziel**. Kompass, Pfeil und Entfernung in der Leiste, der
  Randpfeil auf der Karte, „Navigieren“ und die Annäherungsmeldung zeigen dann dorthin statt zum Cache. Die Karte
  springt zum Parkplatz.
- **Parkplatz löschen:** vergisst ihn wieder. War er das Ziel, gilt wieder der gewählte Cache.

Unter den Knöpfen stehen die Koordinaten des Parkplatzes und wie weit er entfernt ist. Auf der **Karte** liegt er
als grünes Auto-Symbol; ein Tipp darauf öffnet seine Info-Blase, aus der du ihn ebenfalls als Ziel wählen kannst.
Ist er das Ziel, hat er den roten Rahmen.

Der Parkplatz bleibt über den Neustart hinweg gespeichert – das Ziel nicht: nach dem Start zielt die App wieder auf
den gewählten Cache. Wählst du einen Cache oder einen Wegpunkt als Ziel, gibt der Parkplatz das Ziel ebenfalls ab.

Unterschied zu Cachebox: Dort ist der Parkplatz ein eigener Pseudo-Cache („CBPark“), der oben in der Cacheliste
steht und wie ein Cache ausgewählt wird. In iCacheBox kommen Caches immer aus der Liste; der Parkplatz ist darum ein
eigenes Ziel und taucht in der Cacheliste nicht auf. Symbol und Code („CBPark“) sind dieselben.

## Der Solver

![Der Solver](bilder/solver.png)

Für Mysteries und Multis, bei denen du rechnen musst, hat jeder Cache einen **Solver** – wie der **Solver 2** von
Cachebox: eine Liste von Zeilen, jede mit einer Formel und darunter dem Ergebnis. Du öffnest ihn auf dem
**Werkzeuge**-Knopf (nach rechts wischen), über einen Zusatzknopf (das Rechenfeld mit der „2“) oder im Menü des
Werkzeug-Knopfs. Er ist ab dem Funktionsumfang **Expert** da. Der Solver gehört zum gewählten Cache; was du
schreibst, bleibt bei dem Cache, auch in jeder Liste, in der er steht, und wird mit dem iCloud-Abgleich auf deine
anderen Geräte übertragen.

### Eine Zeile schreiben

Tippe eine Zeile an (oder die leere am Ende), und der Editor geht auf. Oben steht die Formel, darunter schon beim
Tippen, was herauskommt – gerechnet mit den Zeilen darüber. **OK** übernimmt die Zeile, **Abbruch** wirft sie weg.
Zwischen Zeilen fügst du mit einem Wisch nach rechts eine ein, mit einem Wisch nach links löschst du eine.

Was in einer Zeile stehen darf:

- **Zahlen und Rechnen:** `+ - * / ^`, Klammern, `3,5` und `3.5` für dasselbe. Punkt vor Strich; `^` rechnet von links
  nach rechts (`2^3^2` ist 64). Ein `:` füllt mit Nullen auf: `7:3` ist `007`.
- **Text** steht in Anführungszeichen: `"N 53° 03."`. Reihst du Teile aneinander, werden sie hintereinander
  geschrieben: `"N 53° 03." A B C` mit A=3, B=0, C=5 ergibt `N 53° 03.305`.
- **Variablen:** `A=3` setzt, `A` liest; Groß- und Kleinschreibung zählt nicht. Eine Variable, die noch nirgends
  gesetzt ist, steht als `fehlt: A` in der Zeile – und über der Liste.
- **Wegpunkte:** `$GC1234` ist die Koordinate des Caches oder eines seiner Wegpunkte (der Code steht in der
  Wegpunktliste); `Distance`, `Bearing`, `Projection` und die anderen Koordinatenfunktionen rechnen damit.
- **Kommentare** beginnen mit `#`.
- **Funktionen**, mit runden, eckigen oder geschweiften Klammern und `;` zwischen den Angaben:
  `AlphaSum("Eiche")` ist 30. Der Knopf **Funktion** im Editor zeigt alle mit Beschreibung und Beispiel: Quersumme,
  Querprodukt, Buchstabenwert, Telefontasten, Länge, Umkehren, Rot13, römische Zahlen, Primzahlen, Runden und für
  Koordinaten Projektion, Peilung, Abstand, Schnittpunkt, Kreuzpeilung, `AddLatLon` und `ReverseWherIgo`. Die Namen
  gibt es wie in Cachebox englisch, deutsch und in der Kurzform (`Quersumme`, `QS`, `CT`).

![Der Editor](bilder/solver-editor.png)

Unter der Formel stehen Knöpfe für die Zeichen, die auf der Tastatur schwer zu finden sind, und drei für das, was
du schon hast: **Funktion**, **Variable** (die darüber gesetzten und die noch fehlenden) und **Wegpunkt**
(`$`-Codes des Caches und seiner Wegpunkte). Sie schreiben an die Stelle des Cursors.

Ein Fehler steht rot in der Zeile, etwa „Fehler: Division durch 0.“, und gibt sich an die Zeilen weiter, die die
Variable benutzen. Fehlt etwas, ist die Zeile orange.

### Das Menü

Der ⋯-Knopf oben (und das Menü des Werkzeug-Knopfs) arbeitet mit der gewählten – gelben – Zeile:

- **Zeile ändern**, **Zeile hinzufügen**, **Zeile löschen** (nach einer Rückfrage).
- **Wegpunkt hinzufügen:** macht aus der Koordinate, die die Zeile ergibt, ein **Final** des Caches. Der
  Wegpunkt-Editor geht auf, damit du Titel und Beschreibung ändern kannst; gespeichert wird er zum **Ziel**.
  Steht Breite und Länge in **zwei Zeilen**, wähle die obere.
- **Kartenmittelpunkt festlegen:** zeigt die Karte an dieser Koordinate.
- **Füge die fehlenden Variablen hinzu:** setzt für jede fehlende Variable oben eine Zeile `X=`, die du dann
  ausfüllst.

Unterschiede zu Cachebox: Cachebox baut die Formel in einem Dialog mit mehreren Seiten zusammen; hier ist es eine
Zeile mit Knöpfen darunter. Schnittpunkte rechnet iCacheBox auf der Kugel statt in der Ebene, und `^` rechnet
von links nach rechts. Ein Minus vor einer Zahl (`-A`, `3--2`) geht, die Division durch Null ist ein Fehler, und
eine Zahl behält ihre Ziffern (`007` bleibt `007`). Zahlen schreibt iCacheBox immer mit Punkt. Den **Solver 1**, in
dem man den ganzen Text auf einmal bearbeitet, gibt es nicht; die Zeilenliste kann dasselbe.

## Funktionsumfang

![Funktionsumfang wählen](bilder/funktionsumfang.png)

Unter **Sonstiges › Mehr › Einstellungen** stehen, von oben nach unten:

- **Rückmeldung:** die Haptik der Knöpfe (siehe unten),
- **Loggen:** die **Log-Vorlagen** (siehe „Log-Vorlagen“),
- **Funktionsumfang:** wie viel in den Menüs steht (siehe unten),
- **Karte:** die **Kartendarstellung** (siehe „Offline-Karten“),
- **Abgleich über iCloud:** deine eigenen Daten auf mehreren Geräten (siehe „Abgleich über iCloud“),
- **geocaching.com:** Pocket Queries, Logs und Bilder (siehe „Logs und Bilder von geocaching.com laden“),
- **Tracks:** Punktabstand und Start mit der App (siehe „Tracks aufzeichnen“),
- **Annäherung:** die Meldung kurz vor dem Ziel (siehe „Benachrichtigung bei Annäherung“).

Cachebox hat viele Funktionen – mehr, als man am Anfang braucht. Unter **Funktionsumfang** stellst du darum ein,
wie viel in den Menüs steht – und was unter **Mehr › Schnellzugriffe** zur Wahl steht:

- **Standard** (voreingestellt): nur das, was man zum Suchen braucht – Liste, Filter, Import, Karte, Kompass,
  Details, Hinweis, Notiz, Navigieren, Wegpunkte anlegen und als Ziel wählen, **Nach Kompass ausrichten**,
  **Parkplatz**.
- **Erweitert**: dazu **Projektion** und **Vom GPS**, „WP vom Kartenmittelpunkt“, **Tracks aufzeichnen**,
  die Theme-Auswahl, „Koordinaten kopieren“, „Im Browser öffnen“, „Caches löschen“ und „Aus der Liste löschen“.
- **Expert**: alles, auch **Stil** und **Overlays** der Themes, der **Solver** und die Einträge, die noch nicht
  gebaut sind (Foto, Video, Sprachnotiz).

Die Einstellung blendet nur Menüeinträge ein und aus; an den Daten ändert sie nichts. In Cachebox gibt es dafür
versteckte Schalter, die bestimmen, welche Einstellungen der Dialog zeigt.

### Haptik der Knöpfe

Unter **Rückmeldung** wählst du, wie stark ein Knopf unter dem Finger antwortet: **Aus**, **Niedrig**, **Mittel**
(voreingestellt) oder **Stark**. Die Wahl ist gleich zu spüren. Gemeint sind die Knöpfe der grünen Seiten und Menüs;
auch ein Tipp auf die fünf Hauptknöpfe, eine Wischgeste darüber, eine Zeile der Cacheliste und die Wahl eines
Caches auf der Karte geben den Stoß. Auf dem iPad bleibt es still, weil ihm die Technik dafür fehlt.

## Abgleich über iCloud

Hast du iCacheBox auf mehr als einem Gerät, kann es **deine eigenen Daten** über deine **private iCloud** abgleichen.
Unter **Mehr › Einstellungen › Abgleich über iCloud** schaltest du **Eigene Daten abgleichen** ein; im Auslieferungszustand
ist es aus. Dafür muss das Gerät bei iCloud angemeldet sein, sonst steht bei **Stand** „Nicht bei iCloud angemeldet“.

**Was mitgeht:** Notizen, Funde, Favoriten, korrigierte Koordinaten, deine eigenen Wegpunkte, die Zeilen des Solvers und
die Log-Vorlagen. **Was nicht mitgeht:** Caches, Beschreibungen, Logs und Bilder – die holt jedes Gerät selbst von
geocaching.com oder aus der GPX-Datei –, außerdem Karten, Tracks, Entwürfe und Trackables.

Ändern zwei Geräte **denselben Cache**, entscheidet iCacheBox **Feld für Feld**: Schreibst du auf dem iPhone eine Notiz
und setzt auf dem iPad den Favoriten, bleibt beides stehen. Nur wenn beide dasselbe Feld ändern, gilt die spätere
Änderung. Die Uhr der Geräte spielt dabei keine Rolle, ein falsch gestelltes Gerät überstimmt deshalb nichts.

Die Seite zeigt unter **Stand**, was gerade passiert (die Zeile blitzt grün, wenn etwas fertig geworden ist), wie viele
Änderungen noch nicht übertragen sind und wann zuletzt abgeglichen wurde. **Jetzt abgleichen** stößt es an.
**Von vorn abgleichen** vergisst nur, was dieses Gerät über den Server weiß, und holt alles neu – deine Daten bleiben
dabei, hier wie in iCloud. Das ist die Antwort, wenn der Stand einmal nicht stimmt.

Ausgeschaltet wird nichts gelöscht: Das Gerät hört nur auf, sich abzugleichen.

## Benachrichtigung bei Annäherung

![Annäherung melden](bilder/annaeherung.png)

Wie Cachebox meldet sich iCacheBox, wenn du dem **Ziel** nahe kommst – dem gewählten Cache oder seinem gewählten
Wegpunkt. Die Einstellungen stehen unter **Sonstiges › Mehr › Einstellungen › Annäherung**:

- **Benachrichtigung bei:** Aus, 2, 10, 25, 50, 100, 200, 500 oder 1.000 Meter – dieselben Stufen wie in Cachebox,
  voreingestellt sind 50 m. Unterschreitest du die Entfernung, kommt **einmal** eine Mitteilung mit Ton und
  Vibration; sie nennt Name, GC-Code und die Entfernung. Erst wenn du dich wieder entfernst (gut 20 m über die
  eingestellte Grenze hinaus), meldet sie sich beim nächsten Mal erneut. Wählst du einen Cache, in dessen Umkreis
  du schon stehst, bleibt es still.
- **Auch bei gesperrtem Bildschirm:** Normalerweise hält iOS eine App im Hintergrund an, dann wird auch die
  Entfernung nicht mehr geprüft. Mit dieser Einstellung verfolgt iCacheBox die Position weiter, solange die App
  läuft – also auch in der Tasche und bei dunklem Bildschirm. iOS zeigt dafür oben die blaue Standortanzeige, und
  es kostet Akku. Beendest du iCacheBox im App-Umschalter, endet auch die Überwachung.
- **Auf Kompass umschalten:** Bei der Meldung wechselt die Ansicht auf den Kompass (Cachebox:
  „Bei Annäherung auf Kompassansicht umschalten“, ebenfalls aus voreingestellt).

Beim ersten Mal fragt iCacheBox nach der Erlaubnis für Mitteilungen. Lehnst du ab, vibriert das Gerät nur noch,
solange die App im Vordergrund ist; die Einstellungsseite zeigt dann einen Hinweis und führt in die
iOS-Einstellungen.

Ziel ist – wie bei Kompass und Karte – der gewählte Wegpunkt, sonst der Cache mit korrigierten Koordinaten
beziehungsweise sein Final. Wechselst du das Ziel, fängt die Überwachung von vorn an.

## Fragen und Antworten

**Welche Version habe ich?**
Unter **Sonstiges › Mehr › Über** stehen die Version, zum Beispiel 1.0.0.21, und wann sie gebaut wurde. Die letzte
Stelle zählt die Änderungen am Quellcode (Commits) und wächst mit jeder neuen Version.

**Ist das die neueste Version?**
Die Version sagt es selbst, in Über und in der Zeile **Über** auf der Seite **Mehr**: Sie steht **schwarz**, wenn
der Build so viele Commits hat wie der Quellcode auf GitHub – dann testest du den aktuellen Stand. **Grün** heißt,
dass der Build neuer ist als das, was auf GitHub liegt (zum Beispiel aus einem eigenen Zweig), **rot**, dass auf
GitHub schon mehr Commits liegen: Dann ist die App auf dem iPhone nicht die neueste. Die Zeile **Stand auf GitHub**
in Über nennt den Unterschied in Zahlen und holt ihn bei einem Tipp neu. Gefragt wird im Hintergrund, die App
wartet nie darauf; ohne Netz bleibt die Version schwarz und darunter steht, warum der Stand unbekannt ist.

**Woher bekomme ich GPX-Dateien?**
Von geocaching.com (einzelne Caches als „GPX-Datei“, Pocket Queries mit Premium-Mitgliedschaft), aus GSAK, aus
c:geo (Export als GPX) oder von Opencaching. Auch Cachebox für Android exportiert GPX-Dateien.

**Wo liegen meine Daten?**
Nur auf dem iPhone. Jede Liste ist eine SQLite-Datei; Karten und Designs liegen ebenfalls auf dem Gerät.
Karten sind von der iCloud-Sicherung ausgenommen, weil sie sich jederzeit wieder laden lassen.

**Warum fehlt die Entfernung?**
Ohne Freigabe des Standorts misst iCacheBox vom gewählten Cache aus. Die Freigabe änderst du in den
iOS-Einstellungen unter **Datenschutz & Sicherheit › Ortungsdienste › iCacheBox**.

**Warum ist der Zugriff auf geocaching.com ausgeschaltet?**
Weil iCacheBox dafür Seiten von geocaching.com benutzt, die nicht als Schnittstelle gedacht sind – die
Nutzungsbedingungen decken das nicht ab, und im schlimmsten Fall sperrt Groundspeak dein Konto. Ob dir die
Pocket Queries, Logs und Bilder das wert sind, sollst du selbst entscheiden; darum ist der Schalter aus, bis
du ihn umlegst.

**Kann iCacheBox meine Pocket Queries selbst holen?**
Ja, sobald der Zugriff eingeschaltet ist und du angemeldet bist: **Sonstiges › Pocket Queries** zeigt die
fertigen Queries deines Kontos, ein Tipp lädt und importiert eine davon. Anlegen und erzeugen lassen musst du
sie weiter auf geocaching.com selbst (Premium-Mitgliedschaft).

**Die Datei lässt sich nicht importieren.**
iCacheBox braucht für die Cacheliste GPX-Dateien mit Geocaches (Groundspeak-Erweiterung). Reine Track- oder
Routendateien enthalten keine Caches; teilst du sie mit iCacheBox, landen sie in der **Trackliste** (siehe „Tracks
aufzeichnen“). Ist die Datei beschädigt, nennt die Fehlermeldung die Zeile, an der das Lesen scheiterte.

## Noch nicht enthalten

Im Vergleich zu Cachebox für Android fehlen noch: die kleine Karte im Kompass, die Kartenmodi WP,
Lock und Car, **Entwürfe als Entwürfe hochladen** (die Webseite kann das nicht – ein Log geht entweder
fertig hinaus oder als Datei, siehe „Logs schreiben und hochladen“), der Solver 1
(der Editor für den ganzen Text – die Zeilenliste des Solvers 2 kann alles, was er kann, und ist geplant als der
einzige Solver), Tracks **erzeugen** (Punkt zu Punkt, Projektion, Kreis), Foto, Video und
Sprachnotiz. Diese Einträge stehen – je nach Funktionsumfang – in den Menüs und bei den
Zusatzknöpfen schon ausgegraut an ihrem Platz. Auch die **Hilfe** unter Mehr ist noch leer; bis dahin ist diese
Anleitung die Hilfe. Den Tag-/Nachtmodus von Cachebox gibt es nicht; die Knöpfe und der Kompass bleiben auch im
dunklen Erscheinungsbild hell.
