# GeoClass SEO: სამუშაოების ანგარიში

ბოლო განახლება: 2026-12-10

ეს დოკუმენტი აღწერს, რა გაკეთდა GeoClass-ის (https://geoclass.qgis.ge) საძიებო სისტემებში ხილვადობისთვის, რა არის შემოწმებული და რა რჩება გასაკეთებელი. სამუშაოს გასაგრძელებლად საკმარისია მხოლოდ ამ დოკუმენტის წაკითხვა.

## მიმდინარე გადაწყვეტილება (2026-12-10)

> **მესამე ეტაპი დროებით შეჩერებულია.** GeoClass-ის 18 თამაშში ჯერ კიდევ ბევრი რამ არის გასასწორებელი. თამაშების ცალკეული SEO გვერდები შეიქმნება მხოლოდ თამაშების საბოლოო მოწესრიგების შემდეგ, რათა თავიდან ავიცილოთ განმეორებითი სამუშაო.
>
> **ამ ეტაპზე არსებული SEO ინფრასტრუქტურა არ შეიცვალოს და არ წაიშალოს** (ჩამონათვალი ქვემოთ, ნაწილი 7).

## მოკლედ

| ეტაპი | შინაარსი | სტატუსი |
|---|---|---|
| 1 | საიტის SEO: about გვერდები, მეტა-ტეგები, Open Graph, JSON-LD, sitemap, robots.txt | დასრულებული, საიტზეა |
| 2 | Search Console, Bing, ბმულები სხვა საიტებიდან, Play-ის აღწერა | დასრულებული |
| 3 | თითო თამაშის გვერდი, მასწავლებლის სახელმძღვანელო, სიტყვების კვლევა | **შეჩერებული** |

## 1. საწყისი მდგომარეობა (შემოწმება, 2026-12-10)

- ორ საძიებო მოთხოვნაზე GeoClass არცერთ შედეგში არ ჩანდა: საიტის მისამართით (`"geoclass.qgis.ge"`) და ქართული სიტყვებით („GeoClass გეოგრაფიული თამაშები სკოლის მოსწავლეებისთვის“).
- Flutter აპი ეკრანს თავად ხატავს, ამიტომ რობოტს გვერდზე წასაკითხი ტექსტი თითქმის არ ხვდება. ერთადერთი ტექსტი ჩატვირთვის შეტყობინება იყო: „აპი ჯერ არ ჩაიტვირთა…“.
- სათაური მხოლოდ „GeoClass“ იყო, აღწერა მხოლოდ ინგლისურად.
- აკლდა: `sitemap.xml`, sitemap-ის მისამართი `robots.txt`-ში, გაზიარების ბარათი (Open Graph) და JSON-LD.
- `robots.txt` Cloudflare-ის ავტომატური ფაილი იყო. საიტს არ კეტავდა, მაგრამ sitemap-ზე არ მიუთითებდა.
- სხვა საიტებიდან GeoClass-ზე ბმული არ იყო. qgis.ge-ზე ბმული საერთოდ არ იყო, spatial.qgis.ge-ზე კი ძველ GitHub-ზე მიდიოდა.

## 2. პირველი ეტაპი: საიტი geoclass.qgis.ge

**commit `1ca07a5` (2026-12-10), Worker-ის ვერსია `1f2d2ef6`**

| რა | ფაილი / მისამართი | რისთვის |
|---|---|---|
| ქართული about გვერდი | `web/about/index.html` → [/about/](https://geoclass.qgis.ge/about/) | საძიებოსთვის წასაკითხი ტექსტი: რა არის GeoClass, როგორ მუშაობს (4 ნაბიჯი), 18 თამაში 3 ჯგუფად, 4 screenshot, კონფიდენციალურობა, ავტორი, DOI |
| ინგლისური about გვერდი | `web/en/about/index.html` → [/en/about/](https://geoclass.qgis.ge/en/about/) | იგივე ინგლისურად |
| about გვერდების სურათები | `web/about/img/*.webp` (qr, student, answers, detective; 360 px) | Play-ის screenshot-ებიდან შემცირებული |
| ენებს შორის კავშირი (`hreflang`) | ორივე about გვერდი და sitemap | ქართული და ინგლისური ვერსია ერთმანეთის თარგმანად აღიქმება; `x-default` ქართულია |
| სათაური | `web/index.html` `<title>` | „GeoClass — გეოგრაფიის საკლასო თამაშები QR კოდით და რუკით“ |
| აღწერა | `web/index.html` `meta description` | ქართულ-ინგლისური, ძებნის შედეგში სათაურის ქვეშ ჩანს |
| `canonical` | ყველა გვერდზე | გვერდის მთავარი მისამართი |
| Open Graph და Twitter ბარათი | `web/index.html`, about გვერდები; სურათი `web/og.png` (1200×630) | ბმულის გაზიარებისას ჩანს სურათი, სათაური და აღწერა |
| JSON-LD (`WebApplication`) | `web/index.html`, about გვერდები | Google-ისთვის: უფასო საგანმანათლებლო აპი, ავტორი, ლიცენზია (v1.5.0-დან GeoClass-ის არაკომერციული), GitHub, DOI |
| ჩატვირთვის ეკრანის ტექსტი | `web/index.html` `#intro` | ჩატვირთვამდე ჩანს სათაური, ორენოვანი აღწერა და about-ის ბმულები. `web/loader.js` მას Flutter-ის პირველი კადრის შემდეგ შლის. ტექსტი ყველას ერთნაირად უჩანს, ამიტომ cloaking არ არის |
| sitemap | `web/sitemap.xml` → [/sitemap.xml](https://geoclass.qgis.ge/sitemap.xml) | 4 მისამართი: `/`, `/about/`, `/en/about/`, `/privacy/` |
| robots.txt | `web/robots.txt` → [/robots.txt](https://geoclass.qgis.ge/robots.txt) | sitemap-ის მისამართი. დახურულია `/api/` და `/photos/` (მასწავლებლების ატვირთული ფოტოები) |
| ვებ-სათაური აპში | `lib/main.dart`, გასაღები `app_web_title` (`lib/l10n.dart`) | ადრე ჩატვირთვის შემდეგ Flutter სათაურს მოკლე „GeoClass“-ად აქცევდა; ახლა ვებზე სრული რჩება (`kIsWeb`). Android-ზე ისევ „GeoClass“-ია |
| ბმული about გვერდზე | `lib/settings_page.dart`, გასაღები `about_page` | პარამეტრებში „GeoClass-ის გვერდი ინტერნეტში“, აპის ენის მიხედვით `/about/` ან `/en/about/` |

**რატომ დარჩა აპი `/`-ზე:** აპის `/app/`-ზე გადატანა და `/`-ზე სტატიკური გვერდის დაყენება დაბეჭდილ QR-კოდებს (`https://geoclass.qgis.ge/#/join/<token>`), Android-ის App Links-ს და service worker-ს გააფუჭებდა. ამიტომ ტექსტი ცალკე about გვერდებზეა, მთავარ გვერდს კი მხოლოდ მეტა-მონაცემები და ჩატვირთვის ტექსტი დაემატა.

## 3. Google Search Console

**commit `2fe4680` (2026-12-10), Worker-ის ვერსია `cad4f37e`**

- დადასტურება HTML ფაილით: `web/googlee9bf269743e956ca.html` → [/googlee9bf269743e956ca.html](https://geoclass.qgis.ge/googlee9bf269743e956ca.html).
- **პრობლემა:** Cloudflare-ის სტატიკური ფაილების სერვისი `/x.html` მისამართს `/x`-ზე გადაამისამართებს (307). Google-ს კი ფაილი ზუსტად თავისი მისამართით სჭირდება.
- **გამოსავალი:** ამ ფაილს Worker თვითონ აბრუნებს, 200 კოდით და გადამისამართების გარეშე.
  - `worker/wrangler.jsonc`: `run_worker_first`-ში დაემატა `"/google*"`;
  - `worker/src/index.ts`: `SEARCH_VERIFICATION` (`/^\/google[0-9a-f]+\.html$/`) და `serveVerification()`;
  - `worker/test/api.test.ts`: 2 ტესტი („search engine verification“).
- ⚠️ **ფაილი არ წაიშალოს და არ შეიცვალოს**, Google ამას თავადვე ითხოვს. წაშლის შემთხვევაში საიტი Search Console-ში დადასტურებას დაკარგავს.
- ⚠️ `run_worker_first`-დან `"/google*"`-ის ამოღება ან `serveVerification`-ის წაშლა ფაილს ისევ 307 გადამისამართებაზე დააბრუნებს.
- მფლობელმა საიტი დაადასტურა და sitemap (`sitemap.xml`) გაგზავნა.
- Bing Webmaster Tools-ში საიტი Search Console-იდან გადმოიტანა.

## 4. მეორე ეტაპი: ბმულები სხვა საიტებიდან

| საიტი | რა შეიცვალა | რეპო და commit |
|---|---|---|
| [spatial.qgis.ge](https://spatial.qgis.ge/ecosystem/) | GeoClass „ხელსაწყოებიდან“ გადავიდა „GIS-Edu-Georgia-ს საგანმანათლებლო პროექტებში“; ბმული ძველი GitHub-ის ნაცვლად `https://geoclass.qgis.ge/`-ზე მიდის; ახალი ორენოვანი აღწერა; სიახლე „GeoClass GIS-Edu-Georgia-ში“ (2026-12-08) | `GIS-Edu-Georgia/gis-edu-platform`, `cbe33ca` (`src/data/ecosystem.ts`, `src/data/updates.ts`) |
| [qgis.ge](https://qgis.ge/) | ორენოვანი ბარათი „GIS GEORGIA-ს საკუთარი პროექტების“ სიაში, პირველი | `GIS-GEORGIA/QGIS_GEORGIA`, `28016ff` (`index.html`, GitHub Pages) |
| Google Play | სრული აღწერის ბოლოს `geoclass.qgis.ge` (ორივე ენაზე); Website ველში `https://geoclass.qgis.ge/about/` | ტექსტი: `docs/play-store.md`, `fe53c57`. მფლობელმა Play Console-ში ჩასვა 2026-12-10 |
| GitHub | რეპო გადავიდა `GIS-Edu-Georgia/geoclass`-ში (ძველი ბმულები გადამისამართდება); Homepage: `https://geoclass.qgis.ge` | ბმულები კოდსა და ტექსტებში: `8be3ecb` (2026-12-08), Worker-ის ვერსია `d0e0438a` |

## 5. შემოწმებული

- ტესტები: Flutter 364/364, Worker 205/205, `flutter analyze` სუფთაა, `npm run check:migration` გავიდა.
- GitHub-ის CI მწვანეა ყველა ზემოთ ჩამოთვლილ commit-ზე.
- საიტზე 200-ს აბრუნებს: `/`, `/about/`, `/en/about/`, `/robots.txt`, `/sitemap.xml`, `/og.png`, `/about/img/qr.webp`, `/privacy/`, `/api/health`, `/googlee9bf269743e956ca.html`.
- საიტზე `robots.txt` ჩვენს წესებს აჩვენებს: `Disallow: /api/`, `Disallow: /photos/`, `Sitemap: https://geoclass.qgis.ge/sitemap.xml`.
- მთავარი გვერდი საიტზე აბრუნებს ახალ `<title>`-ს და `og:title`-ს.
- ლოკალურად:
  - about გვერდები ტელეფონის ზომაზე (375 px) გვერდულად არ იწევა და 4-ივე სურათი ჩაიტვირთა;
  - აპი იტვირთება, კონსოლში შეცდომა არ არის;
  - ჩატვირთვის ტექსტი ქრება, ვებ-სათაური სრული რჩება;
  - პარამეტრებში ბმული ჩანს.
- spatial.qgis.ge-ზე და qgis.ge-ზე ბმული საიტზე შემოწმდა.

## 6. ჯერ შეუმოწმებელი

- როგორ გამოიყურება გაზიარების ბარათი Facebook-სა და Messenger-ში. შეგიძლია [Sharing Debugger](https://developers.facebook.com/tools/debug/)-ით შეამოწმო.
- ინდექსაციის შედეგი: ჩვეულებრივ რამდენიმე დღიდან რამდენიმე კვირამდე სჭირდება.
- JSON-LD-ის შემოწმება Google-ის [Rich Results Test](https://search.google.com/test/rich-results)-ით.
- Play-ის აღწერის ცვლილების დამტკიცება Google-ის მიერ. სანამ აპი დახურულ ტესტირებაშია, მაღაზიის გვერდს მხოლოდ ტესტერები ხედავენ.
- Bing-ის ინდექსაცია.

### როგორ ვადევნოთ თვალი

- **Search Console → Pages:** უნდა ჩანდეს 4 ინდექსირებული გვერდი, sitemap-ის მიხედვით.
- **Search Console → Performance:** რა სიტყვებით გპოულობენ. ეს მონაცემები მესამე ეტაპისთვის გამოგვადგება.
- **Google-ში ჩაწერე** `site:geoclass.qgis.ge`.

## 7. არსებული SEO ინფრასტრუქტურა: არ შეიცვალოს და არ წაიშალოს

| ფაილი | რა არის |
|---|---|
| `web/about/index.html`, `web/en/about/index.html`, `web/about/img/` | about გვერდები |
| `web/index.html` | სათაური, აღწერა, `canonical`, Open Graph, JSON-LD, `#intro` |
| `web/og.png` | გაზიარების სურათი |
| `web/sitemap.xml`, `web/robots.txt` | sitemap და robots |
| `web/googlee9bf269743e956ca.html` | Search Console-ის დადასტურება |
| `worker/wrangler.jsonc` (`"/google*"`), `worker/src/index.ts` (`serveVerification`) | დადასტურების ფაილის მიწოდება |
| `lib/main.dart` (`app_web_title`), `lib/settings_page.dart` (`about_page`), `lib/l10n.dart` | ვებ-სათაური და ბმული აპში |

გამონაკლისი, რომელიც დასაშვებია და საჭიროც: თუ თამაში დაემატება, წაიშლება ან სახელი შეეცვლება, about გვერდების თამაშების სია და `sitemap.xml`-ის `lastmod` უნდა განახლდეს, რომ ტექსტი სიმართლეს შეესაბამებოდეს.

## 8. მესამე ეტაპი: დაგეგმილი, ახლა შეჩერებული

**სტატუსი: შეჩერებულია 2026-12-10-დან.** დაიწყება მხოლოდ მას შემდეგ, რაც 18 თამაში საბოლოოდ მოწესრიგდება და მფლობელი თანხმობას მისცემს.

დაგეგმილი სამუშაოები:

1. **თითო თამაშის გვერდი** (18 გვერდი, ქართულად და ინგლისურად): აღწერა, screenshot, გაკვეთილის იდეა, ასაკი და ხანგრძლივობა, ბმული აპზე. მისამართის სავარაუდო ფორმა: `/games/<id>/` და `/en/games/<id>/`.
2. **მასწავლებლის სახელმძღვანელო** (ერთი გვერდი; მფლობელის გადაწყვეტილებით 2026-12-17-ს მომზადდა ცალკე, `web/guide/index.html`): სესიის შექმნა, QR-კოდი, შედეგების განხილვა.
3. **სიტყვების კვლევა**: რეალური მოთხოვნები Search Console-ის Performance-იდან, რომლებზეც ტექსტი მოვარგოთ.
4. **ბმულები** მასწავლებლების ჯგუფებიდან, სკოლების საიტებიდან და საგანმანათლებლო რესურსებიდან.
5. ახალი გვერდების დამატება `sitemap.xml`-ში და about გვერდებიდან ბმულები.

**დაწყებამდე შესამოწმებელი:**
- თამაშების საბოლოო სია და სახელები (`lib/games/registry.dart`, `lib/l10n.dart`);
- თითოეული თამაშის ახალი screenshot-ები;
- Search Console-ის მონაცემები.
