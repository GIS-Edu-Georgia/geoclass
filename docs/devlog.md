# მუშაობის ჩანაწერი · Development log

სამი გეოგრაფიული თავსატეხი: **სახელების კარუსელი**, **მრგვალი რუკა** და **რომელი ზონაა?** ითამაშე: https://geoclass.qgis.ge/play

*Three geography puzzles: **Name carousel**, **Round map** and **Which zone is it?** Every date links to the commit with its code.*

## რა არსებობდა 17 დეკემბრამდე

თავსატეხები [GeoClass](https://geoclass.qgis.ge/about/)-ის ნაწილია: ეს გეოგრაფიის საკლასო თამაშების აპია, რომელზეც მუშაობა 2026 წლის 2 ნოემბერს დაიწყო. აქედან სამივე თამაში იყენებს აპის საერთო გარსს (პარამეტრები, ორი ენა, თემა), „სახელების კარუსელი“ კი რეგიონებისა და მუნიციპალიტეტების საზღვრებსაც, რომლებიც რუკის ფაზლისთვის იყო მომზადებული. თვითონ სამი თამაშის წესები, ეკრანები, მრგვალი რუკები და ბუნებრივი ზონების რუკები 23 დეკემბრიდან შეიქმნა. კოდი 17 დეკემბრამდე: [89df591](https://github.com/GIS-Edu-Georgia/geoclass/tree/89df591).

*The puzzles are part of GeoClass, a classroom app begun on 2 November 2026. They use its common shell, and Name carousel also its outlines of regions and municipalities. The rules, screens and maps of the three games were made from 23 December on.*

## დღეების მიხედვით

| თარიღი | რა გაკეთდა | კოდი |
|---|---|---|
| 23 დეკემბერი | „სახელების კარუსელისა“ და „მრგვალი რუკის“ პირველი ვერსია: სამი დონე, სვლის გაუქმება, რვა მრგვალი რუკა | [fe8760b](https://github.com/GIS-Edu-Georgia/geoclass/commit/fe8760b) |
| 23 დეკემბერი | თამაშებს ახლანდელი სახელები დაერქვა | [122df47](https://github.com/GIS-Edu-Georgia/geoclass/commit/122df47) |
| 24 დეკემბერი | ორივე თამაში ტელეფონებზე შეჯიბრებადაც მუშაობს: ყველას ერთნაირად არეული რუკა აქვს | [c48caad](https://github.com/GIS-Edu-Georgia/geoclass/commit/c48caad) |
| 24 დეკემბერი | ტელეფონზე ოთხივე პასუხი და მთელი რუკა ერთდროულად ჩანს | [af03467](https://github.com/GIS-Edu-Georgia/geoclass/commit/af03467), [456c206](https://github.com/GIS-Edu-Georgia/geoclass/commit/456c206) |
| 25 დეკემბერი | „რომელი ზონაა?“: მსოფლიოს ბუნებრივი ზონების გამოცნობა, მერე შეჯიბრებაც | [ec4d154](https://github.com/GIS-Edu-Georgia/geoclass/commit/ec4d154), [5400d1c](https://github.com/GIS-Edu-Georgia/geoclass/commit/5400d1c) |
| 25 დეკემბერი | თამაშის მეორე გზა „იპოვე“: ზონას რუკაზე თითით პოულობ | [17baf15](https://github.com/GIS-Edu-Georgia/geoclass/commit/17baf15) |
| 26 დეკემბერი | „იპოვე“ შეჯიბრებაშიც | [3af86be](https://github.com/GIS-Edu-Georgia/geoclass/commit/3af86be) |
| 28 დეკემბერი | რელიეფიანი რუკა, როგორც მინიშნება | [9e363b6](https://github.com/GIS-Edu-Georgia/geoclass/commit/9e363b6) |
| 28 დეკემბერი | საქართველოს შვიდი ბუნებრივი ზონა | [3eba50b](https://github.com/GIS-Edu-Georgia/geoclass/commit/3eba50b), [82ee8ea](https://github.com/GIS-Edu-Georgia/geoclass/commit/82ee8ea) |
| 29 დეკემბერი | გვერდი `/play`: სამივე თამაში რეგისტრაციის გარეშე | [ae503b2](https://github.com/GIS-Edu-Georgia/geoclass/commit/ae503b2) |
| 29 დეკემბერი | „სახელების კარუსელში“ სახელები ტელეფონზე ერთმანეთს აღარ ეფარება | [eb1f532](https://github.com/GIS-Edu-Georgia/geoclass/commit/eb1f532) |

ყველა ცვლილება ერთად: [89df591-დან დღემდე](https://github.com/GIS-Edu-Georgia/geoclass/compare/89df591...main). ვერსიების მოკლე აღწერა: [releases](https://github.com/GIS-Edu-Georgia/geoclass/releases) და `docs/release-notes-*.md`.

## როგორ კეთდება

- **ტექნოლოგია:** Flutter, ერთი კოდი ბრაუზერისა და Android-ისთვის.
- **AI:** ტექნიკური განვითარება Claude Code-ით ხდება. თამაშები, დიზაინი და მისი კომპონენტები ადამიანის მიერ არის შემოწმებული და დამტკიცებული.
- **რუკები:** ღია მონაცემებიდან (OpenStreetMap, NASA SRTM, Natural Earth, RESOLVE Ecoregions და სხვა). წყარო თითოეული თამაშის ეკრანზე წერია.

*Built with Flutter. Technical development: Claude Code (AI); the games and their design are checked and approved by a human. Maps are drawn from open data credited on each game's screen.*
