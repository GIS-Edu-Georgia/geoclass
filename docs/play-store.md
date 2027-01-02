# Publishing GeoClass on Google Play

The owner publishes by hand. Nothing here uploads automatically.

## Build

The upload key is outside the repository in `~/.android-keys/geoclass/`, and `android/key.properties` points to it. Keep an offline copy of both.

```bash
flutter build appbundle --release
```

Upload `build/app/outputs/bundle/release/app-release.aab`. Raise the number after `+` in `pubspec.yaml` for every upload.

## Listing

**App name:** GeoClass

**Short description (ka):** გეოგრაფიული თამაშები კლასისთვის: QR კოდი, პასუხები პირდაპირ რუკაზე.

**Short description (en):** Geography games for the classroom: scan a QR code, see answers on a live map.

**Full description (ka):**

> GeoClass საკლასო გეოგრაფიული თამაშების აპია. მასწავლებელი აჩვენებს QR კოდს, მოსწავლეები ტელეფონიდან ანონიმურად პასუხობენ და პასუხები პირდაპირ რუკაზე ჩნდება.
>
> რუკა და კოორდინატები:
> • სად გსურს მოგზაურობა? — მოსწავლეების არჩეული ადგილები ერთ რუკაზე.
> • კოორდინატების თამაში — გეოგრაფიული (DD, DM, DMS) და მართკუთხა (UTM) კოორდინატები, ქულა და რეიტინგი.
> • კოორდინატების დეტექტივი — ამოიკითხე კოორდინატები სასწავლო ჯარიმის ქვითრიდან ან ვიდეორეგისტრატორის კადრიდან, გადაიყვანე და იპოვე ადგილი.
> • 112: ადგილის შეტყობინება — სავარჯიშო ზარი: ამოიკითხე შენი ადგილი რუკიდან საჭირო ფორმატში, თქვი, რა მოხდა, და აირჩიე ყველაზე გამოსადეგი ფოტო.
> • გამოიცანი საჰაერო ფოტოდან — იპოვე ფოტოზე ნაჩვენები ადგილი რუკაზე.
> • თანამგზავრული ქრონიკა — შეადარე ორი წლის თანამგზავრული სურათი და შემოხაზე, რა შეიცვალა.
> • დახატე შენი უბანი — წერტილებით, ხაზებითა და პოლიგონებით დახატე რაც შეიძლება მეტი ობიექტი.
> • იპოვე ერთი და იგივე ადგილი — რუკის ბარათების წყვილები, სხვადასხვა მასშტაბითა და მობრუნებული.
>
> რელიეფი და წყალი (საქართველოს ციფრული რელიეფის მოდელზე):
> • რელიეფის პროფილი — წაიკითხე ჭრილი: ყველაზე მაღალი და დაბალი წერტილი, სიგრძე, ციცაბო მონაკვეთი.
> • ციცაბო ფერდობები — მონიშნე, სად არის ფერდობი არჩეულ კუთხეზე ციცაბო.
> • ხილვადობა — გამოიცანი, რას დაინახავს დამკვირვებელი მწვერვალიდან ან კოშკიდან.
> • წყალშემკრები აუზი — შემოხაზე მდინარის აუზი.
> • აუზი DEM-იდან (Level 2) — ნაბიჯ-ნაბიჯ: დინების მიმართულება, დაგროვება, ჩამონადენის წერტილი.
> • ყველაზე იოლი გზა — გაიყვანე ყველაზე ნაკლებად დამღლელი მარშრუტი მთაში.
>
> კარტოგრაფია:
> • თემატური რუკა — მასწავლებლის მონაცემებით შეარჩიე კლასები და ფერები.
> • რუკის გაფორმება — გააფორმე საქართველოს რუკა A4-ზე: სათაური, ლეგენდა, ჩრდილოეთის ისარი, მასშტაბი, ბადე და PDF.
> • რუკის ფაზლი — ააწყე საქართველოს რეგიონები ან მუნიციპალიტეტები.
> • რუკის დუელი — ორი ან მეტი მოსწავლე დიდ ეკრანთან ასახელებს რუკაზე ანთებულ ქვეყანას, რეგიონს ან მუნიციპალიტეტს, თითოეული თავის დროში.
> • სახელების კარუსელი — დაატრიალე არეული სახელები, სანამ თითოეული თავის რეგიონს ან მუნიციპალიტეტს არ დაუბრუნდება.
> • მრგვალი რუკა — დაატრიალე რგოლები, შეაერთე გზები და მდინარეები და გამოიცანი ადგილი.
> • რომელი ზონაა? — გამოიცანი რუკაზე გაფერადებული ბუნებრივი ზონა ან თვითონ იპოვე: მსოფლიოსა და საქართველოს რუკაზე.
> • საქართველოს მთები — იპოვე მწვერვალები, მყინვარები და ქედები უწარწერო რელიეფის რუკაზე.
> • მდინარის სისტემა — იპოვე სათავე, შესართავი და წყალგამყოფი, გაჰყევი წყლის წვეთს ზღვამდე და ააწყე მდინარის სისტემა 3D რელიეფზე.
> • რა სიჩქარით ვტრიალებთ? — გამოიცანი გლობუსზე, რა სიჩქარით ატარებს დედამიწის ბრუნვა სხვადასხვა ადგილს.
> • საიდუმლო ქვეყანა — გუნდებმა კითხვებითა და მინიშნების ბარათებით გამოიცანით ქვეყანა და მისი დედაქალაქი.
> • დაალაგე რიგზე — დაალაგე ქვეყნები, რეგიონები ან მუნიციპალიტეტები ჩრდილოეთიდან სამხრეთისკენ ან დასავლეთიდან აღმოსავლეთისკენ, ტელეფონებით ან ერთად დიდ ეკრანზე.
> • ფერების წრეები — ნებაყოფლობითი თამაში: ფერადი წერტილებიდან ამოიცანი რეგიონი, კონტინენტი ან ქვეყანა. პასუხს მოსწავლეები ერთად, ხმამაღლა ამბობენ და არაფერი იგზავნება.
>
> მოსწავლეს არ სჭირდება ანგარიში, სახელი ან ელფოსტა, და აპი ტელეფონის მდებარეობას არ იყენებს. სესიები პასუხებიანად 6 თვეში იშლება. აპს აქვს ქართული და ინგლისური ენა, ღია და მუქი თემა. უფასოა არაკომერციული გამოყენებისთვის, კერძო სკოლებშიც. კოდი საჯაროა, GeoClass-ის არაკომერციული ლიცენზიით: github.com/GIS-Edu-Georgia/geoclass
>
> ვებ-ვერსია ბრაუზერში, ინსტალაციის გარეშე, და მეტი ინფორმაცია აპზე: geoclass.qgis.ge

**Full description (en):**

> GeoClass runs geography games in the classroom. The teacher shows a QR code, students answer anonymously on their phones, and the answers appear live on a map.
>
> Maps and coordinates:
> • Where would you travel? — everyone's chosen places on one map.
> • Coordinates game — geographic (DD, DM, DMS) and rectangular (UTM) coordinates, with scores and a leaderboard.
> • Coordinate detective — read the coordinates off a sample fine receipt or a dashcam frame, convert them and find the place.
> • 112: reporting your location — a practice emergency call: read your place off the map in the format asked for, say what happened and pick the most useful photo.
> • Guess from aerial photos — find the place in the photo on the map.
> • Satellite time-lapse — compare satellite images from two years and outline what changed.
> • Map your neighbourhood — draw as many places as you can with points, lines and polygons.
> • Find the same place — match pairs of map cards shown at different scales and turned.
>
> Terrain and water (on a digital elevation model of Georgia):
> • Terrain profile — read a cross-section: highest and lowest point, length, steepest part.
> • Steep slopes — mark where the ground is steeper than a chosen angle.
> • What can be seen — guess what an observer on a summit or a tower can see.
> • Drainage basin — outline a river's basin.
> • Basin from the DEM (level 2) — step by step: flow direction, accumulation, pour point.
> • The easiest way — plan the least tiring route through the mountains.
>
> Cartography:
> • Thematic map — choose classes and colours for the teacher's data.
> • Map layout — lay out a map of Georgia on A4: title, legend, north arrow, scale bar, grid, PDF.
> • Map puzzle — put Georgia's regions or municipalities together.
> • Map duel — two or more students at one big screen name the country, region or municipality lit on the map, each against their own clock.
> • Name carousel — turn the mixed-up names until each is back on its own region or municipality.
> • Round map — turn the rings until roads and rivers join up, then guess the place.
> • Which zone is it? — name the natural zone lit on the map of the world or of Georgia, or find it yourself.
> • Mountains of Georgia — find summits, glaciers and ranges on a relief map without names.
> • River system — find sources, mouths and the watershed divide, follow a drop of water to the sea and put a river system together on a 3D relief.
> • How fast do we spin? — guess on a globe how fast the Earth's rotation carries different places.
> • Mystery country — in teams, find out the country and its capital with questions and clue cards.
> • Put in order — put countries, regions or municipalities in order from north to south or west to east, on phones or together on the big screen.
> • Colour plates — a voluntary game: spot a region, continent or country in coloured dots. Students say the answer aloud together, and nothing is sent.
>
> Students need no account, name or email, and the app does not use the phone's location. Sessions and their answers are deleted after six months. Georgian and English, light and dark themes. Free for non-commercial use, private schools included. The source code is public under the GeoClass Non-Commercial License: github.com/GIS-Edu-Georgia/geoclass
>
> Play in the browser with nothing to install, and read more about the app: geoclass.qgis.ge

**Category:** Education

**Website** (Store settings → Store listing contact details): https://geoclass.qgis.ge/about/

**Privacy policy:** https://geoclass.qgis.ge/privacy/

**Graphics:** app icon `web/icons/Icon-maskable-512.png`, feature graphic `docs/play/feature-graphic.png`. Phone screenshots still need to be taken on a real phone.

## Console answers to check

These describe how the app works. The answers are the owner's to confirm.

**Ads:** none.

**App access:** teacher functions need a teacher key, so Play's reviewers need one under "App access". Don't give them the owner key: make a teacher account for them in the app (Settings → Teachers, a month is enough) and turn it off after the review. Students need no login, and a QR link works without one.

**Data safety:**

| Question | Answer |
|---|---|
| Collected | App activity: answers typed or chosen, including free text. Location is not collected: points are placed by hand. Device or other IDs: a random id made by the app. Personal info (since 1.5.3) → Name, Email address and Phone number: a teacher asks for a key in the app ("Ask for a key") with a name, an email and, optionally, a phone. The request is kept until the administrator decides (at most 30 days); an approved teacher's name and email stay with their key, the phone is deleted with the request. The email goes to Gmail to deliver the key. Mark all three optional (only teachers asking for a key give them), not processed ephemerally, purpose "App functionality" and "Account management". |
| Shared with third parties | No. Cloudflare and Gmail (Google) only process data on our behalf, as service providers, which Play does not count as sharing. |
| Encrypted in transit | Yes, HTTPS. |
| Can users ask for deletion | Yes, through the teacher or by email. There are no accounts to delete. |
| Key request by email | Not collected: "or write to us by email" opens the teacher's own mail app with a letter to GIS GEORGIA; nothing goes through GeoClass. |
| Camera | Not "collected": Play counts data as collected only when it leaves the device. The QR scanner reads frames on the phone (zxing-cpp, no ML Kit, no Google services) and keeps nothing. Photos and videos: not collected. |

**Permissions in the build:** `INTERNET` and `CAMERA` only. The camera is optional (`uses-feature android:required="false"`), so tablets without one can still install the app. The camera plugin's microphone, storage and network-state permissions are removed in the manifest. To check a build, list the permissions of the merged manifest:

```bash
grep uses-permission build/app/intermediates/merged_manifest/release/processReleaseMainManifest/AndroidManifest.xml
```

If Play Console asks why the app uses the camera: "Students scan the teacher's session QR code inside the app. The camera is opened only on the scan screen, after an explanation, and frames are processed on the device only."

**Target audience:** this needs a decision. Students may be under 13, and choosing an age group under 13 brings Google Play's Families policy into effect. Read that policy before answering. The app has no ads, accounts or analytics, which helps, but the free text field and the OpenStreetMap requests still need to be judged against it.

## Opening QR links in the app (App Links)

Play re-signs the app with its own key, and Android only opens links in the app when that key is listed on the site. Until then QR links open in the browser, which works fine.

Done for this app: `web/.well-known/assetlinks.json` lists the upload key and Play's app signing keys, and is live at https://geoclass.qgis.ge/.well-known/assetlinks.json. If Play's signing key ever changes:

1. In Play Console, open Test and release > App integrity > App signing and copy the SHA-256 of the app signing key.
2. Add it to `sha256_cert_fingerprints` in `web/.well-known/assetlinks.json`, next to the upload key.
3. Build the web app and deploy.

Check on a phone with the build from Play: `adb shell pm get-app-links ge.qgis.geoclass` should say `verified` for `geoclass.qgis.ge`. Students who scan the QR with the phone's own camera app then land in GeoClass; inside GeoClass they can also use Student Mode → Scan QR code.

## When the app is in production

The site's first page has a button to the app's page on Google Play. It is hidden, because during closed testing that page opens for testers only. Once anyone can install the app, set `playReleased` to `true` in `lib/update_page.dart` and publish the site with a new version. The button isn't shown in the Android app itself or on an iPhone.
