# Development and deployment

How GeoClass is built, run, tested and published. What the app is: [README](../README.md).

## How it fits together

```
Flutter app ──HTTP──> Cloudflare Worker (worker/) ──> D1 (SQLite): sessions, answers, teachers
                                                  ├─> R2: terrain areas, satellite frames, 112 photos
                                                  └─> Durable Object: the map duel's phone and big screen
```

The same Worker also serves the web build, so the app and `/api` share one origin. A newer game is one module in `lib/games/` and one in `worker/src/games/`; the older ones are handled in the pages and in `worker/src/index.ts`. The VR client in `vr/` is a separate Unity project, see [vr/README.md](../vr/README.md).

| Decision | Why |
|---|---|
| A **session** is the only grouping | One teacher, one list. A new class gets a new session and old ones stay. |
| **Teacher key** instead of a password | Free Workers allow 10 ms CPU per request, too little for slow password hashing. A long random key is safe with plain SHA-256. |
| **Owner and teachers** | The owner's key (the `TEACHER_KEY_HASH` secret) can do everything. In Settings → Teachers the owner adds a teacher with a validity in days, months or years (at most 5 years); the app shows the new key once, with a message to send in Georgian and English, or sends it by email, and the server keeps only its hash. A teacher can also ask for a key in the app; the owner approves or refuses. A teacher sees, backs up and restores only their own sessions, and can't restore into someone else's. The owner sees every session, with the teacher's name, and can revoke a key, give it back or change its validity. |
| **Only the QR token's hash** is stored | A leaked database doesn't reveal working links. The token itself stays on the teacher's device. Showing the QR on another device means creating a new one, which cancels the old one. |
| **Polling every 3 seconds** instead of WebSockets | Works the same on all platforms. An unchanged session costs one row read. Polling slows after 10 idle minutes and stops in a hidden tab. |
| **All writes go through the Worker** | Students can't read each other's answers. Answers are validated on the server, and unknown fields are dropped. |
| **One answer per student** | Sending again replaces the earlier answer. A retry with the same submission id stores nothing new. |

## Run locally

Needs Flutter and Node.js.

```bash
flutter pub get
flutter build web --release --no-web-resources-cdn --no-wasm-dry-run --base-href /
cd worker
npm install
npm run key
```

`npm run key` prints a teacher key and its hash. Keep the key in a password manager: the server keeps only its hash and never gives out any part of it. After 10 wrong keys in a minute from one address, every teacher call from that address gets 429 until the minute is over, even with the right key; the count is kept in the `auth_failures` table as a keyed hash of the address and deleted after a day. Put the hash in `worker/.dev.vars`:

```
TEACHER_KEY_HASH=<hash>
```

Then create the local database and start the server:

```bash
npm run db:local
npm run dev
```

Open http://localhost:8787 and enter the teacher key. Phones on the same network need the computer's address, and offline mode needs HTTPS.

## Tests

```bash
flutter analyze
flutter test
cd worker && npm run check && npm test && npm run check:migration
```

GitHub runs the same checks on every pull request and every push to `main` (`.github/workflows/`).

## Deploy to Cloudflare

```bash
cd worker
npx wrangler d1 create geoclass
npx wrangler r2 bucket create geoclass-areas
```

Put the printed id into `database_id` in `wrangler.jsonc`, then:

```bash
npx wrangler d1 migrations apply geoclass --remote
npx wrangler secret put TEACHER_KEY_HASH
flutter build web --release --no-web-resources-cdn --no-wasm-dry-run --base-href /
npx wrangler deploy
```

Run the `flutter build` line from the repository root. The migrations in `worker/migrations` (0001 to 0009 the first nine games, 0010 the sign-in limit, 0011 teacher accounts, 0012 the tables for the newer games, 0013 templates, 0014 and 0015 the owner's statistics, 0016 key requests); before applying a new one to the live database, keep a copy with `npx wrangler d1 export geoclass --remote --output <file>.sql`. Native apps use `https://geoclass.qgis.ge` unless built with `--dart-define=API_BASE=<url>`.

The terrain games and the satellite time-lapse stay empty until their packages are built (`tool/areas/`, `tool/timelapse/`) and uploaded to the R2 bucket. Letters to teachers need the owner's one-time Gmail setup, [gmail-setup.md](gmail-setup.md) (in Georgian); without it everything else works.

### Resource page

Settings → Resources (owner only) shows today's use against Cloudflare's free daily limits, storage, 30 days of requests and today's classes (`GET /api/usage`, `worker/src/usage.ts`; numbers are kept for 5 minutes). A second tab has the statistics: sessions, students and answers by teacher and by game (`GET /api/stats`, `worker/src/stats.ts`). Only counts are kept after a session is deleted, no student data. Classes and storage need nothing more. Request and row counts come from Cloudflare's analytics and need two optional secrets: an account API token with only **Account Analytics: Read**, and the account id.

```bash
npx wrangler secret put CF_ANALYTICS_TOKEN
npx wrangler secret put CF_ACCOUNT_ID
```

## Rebuilding the place data

`assets/places.txt` comes from [GeoNames](https://www.geonames.org/) dumps `cities15000` and `GE`:

```bash
node tool/build_places.mjs cities15000.txt GE.txt
```
