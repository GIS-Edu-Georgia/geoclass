# GeoClass 1.7.0 (build 25)

Text for the release. Nothing here is published automatically.

## What changed since 1.6.2

- **Live maps: Georgia with Georgian names.** The games with a live map showed OpenStreetMap's own picture, which writes Russian, Ossetian and Abkhaz names in the occupied territories and draws a border around one of them. In Georgia they now show a map GeoClass draws itself from the same data and NASA SRTM heights. In places without a Georgian name in OpenStreetMap there is no label.
- Elsewhere in Georgia the live OpenStreetMap still takes over at street level, and outside Georgia everywhere. OpenTopoMap is unchanged and keeps its own labels.
- The Worker has a new address, `/tiles/*`, and the R2 bucket new files. The database and the permissions are the same.

Upload the packs to R2 before the Worker and the site: without them Georgia is empty on the live maps. Not checked yet: on a phone.

## Google Play, "What's new" (up to 500 characters each)

Builds 22 to 24 were not uploaded as far as we know, so this text has their changes too.

**ka-GE:**

> • რუკებზე საქართველო ახლა ქართული სახელებითაა, მთელ ტერიტორიაზე.
> • ახალი თამაშები: „სახელების კარუსელი“ და „მრგვალი რუკა“. ინტერნეტის გარეშეც მუშაობს.
> • თამაშებში საქართველო ოფიციალური ადმინისტრაციული დაყოფითაა: 12 მხარე.
> • დაემატა ახალგორის, ჯავის, ერედვის, ქურთის, თიღვისა და ცხინვალის ერთეულები.
> • რუკის ფაზლს ახალი ფონი აქვს, წარწერების გარეშე.
> • ადრე შექმნილი სესიები ისევ მუშაობს.

**en-US:**

> • Maps now show Georgia with Georgian names across its whole territory.
> • New games: "Name carousel" and "Round map". They work without internet.
> • The games show Georgia by its official administrative division: 12 regions.
> • Added: Akhalgori, Java, Eredvi, Kurta, Tighva and Tskhinvali.
> • The map puzzle has a new background without labels.
> • Sessions made earlier still work.
