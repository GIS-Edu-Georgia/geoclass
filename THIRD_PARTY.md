# Third-party components · მესამე მხარის კომპონენტები

GeoClass-ის ლიცენზია (`LICENSE`) ამ მასალაზე არ ვრცელდება. თითოეულს თავისი ლიცენზია აქვს და GeoClass მას არ
ზღუდავს. აპში ლიცენზიების ტექსტები აქ არის: პარამეტრები → მესამე მხარის ლიცენზიები.

The GeoClass license (`LICENSE`) does not apply to this material. Each item stays under its own license,
which GeoClass does not restrict. The app shows the license texts under Settings → Third-party licenses.

## Data, pictures, fonts and animation · მონაცემები, სურათები, ფონტები და ანიმაცია

The full credit lines are in the README section "Data and credits".

| Component | Where | License |
|---|---|---|
| Regions and municipalities of Georgia, © OpenStreetMap contributors | `assets/ge_units.json`, part of `assets/plates.json` | ODbL 1.0 |
| Peaks of Georgia, © OpenStreetMap contributors (changed: chosen, names tidied) | `assets/features/ge_peaks.json`, `docs/mountains-peaks-review.xlsx` | ODbL 1.0 |
| Outlines of glaciers of Georgia in 2019 and 2020: Tielidze, L., Nosenko, G., Khromova, T., Paul, F. (2021), *Glacier inventory for the Greater Caucasus (2000-2020)*, [doi:10.5281/zenodo.5116329](https://doi.org/10.5281/zenodo.5116329) (changed: chosen, simplified, small parts and rocks inside left out) | `assets/features/ge_glaciers.json` | CC BY 4.0 |
| Names of those glaciers, © OpenStreetMap contributors (changed: chosen, other forms added) | `assets/features/ge_glacier_names.json`, `docs/mountains-glaciers-review.xlsx` | ODbL 1.0 |
| Mountain ranges of Georgia, © OpenStreetMap contributors (changed: chosen, parts joined, lines simplified, other forms of the names added) | `assets/features/ge_ranges.json`, `docs/mountains-ranges-review.xlsx` | ODbL 1.0 |
| 14 more ranges, drawn for GeoClass along the crest of SRTM relief (NASA, public domain) | `assets/features/ge_ranges_drawn.json` | The project's own, see LICENSE; SRTM is in the public domain |
| Relief of Georgia without names: rivers and lakes © OpenStreetMap contributors, heights from SRTM (NASA, public domain) | `assets/features/ge_relief.pack` | ODbL 1.0 |
| Country outlines, Natural Earth | `assets/world.json`, part of `assets/plates.json` | Public domain |
| Places, GeoNames | `assets/places.txt`, `assets/spin/places.json` (changed: chosen, some names added) | CC BY 4.0 |
| Facts of Mystery country: GeoNames, RESOLVE Ecoregions 2017 and Natural Earth (changed: reduced to capitals, neighbours and yes or no answers) | `assets/mystery/countries.json`, `docs/mystery-data-review.md` | CC BY 4.0 (GeoNames, RESOLVE), public domain (Natural Earth) |
| World Heritage sites of Mystery country: UNESCO World Heritage Centre, [World Heritage List](https://data.unesco.org/explore/dataset/whc001/) (changed: whether a country has cultural and natural sites, one site for each, Georgian names) | `assets/mystery/heritage.json` | CC BY-SA 4.0 |
| Flags, [flag-icons](https://github.com/lipis/flag-icons) 7.10.0, Panayiotis Lipiridis (changed: made smaller) | `assets/mystery/flags/` | MIT, `assets/mystery/flags_LICENSE.txt` |
| Country names, Unicode CLDR | `assets/countries.json` | Unicode License |
| State border, EuroRegionalMap 2026, © EuroGeographics | `assets/ge_border.json` | EuroGeographics Open Data Licence |
| Rivers of Georgia, EuroRegionalMap 2026, © EuroGeographics, NAPR (changed: chosen, parts joined, lines simplified, links between rivers checked and added) | `assets/rivers/rivers.json.gz`, `assets/rivers/tasks.json`, `assets/rivers/drops.json`, `assets/rivers/systems.json` | EuroGeographics Open Data Licence |
| Heights and river basins of the river game, computed from SRTM (NASA, public domain) | `assets/rivers/dem.u16.gz`, `assets/rivers/basins.u16.gz`, `assets/rivers/area.json` | The project's own, see LICENSE; SRTM is in the public domain |
| Card pictures, OpenStreetMap data and Tracestrack Topo map | `web/cards/` | ODbL 1.0 (data), CC BY 4.0 (Tracestrack) |
| Relief under the natural zones, OpenStreetMap data, SRTM and OpenTopoMap (changed) | `assets/zones/relief.webp`, `assets/zones/relief_pale.webp` | ODbL 1.0 (data), CC BY-SA (OpenTopoMap style) |
| Natural zones and relief of Georgia: outline © OpenStreetMap contributors, heights NASA SRTM, part of the dry zone from RESOLVE Ecoregions 2017 | `assets/zones_ge/` | ODbL 1.0 (outline), public domain (heights), CC BY 4.0 (RESOLVE) |
| Photos of Lisbon, Jakub Hałun, Wikimedia Commons (changed) | `web/presentation/` | CC BY 4.0 |
| Map parts of the screenshots, OpenStreetMap and OpenTopoMap | `web/about/img/`, `web/guide/img/`, `conference_presentation/` | ODbL 1.0 (data), CC BY-SA (OpenTopoMap style) |
| Heights of Kazbegi, Rioni and Mestia, Copernicus DEM GLO-30 | on the server, not in Git | Copernicus DEM licence. The organisations in charge of the Copernicus programme by law or by delegation do not incur any liability for any use of the Copernicus WorldDEM-30. |
| Heights of Tbilisi and Borjomi, NASA SRTM | on the server, not in Git | Public domain |
| Satellite pictures, Landsat (USGS) and Sentinel-2 (Copernicus) | on the server, not in Git; a record of each in `tool/timelapse/imagery.json` | Public domain (Landsat), Copernicus Sentinel data terms; commercial use not yet cleared, see `docs/imagery.md` |
| Base maps shown while the app runs | not distributed with GeoClass | Each map's own terms, credited on the map |
| Noto Sans Georgian | `assets/fonts/` | SIL OFL 1.1, `assets/fonts/NotoSansGeorgian_OFL.txt` |
| Roboto (reduced) | `assets/fonts/` | Apache 2.0, `assets/fonts/Roboto_LICENSE.txt` |
| "Cat playing animation", Abdul Latif | `assets/lottie/` | Lottie Simple License, `assets/lottie/LICENSE.txt` |
| BTU logos | `conference_presentation/` | The university's marks, no license is given here |

## Software · პროგრამული კომპონენტები

| Component | License |
|---|---|
| Flutter and Dart | BSD 3-Clause, with the notices of the parts they include |
| Dart packages (`pubspec.lock`) | BSD 3-Clause, MIT and Apache 2.0; `dbus`, used only on Linux, MPL 2.0 |
| zxing-cpp, inside `flutter_zxing` | Apache 2.0 |
| Files generated by Flutter in `android/`, `windows/` and `linux/` | BSD 3-Clause |

The server (`worker/`) ships no npm packages. The VR client has its own list: `vr/THIRD_PARTY.md`.
