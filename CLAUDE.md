# GeoClass: notes for Claude Code

Classroom geography games: Flutter app (`lib/`), Cloudflare Worker with D1 and R2 (`worker/`), live at https://geoclass.qgis.ge. The VR client is a Unity project in `vr/`.

## Documents to read first

- `docs/SEO_PROGRESS.md`: everything done for search engines, what is checked, and what is planned. Read it before touching `web/index.html`, `web/about/`, `web/en/`, `web/robots.txt`, `web/sitemap.xml`, `web/og.png`, the Google verification file, or the Worker's `serveVerification`.
- `docs/geoclass-vr-architecture.md`: the VR plan.
- `docs/play-store.md`: the Play listing text and publishing steps.

## SEO: current decision (2026-12-10)

- **Phase 3 is paused.** No per-game SEO pages or other new SEO pages until the 18 games are finished and the owner says to start. This avoids doing the pages twice.
- **Do not change or delete the existing SEO setup** listed in `docs/SEO_PROGRESS.md` (section 7). Above all, keep `web/googlee9bf269743e956ca.html` and the `"/google*"` entry in `worker/wrangler.jsonc`: without them the site loses its Google Search Console verification.
- The only expected edit: when a game is added, removed or renamed, update the game list on both About pages and the `lastmod` dates in `web/sitemap.xml`.

- Exception (owner, 2026-12-17): the teacher guide, `web/guide/index.html` (Georgian), was written ahead of the rest. Keep its button names the same as the app's.

## Checks

- Flutter: `flutter analyze` and `flutter test` from the repository root.
- Worker: `npm run check`, `npm test` and `npm run check:migration` in `worker/`.
- Web build: `flutter build web --release --no-web-resources-cdn --no-wasm-dry-run --base-href /`, then `npx wrangler deploy` in `worker/` (deploy only with the owner's approval).
