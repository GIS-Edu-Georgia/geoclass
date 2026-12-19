# Owner's usage statistics: design

Owner's request (2026-12-19): statistics on the owner's resources page, covering which teachers use GeoClass most, which games, and so on. The owner chose **both**: a live view of what the database still holds (the last 6 months), and long-term totals kept after sessions are deleted.

## What the owner sees

A **Statistics** tab on the resources page (Settings → Resources, owner only). Teachers never see it.

- **Period:** 7, 30 or 180 days, a year, or all time.
- **Totals:** sessions, students and answers. Students are counted per session: the same child in two sessions counts twice. GeoClass can't tell people apart across sessions, and must not.
- **Teachers:** a ranking by sessions. Each row shows the name (the owner's own sessions as "owner"; a teacher whose record has been deleted as "deleted teacher"), sessions, students, answers, the last session date and the 3 most used games.
- **Games:** a ranking by sessions, with students, answers and how many teachers used each game. Games nobody has played are listed with 0.
- **Weekly chart:** sessions per week.
- A note that big-screen modes (the order game on the screen, the local duel) send nothing, so they are not counted.

## How the numbers are kept

- **Live part:** sessions still in the database, from `sessions`, `responses`, `attempts` and `participants`, counted per session.
- **Long-term part:** a new table `usage_totals`, one row per day (the session's creation day, UTC), teacher id (empty for the owner) and game. Each row holds the counts of sessions, students and answers. A session's counts are added there **when it is deleted**: by the nightly 6-month cleanup, or by the teacher with delete or bulk delete. The live part and the totals never overlap, so nothing is counted twice. A second table, `counted_sessions`, keeps only the random ids of sessions already counted. A session restored from a backup is then left out of the live count, and if it is deleted again it isn't added again (a teacher can't pad their numbers with backup, delete, restore).
- Both parts are filtered by the session's creation day (UTC), so a session at the edge of the period counts the same before and after it is deleted. Restore accepts only a whole-second creation time between 1970 and a day from now.
- **No student data is kept**, only counts. The teacher id stays in the totals; a teacher's name lives only in `teachers` and goes when that record is deleted. Their totals then show as "deleted teacher".
- **Privacy page:** one sentence in Georgian and English saying that daily counts per teacher and game are kept without any student data.
- **Migration** `0014_usage_totals.sql` only adds two tables. Take a D1 export before applying it remotely, with the owner's approval.

## Known limits (accepted)

- Clearing a session's answers (keeping the session) reduces its answer count. The answers are gone, so they are gone from the stats too.
- Activity before this ships survives only for sessions not yet deleted.

## Approaches considered

1. **Roll up when a session is deleted (chosen):** exact, with no double counting and no extra nightly work beyond the cleanup itself.
2. **Roll up every night by day:** answers can come in days after a session starts, so yesterday's totals would be wrong unless recomputed. Rejected.
3. **Keep all sessions forever:** breaks the 6-month promise on the privacy page. Rejected.

## Checks

- Worker tests:
  - `GET /api/stats` is owner only;
  - totals, teacher and game rankings on seeded data;
  - the period filter;
  - deletion (nightly, single, bulk) moves counts into `usage_totals`, and the stats stay the same before and after;
  - deleted teachers show without a name.
- App: widget tests for the tab, with a fake loader.
- Local browser check.
