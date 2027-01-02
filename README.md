# GeoClass

[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.24144115.svg)](https://doi.org/10.5281/zenodo.24144115) [![Release](https://img.shields.io/github/v/release/GIS-Edu-Georgia/geoclass)](https://github.com/GIS-Edu-Georgia/geoclass/releases) [![License: GeoClass Non-Commercial](https://img.shields.io/badge/License-GeoClass_Non--Commercial-blue.svg)](LICENSE)

Classroom geography games. The teacher shows a QR code, students answer anonymously on their phones, and the answers appear live on a map.

საკლასო გეოგრაფიული თამაშები. მასწავლებელი აჩვენებს QR კოდს, მოსწავლეები ტელეფონიდან ანონიმურად პასუხობენ, პასუხები კი პირდაპირ რუკაზე ჩნდება.

GeoClass is a set of classroom geography games for school students. Students play on their own phones during the lesson, get used to online maps, learn the different ways of writing coordinates and train their memory, while the teacher sees the results at once and the class talks them over together.

GeoClass არის გეოგრაფიის საკლასო თამაშების კრებული მოსწავლეებისთვის. მოსწავლეები გაკვეთილზე საკუთარ ტელეფონზე თამაშობენ, ეჩვევიან ონლაინ რუკებთან მუშაობას, სწავლობენ კოორდინატების სხვადასხვა ფორმას და ავარჯიშებენ მეხსიერებას. მასწავლებელი შედეგებს მაშინვე ხედავს და ისინი კლასთან ერთად განიხილება.

**Idea and development / იდეა და შემუშავება:** Giorgi Kapanadze, Associate Professor at the Business and Technology University (BTU) / გიორგი კაპანაძე, ბიზნესისა და ტექნოლოგიების უნივერსიტეტის (BTU) ასოცირებული პროფესორი.

**Status:** 27 games, live at https://geoclass.qgis.ge (version 1.15.1). The latest [release](https://github.com/GIS-Edu-Georgia/geoclass/releases/latest) on GitHub is v1.13.0, archived on Zenodo ([10.5281/zenodo.25841853](https://doi.org/10.5281/zenodo.25841853)); [10.5281/zenodo.24144115](https://doi.org/10.5281/zenodo.24144115) stands for all versions. The Android app is in testing on Google Play and is not public there yet, see [docs/play-store.md](docs/play-store.md).

**მდგომარეობა:** 27 თამაში მუშაობს საიტზე https://geoclass.qgis.ge (ვერსია 1.15.1). GitHub-ზე ბოლო [რელიზი](https://github.com/GIS-Edu-Georgia/geoclass/releases/latest) v1.13.0-ია და Zenodo-ზეც ინახება. Android-ის აპი Google Play-ზე ტესტირებაშია და იქ საჯაროდ ჯერ არ ჩანს.

[For teachers: a guide in Georgian · მასწავლებლის სახელმძღვანელო](https://geoclass.qgis.ge/guide/) · [About](https://geoclass.qgis.ge/en/about/) · [აპის შესახებ](https://geoclass.qgis.ge/about/)

## Games

Every game but the map duel runs as a session: the teacher creates it, shows the QR code, and students join on their own phones with no account. The teacher's screen fills in live. *Put in order*, *Name carousel*, *Round map*, *Which zone is it?* and *Mystery country* can also be played on one screen, without a session.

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
| Mountains of Georgia | Match the names of summits, glaciers and ranges to their places on a relief map without names, or mark and name them from memory | Where the mountains, glaciers and ranges of Georgia are |
| River system | On a 3D relief map, find a river's source, mouth, tributary, main river or the divide; follow a drop of water to the sea; or put a river system together | How rivers join into systems, basins and watershed divides, where Georgia's water goes |
| How fast do we spin? | On a globe, guess how fast the Earth's rotation carries a place, find the latitude of a given speed, or put places in order | The Earth's rotation, latitude and the length of the parallels |
| Mystery country | In teams, find out which country is meant: ask questions with a yes or no answer, open clue cards, then name the country and its capital | Countries and capitals of the world; asking a question that narrows the choice |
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
| Satellite time-lapse | Watch a place from 1984 until today, compare two years side by side and outline what changed between two years | Reading satellite pictures, measuring change |

All games teach working alone on a small problem and talking the results over with the class.

## Features

- Flutter app for Web (PWA), Android, Windows and Linux, from one codebase
- Georgian and English, light and dark themes
- Accessibility settings: text size up to 200%, high contrast and less motion (see [Accessibility](#accessibility))
- A 3D view of the relief in the terrain games
- A flat map and a globe on one page, without a game, each with a standard and a topographic base map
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

## Privacy and GDPR

GeoClass asks students for no name or contact; answers are linked only by a random code made on the device. What it keeps, why and for how long is in the privacy policy, `web/privacy/index.html`, written for the GDPR and the Law of Georgia on Personal Data Protection.

- Sessions and their answers are deleted automatically 6 months after they were made: a cron trigger in `worker/wrangler.jsonc` runs `deleteOld` every night. Change `KEEP_SEC` in `worker/src/retention.ts` and the policy together.
- A student can delete their own answers in a session from the ⓘ dialog on the student page (`POST /api/forget` with the session token and the device's random code). That also clears the session from the device.
- Cloudflare's request logs (`observability` in `worker/wrangler.jsonc`) are kept for up to 7 days; the policy says so.
- A teacher who asks for a key gives a name, an email and, if they like, a phone. The request is deleted once it is decided, or after 30 days. The email of a teacher with a key is used only for letters about that key.
- The app sets no cookies; browser storage holds only what the app needs.
- The camera is used only by the Android app's QR scanner, only while it is open, and frames stay on the phone. No GPS, no microphone.

## Documentation · დოკუმენტაცია

- [Teacher's guide](https://geoclass.qgis.ge/guide/) (in Georgian) / მასწავლებლის სახელმძღვანელო
- [docs/games.md](docs/games.md): the rules and scoring of every game, and how its maps are made / თითოეული თამაშის წესები, ქულები და რუკების წარმოშობა
- [docs/development.md](docs/development.md): how the app is built, run, tested and published / როგორ არის აპი მოწყობილი და როგორ გაიშვას

GeoClass is a Flutter app with a Cloudflare Worker (D1, R2) behind it.

## Data and credits

- Map data: © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors (ODbL), SRTM; map style: © [OpenTopoMap](https://opentopomap.org/about) (CC-BY-SA). Credits shown in the app are in `lib/map_credit.dart`. Base map addresses are in `lib/geo_map.dart`. The live game maps have GeoClass's own Georgia in them (`tool/tiles/`): © OpenStreetMap contributors (ODbL), hill shading from NASA SRTMGL1 (public domain).
- Outlines in the colour plates: Natural Earth (public domain); regions and municipalities of Georgia © OpenStreetMap contributors (ODbL). The same for the map puzzle (`assets/ge_units.json`) and the map duel (`assets/world.json`).
- State border on the game maps (`assets/ge_border.json`, drawn by `lib/state_border.dart`): [EuroRegionalMap 2026](https://www.mapsforeurope.org/datasets/euro-regional-map), © EuroGeographics, data for Georgia from the National Agency of Public Registry, under the [EuroGeographics Open Data Licence](https://www.mapsforeurope.org/licence); simplified to 100 m and shown from zoom 5 to 11. The puzzle, the map layout, the colour plates, the thematic map and the map duel don't have it: they are drawn from their own outlines, from OSM and Natural Earth. This dataset includes Intellectual Property from European National Mapping and Cadastral Authorities and is licensed on behalf of these by EuroGeographics. Original dataset is available for free at https://www.mapsforeurope.org. Terms of the licence available at https://www.mapsforeurope.org/licence. To rebuild it, keep the download outside the project and run `python3 tool/border/build_border.py path/to/FullEurope.gpkg`.
- Heights in the terrain games (`tool/areas/`): Kazbegi, Rioni and Mestia from the Copernicus DEM GLO-30, produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved. The organisations in charge of the Copernicus programme by law or by delegation do not incur any liability for any use of the Copernicus WorldDEM-30. Tbilisi and Borjomi from NASA SRTM Global 1 arc second v3 ([SRTMGL1](https://doi.org/10.5067/MEaSUREs/SRTM/SRTMGL1.003)), public domain.
- Pictures in Round map (`assets/rings/`) and on the pieces of the map puzzle (`assets/puzzle/`): © OpenStreetMap contributors (ODbL); hill shading from NASA SRTMGL1 (public domain).
- Maps of the natural zones of Georgia (`assets/zones_ge/`, drawn by `tool/zones/build_georgia_zones.py`): heights NASA SRTM (public domain), outline © OpenStreetMap contributors (ODbL), part of the dry zone from RESOLVE Ecoregions 2017 (CC BY 4.0); the rules follow "Natural Forests of Georgia", Ilia State University, 2023
- Maps of the natural zones (`assets/zones/`, drawn by `tool/zones/build_zone_maps.py`): [RESOLVE Ecoregions 2017](https://ecoregions.appspot.com/) (CC BY 4.0); wetlands from [GLWD v2](https://www.hydrosheds.org/products/glwd), Lehner et al. 2025 (CC BY 4.0); coral reefs from WRI, [Reefs at Risk Revisited](https://www.wri.org/data/reefs-risk-revisited), 2011 (CC BY 4.0), compiled from IMaRS/USF, IRD, UNEP-WCMC and the WorldFish Center; glaciers from Natural Earth (public domain). The relief under them (`relief.webp`, `relief_pale.webp`, drawn by `tool/zones/build_relief.py`) is OpenTopoMap, bent to another projection and, in the second, made pale: map data © OpenStreetMap contributors, SRTM; map style © OpenTopoMap (CC-BY-SA); both pictures stay under CC-BY-SA. Changed: joined into twelve zones, simplified, reefs and wetlands drawn thicker.
- Satellite pictures in the time-lapse: Landsat imagery courtesy of the U.S. Geological Survey (public domain); contains modified Copernicus Sentinel data 2017–2025. The source, date, licence and checksums of each picture are in `tool/timelapse/imagery.json` ([about it](docs/imagery.md)).
- Facts in Mystery country (`assets/mystery/`, made by `tool/mystery/build_countries.py`): `countries.json` from GeoNames (CC BY 4.0), RESOLVE Ecoregions 2017 (CC BY 4.0) and Natural Earth (public domain), changed; `heritage.json` from the UNESCO World Heritage Centre's [World Heritage List](https://data.unesco.org/explore/dataset/whc001/) (CC BY-SA 4.0), changed and shared under the same licence. Flags: [flag-icons](https://github.com/lipis/flag-icons) (MIT), made smaller. What was changed is in `assets/mystery/SOURCES.txt`.
- Places: GeoNames (CC BY 4.0). Country names: Unicode CLDR.
- Font: Noto Sans Georgian (SIL OFL).
- Font: Roboto, reduced to Latin, Greek, Cyrillic and punctuation (Apache 2.0, `assets/fonts/Roboto_LICENSE.txt`).
- The cat in the settings: "Cat playing animation" by Abdul Latif, [LottieFiles](https://lottiefiles.com/free-animation/cat-playing-animation-1cwXJbHzz7), under the Lottie Simple License (`assets/lottie/LICENSE.txt`).
- Photos of Lisbon in the example presentation (`web/presentation/`): Jakub Hałun, Wikimedia Commons, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/); cropped, resized and compressed for the slides. The page of each of the eight photos is listed in `tool/presentation/text.js`.

## Citation · ციტირება

**Author · ავტორი:** Giorgi Kapanadze / გიორგი კაპანაძე ([ORCID 0009-0006-4193-5939](https://orcid.org/0009-0006-4193-5939))
**Affiliation · აფილიაცია:** Associate Professor, Business and Technology University (BTU) / ასოცირებული პროფესორი, ბიზნესისა და ტექნოლოგიების უნივერსიტეტი (BTU)

GeoClass შექმნილია მოსწავლეებისთვის, გეოგრაფიის გაკვეთილზე თამაშით სწავლისთვის. თუ მას კვლევაში, სტატიაში ან სასწავლო მასალაში იყენებთ, გთხოვთ, მიუთითოთ. GitHub-ის „Cite this repository“ ღილაკი (`CITATION.cff`) APA და BibTeX ფორმატებს ავტომატურად გასცემს. იგივე ტექსტი აპშიც არის: პარამეტრები → ციტირება.

If you use GeoClass in research, a paper or teaching materials, please cite it. GitHub's "Cite this repository" button (`CITATION.cff`) gives a ready-made APA or BibTeX entry. The app shows the same under Settings → How to cite.

```bibtex
@software{kapanadze_geoclass_2026,
  author      = {Kapanadze, Giorgi},
  title       = {{GeoClass}: ინტერაქციული გეოგრაფიული თამაშები სკოლის მოსწავლეებისთვის / {Interactive Geography Games for School Students}},
  year        = {2027},
  version     = {1.15.1},
  publisher   = {Zenodo},
  doi         = {10.5281/zenodo.24144115},
  url         = {https://doi.org/10.5281/zenodo.24144115}
}
```

Kapanadze, G. (2027). GeoClass: ინტერაქციული გეოგრაფიული თამაშები სკოლის მოსწავლეებისთვის / Interactive Geography Games for School Students (Version 1.15.1) [Computer software]. Zenodo. https://doi.org/10.5281/zenodo.24144115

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
