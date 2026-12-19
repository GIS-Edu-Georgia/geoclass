# Order game Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add the game `order` ("დაალაგე რიგზე" / "Put in order"). Students order 4–6 places by direction, either on
their phones through a session or as a class on the big screen.

**Architecture:**
- **Server:** a Worker GameModule `order` checks the settings, hides the right order from students and scores pairs.
- **App, shared core:** a pure-Dart core (`lib/order/order.dart`) works out reference points, picks questions under
  the gap rule and computes scores and class positions. Both modes share it, along with one answer widget (list + map).
- **App, modes:** phones mode is a normal session module. Big-screen mode is a page without a session, opened from
  the create page like the duel.

**Tech Stack:** Flutter (Dart), Cloudflare Worker (TypeScript, vitest), existing assets `world.json`, `ge_units.json`.

**Spec:** `docs/superpowers/specs/2026-12-19-order-game-design.md`

## Global Constraints

- **Game id:** `order`. Titles: ka "დაალაგე რიგზე", en "Put in order".
- **Settings:**
  - maps: `world`, `Europe`, `Asia`, `Africa`, `North America`, `South America`, `Oceania`, `ge_regions`,
    `ge_municipalities`;
  - directions: `ns`, `sn`, `we`, `ew`;
  - places per question: 4, 5 or 6;
  - questions: 1–10, default 5.
- **Minimum gap** in the direction: world or continent 3°, `ge_regions` 0.15°, `ge_municipalities` 0.08°.
- **Small countries:** under 25,000 km² are left out unless "every country" is chosen (the duel's `duelSmallCountry`).
- **180° line:** countries whose main part crosses it are left out of `we`/`ew` questions.
- **Score:** `round(100 × right pairs / all pairs)`.
- **Answers:** `answers: 'first'`.
- **What students see:** their score only. The right order never reaches a student device: it is not in
  `studentView` and not in `feedback`.
- **Territories:** no code, test, filter or note names any territory. Abkhazia and the Tskhinvali Region are plain
  data like the rest.
- **No new dependencies.** Format only new Dart files, with `dart format -l 120`. Never format `lib/l10n.dart`,
  `lib/games/registry.dart`, `lib/sessions/create_session_page.dart` (check before formatting) or the other
  hand-formatted files.
- **Commits:** no commit, push or deploy without the owner's approval. Commit steps below are local only and run
  when the owner says.

## Review Focus

1. **Answer to an unknown round, or an order missing or repeating ids:** a 400, with nothing stored. (Task 1 test)
2. **A map too small for the chosen count** (Oceania with 6, size rule on): that count is disabled in the setup, and
   the picker never returns a question that breaks the gap. (Task 2 test)
3. **A municipality made of several parts, and a country across the 180° line:** the reference point lies on the main
   part, not in the sea between parts or at longitude 0. (Task 2 test)
4. **A student who has not answered every question:** class positions count only those who answered that question.
   A question nobody answered shows the right order with no class marks. (Task 2 test)
5. **Swapping a place in the setup:** only candidates that keep the gap are offered, and the right order is computed
   again. (Task 3 test)

---

### Task 1: Worker module `order`

**Files:**
- Create: `worker/src/games/order.ts`
- Modify: `worker/src/games/registry.ts` (import, add `order` to the list)
- Test: `worker/test/order.test.ts`

**Interfaces:**
- Produces:
  - settings JSON `{ map: string, direction: 'ns'|'sn'|'we'|'ew', questions: { items: {id,ka,en}[], order: string[] }[] }`;
  - `studentView` → `{ map, direction, questions: { items: {id,ka,en}[] }[] }`, each question's items shuffled with a
    seeded shuffle from the session id, so a reload gives the same order;
  - answer `{ order: string[] }` with `round`;
  - `feedback` → `{ score }`.

- [ ] **Step 1: Write the failing tests** in `worker/test/order.test.ts`, following the style of the existing module
  tests (direct calls on the module, plus one through `create`/`join`/`submit` like the others):
  - `settings` accepts a valid 2-question body and refuses, with `HttpError` 400, each of: unknown map, unknown
    direction, 3 or 7 items, 11 questions, an `order` that is not a permutation of `items`, a duplicate item id, a
    name over 80 characters.
  - `studentView` output contains no `order` key anywhere (`JSON.stringify(view).includes('"order"') === false`), keeps
    the same item set, and is the same for two calls with the same session id.
  - `score`: right order 100, fully reversed 0, `[b,a,c,d]` against `[a,b,c,d]` gives 83 (5 of 6 pairs).
  - `validateAnswer` refuses a missing id, a repeated id and an unknown id, and `score` refuses round 2 of a
    2-question session.
  - `feedback` returns only `score`.
  - Through submit, a second answer to the same round gets the first answer's result.
- [ ] **Step 2:** run `npm test -- order` in `worker/`. Expected: FAIL (module missing).
- [ ] **Step 3: Implement `export const order: GameModule<OrderSettings>`** with `timed: false`, `answers: 'first'`.
  `restoreSettings` runs the same checks as `settings`. Register it in `registry.ts`.
- [ ] **Step 4:** run `npm test`, `npm run check` and `npm run check:migration`. Expected: all pass, no migration needed.

### Task 2: Dart core `lib/order/order.dart`

**Files:**
- Create: `lib/order/order.dart`
- Test: `test/order_test.dart`

**Interfaces:**
- Consumes: `DuelShape`, `loadDuelWorld`, `duelWorldMaps`, `duelGeorgiaMaps`, `duelSmallCountry` from
  `lib/duel/duel.dart`; `GeoUnits`, `loadGeoUnits` from `lib/puzzle.dart`.
- Produces:
  - `const orderDirections = ['ns','sn','we','ew']`, `const orderCounts = [4,5,6]`, `double orderGap(String map)`.
  - `class OrderPlace { final String id, ka, en; final Offset point; /* lon, lat */ final bool crosses180; String name(String lang); }`
  - `Offset referencePoint(List<List<Offset>> rings)`: the area centroid of the main parts (biggest ring and rings ≥ ¼
    of it). Longitudes are unwrapped when a ring spans more than 180°, and the result is normalised to −180..180.
  - `bool crossesAntimeridian(List<List<Offset>> rings)`.
  - `Future<List<OrderPlace>> orderPlaces(String map, {bool small = false})`, plus a pure
    `List<OrderPlace> orderPlacesOf(String map, List<DuelShape> world, GeoUnits units, {bool small = false})`. World
    shapes need their rings, so this task adds `final List<List<Offset>> rings` to `DuelShape`, set in its factory,
    leaving everything else unchanged.
  - `double orderKey(OrderPlace p, String direction)`: sorting key, ascending equals the right order (`ns` → −lat,
    `sn` → lat, `we` → lon, `ew` → −lon).
  - `class OrderQuestion { final List<OrderPlace> items; List<String> rightOrder(String direction); }`
  - `List<OrderQuestion> pickQuestions(List<OrderPlace> places, String direction, int count, int questions, Random random)`:
    the gap holds inside each question, `crosses180` places are skipped for `we`/`ew`, places not yet used are
    preferred, and the result may be shorter if impossible.
  - `int maxCount(List<OrderPlace> places, String direction, String map)`: the largest count one question can have
    under the gap. The setup disables counts above it.
  - `List<OrderPlace> swapCandidates(OrderQuestion q, int index, List<OrderPlace> places, String direction, String map)`.
  - `int pairScore(List<String> answer, List<String> right)`.
  - `Map<String, int> classPositions(List<List<String>> answers)`: id → rounded mean 1-based position; empty input
    gives an empty map.
  - `Map<String, dynamic> orderSettings(String map, String direction, List<OrderQuestion> qs)`: Task 1's JSON.

- [ ] **Step 1: Write the failing tests** in `test/order_test.dart`:
  - **referencePoint:** a square at lon 10..12, lat 40..42 gives (11, 41). A big square plus a tiny far square still
    gives the big one's centre. A ring from lon 179 to −179 gives |lon| ≥ 179, and `crossesAntimeridian` is true for
    it.
  - **orderKey and rightOrder:** for three made-up places, each of the four directions.
  - **pairScore:** 100, 0, 83, as in Task 1.
  - **pickQuestions** on the real `ge_regions` (load the assets in the test as `test/puzzle_test.dart` does):
    5 questions of 5 places; every pair within a question is ≥ 0.15° apart in latitude for `ns`; no id repeats inside
    a question.
  - **pickQuestions on Oceania** with 6 and the size rule on returns no question that breaks the gap, and
    `maxCount < 6`.
  - **`we` on `world`** never includes a `crosses180` place.
  - **classPositions:** `[[a,b,c],[b,a,c]]` gives a→2 (1.5 rounded up), b→2, c→3, and empty input gives `{}`.
  - **A real multi-part municipality** gives a point inside its own outline (use `insideRings` from `puzzle.dart`).
- [ ] **Step 2:** run `flutter test test/order_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement**, and add the `rings` field to `DuelShape`.
- [ ] **Step 4:** run `flutter test test/order_test.dart test/duel_test.dart` (or whichever duel tests exist) and
  `flutter analyze`. Expected: pass, no issues.

### Task 3: Setup page, mode choice, module registration

**Files:**
- Create: `lib/order/order_setup_page.dart`, `lib/games/order.dart`
- Modify:
  - `lib/games/registry.dart`: add `OrderGame()` to the list and `'order'` to `_order` after `'puzzle'`;
  - `lib/sessions/create_session_page.dart`: in `_pick`, for `'order'`, show a dialog with "მოსწავლეები ტელეფონით" /
    "კლასი დიდ ეკრანზე". Big screen pushes `OrderSetupPage(screen: true)` and returns, as `screenGames` does. Phones
    continues the normal flow;
  - `lib/l10n.dart`: ka and en keys `game_order`, `order_*`.
- Test: `test/order_setup_test.dart`

**Interfaces:**
- Consumes: Task 2.
- Produces:
  - `OrderSetupPage({required S s, required String lang, required bool screen})`. With `screen: false` it pops a
    `Map<String,dynamic>` (Task 1's settings). With `screen: true` it pushes `OrderScreenPage` (Task 5) with
    `(map, direction, List<OrderQuestion>)`.
  - `class OrderGame extends GameModule` with `id 'order'`, `Icons.swap_vert`, `hasSetup true`.

- [ ] **Step 1: Write failing widget tests:**
  - the setup shows maps, directions, counts and questions with defaults `world`, `ns`, 5, 5;
  - choosing Oceania disables count 6;
  - "every country" changes the place list;
  - the swap button on a place offers only `swapCandidates` and updates the list;
  - "Create" pops settings whose `order` matches `rightOrder`;
  - the create page shows the mode dialog for `order`.
- [ ] **Step 2:** run them. Expected: FAIL.
- [ ] **Step 3: Implement.** The setup lists each question's places as chips, each with a swap icon, and has a
  "new places" button that re-runs `pickQuestions`.
- [ ] **Step 4:** run `flutter test` and `flutter analyze`. Expected: pass.

### Task 4: Answer view (list + map) and student play

**Files:**
- Create: `lib/order/order_answer.dart`, `lib/order/order_play.dart`
- Test: `test/order_play_test.dart`

**Interfaces:**
- Consumes: Task 2, `DuelMap`/`DuelShape` painting from `lib/duel/duel_map.dart`, `SubmissionQueue` as in
  `lib/timelapse/timelapse_play.dart`, `PlayContext`.
- Produces:
  - `OrderAnswerView({required String map, required String direction, required List<OrderPlace> items, required List<String> right, Map<String,int>? classPos, List<String>? student, required S s, required String lang})`:
    - list and map side by side when width ≥ 720, the map above the list otherwise;
    - **map:** the places numbered in the right order, a dot at each `point`. World maps draw the equator and the
      Greenwich meridian; Georgia maps draw a line of latitude (`ns`/`sn`) or longitude (`we`/`ew`) through each dot.
      Where there is a class or student position, the place is green when it matches the right position and orange
      when not, labelled "კლასი: 3 (სწორი: 2)";
    - **list:** the right order with the class position and ✓/✗.
  - `OrderPlay({required PlayContext ctx})`: one question at a time with a `ReorderableListView` of names (large
    tiles), "Send", then the score only, then "Next". Submits `{answer: {order}, round, lat: 0, lon: 0}`. Questions
    already answered show their stored score.

- [ ] **Step 1: Write failing widget tests:**
  - dragging the first tile to the end and sending submits the reordered ids for round 0;
  - after the reply only the score is shown, and no place number or "სწორი" text appears;
  - `OrderAnswerView` at width 1000 shows the list and map side by side, at 400 stacked;
  - with `classPos` the right/wrong marks match.
- [ ] **Step 2:** run them. Expected: FAIL.
- [ ] **Step 3: Implement**, and add `play` to `OrderGame`.
- [ ] **Step 4:** run `flutter test` and `flutter analyze`. Expected: pass.

### Task 5: Teacher session page and big-screen page

**Files:**
- Create: `lib/order/order_session_page.dart`, `lib/order/order_screen_page.dart`
- Test: `test/order_session_test.dart`

**Interfaces:**
- Consumes: `SessionPageBase`/`SessionPageState` from `lib/session_base.dart`, as `TimelapseSessionPage` uses them;
  Task 2 and Task 4.
- Produces:
  - `OrderSessionPage(settings, session, showQrOnOpen)`, the usual QR, pause and close controls. It shows:
    - per question: how many answered and the average score, with a "Show answer" button that opens
      `OrderAnswerView` with `classPositions` of that question's answers;
    - a student dropdown in the answer view: picking a student passes their order as `student`;
    - per student: the total.
  - `OrderScreenPage({required String map, required String direction, required List<OrderQuestion> questions, required S s, required String lang})`:
    1. shuffled names in a large `ReorderableListView`;
    2. "Check" shows `OrderAnswerView` with the dragged order as `classPos`, plus the score;
    3. "Next" moves on, and the end shows a summary of the scores.
    
    No `Api` is used.

- [ ] **Step 1: Write failing widget tests:**
  - the session page with two fake responses shows the averages and totals, and "Show answer" renders the answer
    view with class marks;
  - the screen page goes shuffled → Check → answer view → Next → summary, without network.
- [ ] **Step 2:** run them. Expected: FAIL.
- [ ] **Step 3: Implement**, and add `teacherSession` to `OrderGame`.
- [ ] **Step 4:** run `flutter test` and `flutter analyze`. Expected: pass.

### Task 6: Records and final checks

**Files:**
- Modify:
  - `web/about/index.html` and `web/en/about/index.html`: one `<dt>/<dd>` for the game, after the time-lapse entry
    (add the missing ka time-lapse line only if it is truly missing; check first);
  - `web/sitemap.xml`: `lastmod` of both About pages and the guide set to the deploy date;
  - `web/guide/index.html`: a short section on both modes, with button names exactly as in the app;
  - `docs/SEO_PROGRESS.md`, `CLAUDE.md`, `conference_presentation/presentation_sources.md`: "18 games" becomes 19
    only in the living docs (`CLAUDE.md`, `SEO_PROGRESS.md`). The conference file stays as delivered.

- [ ] **Step 1:** make the edits.
- [ ] **Step 2:** run `flutter analyze`, `flutter test`, and in `worker/` `npm run check`, `npm test` and
  `npm run check:migration`. Expected: everything passes.
- [ ] **Step 3: Local check in the browser:**
  - build the web app and run the local preview with the local teacher key only;
  - create a phones session and play it as a student in a second tab;
  - open the big-screen mode;
  - take a screenshot at phone width and at desktop width.
- [ ] **Step 4:** report to the owner and ask before commit, push and deploy.
