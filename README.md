# GeoClass

[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.24144115.svg)](https://doi.org/10.5281/zenodo.24144115) [![Release](https://img.shields.io/github/v/release/GIS-Edu-Georgia/geoclass)](https://github.com/GIS-Edu-Georgia/geoclass/releases) [![License: GeoClass Non-Commercial](https://img.shields.io/badge/License-GeoClass_Non--Commercial-blue.svg)](LICENSE)

Classroom geography games. The teacher shows a QR code, students answer anonymously on their phones, and the answers appear live on a map.

საკლასო გეოგრაფიული თამაშები. მასწავლებელი აჩვენებს QR კოდს, მოსწავლეები ტელეფონიდან ანონიმურად პასუხობენ, პასუხები კი პირდაპირ რუკაზე ჩნდება.

GeoClass is a set of classroom geography games for students in grades 6–9. Students play on their own phones during the lesson, get used to online maps, learn the different ways of writing coordinates and train their memory, while the teacher sees the results at once and the class talks them over together.

GeoClass არის გეოგრაფიის საკლასო თამაშების კრებული VI–IX კლასის მოსწავლეებისთვის. მოსწავლეები გაკვეთილზე საკუთარ ტელეფონზე თამაშობენ, ეჩვევიან ონლაინ რუკებთან მუშაობას, სწავლობენ კოორდინატების სხვადასხვა ფორმას და ავარჯიშებენ მეხსიერებას. მასწავლებელი შედეგებს მაშინვე ხედავს და ისინი კლასთან ერთად განიხილება.

**Idea and development / იდეა და შემუშავება:** Giorgi Kapanadze, Associate Professor at the Business and Technology University (BTU) / გიორგი კაპანაძე, ბიზნესისა და ტექნოლოგიების უნივერსიტეტის (BTU) ასოცირებული პროფესორი.

**Status:** 23 games, live at https://geoclass.qgis.ge (version 1.12.0). The latest [release](https://github.com/GIS-Edu-Georgia/geoclass/releases/latest) on GitHub is v1.6.0, archived on Zenodo ([10.5281/zenodo.25564778](https://doi.org/10.5281/zenodo.25564778)); [10.5281/zenodo.24144115](https://doi.org/10.5281/zenodo.24144115) stands for all versions. The Android app is in testing on Google Play and is not public there yet, see [docs/play-store.md](docs/play-store.md).

**მდგომარეობა:** 23 თამაში მუშაობს საიტზე https://geoclass.qgis.ge (ვერსია 1.12.0). GitHub-ზე ბოლო [რელიზი](https://github.com/GIS-Edu-Georgia/geoclass/releases/latest) v1.6.0-ია და Zenodo-ზეც ინახება. Android-ის აპი Google Play-ზე ტესტირებაშია და იქ საჯაროდ ჯერ არ ჩანს.

[For teachers: a guide in Georgian · მასწავლებლის სახელმძღვანელო](https://geoclass.qgis.ge/guide/) · [About](https://geoclass.qgis.ge/en/about/) · [აპის შესახებ](https://geoclass.qgis.ge/about/)

## Games

Every game but the map duel runs as a session: the teacher creates it, shows the QR code, and students join on their own phones with no account. The teacher's screen fills in live. *Put in order*, *Name carousel*, *Round map* and *Which zone is it?* can also be played on one screen, without a session.

### Maps and coordinates

| Game | What students do | What it practises |
|---|---|---|
| Where would you travel? | Put a point on the map and say why | Finding places on an online map, zoom and layers |
| Coordinates game | Find a place from its coordinates, or read the coordinates of a place | DD, DM, DMS and UTM; latitude and longitude |
| Aerial photo | Guess where a photo from above was taken | Reading the landscape, matching a photo to a map |
| Mapping race | Draw points, lines and polygons before the clock runs out | Drawing on a map, working against time |
| Cards | Find pairs of map cards that show the same place | Visual memory, recognising places |
| Coordinate detective | Read coordinates from a training picture, write them in another format, find the place and name it | Converting coordinates, careful reading, step-by-step reasoning |
| Colour plates | Find the region, country or continent hidden in a plate of coloured dots; the class answers aloud | Recognising shapes; why map colours matter for people who see colour differently |
| Map puzzle | Put Georgia together from its regions or municipalities | The shapes and positions of regions and municipalities |
| Map layout | Colour the units by a legend, place title, north arrow, legend, scale and grid, print on A4 | The parts of a map, scale, grids and care with detail |
| Map duel | Two or more students at one big screen name the place lit on the map, each against their own clock | Countries of the world, regions and municipalities of Georgia |
| Name carousel | Turn the names round the points where three places meet, until each is on its own place | Where the regions, their centres and the municipalities lie, and which are neighbours |
| Round map | Turn the rings of a round map until its roads and rivers join up, then name the place | Following lines on a map, recognising a place from its rivers, coast and roads |
| Which zone is it? | Name the natural zone lit on the map of the world or of Georgia, or read a name and find the zone on the map | The natural zones of the world and of Georgia, and what each is like |
| Put in order | Put countries, regions or municipalities in order from north to south or from west to east | Where places lie relative to each other |

### GIS lab: terrain, water and data

| Game | What students do | What it practises |
|---|---|---|
| Terrain profile | Read a height profile along the teacher's line: highest and lowest point, length, steepest part | Reading a cross-section |
| Steep slopes | Mark the squares steeper than 5°, 15° or 30° | Reading contours and shaded relief |
| What can be seen | Say what an observer on a peak or a tower sees | Visibility, and what hides behind a mountain |
| Drainage basin (two levels) | Draw the basin of a stream by hand; then find it from the elevation model, step by step | Water divides, flow direction and accumulation |
| The easiest way | Draw a route through the mountains and compare it with the least-cost path | Slope, distance and effort |
| Thematic map | Make a map from the teacher's table: field, classes, method and colours | Equal intervals, quantiles and Jenks; choosing a fair map |

### Life skills

| Game | What students do | What it practises |
|---|---|---|
| 112: reporting your location | Read their position from a map, fill in the message and pick the most useful photo. An exercise only: nothing reaches 112 | Telling a rescuer where you are |
| Satellite time-lapse | Watch a place from 1984 until today and outline what changed between two years | Reading satellite pictures, measuring change |

All games teach working alone on a small problem and talking the results over with the class.

## Features

- Flutter app for Web (PWA), Android, Windows and Linux, from one codebase
- Georgian and English, light and dark themes
- Accessibility settings: text size up to 200%, high contrast and less motion (see [Accessibility](#accessibility))
- A 3D view of the relief in the terrain games
- Works on a weak connection: a bar says when the server can't be reached, and the Android app can save all terrain areas before class
- Students need no account: no name, email or phone, only a random id made on the device
- Answers wait on the device when the connection drops, and are sent later without duplicates
- GeoClass's own map of Georgia with Georgian names, OpenStreetMap and OpenTopoMap base maps, layer control, opacity, marker clusters, lesson mode
- Place search bundled with the app, so searching calls no outside service
- Hide or delete an answer before the class sees it
- CSV, GeoJSON and JSON export, restore from backup, and reset per session
- A clock the teacher starts for timed games (mapping race, cards, map puzzle, name carousel, round map, natural zones), and leaderboards by random nicknames
- Coordinate converter for students (DD, DM, DMS, UTM 37N/38N), which the teacher can turn off per task
- A4 PDF of a map layout sheet, made on the device
- Teachers ask for a key in the app; the owner approves, and the key comes by email
- A notice when a new version is out, with how to update
- Privacy ⓘ dialog on every page; sessions deleted after 6 months
- About text and a citation dialog (APA and BibTeX) in the settings
- Teacher and Student modes on the first screen; the Android app scans the session's QR code itself

## Teacher and Student modes

The first screen asks who is using the app. **Teacher** leads to the teacher key, as before; once signed in, the app opens straight on the sessions. **Student** opens Student Mode:

- **Scan QR code** (Android app): explains why the camera is needed, then asks for it. The first GeoClass code it reads opens the session in the app; a code of anything else (another site, Wi-Fi, text) gets a message and the camera reads on. A code read many times opens one session page only.
- **Paste a link or code**: the session link (`https://geoclass.qgis.ge/#/join/<token>`), its `#/join/<token>` part, or the token alone. Links to other sites are refused, even when they contain `#/join/`.
- If the camera is denied, missing or busy, the scanner says so and offers to try again or paste the link.

The session itself is the same page as before (`StudentPage`): the server decides whether the session is open, closed or gone, and an expired link says so.

| Piece | Where |
|---|---|
| Mode choice | `lib/home_page.dart` (`_ModePage`) |
| Student Mode, scanner, link parsing (`parseJoinInput`) | `lib/student_mode.dart` |
| Route parsing for links (`joinToken`, `routePath`) | `lib/main.dart` |
| Tests | `test/student_mode_test.dart`, `test/logic_test.dart` |

**Scanner library.** [`flutter_zxing`](https://pub.dev/packages/flutter_zxing) (MIT) reads QR codes with zxing-cpp on the device. It was chosen over `mobile_scanner` because that package's Android build uses Google ML Kit, which sends device and usage data to Google for diagnostics and analytics; zxing sends nothing. It brings the `camera` plugin (CameraX) and `image_picker` as dependencies; the app uses neither directly.

**Android permissions.** `android/app/src/main/AndroidManifest.xml` adds `CAMERA` and marks the camera as not required, so devices without one can still install the app. The camera plugin's `RECORD_AUDIO`, `WRITE_EXTERNAL_STORAGE`, `READ_EXTERNAL_STORAGE` and `ACCESS_NETWORK_STATE` are removed with `tools:node="remove"`: the scanner records nothing and saves nothing. The resulting permissions are `INTERNET` and `CAMERA`.

**Links and the web.** A session link opens the Android app when Android has verified the domain (App Links, `android:autoVerify` in the manifest and `web/.well-known/assetlinks.json` on the site); otherwise it opens in the browser, where the web app works as before. On the web, Student Mode offers the pasted link only: students there arrive by the link itself. The teacher's QR, copy and share buttons are unchanged. To check verification on a phone with the Play build installed:

```bash
adb shell pm get-app-links ge.qgis.geoclass
```

`geoclass.qgis.ge: verified` means links open in the app; `adb shell pm verify-app-links --re-verify ge.qgis.geoclass` asks Android to check again.

## Accessibility

Settings → Accessibility has three settings, kept only on the device: text size from 100% to 200%, high contrast, and less motion. The same page says how far each thing is supported and which games can be played with a screen reader, with tips for teachers.

**What is not there yet.** Most games need the map or the picture to be seen: a screen reader can't read maps and photos, and no game has a text version of its map. TalkBack was tried on one phone, in Georgian, on the main page and in the settings; inside the games only automated tests have checked it. Nobody with a disability has tried the app yet. If something doesn't work for a student, please write to aigroegsig@gmail.com.

The shared pieces are in `lib/a11y.dart`, the page in `lib/accessibility_page.dart`. `test/a11y_test.dart` checks, among other things, that every drop-down has a name for screen readers.

## The travel game

Students answer "Where would you travel?" by putting a point on the map and writing a short reason. The points appear on the teacher's map at once, in clusters when many are close. The teacher can hide or delete an answer before showing the map to the class.

Afterwards the teacher can send a **presentation assignment** from the session page: which questions to answer, how many slides for them (the student also sees the total, with the title, introduction, conclusion and sources) and minutes, a due date and a note. Each student sees it under their own place, can copy the text or save it as a PDF, and finds the answer and the assignment again after reopening the link, also when the session is closed. The card also gives a **fillable PowerPoint template** with slides for each of those questions, made on the student's device in their language, and a **filled example** about Lisbon to look at (`tool/presentation/`). The presentation itself is made outside the app; nothing is uploaded. The assignment is kept in the session's settings (`POST` and `DELETE /api/sessions/:id/assignment`, the teacher's own sessions only).

## The mapping race

The teacher sets the task and a clock. Students draw points, lines or polygons on the map, for example their neighbourhood, before the time runs out. The drawings come together on the teacher's map and can be exported as GeoJSON.

## The coordinates game

The teacher picks random Georgian places, taps the map or types coordinates, up to 30 tasks. Each task is one of:

- **Coordinates → map:** the student sees coordinates and places a point on the map.
- **Map → coordinates:** the student sees a marked point and types its coordinates.

Coordinates are decimal degrees (DD), degrees and decimal minutes (DM), degrees-minutes-seconds (DMS) or rectangular UTM on the WGS84 datum. The map shows a matching grid. After each task the student sees the miss in metres, the score, both points in all three formats, and links to Google Maps and OpenStreetMap.

The score is 100 within 1 km, 50 at 10 km and 0 from 100 km, on a logarithmic scale. The Worker works it out from the coordinates, and only the first try at each task counts. The leaderboard shows nicknames like „ლურჯი მელა“ made from the random student id, so no name is asked for or stored.

## The aerial photo game

The student sees a photo, taps the map where they think it is, and is scored by distance as in the coordinates game. On the teacher's map the answer stays hidden until the eye button is pressed, so the page can be projected during play.

Photos come only from this repository, with no outside imagery service:

1. Put the files in `web/aerial/`. Use JPEG, PNG or WebP, with names of letters, digits, `-` and `_` only. About 1600 px wide and under 500 KB keeps them quick on phones.
2. List each one in `web/aerial/index.json`:

   ```json
   [
     { "file": "p01.jpg", "ka": "თბილისი", "en": "Tbilisi", "lat": 41.6938, "lon": 44.8015 }
   ]
   ```

3. Run `flutter test`, which names any mistake in the list, then build and deploy as usual.

Students' phones receive the photo names and coordinates so the app can score offline. A student who reads the page's network traffic could find them, and this is a classroom game, so that is accepted. Neutral file names like `p01.jpg` and photos without GPS data in the file avoid giving the answer away more easily.

## The coordinate detective

Each task is a picture the app draws: an educational fine receipt, plainly marked as a training sample, or a dashcam frame. It shows coordinates the teacher gives, in the format the teacher picks (DD, DM, DMS or UTM). A receipt is for one of 13 offences a pupil knows from the street (littering, crossing away from the zebra, riding without a ticket, speeding and so on), which the teacher picks; its fine is the one in Georgian law as of 14 December 2026. The other details (number, date, speed) are made up from a seed, the same for every student. There is no emblem, office, person, car or plate on either picture.

For each task the teacher also picks the format of the answer, which can differ from the one shown, and which questions to ask, all three by default:

- a) write the coordinates in the answer format (UTM as zone, X and Y). 100 points within 30 m, falling to 0 at 5 km.
- b) mark the place on the map, scored as in the coordinates game.
- c) name what is there. The teacher lists the accepted names; case, spaces and punctuation don't count.

Students can open a coordinate converter (DD, DM or DMS to every format, and UTM 37N/38N back to DD), unless the teacher turns it off for the task. Results show after each task. On the review screen the teacher can mark any answer "count as right" for a small slip, and undo it; the leaderboard counts it as 100 and the original score is kept.

## The cards game

Every student gets the same table of cards, two for each place, at different scales and, if the teacher wants, turned. They find the pairs against the teacher's clock. The ranking is pairs found, then fewer wrong tries, then whoever was sooner. The teacher also sees which pairs were found least and mixed up most.

The teacher chooses the pairs, how the cards are turned (not at all, quarter turns or any angle) and whether a north arrow shows on each card. With the arrow on, a card can be opened full screen and, in the Android app, turned by the phone's compass so its north points to the real north. The compass is not offered on the web, where phones report it unreliably. It stays on the device and is never sent.

Pictures come only from this repository, like the aerial photos:

1. Put the files in `web/cards/`, two for each place: the same place at two scales, north up. JPEG, PNG or WebP, names of letters, digits, `-` and `_` only, roughly square, about 800 px and under 200 KB each.
2. List each place in `web/cards/index.json`. `level` is how different the two scales are, 1 (the same) to 3, and only helps the teacher choose:

   ```json
   [
     { "a": "tbilisi-1.jpg", "b": "tbilisi-2.jpg", "ka": "თბილისი", "en": "Tbilisi", "level": 2 }
   ]
   ```

3. Run `flutter test`, which names any mistake in the list, then build and deploy as usual.

The cards screens carry the credit that OpenStreetMap and Tracestrack Topo require, because these pictures come from those two layers (Tracestrack's terms are CC BY 4.0). Each osm.org layer has its own terms, so pictures from another layer or source need `CardsCredit` in `lib/cards.dart` changed. Turn off labels when making them, or students will compare the names instead of the map. PNG keeps map lines sharper than JPEG.

The app turns the cards itself, so a place needs no rotated copies. Students' phones receive the file names of the chosen pairs, which say which cards match. This is a classroom game, so that is accepted; neutral names like `p01-1.jpg` and `p01-2.jpg` make it less obvious.

## Colour plates

Each plate is a circle of coloured dots with a shape hidden in it, in colours of about the same lightness, so the shape shows only by its hue, as on colour vision plates. The teacher chooses what to hide (regions of Georgia, municipalities of Georgia, continents, countries of the world; one or more), how many plates and the colours, and the app picks the plates at random.

It is a session like the others: students scan the QR code and see the plate the teacher shows on their own phone or tablet, while the teacher projects it from the laptop. The teacher moves the plates and shows the answer; the phones follow within a few seconds. Nobody sends an answer: the class says it aloud, together. Phones ask the server for the current plate every 3 seconds while the screen is on, and only ever get the plate on screen, not the ones to come.

It opens with a notice for the teacher to read aloud, which students also see: taking part is voluntary, the class answers together and nobody is asked alone, "I can't see it" is a normal answer, it is not a medical test, and nothing is collected. "Show the answer" fades the background and darkens the shape, so everyone can see it. It ends with a short explanation of colour vision and why map colours matter. On the teacher's screen the arrow keys or Page Up/Down move between plates, and Space or Enter shows the answer.

The plates are drawn by the app from outlines in `assets/plates.json`. To change the list, edit `tool/plate_shapes.json` and rebuild. Countries and continents come from Natural Earth's [`ne_50m_admin_0_countries.geojson`](https://github.com/nvkelso/natural-earth-vector/tree/master/geojson), Georgia's regions and municipalities from OpenStreetMap, downloaded once through the Overpass API:

```bash
node tool/fetch_osm.mjs osm_boundaries.geojson
```

```bash
node tool/build_plates.mjs ne_50m_admin_0_countries.geojson osm_boundaries.geojson
```

An entry takes `countries` (ADM0_A3 codes, joined into one shape), `continent`, `osm` (a relation id) or `file`: a GeoJSON of your own in WGS84, for example a municipality exported from QGIS, with the path relative to `tool/`. `largestOnly` keeps only the biggest piece (Akhmeta's winter pastures in Shiraki, for instance, would shrink the rest). Small islands are left out.

All of Georgia takes part in every game by the same rules, and it is divided the way Georgia divides it: twelve regions with Tbilisi and Abkhazia, and the municipalities of Akhalgori, Java, Eredvi, Kurta, Tighva and Tskhinvali in their regions. Where OpenStreetMap has two outlines of a unit, GeoClass takes the one marked `claimed_by=Georgia`; de facto districts are not used. No code names or filters a territory (`test/equal_territories_test.dart` checks each game). Abkhazia is one unit at the municipality level: the list has no municipalities for it. The outlines are simplified, and the changed data stays under the ODbL.

When units change, `assets/ge_units.json` keeps the earlier ones under `before`: a session made then is played on the map it was made with.

## Map puzzle

Each student puts a map of Georgia together on their own phone, against the teacher's clock. The teacher chooses:

- **What it's made of:** all the regions; the municipalities of the whole country or of one region; or the map of Georgia or of a region cut into a classic jigsaw of 9 to 64 pieces, or into equal hexagons.
- **Turned pieces:** not at all, quarter turns or any angle (steps of 30°). A tap turns a piece.
- **Help on the board:** the outline of every piece, only the outer border, or nothing.
- **Names** under the pieces, or not. A placed piece always shows its name.
- **The finished picture** in the top right corner of the student's screen, opened large by a tap, made smaller or folded into a button when it lies over the board; the teacher can turn it off for a harder puzzle, also while the game runs.
- **Picture:** GeoClass's own map without names (relief, forests, rivers, roads), the live OpenTopoMap, or plain colours (neighbours never share one).

A piece is dragged up from the tray to the board and stays where it belongs if it lands near its place, turned the right way; otherwise it counts as a wrong placement and goes back. The board zooms by buttons, fingers or the mouse wheel; the pieces in the tray can be made bigger, or looked at one by one over the whole screen. Every phone deals its own order and turns. The teacher sees who finished, how fast (from the start of the clock) and with how many wrong placements, and which pieces were hardest. The solved picture is hidden on the teacher's screen until asked for, so it can't be copied from the projector.

The app cuts the pieces itself, so every phone gets the same puzzle from a few settings; the map picture is in the app (`assets/puzzle/`: Georgia and each region, about 2 MB) and needs no internet, with the credit always on screen. It carries no names: a live map writes its own, in the language of whoever mapped the place. If the picture can't be read, the pieces are in plain colours. OpenTopoMap comes from its live tiles, with their labels, through the same cache as the maps (`lib/tile_loader.dart`). Without internet, live maps use the tiles they have already kept, old ones too. The pictures are drawn from local copies of OpenStreetMap ([Geofabrik](https://download.geofabrik.de/)'s extract) and NASA SRTMGL1; draw them again when an outline of a region changes (`test/puzzle_art_test.dart` checks that they cover it):

```bash
python3 tool/puzzle/build_puzzle_art.py georgia-latest-free.shp srtm_hgt_dir
```

The outlines are in `assets/ge_units.json`, from OpenStreetMap through the Overpass API, with the relation ids from `tool/plate_shapes.json`:

```bash
node tool/build_ge_units.mjs
```

Neighbouring units share their border ways in OSM; each way is simplified once, so neighbours keep exactly the same edge. At the municipality level (puzzle and thematic map) a region the data has no municipalities for takes part as one unit, whichever region it is. A session keeps the number of pieces or legend colours it was made with, so new regions go at the end of the list and sessions made before them still work.

## Map layout

Each student gets Georgia's outline on an A4 landscape sheet, the regions (or one region's municipalities) drawn but blank, and a ready legend that gives every unit its own colour. They colour the units by the legend, put a title, north arrow, legend and scale bar on the page wherever they like (drag to move, the blue circle to resize), choose a 1° or 0.5° grid, hand the sheet in and print it as an A4 PDF.

The teacher chooses the area; the colours are dealt at random and can be dealt again. The legend is kept in the session, so the server scores each sheet itself: 70 for the colouring (in proportion), 6 each for the title (with text), north arrow, legend and scale bar on the page, and 6 for the grid. Handing in again replaces the sheet. The teacher sees every sheet, can open it large and download it as a PDF.

The scale bar and the numeric scale (1 : n on A4) are worked out from the map's Web Mercator scale at its middle latitude, so they hold for a print at 100 %. The PDF is the sheet drawn at about 200 dpi, made on the device with the [`pdf`](https://pub.dev/packages/pdf) package (Apache 2.0); `image` is kept below 4.6 because `pdf` 3.12 needs `archive` below 4.1. The outlines are those of the puzzle (`assets/ge_units.json`), and every sheet carries the OSM credit.

## Map duel

For two or more students at a projector or a board, on one device and without a session. It is in the teacher's list of games beside the others, and opens right away: there is nothing to name and nothing to join. The names are not sent or stored. A place lights up on a map without labels, the map flies to it so that its neighbours show too, and the student whose turn it is names it aloud. The teacher judges: right is a point; a pass costs 3 seconds and shows the name; after either the turn goes to the next student and a new place. Wrong guesses cost nothing but time. Only the clock of the student whose turn it is runs, and it stands still while the map moves or a name is shown. Whoever runs out of time is out; the last one left wins. A wrong press of the teacher can be turned round. Keys: space for right, right arrow for pass, A to show the answer, P for pause.

The teacher needs the right answer without the class seeing it first, and picks either way at any moment:

- **On the phone.** *Answers on my phone* shows a QR code; the phone then has the right answer and the buttons (correct, pass, pause, undo), and the big screen follows them. The phone asks for the teacher's key, so a student who scans the code gets nowhere. The two meet in a Durable Object (`worker/src/duel.ts`) that keeps only each side's latest message, in memory: the place asked and the button pressed, never the students' names. The QR code leads to `/duel`, not `/`, because an installed Android app opens links to `/`.
- **On the big screen.** *Show the answer* stops the clock and shows the name to everyone; then the teacher says right or wrong. It needs no second device and no connection.

The teacher chooses the map (the world, a continent, the regions or the municipalities of Georgia), the time, and whether countries under 25,000 km² are asked. The rules are in `lib/duel/duel.dart`.

The world is `assets/world.json`: Natural Earth 1:10m in its Ukrainian point of view, the one of its versions that follows international recognition: Georgia whole, Crimea in Ukraine, Transnistria in Moldova, one Cyprus, one Somalia. Its borders are as the source has them, with coordinates only rounded to 0.001°. The Golan Heights and Abyei are in no country there, so they are drawn as plain land. The states asked are those the source itself classifies as countries by ISO 3166 (194: the UN members and the Vatican); the other shapes are drawn but not asked. To rebuild it:

```bash
node tool/build_world.mjs ne_10m_admin_0_countries_ukr.geojson ne_50m_admin_0_countries.geojson
```

## Name carousel and Round map

Two puzzles turned like a Rubik's cube, on one device or a big screen, or as a contest on the students' phones. On one screen there is no session, no server and nothing stored. Each has three levels, undo and a new start. The rules are in `lib/turning/turning.dart`.

- **Name carousel.** The names of the regions, of their administrative centres or of one region's municipalities are mixed up on the map. A point turns the three names around it. The points come from the outlines (`assets/ge_units.json`): wherever three places meet, plus one on the border of a place that meets no two others, so every place takes part. The names are mixed only by such turns, so they can always be put right.
- **Round map.** The middle of a round map stands still with north up; three or four rings around it are turned. On the hard level a ring takes the next outer one with it, so it is solved from the inside out. Then the students say which of four places it is.

In the contest everyone gets the same mixed maps, 1 to 5 rounds of them, when the teacher starts the clock. A phone sends the turns made, not a result, and the Worker does them again (`worker/src/games/turning.ts`). A Name carousel round is 100 points when every name is in place, else the share of the misplaced names that were put right. A Round map round is 80 for the whole map, or a share for each ring that stands right, and 20 more for naming the place. With equal points, whoever handed in the last round sooner is ahead. What stands when the time is up is handed in by itself.

The eight round maps (`assets/rings/`) carry no names. They are drawn from local copies of OpenStreetMap ([Geofabrik](https://download.geofabrik.de/)'s extract) and NASA SRTMGL1:

```bash
python3 tool/rings/build_ring_maps.py georgia-latest-free.shp srtm_hgt_dir
```

## Which zone is it?

Two ways to play. *Name it*: one natural zone lights up on the map of the world and the student picks its name from four. *Find it*: the student reads the name and touches the zone on the map. A short explanation follows each answer. The easy level has seven large zones, the hard one all twelve, with answers that are alike. The zones and their words are in `lib/zones/zones.dart`. For whoever cannot see the map, a screen reader is told where the zone lies, not its name; *Find it* needs seeing the map.

On one screen nothing is sent or stored. In the contest every student gets the same questions when the teacher starts the clock, each in another order. The first answer to a question counts, and the Worker gives 100 points for a right one (`worker/src/games/zones.ts`). In *Find it* the app and the Worker judge a touch with the same grid, `assets/zones/touch.bin`, and a finger that just misses is accepted. An app older than 1.10.0 can play only *Name it*. With equal points, whoever answered last sooner is ahead.

The teacher can choose a map with relief instead of the plain one, as a hint: bright while a zone is to be found, pale under a zone in colour. Everyone in a contest gets the same map; an app older than 1.11.0 shows the plain one.

The game can also be played on the map of Georgia, on one screen or as a contest, with seven zones (`lib/zones/georgia.dart`) from the Colchis lowland to the glaciers. An app older than 1.12.0 cannot play such a contest: a student is asked to update as soon as it is opened. No open map of these zones was found, so they are drawn by rules from heights, slopes and river basins, after "Natural Forests of Georgia" (Ilia State University, 2023) and the Georgian Encyclopedia. The map is a scheme, and the game says so.

The maps are built from local copies of the open data listed in the scripts:

```bash
python3 tool/zones/build_georgia_zones.py <dir with SRTM .hgt files> <Ecoregions2017.shp>
python3 tool/zones/build_zone_maps.py <data dir>
python3 tool/zones/build_relief.py <dir with OpenTopoMap tiles>
```

## The base map

OpenStreetMap's live map writes names as they are used on the spot, which in Abkhazia and the Tskhinvali Region is not in Georgian. So the live game maps show GeoClass's own tiles in Georgia, drawn from the same OpenStreetMap data: names come only from `name:ka`, or from `name` when it is in Georgian letters, and a place without one gets no label. The own map goes to zoom 14 in the whole country and to zoom 15, enlarged beyond that, in those two; elsewhere and closer the live map shows. At the border both are joined into one picture (`lib/georgian_tiles.dart`).

```bash
tool/tiles/prepare.sh georgia-latest.osm.pbf work_dir
python3 tool/tiles/build_tiles.py work_dir srtm_hgt_dir tiles_dir --zooms 5-14
python3 tool/tiles/build_tiles.py work_dir srtm_hgt_dir tiles_dir --zooms 15-15 --units <unit ids>
python3 tool/tiles/check_tiles.py work_dir tiles_dir --zooms 5-14
python3 tool/tiles/pack_tiles.py tiles_dir packs_dir lib/georgian_tiles_index.dart
```

The packs are in Cloudflare R2, not in Git, under `tiles/v1/`; the Worker cuts single tiles out of them at `/tiles/*` (`worker/src/tiles.ts`). A redrawn map gets a new version number in both places.

## Put in order

Students see the names of 4 to 6 places, shuffled, and drag them into order: north to south, south to north, west to east or east to west. The teacher picks the map (the world, a continent, the regions or the municipalities of Georgia), the direction and up to 10 questions. The app chooses the places and never takes two that lie too close to order without doubt; the teacher can swap any of them.

The score is the share of pairs in the right order, worked out by the Worker. The right order and the class's order show together, as a list and on a map. It is played on the phones in a session, or together on the big screen, where nothing is sent or stored.

## The terrain games

Terrain profile, Steep slopes, What can be seen, the two Drainage basin games and The easiest way use real heights on a 30 m grid for five areas: Kazbegi and Gergeti, the Rioni near Kutaisi, Mestia, Tbilisi and Mtatsminda, and the Borjomi gorge. The areas are in Cloudflare R2, not in Git; the Worker serves them at `/areas/*` (`worker/src/areas.ts`).

| Game | Score out of 100 |
|---|---|
| Terrain profile | Each question: heights and the top's place within a tolerance, length within 10% |
| Steep slopes | How much the student's squares overlap the steep ones |
| What can be seen | The share of points judged right, or the overlap of the marked squares |
| Drainage basin | How much the student's basin overlaps the computed one |
| The easiest way | The best route's cost over the student's; the cost grows with slope, or is walking time by Tobler's formula |

The first answer counts, and the right answer isn't sent to a phone before the student has answered. Every terrain map has a **3D** button: a model to turn, tilt and zoom, to look at only; answers stay on the flat map. The Android app can keep all areas for a lesson without internet (Settings → Online and offline).

To build an area, add it to `tool/areas/areas.json`; both scripts say at the top what they need:

```bash
python3 tool/areas/build_area.py <id>
```

```bash
python3 tool/areas/build_watershed.py <id>
```

## The thematic map

The teacher brings a table of numbers by region or municipality, and the app matches its rows to the map. Students choose the field, whether to show it per km², the method (equal intervals, quantiles, Jenks or their own breaks), the number of classes and the colours. Either the teacher sets a target choice, worth 25 points for each of field, per km², method and number of classes, or everyone makes their own map without a score.

## 112: reporting your location

An exercise, never a call: nothing here reaches 112. The teacher prepares up to 8 points once, as a template: a short story, the facts to report, the coordinate format the operator asks for, and 2 to 4 photos. The student reads "you are here" from the map, writes the coordinates, fills in the message and picks the most useful photo. Out of 100: 40 for the place, 20 for the format, 20 for the message and 20 for the photo. The app makes the photos small before sending them; they are deleted with their template.

## Satellite time-lapse

One clear satellite picture a year, from 1984, for four places: the Chiatura manganese pits, the Chorokhi delta and Batumi, the Madneuli pit at Kazreti, and Tbilisi. A few years are missing where no clear picture was found. The teacher picks two years and outlines what is to be found; the student does the same on both pictures and sees the areas and the change. The score is how well the outlines overlap.

The frames are Landsat to 2016 and Sentinel-2 from 2017, built by `tool/timelapse/build_timelapse.py` and kept in R2.

## Privacy and GDPR

GeoClass asks students for no name or contact; answers are linked only by a random code made on the device. What it keeps, why and for how long is in the privacy policy, `web/privacy/index.html`, written for the GDPR and the Law of Georgia on Personal Data Protection.

- Sessions and their answers are deleted automatically 6 months after they were made: a cron trigger in `worker/wrangler.jsonc` runs `deleteOld` every night. Change `KEEP_SEC` in `worker/src/retention.ts` and the policy together.
- A student can delete their own answers in a session from the ⓘ dialog on the student page (`POST /api/forget` with the session token and the device's random code). That also clears the session from the device.
- Cloudflare's request logs (`observability` in `worker/wrangler.jsonc`) are kept for up to 7 days; the policy says so.
- A teacher who asks for a key gives a name, an email and, if they like, a phone. The request is deleted once it is decided, or after 30 days. The email of a teacher with a key is used only for letters about that key.
- The app sets no cookies; browser storage holds only what the app needs.
- The camera is used only by the Android app's QR scanner, only while it is open, and frames stay on the phone. No GPS, no microphone.

## How it fits together

```
Flutter app ──HTTP──> Cloudflare Worker (worker/) ──> D1 (SQLite): sessions, answers, teachers
                                                  ├─> R2: terrain areas, satellite frames, 112 photos
                                                  └─> Durable Object: the map duel's phone and big screen
```

The same Worker also serves the web build, so the app and `/api` share one origin. A newer game is one module in `lib/games/` and one in `worker/src/games/`; the older ones are handled in the pages and in `worker/src/index.ts`. The VR client in `vr/` is a separate Unity project, see [vr/README.md](vr/README.md).

| Decision | Why |
|---|---|
| A **session** is the only grouping | One teacher, one list. A new class gets a new session and old ones stay. |
| **Teacher key** instead of a password | Free Workers allow 10 ms CPU per request, too little for slow password hashing. A long random key is safe with plain SHA-256. |
| **Owner and teachers** | The owner's key (the `TEACHER_KEY_HASH` secret) can do everything. In Settings → Teachers the owner adds a teacher with a validity in days, months or years (at most 5 years); the app shows the new key once, with a message to send in Georgian and English, or sends it by email, and the server keeps only its hash. A teacher can also ask for a key in the app; the owner approves or refuses. A teacher sees, backs up and restores only their own sessions, and can't restore into someone else's. The owner sees every session, with the teacher's name, and can revoke a key, give it back or change its validity. |
| **Only the QR token's hash** is stored | A leaked database doesn't reveal working links. The token itself stays on the teacher's device. Showing the QR on another device means creating a new one, which cancels the old one. |
| **Polling every 3 seconds** instead of WebSockets | Works the same on all platforms. An unchanged session costs one row read. Polling slows after 10 idle minutes and stops in a hidden tab. |
| **All writes go through the Worker** | Students can't read each other's answers. Answers are validated on the server, and unknown fields are dropped. |
| **One answer per student** | Sending again replaces the earlier answer. A retry with the same submission id stores nothing new. |

## Run locally

Needs Flutter and Node.js.

```bash
flutter pub get
flutter build web --release --no-web-resources-cdn --no-wasm-dry-run --base-href /
cd worker
npm install
npm run key
```

`npm run key` prints a teacher key and its hash. Keep the key in a password manager: the server keeps only its hash and never gives out any part of it. After 10 wrong keys in a minute from one address, every teacher call from that address gets 429 until the minute is over, even with the right key; the count is kept in the `auth_failures` table as a keyed hash of the address and deleted after a day. Put the hash in `worker/.dev.vars`:

```
TEACHER_KEY_HASH=<hash>
```

Then create the local database and start the server:

```bash
npm run db:local
npm run dev
```

Open http://localhost:8787 and enter the teacher key. Phones on the same network need the computer's address, and offline mode needs HTTPS.

## Tests

```bash
flutter analyze
flutter test
cd worker && npm run check && npm test && npm run check:migration
```

GitHub runs the same checks on every pull request and every push to `main` (`.github/workflows/`).

## Deploy to Cloudflare

```bash
cd worker
npx wrangler d1 create geoclass
npx wrangler r2 bucket create geoclass-areas
```

Put the printed id into `database_id` in `wrangler.jsonc`, then:

```bash
npx wrangler d1 migrations apply geoclass --remote
npx wrangler secret put TEACHER_KEY_HASH
flutter build web --release --no-web-resources-cdn --no-wasm-dry-run --base-href /
npx wrangler deploy
```

Run the `flutter build` line from the repository root. The migrations in `worker/migrations` (0001 to 0009 the first nine games, 0010 the sign-in limit, 0011 teacher accounts, 0012 the tables for the newer games, 0013 templates, 0014 and 0015 the owner's statistics, 0016 key requests); before applying a new one to the live database, keep a copy with `npx wrangler d1 export geoclass --remote --output <file>.sql`. Native apps use `https://geoclass.qgis.ge` unless built with `--dart-define=API_BASE=<url>`.

The terrain games and the satellite time-lapse stay empty until their packages are built (`tool/areas/`, `tool/timelapse/`) and uploaded to the R2 bucket. Letters to teachers need the owner's one-time Gmail setup, [docs/gmail-setup.md](docs/gmail-setup.md) (in Georgian); without it everything else works.

### Resource page

Settings → Resources (owner only) shows today's use against Cloudflare's free daily limits, storage, 30 days of requests and today's classes (`GET /api/usage`, `worker/src/usage.ts`; numbers are kept for 5 minutes). A second tab has the statistics: sessions, students and answers by teacher and by game (`GET /api/stats`, `worker/src/stats.ts`). Only counts are kept after a session is deleted, no student data. Classes and storage need nothing more. Request and row counts come from Cloudflare's analytics and need two optional secrets: an account API token with only **Account Analytics: Read**, and the account id.

```bash
npx wrangler secret put CF_ANALYTICS_TOKEN
npx wrangler secret put CF_ACCOUNT_ID
```

## Rebuilding the place data

`assets/places.txt` comes from [GeoNames](https://www.geonames.org/) dumps `cities15000` and `GE`:

```bash
node tool/build_places.mjs cities15000.txt GE.txt
```

## Data and credits

- Map data: © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors (ODbL), SRTM; map style: © [OpenTopoMap](https://opentopomap.org/about) (CC-BY-SA). Credits shown in the app are in `lib/map_credit.dart`. Base map addresses are in `lib/geo_map.dart`. The live game maps have GeoClass's own Georgia in them (`tool/tiles/`): © OpenStreetMap contributors (ODbL), hill shading from NASA SRTMGL1 (public domain).
- Outlines in the colour plates: Natural Earth (public domain); regions and municipalities of Georgia © OpenStreetMap contributors (ODbL). The same for the map puzzle (`assets/ge_units.json`) and the map duel (`assets/world.json`).
- State border on the game maps (`assets/ge_border.json`, drawn by `lib/state_border.dart`): [EuroRegionalMap 2026](https://www.mapsforeurope.org/datasets/euro-regional-map), © EuroGeographics, data for Georgia from the National Agency of Public Registry, under the [EuroGeographics Open Data Licence](https://www.mapsforeurope.org/licence); simplified to 100 m and shown from zoom 5 to 11. The puzzle, the map layout, the colour plates, the thematic map and the map duel don't have it: they are drawn from their own outlines, from OSM and Natural Earth. This dataset includes Intellectual Property from European National Mapping and Cadastral Authorities and is licensed on behalf of these by EuroGeographics. Original dataset is available for free at https://www.mapsforeurope.org. Terms of the licence available at https://www.mapsforeurope.org/licence. To rebuild it, keep the download outside the project and run `python3 tool/border/build_border.py path/to/FullEurope.gpkg`.
- Heights in the terrain games (`tool/areas/`): Kazbegi, Rioni and Mestia from the Copernicus DEM GLO-30, produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved. Tbilisi and Borjomi from NASA SRTM Global 1 arc second v3 ([SRTMGL1](https://doi.org/10.5067/MEaSUREs/SRTM/SRTMGL1.003)), public domain.
- Pictures in Round map (`assets/rings/`) and on the pieces of the map puzzle (`assets/puzzle/`): © OpenStreetMap contributors (ODbL); hill shading from NASA SRTMGL1 (public domain).
- Maps of the natural zones of Georgia (`assets/zones_ge/`, drawn by `tool/zones/build_georgia_zones.py`): heights NASA SRTM (public domain), outline © OpenStreetMap contributors (ODbL), part of the dry zone from RESOLVE Ecoregions 2017 (CC BY 4.0); the rules follow "Natural Forests of Georgia", Ilia State University, 2023
- Maps of the natural zones (`assets/zones/`, drawn by `tool/zones/build_zone_maps.py`): [RESOLVE Ecoregions 2017](https://ecoregions.appspot.com/) (CC BY 4.0); wetlands from [GLWD v2](https://www.hydrosheds.org/products/glwd), Lehner et al. 2025 (CC BY 4.0); coral reefs from WRI, [Reefs at Risk Revisited](https://www.wri.org/data/reefs-risk-revisited), 2011 (CC BY 4.0), compiled from IMaRS/USF, IRD, UNEP-WCMC and the WorldFish Center; glaciers from Natural Earth (public domain). The relief under them (`relief.webp`, `relief_pale.webp`, drawn by `tool/zones/build_relief.py`) is OpenTopoMap, bent to another projection and, in the second, made pale: map data © OpenStreetMap contributors, SRTM; map style © OpenTopoMap (CC-BY-SA); both pictures stay under CC-BY-SA. Changed: joined into twelve zones, simplified, reefs and wetlands drawn thicker.
- Satellite pictures in the time-lapse: Landsat, courtesy of the U.S. Geological Survey (public domain); Sentinel-2, contains modified Copernicus Sentinel data.
- Places: GeoNames (CC BY 4.0). Country names: Unicode CLDR.
- Font: Noto Sans Georgian (SIL OFL).
- Font: Roboto, reduced to Latin, Greek, Cyrillic and punctuation (Apache 2.0, `assets/fonts/Roboto_LICENSE.txt`).
- The cat in the settings: "Cat playing animation" by Abdul Latif, [LottieFiles](https://lottiefiles.com/free-animation/cat-playing-animation-1cwXJbHzz7), under the Lottie Simple License (`assets/lottie/LICENSE.txt`).
- Photos of Lisbon in the example presentation (`web/presentation/`): Jakub Hałun, Wikimedia Commons, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/); cropped, resized and compressed for the slides. The page of each of the eight photos is listed in `tool/presentation/text.js`.

## Citation · ციტირება

**Author · ავტორი:** Giorgi Kapanadze / გიორგი კაპანაძე ([ORCID 0009-0006-4193-5939](https://orcid.org/0009-0006-4193-5939))
**Affiliation · აფილიაცია:** Associate Professor, Business and Technology University (BTU) / ასოცირებული პროფესორი, ბიზნესისა და ტექნოლოგიების უნივერსიტეტი (BTU)

GeoClass შექმნილია VI–IX კლასის მოსწავლეებისთვის, გეოგრაფიის გაკვეთილზე თამაშით სწავლისთვის. თუ მას კვლევაში, სტატიაში ან სასწავლო მასალაში იყენებთ, გთხოვთ, მიუთითოთ. GitHub-ის „Cite this repository“ ღილაკი (`CITATION.cff`) APA და BibTeX ფორმატებს ავტომატურად გასცემს. იგივე ტექსტი აპშიც არის: პარამეტრები → ციტირება.

If you use GeoClass in research, a paper or teaching materials, please cite it. GitHub's "Cite this repository" button (`CITATION.cff`) gives a ready-made APA or BibTeX entry. The app shows the same under Settings → How to cite.

```bibtex
@software{kapanadze_geoclass_2026,
  author      = {Kapanadze, Giorgi},
  title       = {{GeoClass}: ინტერაქციული გეოგრაფიული თამაშები სკოლის მოსწავლეებისთვის / {Interactive Geography Games for School Students}},
  year        = {2026},
  version     = {1.12.0},
  publisher   = {Zenodo},
  doi         = {10.5281/zenodo.24144115},
  url         = {https://doi.org/10.5281/zenodo.24144115}
}
```

Kapanadze, G. (2026). GeoClass: ინტერაქციული გეოგრაფიული თამაშები სკოლის მოსწავლეებისთვის / Interactive Geography Games for School Students (Version 1.12.0) [Computer software]. Zenodo. https://doi.org/10.5281/zenodo.24144115

## License · ლიცენზია

Copyright (c) 2026 GIS GEORGIA — GIORGI KAPANADZE

From v1.5.0, GeoClass is released under the [GeoClass Non-Commercial License](LICENSE). It is a custom source-available license, not an OSI-approved Open Source license. GeoClass is free for learning, teaching, personal use, modification and free sharing. Private schools may use it free of charge even if they collect tuition fees. Commercial use, such as separately sold courses, paid hosting or a paid online service, needs the author's written permission.

v1.5.0-დან GeoClass ვრცელდება [GeoClass-ის არაკომერციული ლიცენზიით](LICENSE). ეს სპეციალური source-available ლიცენზიაა და არა OSI-ის მიერ აღიარებული Open Source ლიცენზია. GeoClass უფასოა სწავლისთვის, სწავლებისთვის, პირადი გამოყენებისთვის, შეცვლისა და უფასო გავრცელებისთვის. კერძო სკოლებსაც უფასოდ შეუძლიათ გამოყენება, მაშინაც, როცა სწავლა ფასიანია. კომერციულ გამოყენებას, მაგალითად ცალკე გაყიდულ კურსს, ფასიან ჰოსტინგს ან ფასიან ონლაინ სერვისს, ავტორის წერილობითი ნებართვა სჭირდება.

Every version and commit published before that change, up to and including `915c6fa`, stays under the [MIT License](LICENSES/MIT.txt), and so does the `vr/` directory ([vr/LICENSE](vr/LICENSE)). / ამ ცვლილებამდე გამოქვეყნებული ყველა ვერსია და commit, `915c6fa`-ის ჩათვლით, [MIT ლიცენზიით](LICENSES/MIT.txt) რჩება, ისევე როგორც `vr/` საქაღალდე.

- [RIGHTS_SUMMARY.md](RIGHTS_SUMMARY.md): who may do what, in plain words / ვის რისი უფლება აქვს, მარტივად
- [LICENSING_POLICY.md](LICENSING_POLICY.md): the license explained, with examples / ლიცენზიის ახსნა მაგალითებით
- [LICENSE_TRANSITION.md](LICENSE_TRANSITION.md): what stays under MIT / რა რჩება MIT-ით
- [COPYRIGHT.md](COPYRIGHT.md), [TRADEMARK.md](TRADEMARK.md): author, name and logo / ავტორი, სახელი და ლოგო
- [THIRD_PARTY.md](THIRD_PARTY.md): other people's material and its licenses / სხვისი მასალა და მისი ლიცენზიები
