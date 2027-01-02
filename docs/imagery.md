# Satellite pictures: sources, licences and how to add one

GeoClass may one day be sold, so every satellite picture needs terms that allow commercial use and redistribution. If the terms are unclear, the picture is not marked as cleared. `tool/timelapse/imagery.json` holds one record for each picture.

## What a record holds

| Field | What it is |
|---|---|
| `id` | `timelapse/<site>/<version>/<year>` |
| `place`, `centre`, `bbox` | the place's names, its middle as [latitude, longitude], and its box as [west, south, east, north] |
| `year`, `acquired` | the year and the exact day the picture was taken |
| `satellite`, `instrument`, `resolution` | for example Sentinel-2A, MSI, 10 (metres) |
| `dataset`, `product` | the data set and the full identifier of the original product |
| `source` | who served the file, a link to its description and to the bands that were used |
| `official` | the same product in the USGS or Copernicus catalogue, with its checksums; `null` when it is no longer there |
| `licence`, `attribution` | the terms with a link, and the notice to show |
| `commercial` | the status, the open issues, and the owner's decision if there is one |
| `frame` | our own JPEG: its name, size and SHA-256 |

The steps of processing are the same for all pictures and stand once at the top of the file (`processing`).

Two limits of the checksums:

- For Landsat, they are for each band file (SHA-512, written as a multihash). For Sentinel-2, they are for the whole product, while the builder reads a copy of it made for quick reading (`sentinel-cogs`).
- The builder does not keep the source files, so the files used in November 2026 were not compared with the official checksums.

## Statuses

| Status | Meaning |
|---|---|
| `permitted` | The owner has decided that commercial use is allowed. It needs `decided` (`by`, `on`) and no open issues. |
| `owner_decision` | The official terms are read. They allow copying, distribution and changes but do not name commercial use. The owner decides. |
| `review` | Something about the origin or terms is still open. Not cleared. |

The builder never writes `permitted` itself. A decision written by hand is kept when the records are made again, as long as the picture is the same.

## The 174 pictures on 2 January 2027

| Place | Landsat, `review` | Sentinel-2, `owner_decision` | All |
|---|---|---|---|
| Chiatura | 32 | 9 | 41 |
| Chorokhi delta and Batumi | 30 | 9 | 39 |
| Dali reservoir (Kakheti) | 0 | 9 | 9 |
| Madneuli | 30 | 9 | 39 |
| Shaori reservoir (Racha) | 0 | 9 | 9 |
| Tbilisi | 28 | 9 | 37 |
| **All** | **120** | **54** | **174** |

None is `permitted`. An official checksum was found for 144: 117 Landsat and 27 Sentinel-2. For the other 30 (3 and 27) the official catalogue no longer has that processing of the scene, only a newer one; their records carry the issue `no_official_checksum`.

## The terms, as read on 31 December 2026

**Landsat.** USGS says of data downloaded from it: "There are no restrictions on Landsat data downloaded from the USGS" ([FAQ](https://www.usgs.gov/faqs/are-there-any-restrictions-use-or-redistribution-landsat-data)). It asks for a credit. The page does not name commercial use.

Our 120 files came through Microsoft Planetary Computer, a copy of the USGS product. [Its terms](https://planetarycomputer.microsoft.com/terms) are written for evaluation and testing, say that production use is not prohibited, and forbid monetising its access tokens. Whether that touches pictures made from public-domain data is not settled, so these files stay in `review`.

**Sentinel-2.** The [legal notice](https://sentinels.copernicus.eu/documents/247904/690755/Sentinel_Data_Legal_Notice) allows reproduction, distribution, communication to the public, and adaptation. [Delegated Regulation 1159/2013](https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX:32013R1159) allows redistribution with or without modifications (recital 8). Neither names commercial use. Changed data must carry the notice "Contains modified Copernicus Sentinel data [Year]"; the app shows it with the year of the picture.

This is a reading of the published texts, not legal advice.

## Adding a place

Each download, upload and release needs the owner's approval.

1. Add the place to `tool/timelapse/sites.json`: `id`, `version` 1, the names, `kind`, `bbox` and `cell` (10, or 20 for a large place).
2. Build its pictures: `python3 tool/timelapse/build_timelapse.py <id>`. For Landsat this still reads from Planetary Computer; take new Landsat pictures from USGS once that is set up, or they start in `review`.
3. Look at every picture for clouds, coloured dots, wrong brightness and a cut edge. If a year's picture has such a fault, name a better scene for it in `sites.json` (`scenes`: year to scene) and build that year again (`--from`, `--to`). A published picture is kept by browsers for a year, so a changed one needs a higher `version` of its place.
4. Make the records: `python3 tool/timelapse/build_timelapse.py --records --out <folder>`. The folder must hold all the places, since the file is written whole. This reads only descriptions and downloads no pictures.
5. Go through the checklist below, then run the tests:

   ```bash
   python3 -m unittest discover -s tool/timelapse
   flutter test test/timelapse_test.dart
   ```

   Both check the number of pictures, 156 now: change it in both.
6. Upload the new folder and `catalog.json` to R2 under `timelapse/`. Never change a version that is already there, since phones keep it for a year: give the place a new `version`.

## Licence checklist

For each new source or data set:

- [ ] The terms are read on the owner's own site (USGS, Copernicus), not only on a copy's.
- [ ] They allow commercial use, or put no limit on it.
- [ ] They allow redistribution inside an app and on a site.
- [ ] They allow cutting, resizing and changing colours.
- [ ] The service the file came through adds no limits of its own.
- [ ] The notice they ask for is in `attribution`, with the year if asked for, and shows in the app.
- [ ] The product identifier, link and official checksum are in the record.
- [ ] Nothing is unclear. If something is, the status stays `review`.
- [ ] The owner has decided, and `decided` says who and when.

Not to be used: Google Earth, Google Maps or ArcGIS imagery, unless their written terms allow all of the above.
