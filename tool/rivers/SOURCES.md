# მდინარეთა მონაცემების წყაროები და ლიცენზიები (ეტაპი 1)

| წყარო | რისთვის გამოიყენება | ლიცენზია | რა გადაეცემა შედეგში |
|---|---|---|---|
| **EuroRegionalMap 2026** (EuroGeographics; საქართველო: NAPR), შრე `WatrcrsL`, ადგილობრივი ფაილი `EURO/FullEurope` | **მთავარი წყარო**: ხაზი, ქართული სახელი, დინების მიმართულება, შესართავი | **EuroGeographics Open Data Licence**: უფასო, კომერციულიც; წყაროს მითითება სავალდებულოა; მონაცემი ისე არ უნდა შეიცვალოს, რომ მცდარი გახდეს | ხაზები (`rivers.geojson`), სახელები, სათავე, შესართავი |
| **OpenStreetMap**, Geofabrik-ის საქართველოს ფაილი 2026-10-13 (`OSMgeorgia-261013`) | კავშირების, სათავეებისა და შესართავების დამოუკიდებელი შემოწმება | **ODbL 1.0**, © OpenStreetMap contributors | მხოლოდ დასკვნები და სახელები შესადარებლად (`osm_names`); ხაზები არა |
| **HydroRIVERS v1.0** (WWF, 2019), `HydroRIVERS_v10_eu_shp.zip`, data.hydrosheds.org | კავშირების დამოუკიდებელი შემოწმება (`NEXT_DOWN`), საბოლოო ზღვა (`MAIN_RIV`, ბოლო მონაკვეთი), აუზის ფართობი, ხარჯი | **HydroSHEDS v1 License Agreement** (WWF) — არა CC-BY | მხოლოდ რიცხვები და ჩვენი დასკვნები (კავშირი, ზღვა, ფართობი); **გეომეტრია არა** |
| **SRTM 1″** (NASA/USGS), ადგილობრივი ფილები `/home/k/Desktop/QGIS/Raster/hgt` | სათავისა და შესართავის სიმაღლე, „სათავე შესართავზე მაღლაა“ შემოწმება, რუკების ფონი | საჯარო (public domain) | სიმაღლეები მეტრებში |
| **საქართველოს საზღვარი** `assets/ge_border.json` (EuroRegionalMap, © EuroGeographics; NAPR) | რომელი მდინარეა საქართველოში | იგივე, რაც აპში | არაფერი ახალი; საზღვარი არ შეცვლილა |
| **Wikipedia (en)**, 10 სტატია, წაკითხულია 2026-12-21; ბმულები `abroad.json`-ში | საზღვარს იქით: რას უერთდება მდინარე და რომელ ზღვამდე მიდის | CC BY-SA 4.0 | მხოლოდ ფაქტები, ჩვენი სიტყვებით |
| **Wikidata** | — | CC0 | **არ გამოყენებულა**: ჩამოტვირთვა არ დამტკიცდა |

UNECE-ის „Second Assessment of Transboundary Rivers“ (2011) უკეთესი წყარო იქნებოდა, მაგრამ საიტმა არ გახსნა (HTTP 403).

## EuroRegionalMap — მითითება

მოკლე ფორმა ლიცენზიიდან: „© EuroGeographics“ (ლიცენზიის ტექსტში წელი 2024 წერია); საქართველოსთვის — National Agency of Public Registry (NAPR). ზუსტი ტექსტები: `EURO/FullEurope/Documents/`. არ უნდა ჩანდეს, თითქოს ოფიციალური მონაცემია ან EuroGeographics GeoClass-ს მხარს უჭერს.

## HydroRIVERS — რას ითხოვს ლიცენზია

ტექნიკური დოკუმენტაცია (HydroRIVERS TechDoc v1.0, §4.1) ამბობს: HydroRIVERS-ზე იგივე ლიცენზია ვრცელდება, რაც HydroSHEDS-ზე. HydroSHEDS TechDoc v1.4, დანართი A:

- უფასოა არაკომერციული და კომერციული გამოყენებისთვის;
- **„In no event shall Licensee license or distribute the Licensed Materials as a stand-alone product“**: მონაცემები ცალკე, დამოუკიდებელ პროდუქტად ვერ გავავრცელებთ. ამიტომ მისი ხაზები `out/`-ში არ ჩაიწერება და GitHub-ზე არ უნდა აიტვირთოს;
- სავალდებულო მითითება (Exhibit B), თუ ჩვენი პროდუქტი მის მონაცემს შეიცავს (მაგ. აუზის ფართობს):

> This product GeoClass incorporates data from the HydroSHEDS version 1 database which is © World Wildlife Fund, Inc. (2006-2022) and has been used herein under license. WWF has not evaluated the data as altered and incorporated within GeoClass, and therefore gives no warranty regarding its accuracy, completeness, currency or suitability for any particular purpose. Portions of the HydroSHEDS v1 database incorporate data which are the intellectual property rights of © USGS (2006-2008), NASA (2000-2005), ESRI (1992-1998), CIAT (2004-2006), UNEP-WCMC (1993), WWF (2004), Commonwealth of Australia (2007), and Her Royal Majesty and the British Crown and are used under license. The HydroSHEDS v1 database and more information are available at https://www.hydrosheds.org.

- სამეცნიერო ციტატა: Lehner, B., Grill, G. (2013). Global river hydrography and network routing. *Hydrological Processes* 27(15): 2171–2186. https://doi.org/10.1002/hyp.9740
- შენიშვნა: CC-BY 4.0 HydroSHEDS **v2**-ზე ვრცელდება. HydroRIVERS v1.0 ამ ლიცენზიით არ არის.

## OSM — ODbL

OSM-ის ხაზები შედეგში არ შედის. თუ `osm_names` ველი გამოქვეყნდება, მითითება „© OpenStreetMap contributors“ სავალდებულოა; თამაშს ეს ველი არ სჭირდება და შეიძლება მოიხსნას.

## სად ინახება საწყისი მონაცემები

`/home/k/Projects/geoclass-sources/rivers/` (რეპოზიტორიის გარეთ, git-ში არ შედის):
- `hydrorivers/HydroRIVERS_v10_eu_shp.zip`: 67 648 957 ბაიტი, sha256 `500da7d36ceee0aa4c82dd625f5c53d80ba2f7ac14ad022cd3a6601bf55068e5`;
- `hydrorivers/caucasus.gpkg`: `ogr2ogr -spat 38.5 38.0 50.5 44.8` ამონაჭერი;
- ERM და OSM ფაილები მხოლოდ იკითხება: `/home/k/Desktop/QGIS/EURO`, `/home/k/Desktop/QGIS/OSMgeorgia-261013`.
