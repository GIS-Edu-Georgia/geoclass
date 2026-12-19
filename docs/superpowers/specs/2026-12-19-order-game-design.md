# Order game ("დაალაგე რიგზე" / "Put in order"): design

Date: 2026-12-19. Status: draft, waiting for the owner's approval.

## Intent

Students put a handful of places in order by where they lie: north to south, south to north, west to east, or east to
west. The places are countries of the world or of one continent, Georgia's regions, or Georgia's municipalities. The
idea came from a quiz-show clip ("put these countries in order from north to south"). Only the ordering idea is used:
no show name, look or sound.

The point is a sense of where places lie relative to each other: which country is further north, which municipality
lies further east. It suits a quick warm-up at the start of a lesson.

## Decided by the owner

- **One game in the list, two ways to play it** (approach A below). The teacher picks the way when setting it up:
  - **Phones:** each student orders the places on their own phone, through the usual session with a QR code. The
    server scores the answers, and the teacher sees the results.
  - **Big screen:** the whole class plays together on the teacher's screen, like the duel, with no session.
- **Places come from the project's own vector data:** `assets/world.json` (251 countries, with continents) and
  `assets/ge_units.json` (13 regions, 64 municipalities). No new data, and no data changes.

## Goals

- The teacher picks:
  - **map:** world, one continent (the duel's list: Europe, Asia, Africa, North America, South America, Oceania),
    Georgia's regions or Georgia's municipalities;
  - **direction:** N→S, S→N, W→E or E→W;
  - **places per question:** 4, 5 or 6;
  - **number of questions:** 1–10, default 5.
- **The app picks the places.** It never picks two places whose positions are too close to order without doubt. The
  teacher can swap any place before starting.
- **Students see only the names**, shuffled, and drag them into order. No map while answering, or the task would be
  trivial.
- **Score per question:** the share of place pairs in the right order, 0–100. Partly right orders earn partial credit.
- **The answer: list and map together (owner, 2026-12-19).** When the right order is shown, the list and the map
  appear side by side: on a wide screen next to each other, on a narrow one the map above the list. There is no
  separate "map" button.
  - **The map:** the places numbered in the right order, a dot at each place's reference point, and the equator and
    Greenwich meridian drawn (on the Georgia maps, a line of latitude or longitude through each dot).
  - **The class's answer on the map too (owner):** each place also shows where the class put it, and is coloured
    green where the class got it right and orange where it didn't.
    - **Big screen:** the class's answer is the order dragged on the screen.
    - **Phones:** the class's answer is each place's average position across the students who answered, rounded,
      e.g. "class: 3rd (right: 2nd)".
    - **One student:** on the phones session page, the teacher can pick one student and see that student's order on
      the same map.
  - **The list** shows the right order, and next to each place the class's position and ✓ or ✗.
- **Phones:** the teacher sees each question's average score and each student's total, and can reveal the answer map
  on the projector.
- **Big screen:** the teacher, or a student at the board, drags the places into the order the class agrees on and
  presses "Check". The right order and the map appear, with each place marked right or wrong. Nothing is stored.
- **Both languages:** Georgian and English, like the other games.

## Non-goals

- No other orderings such as size, population or height. They could come later and would need other data.
- No timer in the first version.
- No new data, and no change to existing data or borders.

## Anti-goals

- **No answer that can be argued.** If a pair of places could honestly go either way, the game has failed even when
  the code "works". That is why the minimum gap below matters more than anything else.
- **No special handling of any territory.** Abkhazia and the Tskhinvali Region take part like every other region and
  municipality: no separate rule, filter, note, test or mention in code.
- **No quiz-show copy.** No show name, logo, layout, colours or sounds.

## Constraints

- **Code:**
  - Follow the GameModule pattern on both sides (`lib/games/game.dart`, `worker/src/games/types.ts`). Register the game
    in `lib/games/registry.dart` and `worker/src/games/registry.ts`.
  - Free Cloudflare plan: 10 ms CPU per request. Scoring is a pair count over at most 6 items, which is cheap.
  - No new dependencies.
- **Formatting:** don't run dart format over lib. Format only new files, with `-l 120`. `lib/games/registry.dart`,
  `lib/l10n.dart` and the other listed hand-formatted files stay unformatted.
- **Server data:** the Worker has no world or Georgia geometry, and should not get any. The teacher's app works out
  the right order and sends it with the settings, as the least-cost game sends its best route. The Worker never
  sends the right order to students (`studentView`).
- **Answers:** `answers: 'first'`. The first answer to each question counts, so trying again can't find the right
  order.
- **Records:** when the game is added, update the game list on both About pages and the `lastmod` dates in
  `web/sitemap.xml` (repo CLAUDE.md). SEO phase 3 stays paused: no new SEO pages.
- **Workflow:** commit, push, deploy and any remote migration each need the owner's approval, as usual.

## Approaches considered

- **A. One game, the mode in its setup (chosen by the owner).** One entry in the list. The setup page asks phones or
  big screen. Phones creates a normal session. Big screen opens a screen page like the duel, without a session. It
  costs no server requests and works offline. The place picking, scoring and answer map are shared.
- **B. Always a session.** The big-screen mode also creates a session nobody joins. It is a little simpler to build,
  but it loads the server for nothing and needs the internet.
- **C. Two entries in the list.** It is simplest to build, but the teacher sees the same game twice. Rejected.

## How it works

### Reference point (my call)

- **A place's position** is the area centroid of its main parts: the biggest polygon and any polygon at least a
  quarter of its size. This is the duel's `focus` rule (`lib/duel/duel.dart`), so far-off islands and overseas parts
  don't drag the point away.
- **Countries across the 180° line** (Russia, Fiji and others): their longitudes are unwrapped before averaging, so the
  point lands on the country. For west–east questions, any country whose main part crosses 180° is left out. Its
  "longitude" would mislead.
- **West to east** sorts by longitude from −180° to 180°. "East of Greenwich" needs no separate mode: the answer map
  draws the Greenwich meridian, and the teacher can say it.

### Minimum gap (my call, kept in one constant per map)

In the chosen direction, any two places in a question must be at least this far apart:

| Map | Minimum gap |
| --- | --- |
| World or continent | 3° |
| Georgia's regions | 0.15° |
| Georgia's municipalities | 0.08° |

- **Automatic picks** always respect the gap. If the map can't give enough places, fewer questions are offered. Each
  continent should still give 6.
- **Teacher swaps:** the picker only offers places that keep the gap.
- **Repeats (my call):** a place never appears twice in one question. Across questions it may repeat, but the
  picker uses places not yet asked first. So Georgia's 13 regions can still fill 5 questions.
- **Maps that can't fill a count (my call):** the setup greys out the place counts a map can't fill, for example 5 and
  6 on Oceania with the size rule on. The continent list stays the duel's.
- **Small countries** use the duel's rule: those under 25,000 km² are left out unless the teacher asks for every
  country. Students should know the names.

### Settings (sent to the server when the mode is phones)

```
{ map, direction, questions: [ { items: [ {id, ka, en} … ], order: [id …] } … ] }
```

- **Server checks:** the map and direction come from fixed lists; each question has 4–6 items; at most 10 questions;
  every `order` is a permutation of its `items`; name lengths are limited.
- **`studentView`** sends each question's items in a shuffled order. It never sends `order`.

### Answer and score

- **Answer:** `{ round, order: [id …] }`. `validateAnswer` checks that the order is a permutation of that question's
  items.
- **Score:** `100 × (pairs in the right relative order) / (all pairs)`, rounded. A fully reversed order scores 0.
- **Pace (my call):** students go through the questions at their own pace, as in the coordinates game. No
  "current question" state, no migration.
- **Feedback (owner, 2026-12-19):** after an answer, the student sees only their score for that question. The right
  order is shown by the teacher, on the projector, through the answer map. It is never sent to a student's phone.

### Teacher's session page (phones)

- **Per question:** the average score and how many students answered.
- **Per student:** the total, by nickname.
- **Answer per question:** list and map together (see Goals), for the projector, with the class's answer and an
  optional single student's.
- **Export:** as other games do, if it fits the existing export without new work. Otherwise it is left out of the
  first version.

### Big-screen page

The screen shows one question at a time with these steps:

1. The names appear in shuffled order, large enough for a projector.
2. The teacher drags them into the order the class agrees on.
3. "Check" shows the list and the map together: the right order, the class's order, a ✓ or ✗ per place and the score.
4. "Next" moves to the next question. At the end a summary of all scores appears.

Nothing is sent to the server.

### Teacher guide (my call)

A short section in `web/guide/index.html`, with button names matching the app.

## Left to the builder

- **Picking the mode:** where exactly the mode choice sits in the create flow. When the teacher picks the game, they
  choose phones or big screen. Big screen goes straight to the setup and the screen page, without a session name, as
  `screenGames` does today. Phones goes through the usual name → setup → session.
- **Drag-to-order widget:** probably `ReorderableListView`. Big touch targets on phones.
- **Answer map drawing:** reuse the duel's map painting (`DuelMap`, `DuelShape`) where possible.
- **Tests:**
  - centroid, including the antimeridian case;
  - gap rule;
  - picker;
  - pair score;
  - Worker validation and `studentView`, with no `order` leak;
  - widget tests for the student, teacher and screen pages.
- **Migration:** whether a D1 migration is needed at all. Most likely not, if the game fits the existing tables like
  other modules.
