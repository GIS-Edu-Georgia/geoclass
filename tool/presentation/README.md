# Presentation files of the travel assignment

| File | What it is |
|---|---|
| `assets/presentation/template_<ka\|en>.pptx` | The fillable template. `lib/travel/template.dart` fills in the place, the facts and the slides for the questions the teacher picked, on the student's device. |
| `web/presentation/GeoClass_Example_<KA\|EN>.pptx` | The filled example, "My Journey to Lisbon". |
| `web/presentation/<ka\|en>/1..11.jpg` | Its slides as pictures, for the page in the app. |

They are only made again when their look or words change. Words are in `text.js`, the layout is in `build.js`.
The questions, hints and picture ideas are in `lib/l10n.dart` (`assignment_q_*`, `template_hint_*`, `template_visual_*`).

```bash
python3 maps.py <inputs> <inputs>/maps   # two maps and the globe
python3 photos.py <inputs>               # photos cut to their frames
NODE_PATH=<folder>/node_modules node build.js <inputs>   # needs pptxgenjs 4
```

Then each example is saved as PDF and its pages as pictures (`pdftoppm -r 120 -jpeg`).

`<inputs>` is not in the repository:

- `photos/` `luzia roca alfama castle jeronimos belem bridge hero` `.jpg`, 1920 px wide: Jakub Hałun, Wikimedia
  Commons, CC BY 4.0. The page of each is in `text.js`.
- `ne/` Natural Earth 1:50m countries (public domain).
- `dem/d.tif` Copernicus DEM GLO-30, tile N38 W010, © DLR e.V. 2010–2014 and © Airbus Defence and Space GmbH
  2014–2018, provided under COPERNICUS by the European Union and ESA.

Prices and the exchange rate on the Lisbon slides were collected on 14 December 2026. When they are updated, change
the date on slides 8 and 11 too.

To see a made template in PowerPoint: `TEMPLATE_OUT=<folder> flutter test test/template_test.dart`.
