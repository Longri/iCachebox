# Privacy Policy

This policy covers the app **iCachebox** and this website. It explains which data go where – and above all which data
do **not**. The German version ([Datenschutzerklärung](datenschutz)) is the authoritative text.

## Controller

{{anschrift}}

Email: {{email}}

## About us

iCachebox is the iOS version of Cachebox, a geocaching app made by geocachers for geocachers. It exists because it fits our
own needs better, and we make it available to other geocachers. We do not collect data and we do not trade in data. If some
features cost money, the proceeds go towards development and the running costs of the project, for example the Apple
developer account.

## How to reach us

By email at the address above. You can also ask questions about the app through the tickets on this website.

## About this privacy policy

The app collects no data from you for us: no account, no analytics, no sharing. It does, however, process **location data**
on your device, because distance, direction, the approach alert, track recording and the search for caches need it – and,
if you enable it, also while the app runs in the background or the screen is locked. Your location is used to show your
position relative to the caches and is **not stored permanently**. The only things stored are those you create yourself: a
recorded track (as a file in the app's private storage), your parking spot, or a waypoint you take over from the GPS.

Cache data comes from GPX files and pocket queries or – if you switch it on – from geocaching.com (Groundspeak). You need an
account there for that, unless you enter coordinates by hand. geocaching.com is covered by
[Groundspeak's privacy policy](https://www.geocaching.com/account/documents/privacypolicy).

## In short

- The app has **no user account with us**, no advertising, no analytics tools and no tracking. We do not run a server that
  the app sends your data to.
- Your caches, notes, logs, tracks and images are stored **on your device**. Your location is used on the device only and is
  not sent to us.
- Connections to the outside happen only when you use a feature that needs them (map download, optional iCloud, optional
  geocaching.com). They are listed one by one below.

## The app

### Data on your device

iCachebox stores on your device: imported cache lists, your notes, finds, favourites and corrected coordinates, your own
waypoints, solver lines, log drafts with their images, recorded and loaded GPX tracks, your parking spot, downloaded maps and
your settings. These data leave the device only when you share them yourself or switch on one of the features named below.
You delete them by removing them in the app or by deleting the app from your device.

### Location

The app asks for your location to show distance and direction to the caches, to sort the cache list, to alert you when you
approach the selected cache and, if you want, to record your route as a track. The location is processed on the device.
Location updates run in the background only if you enable "Also with the screen locked" or while a recording is running; iOS
then shows you an indicator. The legal basis is your consent (Art. 6(1)(a) GDPR) given through the iOS permission, which you
can withdraw at any time in the iOS settings.

### Camera, photos and notifications

The camera opens only when you want to take a photo in the log editor. You pick images from your photo library through the
system picker; the app sees only what you select. The images stay on the device until you upload a log with images
yourself. Notifications are local notifications (approach alert) and are not sent through a server.

### Connections to the outside

- **Map download (Freizeitkarte).** When you open "Maps and themes" or download a map, the app retrieves the catalogue and the
  map files from `repository.freizeitkarte-osm.de` and `download.freizeitkarte-osm.de`. The operator of those servers sees
  your IP address and what you download. The catalogue is offered over HTTP only; the files arrive over HTTPS and are checked
  with a checksum.
- **Apple Maps.** The map display and the place search ("Download caches › Place") use Apple's MapKit. Apple processes
  requests under Apple's privacy policy; a place name you search for goes to Apple.
- **iCloud sync (optional, off by default).** If you switch it on, the app syncs **only your own statements** (notes, finds,
  favourites, corrected coordinates, own waypoints, solver lines, log templates and a few settings) between your devices
  through **your private iCloud database**. Descriptions, logs and images of the caches are not transferred. The data lives
  with Apple under your Apple account; we have no access to it. You can delete it under iOS Settings › [your name] › iCloud ›
  Manage Storage › iCachebox.
- **geocaching.com (optional, off by default).** If you switch on "Pocket queries, logs and images", you sign in on the
  geocaching.com page itself. The app never sees your password; it only takes over the session cookies of geocaching.com and
  stores them in your device's iOS Keychain. With these cookies the app sends requests to geocaching.com when you use a
  feature: loading pocket queries, searching for caches (the chosen centre point is sent), fetching cache pages, logs and
  trackables, and uploading logs with images. What is stored there is governed by the privacy policy of geocaching.com
  (Groundspeak). "Sign out" deletes the cookies on the device. We are not affiliated with Groundspeak.
- **Images from descriptions.** If you use "Load images too", the app downloads images that cache owners embedded in their
  descriptions from those owners' servers. This happens **without** your geocaching.com cookie, but the operator of that
  server sees your IP address.
- **Purchases.** If the app offers paid features, Apple handles the purchase. We receive no payment data, only Apple's
  confirmation that the feature is unlocked.

Everything else – tracking, advertising, passing data on to third parties, analysing your behaviour – does not exist in the
app.

## The website

### Server and access data

When you visit, your browser transmits technical data, including your IP address, date and time, the page requested and
details about your browser. The web server processes them to deliver the page and to keep it secure (Art. 6(1)(f) GDPR).
Logs are kept only as long as needed for operation, troubleshooting and the defence against abuse. The website runs on a
rented server at a hosting provider with whom a data processing agreement exists.

### Visitor counts

The website counts page views to see which pages are read. Only **daily counters** per page are stored, the rough country of
origin, the address of the referring website (host name only), a device class (smartphone, tablet, desktop) and whether it was
a search robot. The country is derived from the IP address; **the IP address itself, a cookie or an identifier are not stored
for this.** The counters are deleted after 399 days. The legal basis is our legitimate interest (Art. 6(1)(f) GDPR) in an
overview of how the site is used.

### Cookies

- **Session cookie** (`JSESSIONID`): keeps your session so the site works and you stay signed in; it lasts at most 30 minutes
  of inactivity and is not used for advertising.
- **Voting cookie** (`cachebox-feature-voter`): a random identifier that is set only when you vote on the feature wishes. It
  prevents multiple votes and carries no account and no IP address. It lasts one year; you can delete it in your browser at
  any time.

Both are necessary for the feature you asked for; a consent banner is not required for them.

### Account and tickets

If you create an account on the website, we store the **user name** you chose and your password only as a **hash** (bcrypt),
never in plain text. No email address is requested. Tickets (title, description, replies) and screenshots you create are
stored so that we can process them (Art. 6(1)(b) or (f) GDPR). You can ask for your account and your tickets to be deleted
(contact above).

**Important:** When you create a ticket you decide whether it may appear in the **public** GitHub repository
`Longri/iCachebox`. Only then are the title, description, your user name and later public replies transferred there, and
they are visible to everyone. GitHub belongs to Microsoft (USA); its privacy terms apply. Screenshots stay on this website.
Do not put personal data in public tickets.

### Geocaching access

The page "Geocaching-Zugang" sends you to geocaching.com to sign in. The access token you receive is shown to you and held
only for the duration of your session in the server's memory, not stored permanently.

### Links to other sites

The website links to GitHub, the Google Play Store, Apple and other sites. The respective operators are responsible for
their privacy. Fonts and images of the website are loaded from our own server, not from third parties.

## Your rights

Under the GDPR you have the right of access, rectification, erasure, restriction of processing, data portability and
objection (Art. 15–21 GDPR), and the right to **withdraw consent**. Write to the address given above. You may also complain
to a data protection supervisory authority, for example the state authority where you live.

Because the app stores no data about you with us, there is nothing for us to hand over: your data is on your device and, if
you switch on sync, in your iCloud.

## Changes

If the app or the website changes, we adapt this policy. The date is shown below.

Last updated: December 2026
