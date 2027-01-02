# The games in detail

Rules, scoring, and how the maps and pictures of each game are made. A short list of the games is in the [README](../README.md#games). Commands are run from the repository root.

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

- **Name carousel.** The names of the regions, of their administrative centres or of one region's municipalities are mixed up on the map. A point turns the three names around it. The points come from the outlines (`assets/ge_units.json`): wherever three places meet, plus one on the border of a place that meets no two others, so every place takes part. The names are mixed only by such turns, so they can always be put right. A name without room on its place stands beside it, with a line to the place (`lib/turning/names_layout.dart`).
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

## Playing without a key

`geoclass.qgis.ge/play` lets a visitor play Name carousel, Round map and Which zone is it? on one screen, with neither a teacher's key nor a session (`lib/play_page.dart`). `web/play/index.html` only leads to `/#/play`: a link to `/` would be taken over by an installed Android app.

## The map and the globe by themselves

`#/map` (`lib/map/map_page.dart`) is a map without a game, key or session: the standard and the topographic base map, place search and a way back to the first view. It opens from the first page and from the teacher's list of sessions, never from a session, where students would look up the answers. Search uses the list of places that comes with the app (`assets/places.txt`), so what is typed is not sent anywhere. Most places outside Georgia, and mountains and rivers, are not found by a Georgian name.

`#/globe` opens the same page as a globe: the standard and the topographic map bent over a sphere, turned by finger, mouse or arrow keys. The app draws it itself (`lib/map/globe.dart`, `globe_view.dart`) from the tiles of the flat map, with no library; the surface is smooth, without raised relief. The switch at the top goes from one to the other. So does zooming: the map becomes the globe when zoomed out as far as it goes (zoom 2), and the globe becomes the map at zoom 6.5, where it looks flat. The place found, the base map and the spot in the middle are kept.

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

One clear satellite picture a year for six places. From 1984: the Chiatura manganese pits, the Chorokhi delta and Batumi, the Madneuli pit at Kazreti, and Tbilisi. From 2017: the Dali reservoir in Kakheti and the Shaori reservoir in Racha. A few years are missing where no clear picture was found. The teacher picks two years and outlines what is to be found; the student does the same on both pictures and sees the areas and the change. The score is how well the outlines overlap.

The two years can also be laid over each other: a handle in the middle is moved left and right, by finger or with the slider under the map. Nothing is drawn in this view. The teacher has the same view for any two years on the session's page.

The frames are Landsat to 2016 and Sentinel-2 from 2017, built by `tool/timelapse/build_timelapse.py` and kept in R2. Under each picture the app writes its date, satellite, resolution and the notice its source asks for. Where each picture is from, on what terms, and how to add one: [imagery.md](imagery.md).

## Mountains of Georgia

Summits, glaciers and ranges, with templates and more rules ([plan](superpowers/plans/2026-12-31-mountains.md)). The teacher chooses any of the three or several together.

Two ways to play. *Names on the map*: 3 to 20 numbered places on the map and their names in mixed order. A name is put to its place by tapping (always) or also by dragging (the teacher chooses). *From memory*: an empty map; the student marks summits and writes their names. Any of the 918 summits in the chosen area counts, not only the well-known ones.

The Worker scores the answer (`worker/src/games/mountains.ts`); a phone gets the places and the names, not which is which. The whole answer is sent at once, and the first one of each try counts. *Names on the map*: the share of right names. *From memory*: half for the name and half for the place, which falls from full to nothing between 2 and 15 km (easy 5 and 30, hard 1 and 8). With a wrong name the points for the place stay, but only near a well-known summit: with all 918 of them any tap in the mountains would be near one. Of two summits with one name, the nearer to the mark is meant, and none counts twice. Letter case, spaces, the word "mount" and Georgian in Latin letters do not matter (`worker/src/games/feature_names.ts`); one wrong letter passes only if the teacher allows it.

A glacier is an area, mapped in 2019 or 2020; its outline is never shown without the year, since glaciers shrink. In *Names on the map* the outlines are on the map under their numbers. *From memory*, a touch inside the outline or up to 500 m from its edge earns all the points for the place, which fall to nothing at the same distance as for a summit. When several kinds are in the session the student says which one a mark is, so "Ushba" the summit and "Ushba" the glacier are told apart. The word "glacier" does not matter, nor whether the name is in the genitive ("ადიში", "ადიშის"). If the teacher turns on *Drawing big glaciers*, half of the points for the place of a glacier over 5 km² are for its outline, up to 30 points drawn by the student: overlap (IoU) of a half earns them all, a tenth nothing. The outlines and the names are two files under two licences; see [mountains-data.md](mountains-data.md).

A range is a line, never a point. In *Names on the map* the lines are on the map under their numbers, and the one whose number is pressed stands out. *From memory*, a touch anywhere along the line counts, with the same distances as for a summit. With drawing turned on, half of the points for the place of a range over 20 km are for its line (`worker/src/games/range_shape.ts`): 2PR / (P + R), where P is the share of the drawn line that is by the range and R the share of the range that is by the drawn line, both within 5 km, or a sixth of the length of a shorter range. So neither a short piece nor a line across the map earns everything; the direction does not matter. The whole range is expected, even where it leaves the chosen region. The word "range" ("ქედი") does not matter in a name.

The list of ranges is not complete: 37 have a line with a Georgian name in OpenStreetMap (`ge_ranges.json`), and 14 more, such as the Meskheti and Trialeti, are approximate lines computed along the crest of SRTM relief (`ge_ranges_drawn.json`, not from another map). Five wait for the owner's check. The setup page says so.

Under *More rules* the teacher may set three things; left alone, the game is as before.

- *Tries*, 1 to 3. Each is a round of its own in `responses`, and the last one counts. Before it the server says only what was right, never what is right (`more: true`): from memory neither which summit a mark was near nor where it is. A student may finish early: the phone sends the same answer once more as the last try and gets the right ones. More than one try needs the result to be shown to students.
- *Hints*, up to 5. *Names on the map*: the region of the chosen name, outlined on the map, and its height, area or length. *From memory*: the first letter, region and size of a well-known place not named yet. A hint takes no points; the teacher sees how many each student used. The phone counts them.
- *Time*, 5 to 30 minutes for each student from opening the task, over all the tries. At the end what is filled in goes as the last try. The phone keeps the time, not the server, so it is for practice, not for an exam: closing the page does not stop it, but starting over on another phone does.

A *template* is a game the teacher keeps: the settings and, for *Names on the map*, what the list was chosen from. It opens in the setup page, can be changed there and saved again or as a new one. Templates are in the same `templates` table as those of the 112 game (up to 50 for a teacher, `worker/src/templates.ts`); a session made from one keeps its own copy.

Not made: the teacher's own numbers for points and distances, points taken off for hints, and results shown only when the session ends.

The map without names comes with the app, `assets/features/ge_relief.pack` (zoom 6 to 10, 1.3 MB). To make it again:

```sh
python3 tool/tiles/build_tiles.py <work dir> <dir with SRTM .hgt files> <tiles dir> --zooms 6-10 --plain
python3 tool/features/pack_relief.py <tiles dir> assets/features/ge_relief.pack
```

## River system

*Find it on the map*: the student marks a river's source, its mouth, any tributary of it, the river it flows into, or the divide between the Black Sea and the Caspian, on a 3D relief map that can be made flat. The teacher chooses all of Georgia or one system (Mtkvari, Rioni, Enguri, Alazani), the terms, 5 to 15 tasks, how strict the points are, and whether names are shown and results told.

The Worker draws the tasks by chance and scores each answer (`worker/src/games/rivers.ts`); the first answer counts. Full points for a source, a mouth or the divide are given within 8, 4 or 2 km (easy, normal, strict) and none from 40, 25 or 12 km; for a river, within 5, 3 or 1.5 km and none from 20, 12 or 6 km. When the river asked for is another one than the one touched, there are no points. The lines of the rivers come with the app, so the answers are not secret from someone who reads its files.

Only what was confirmed is asked: `tool/rivers/build_tasks.py` writes `assets/rivers/tasks.json` from the checked data (`tool/rivers/REPORT.md`) and leaves out the unsettled Khobi and Khobistsqali, rivers of one name that cannot be told apart, and the source of the Aragvi. Over all Georgia rivers from 25 km are on the map, in one system from 12 km.

*Follow the drop*: a drop of water falls on the relief. The student says which sea its water ends in and by which rivers, in order, by touching them on the map or by choosing names. Then the drop runs its way: down the slope by the heights of the map (`RiverData.fall`), and on by the rivers' own lines to the sea or the border. The divide between the seas, of which the Likhi Range is a part, is shown after the answer.

The teacher chooses all of Georgia or one system, 3 to 10 drops, and who puts them: the game, the same for all, or each student, every time by another river (the phone sees to that). On the map of all Georgia the game's drops fall on both seas' sides in turn, every third within 15 km of the divide. The stricter the level, the more wrong names are among those to choose from: 2, 4 or 7. Points (`worker/src/games/drop.ts`): 30 for the sea, 70 for the rivers, by how many are in the right order out of the longer of the two lists.

A drop falls only where the whole way is sure: `tool/rivers/build_drops.py` writes `assets/rivers/drops.json`, which leaves out places whose way has a link that only one source gives, and places within 500 m of a divide. That is about two thirds of the land of the rivers. A student's touch elsewhere goes to the nearest sure place within 2 km, if there is one. In one system the way ends with the system's own river.

*Put the system together*: some rivers of one system are on the relief, all drawn alike and without the moving water. In three steps the student says which is the main river, joins each of the others to the river it flows into (by touching them on the map or by choosing names), and marks the boundary of the basin corner by corner. Then the water begins to run, right and wrong links are told apart and everything outside the basin is dimmed.

The teacher chooses the area, 1, 3 or 5 systems (fewer where there are no more), the level (3, 5 or up to 8 tributaries, and how exact the boundary must be) and whether the boundary is asked: it can only be marked by touch, so it can be switched off for a class with a student who uses a screen reader. Points (`worker/src/games/build.ts`): 20 for the main river, 50 for the links, 30 for the boundary by how much of the two areas together is common; 30 and 70 where no boundary is asked.

`tool/rivers/build_systems.py` writes `assets/rivers/systems.json`, read by the server only: 25 systems with the links that two sources confirm. The boundary is asked only where the basin's area is within 8% of HydroRIVERS' own, so not for the Mtkvari, the Alazani or the Khrami, whose water comes from beyond the border as well.

*In all three modes* the teacher can turn on hints and a time limit of 5 to 30 minutes; both are off at first. Neither changes the points: the teacher sees how many hints each student used and how long the answers took. A hint, one to a task, makes the river asked about stand out, gives a first letter, or names one river or link. The time is each student's own and covers all the tasks; it runs while a task waits for an answer and stands still while the student reads what was right. At the end a filled-in answer goes by itself, and the tasks after it earn nothing. The phone counts both (`RiverRoundState`), and the server keeps `hint` and `seconds` with an answer only in a session that has them on. An app that does not know them plays without them.

After an answer of 50 points or more a card tells about the river: its length, where it flows and its tributaries. At the end the student sees, besides the points, the terms from the hardest to the easiest ("Find it on the map") and a still map of their mistakes; a control session shows none of this.

On the teacher's page a touch on a student leaves only that student's answers on the map.

## How fast do we spin?

Three kinds of task on the globe: *Guess the speed* with which the Earth's rotation carries a place, *Find the latitude* where the ground moves at a given speed (either hemisphere, any longitude), and *Which is faster?*, four places put in order from the fastest. The teacher chooses the kinds, 5 to 15 tasks, how strict the points are, whether the latitude stands beside the name, and whether results are told. After an answer the parallels are drawn around the globe with arrows eastwards, and a short explanation is shown.

The speed is `ω · R · cos φ`, with the radius of the WGS 84 parallel and one turn in a sidereal day (23 h 56 min): 1674 km/h at the equator, 1252 in Tbilisi, 839 at 60°, 0 at the poles. It is around the Earth's axis and at sea level. Full points are given up to 60, 30 or 10 km/h off (easy, normal, strict) and none from 400, 250 or 120, so the 1670 km/h of books that count with 24 hours is right at every level. For an order, points go by the share of pairs the right way round.

The Worker draws and scores (`worker/src/games/spin.ts`), and the first answer counts. The app works the speeds out by the same formula (`lib/spin/spin.dart`), so they are no secret. The places are in `assets/spin/places.json`, made by `tool/spin/build_places.py` from the GeoNames cities of the place search; one *Guess the speed* place in each session is in Georgia.

## Mystery country

2 to 8 teams take turns to find out which country is meant, 1 to 20 rounds. On its turn a team does one thing: it asks aloud a question with a yes or no answer, which the teacher answers with a button, or it opens a clue card, which the app answers. Then it may name the country or pass the turn; passing is allowed at any time. Questions are free. The right country brings 5 points with no card open, 4 with one, 3 with two and 2 with three or more; the cards count for the whole round, whoever opened them. The team that found it has one try at the capital for 1 point more. A wrong country costs no points but the turn, and cannot be named twice in a round. No country comes twice in a game.

There are 17 cards about location, nature, borders, people and heritage. Each continent and each hemisphere is a clue of its own. Each card has a note on what "yes" means and where the answer is from.

*On one screen* there is no session and nothing is sent; it works without internet. *Teams on phones* is a session: one phone for a team is enough, and the teacher can make a move for a team without one. The teacher sees the secret countries only while pressing and holding a button, so they do not show on a projector by accident.

The rules are in `lib/mystery/mystery.dart` for one screen and in `worker/src/games/mystery.ts` for a session, and `test/fixtures/mystery_rules.json` holds both to them. In a session the whole game is in the session's settings, not in `responses`. A move goes to `POST /api/play` (a team) or `POST /api/sessions/:id/play` (the teacher) with the number of moves the sender has seen; if the game has gone on since, the move is refused and the new state comes back. Phones do not get the secret country until it is found or the round ends. Of a question only the answer and the team are kept, never the words. Phones ask for the game every 3 seconds when it is their team's turn, every 8 otherwise, every 15 in a pause or between rounds, and not at all while hidden. An app older than 1.14.0 does not know the game.

The 132 countries are members of the UN over 2,000 km² for which every card could be confirmed; 36 were left out because an answer could not be. The lists and the doubtful facts are in [mystery-data-review.md](mystery-data-review.md). Georgia and the other countries between Europe and Asia count in both. To make the facts again, see `tool/mystery/build_countries.py`; the flags are made by `tool/mystery/build_flags.mjs`.
