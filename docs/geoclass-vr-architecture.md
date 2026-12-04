# GeoClass VR for Meta Quest 3: architecture and terrain pilot

Status: architecture audit and plan only (2026-12-02). Nothing here is built yet. The Flutter app, the Worker and the
Play testing track are unchanged by this document.

Contents:

1. [The GeoClass we have](#1-the-geoclass-we-have)
2. [Recommended VR architecture](#2-recommended-vr-architecture)
3. [Who does what: Flutter, Unity, OpenXR, backend](#3-who-does-what-flutter-unity-openxr-backend)
4. [Joining a session from the headset](#4-joining-a-session-from-the-headset)
5. [Terrain rendering](#5-terrain-rendering)
6. [Geospatial data and formats](#6-geospatial-data-and-formats)
7. [Quest 3 performance](#7-quest-3-performance)
8. [Interaction and classroom UX](#8-interaction-and-classroom-ux)
9. [Privacy and security](#9-privacy-and-security)
10. [Dependencies and development environment](#10-dependencies-and-development-environment)
11. [Testing](#11-testing)
12. [Risks and open questions](#12-risks-and-open-questions)
13. [Phases and estimates](#13-phases-and-estimates)
14. [The first terrain pilot, step by step](#14-the-first-terrain-pilot-step-by-step)
15. [Proposed Unity project structure](#15-proposed-unity-project-structure)

---

## 1. The GeoClass we have

Checked against the source on `main` (a3ce8e8), not against the README.

```mermaid
flowchart LR
  T[Teacher: Flutter app<br/>web / Android / desktop] -- "Bearer teacher key<br/>/api/sessions, /responses" --> W
  S[Student: Flutter app or browser] -- "token from QR<br/>/api/join, /api/submit" --> W
  W[Cloudflare Worker<br/>worker/src/index.ts] --> D1[(D1: sessions, responses)]
  W --> R2[(R2 'AREAS': DEM packages<br/>/areas/...)]
  W --> A[Static web build<br/>same origin]
```

**Sessions and tokens** (`worker/src/index.ts`):

- A teacher (bearer key, only its SHA-256 is stored) creates a session with `POST /api/sessions` `{name, game, ...game settings}`. The response carries a random **token**: 32 bytes, base64url, 43 characters (`randomToken()`). The server stores only `sha256(token)` (`token_hash`), so it can never show the token again; the teacher's device keeps it and draws the QR code `https://geoclass.qgis.ge/#/join/<token>`.
- Students are anonymous. `POST /api/join {token}` returns `{name, game, status, settings, now}`, where `settings` is the game's **student view** (no answers). `POST /api/submit {token, submissionId, participantId, answer, lat, lon, round}` stores an answer.
  - `submissionId` is an idempotency key made on the device: a retry returns `duplicate: true` and the stored result.
  - `participantId` is a random id per session made on the device (`lib/queue.dart`), checked by `ID_RE = /^[A-Za-z0-9_-]{8,64}$/`.
  - Submits are rate-limited per IP (`SUBMIT_LIMIT`: 600 a minute), bodies are capped at 8 KB, a session at 2000 respondents.
- The teacher polls `GET /api/sessions/:id/responses?rev=` every 3 s (`lib/session_base.dart`); an unchanged session costs one row read.
- Sessions and answers are deleted after 6 months (`worker/src/retention.ts`).

**Game modules.** New games plug into the Worker as a `GameModule` (`worker/src/games/types.ts`):

- each module has `settings`, `studentView`, `validateAnswer`, `score`, `feedback` and `restoreSettings`;
- scoring always happens on the server, and the right answers never reach the student before answering;
- since migration `0012_v2.sql` the `sessions.game` column has no CHECK constraint: the registry (`worker/src/games/registry.ts`) is the only guard.

Terrain games already exist this way: `profile`, `slope`, `viewshed`, `watershed`, `hydro`, `least_cost`.

**Terrain data already served** (`worker/src/areas.ts`, `tool/areas/build_area.py`):

| File | Content |
|---|---|
| `/areas/catalog.json` | list of areas: id, version, names (ka/en), bbox, min/max height |
| `/areas/<id>/<v>/area.json` | UTM 38N (EPSG:32638) bounds, 30 m cells, width/height, sha256, source, licence, required attribution |
| `/areas/<id>/<v>/dem.u16.gz` | heights, UInt16 LE, 0.1 m steps, rows north→south, 65535 = no data |
| `/areas/<id>/<v>/flow.u8.gz` | D8 flow direction per cell (GRASS `r.watershed -s`), 255 = leaves area |

Three areas are live: `kazbegi` (604×448 cells, 1374–5021 m), `kutaisi-rioni`, `mestia`. The source is the Copernicus DEM GLO-30. Versioned files are immutable and cached for a year, and they are public (`Access-Control-Allow-Origin: *`).

**What this means for VR.** Everything a terrain module needs already exists on the server:

- small, checksummed height grids with a licence trail;
- flow directions, from which rivers and valleys can be derived;
- a module pattern for server-scored answers that carry a map position (`lat`, `lon`).

The VR client can be another client of the same API.

**Findings while auditing** (not fixed here, as this task changes no code):

- The README's "Data and credits" section does not list the Copernicus DEM attribution. The app does show it, in `lib/terrain/map_workspace.dart`, from `area.json`.
- The student token is long (43 characters). That is fine in a QR code and unusable on a VR keyboard: see section 4.

---

## 2. Recommended VR architecture

### Options compared

| | A. Standalone Unity VR app | B. Unity VR module on the GeoClass backend | C. Hybrid: Flutter stays primary, Unity is the separate VR client |
|---|---|---|---|
| What it is | Own content, no server, no sessions | A Unity app that joins GeoClass sessions through the API | Same as B, plus a clear rule about which client owns which job: the teacher's work stays in Flutter |
| Classroom value | Exploration only; the teacher sees nothing | Results reach the teacher | Results reach the teacher's existing dashboard; one session can mix VR, phones and browsers |
| Backend work | None | One game module, a join code | Same as B |
| Flutter work | None | None at first, or a duplicate teacher UI in Unity | A small teacher page for the new game, in the existing app |
| Cost | Lowest (~6–8 weeks) | Medium | Medium (~10–16 weeks, see section 13) |
| Risks | Becomes a dead end; duplicates data handling; no assessment | Teams are tempted to rebuild teacher features in VR | Two codebases to keep in step (API contract) |
| Maintainability | Good alone, isolated from GeoClass | Fair | **Best**: each client does what it is good at |

Embedding Unity *inside* the Flutter app (`flutter_unity_widget` / Unity as a Library) was also considered and rejected:

- Quest apps must be OpenXR activities with VR launch categories, which conflicts with the Flutter Android app's manifest and Play track.
- The phone build would carry ~50+ MB of Unity runtime for a feature phones can't use.
- That plugin is community-maintained and lags Unity versions.

### Recommendation: C

- The **Flutter app stays the only teacher tool**: it creates sessions, shows the join code and QR code, runs the dashboard, and handles backup/restore.
- A **separate Unity/OpenXR app for Quest 3** is purely a *student* client. It uses the existing student endpoints (`join`, `submit`, `nickname`) and the existing `/areas/` files.
- The **backend gets one new game module** (`terrain3d`) and one small, isolated join-code feature. Nothing about the existing validation changes.

The pilot is built in an order that keeps risk low:

1. offline exploration first;
2. then tasks;
3. then the backend link.

```mermaid
flowchart TB
  subgraph Teacher["Teacher (Flutter, existing app)"]
    TC[Create session: game terrain3d,<br/>area + tasks] --> TQ[Show QR + VR join code]
    TD[Dashboard: picks on map,<br/>scores, VR and phone together]
  end
  subgraph Server["Cloudflare Worker (existing)"]
    API["/api/join, /api/submit (existing)"]
    JC["/api/vr-code (new, small)"]
    MOD[terrain3d GameModule: new]
    AREAS["/areas/ (existing)"]
  end
  subgraph Quest["Meta Quest 3 (Unity, new)"]
    VJ[Enter 8-char code] --> VE[Terrain explorer + tasks]
    VE --> VQ[Answer queue]
  end
  subgraph Phone["Phone / browser students (Flutter, existing)"]
    PJ[Scan QR] --> PP[2D version of the same tasks]
  end
  TQ -. code .-> VJ
  VJ --> JC
  VE --> AREAS
  VQ --> API
  PP --> API
  API --> MOD
  TD --> API
```

---

## 3. Who does what: Flutter, Unity, OpenXR, backend

| Piece | Responsibility | Not its job |
|---|---|---|
| **Flutter app** (existing) | Teacher sign-in, session creation for `terrain3d` (pick area, choose tasks), QR + VR code display, live results, export, backup. Later: a 2D student version of the same tasks for phones/web (`map_workspace.dart`, hillshade, the existing DEM loader) | Anything in the headset |
| **Unity app** (new, C#) | Area loading and checks, mesh building, contour and river display, labels, task flow, answer queue, localisation ka/en, comfort settings | Teacher features, accounts, storing student data beyond the queue |
| **OpenXR** (runtime on Quest) | Head and controller pose, frame submission, foveation, refresh rate | Game logic |
| **OpenXR Plug-in, Meta Quest features** | Quest support (manifest entries, supported-device list), Touch and Touch Plus controller profiles, fixed foveation. The separate *Unity OpenXR: Meta* package is **not used** (see section 10). **Not used either:** passthrough camera, anchors, Meta Platform SDK | |
| **XR Interaction Toolkit** | Ray interactors, teleport anchors, snap turn, UI on world-space canvases | |
| **Worker** | Join-code exchange, `terrain3d` module: validates and scores answers, never sends the right answers before answering | Rendering; anything VR-specific beyond the code |
| **R2 `/areas/`** | The same DEM and flow files for phones, web and VR | |

What cannot be reused from Flutter directly:

- No Dart code: `lib/terrain/elevation.dart`, `watershed.dart` and `coords.dart` (UTM via proj4dart) are ported to C#.
- That port must produce the same numbers as the Dart code. The checks are shared JSON fixtures produced from the Dart/GDAL side (section 11).
- The things that *are* reused are the **file formats, the API contract, the scoring on the server and the teacher UI**.

---

## 4. Joining a session from the headset

**The problem.**

- The join token is 43 random characters, the right size for a QR code and far too long to type with a VR keyboard.
- Scanning the teacher's QR inside the headset would need the Quest's passthrough camera API: an extra camera permission, against this project's privacy rules.
- The server cannot show the token again: it only stores its hash.

**Proposal: a short-lived VR join code**, created by the teacher's app, which does know the token.

```mermaid
sequenceDiagram
  participant T as Teacher app (Flutter)
  participant W as Worker
  participant Q as Quest app (Unity)
  T->>W: POST /api/sessions/:id/vr-code {token} (Bearer teacher key)
  W->>W: check owner, check sha256(token) == token_hash
  W->>W: code = 8 chars (no 0/O/1/I), store sha256(code),<br/>token sealed with AES-GCM (Worker secret), expires in 15 min
  W-->>T: {code: "K7QM-4XRP", expiresAt}
  T->>T: show code large next to the QR
  Q->>W: POST /api/vr-code/redeem {code} (rate-limited)
  W-->>Q: {token} (code may be redeemed by many headsets until it expires)
  Q->>W: POST /api/join {token}  (existing, unchanged)
  Q->>W: POST /api/submit {token, submissionId, participantId, ...} (unchanged)
```

Why this shape:

- `join` and `submit` are **unchanged**, so no existing validation or scoring is touched. The headset becomes an ordinary token holder, exactly like a phone that scanned the QR.
- The code is short-lived (15 min) and hashed at rest. The token is stored only sealed with a Worker secret, and only until the code expires; the nightly cron deletes expired rows.
  - An 8-character code from a 32-symbol alphabet has 32⁸ ≈ 1.1 × 10¹² values.
  - With a dedicated rate limit (for example 30 tries a minute per IP), guessing is impractical.
- The teacher can revoke everything with the existing "new QR" action, which replaces `token_hash`: the redeemed token stops working.

Alternatives considered:

| Option | Why not (for now) |
|---|---|
| Type the 43-char token | Unusable in VR |
| Passthrough-camera QR scan | Extra camera permission, Meta-specific API, privacy review; against the brief |
| Open the link in the Quest browser and hand it to the app | Android App Links on Horizon OS are not something to rely on in a classroom; still a long URL to type |
| A per-headset "seat" credential accepted by `submit` | Changes `submit`'s auth path; more to review |
| Teacher pairs headsets over the local network | Needs LAN discovery and firewall-friendly classrooms; more complex than a code |

**Identity in the headset.**

- Each join creates a new random `participantId`, kept only in memory and the answer queue for that session. Headsets are shared between students and classes, so ids must not carry over.
- The existing `POST /api/nickname` gives the random nickname shown on leaderboards.
- No name, account or device id is sent. The app makes no use of the Meta account signed in on the headset.

---

## 5. Terrain rendering

**Decision: a custom mesh built at load time from `dem.u16`, not Unity Terrain and not a streaming globe.**

| Approach | Verdict |
|---|---|
| **Custom mesh from the existing grid** | ✅ Exact same heights as the phone games; any size; full control of vertex count, LOD and shaders; no extra data |
| Unity Terrain component | Needs a square power-of-two-plus-one heightmap (our grids are 604×448 etc.), resampling changes heights the server scores against; its shaders and detail systems are heavier than needed on mobile |
| Cesium for Unity (3D Tiles) | Powerful, but streams from Cesium ion (account, network, terms) and is overkill for 20 km areas; offline use is awkward |
| Pre-built meshes (glTF) per area | Fine later for imagery-draped models, but adds a build step and a second source of truth |

How it is built:

1. **Load the area** (from `StreamingAssets` or `/areas/`), check its size and `sha256` against `area.json`, and decode it to metres: `value × 0.1`, with 65535 as no data.
2. **Build chunks.** Split the grid into chunks of 128×128 cells, so 16-bit index buffers stay below 65k vertices. Kazbegi is 604×448 = 270 k cells, i.e. 5×4 chunks.
3. **Make two LODs per chunk:**
   - full resolution, 30 m cells;
   - every second cell, 60 m.

   On the "table" (section 8) the whole area is about 1 m across, so the 60 m level is usually enough, and full resolution is used when "flying in".
4. **Place the mesh in local metres:** x = easting − left, z = northing − bottom, y = height × exaggeration.
   - The exaggeration (1×, 1.5×, 2×, 3×) is a material parameter, so it changes without rebuilding.
   - The UI always says when heights are exaggerated.
5. **Shade it in one URP shader:**
   - hypsometric tint (colour by height, a legend shown on the panel);
   - optional hillshade from vertex normals;
   - **contour lines computed in the shader** from height: `frac(h / interval)` with screen-space derivatives for constant line width. Intervals are 50/100/200 m, with index lines every fifth.

   No contour geometry is generated at all; turning contours on and off is a uniform.
6. **Draw rivers from `flow.u8`:**
   - compute flow accumulation once at load (same algorithm as `lib/terrain/watershed.dart`);
   - cells above a threshold (the same one `watershed.json` records) become polylines, drawn as thin ribbons on the surface.

   Rivers are then *consistent with the terrain by construction*, which is the lesson: water follows valleys.
7. **Labels:**
   - places within the bbox come from `assets/places.txt`, which the app already bundles (GeoNames, CC BY 4.0);
   - peaks come from local maxima, with the height as the label;
   - optionally, a short list of named features per area (in `areas.json` or a new `features.geojson`) curated by the teacher's team.

   Labels are world-space TextMeshPro with Noto Sans Georgian, and they billboard to face the user.

**Coordinates.**

- A picked point is a ray–mesh hit, then grid cell, then UTM easting/northing, then WGS84 lat/lon (a C# port of the transverse Mercator inverse, ~80 lines).
- It is checked against proj4 / `lib/coords.dart` fixtures to millimetres.
- Answers go to the server as `lat`/`lon`, like every other game, so the teacher's map works unchanged.

---

## 6. Geospatial data and formats

| Need | Use | Format | Licence / attribution | Notes |
|---|---|---|---|---|
| Heights | **Copernicus DEM GLO-30** (already in use) | `dem.u16.gz` + `area.json` (existing) | Free use with the attribution string in `area.json` ("produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus…"), shown in-app | 30 m, a DSM (forest and buildings included), EGM2008 heights. Accuracy is ample for valleys and slopes, not for buildings |
| Rivers, valleys | Derived from the DEM (existing `flow.u8.gz`) | `flow.u8.gz` | Same as DEM | No third-party river data needed for the pilot |
| Place names | GeoNames (already bundled) | `assets/places.txt` | CC BY 4.0, credited in README | |
| Named rivers, lakes, ridges | OpenStreetMap, *if* needed | GeoJSON per area, built by a script and reviewed | ODbL: "© OpenStreetMap contributors" in the app; a derived database must stay ODbL | Optional, phase 4+; check each extract |
| Country/region outlines | Natural Earth / existing `ge_units.json` | GeoJSON | Public domain / ODbL (as in README) | For context maps on panels |
| Imagery drape | Not in the pilot. Later: Sentinel-2 (Copernicus, free with attribution) | JPEG/KTX2 texture per area | Copernicus Sentinel data terms | Commercial basemaps (Esri, Google) do not allow offline caching or redistribution |

Format decisions:

- **GeoTIFF stays on the build side** (`tool/areas/build_area.py` uses GDAL). The headset never parses GeoTIFF: the small, checksummed `u16` grid is simpler and faster.
- **Heightmap PNGs** are not used: they lose the 0.1 m scale and the no-data value.
- **GeoJSON** is used for named features, read with a small parser (or `System.Text.Json`, see section 10).
- **Mesh files** (glTF) are only an option for later imagery-draped areas.

Size: a 604×448 area is ~540 KB raw and ~200–300 KB gzipped. Dozens of areas fit in the app for **fully offline** use. Bundled areas are read from `StreamingAssets` and fetched from `/areas/` only when the session names an area or version the app doesn't have, with the same sha256 check.

No dataset is downloaded or added by this document. Each new source gets its licence checked and its attribution added to `area.json`, the app and the README before use.

---

## 7. Quest 3 performance

Target and budgets (from Meta's current guidance; to be confirmed with our own profiling):

| | Target |
|---|---|
| Frame rate | 72 Hz minimum, **stable**; aim for 90 Hz once the scene is profiled (13.8 ms at 72 Hz, 11.1 ms at 90 Hz) |
| Draw calls | < 200 per frame (planned: ~20–40) |
| Triangles | < 1.5 M per frame (planned: < 300 k with LOD) |
| Memory | Quest 3 has 8 GB shared; plan for < 1 GB app use (meshes for one area are a few MB) |
| Load time | < 5 s from code entry to standing at the terrain table |

Techniques:

- **URP**, Forward rendering, single-pass instanced (multiview) stereo, **Vulkan**, MSAA 4×.
- No post-processing, no real-time shadows: the hillshade lives in the shader.
- **Fixed foveated rendering** (Meta XR Foveation feature), with dynamic resolution only if profiling needs it.
- The terrain in at most ~20 chunk meshes, sharing one material (SRP Batcher). Labels use one TMP font atlas. No transparent overdraw except labels and panels.
- **Mesh building off the main thread:** decode and build arrays in a job/thread, then upload with `Mesh.SetVertexBufferData`. A 270 k-cell area builds in well under a second.
- **Thermal and battery:**
  - no constant CPU work (accumulation is computed once);
  - CPU/GPU levels are left to the OS;
  - in a 30-minute test, battery and temperature are checked: a lesson of 15–20 minutes in the headset is the design point.
- **Standalone only**: no PC, no Link. Network access is optional after the join.

---

## 8. Interaction and classroom UX

Design principles: comfort first, little movement, quick to learn in a lesson, usable seated or standing.

**Main mode: the terrain table.**

- The area appears as a model about 1 m wide on a virtual table at waist height, in a calm neutral room. The user stays still; the *model* moves.
  - Grab with grip: rotate on its vertical axis, tilt up to 30°, scale 0.5×–3×.
  - The thumbstick on the off-hand turns the table in 30° snaps.
- Students see mountains, valleys and plains from above, like a large relief model. That is the strongest learning view and causes no motion sickness.

**Secondary mode: stand on the terrain.**

- Teleport to a point on the model, or to teacher-set viewpoints. The user is then placed at 1:1 scale at that spot: fade-to-black teleport, no smooth movement, snap turn only.
- A **"Back to table"** button is always visible on the wrist panel.

**Pointing and selecting.**

- A ray from the dominant controller (trigger) shows a reticle on the terrain with a live readout: height, a coordinate in the format the task asks for, and the slope.
- Picking selects a point (the task answer) or a label (information panel).

**Panels.**

- One world-space panel follows the user loosely (lazy follow, not head-locked) with:
  - the task text, map legend, height colour legend and contour interval;
  - toggles: contours, rivers, labels, exaggeration;
  - language (ka/en) and the attribution.
- Text is large (≥ 28 px equivalent at 1 m), with high contrast.

**Tasks** (scored by the server in phase 5; offline with local feedback before that):

- "Find the highest point in the area" or "point to the summit of Kazbek": the pick's distance and height difference are scored.
- "Which is higher, A or B?" or "Estimate the height of A to ±100 m".
- "Point to where the river leaves the area" or "follow the valley downhill": the pick is checked against the flow path.
- "Which contour interval is shown?" or "Where are the contours closest, and why?": a pick on the steepest slope.
- "Is this a valley, a ridge, a plain or a slope?": a multiple choice about a marked spot.

**Accessibility and comfort.**

- Seated mode (raise the table), left/right-handed setting, no time pressure by default (the teacher's clock is optional, as in other games).
- A colour-blind-safe height palette: the colour plates game is about exactly this.
- A comfort vignette on teleport, nothing that moves the camera without the user's input.

**Hand tracking** is not in the pilot.

- Controllers are more precise for pointing at a 30 m cell from 1 m away, and easier to explain to a class.
- Hand tracking needs an extra permission and adds tracking data on the device.
- It can be added later via XR Hands if teachers ask.

**Classroom flow.**

1. The teacher charges and boots the headsets and opens GeoClass VR (pinned in the library).
2. The students put the headsets on and enter the code shown on the board.
3. A short "how to point and grab" scene, about 1 minute and skippable.
4. The tasks, in 10–15 minutes.
5. The end screen tells the student to take the headset off.

A headset never needs a student's own account.

---

## 9. Privacy and security

The VR client keeps GeoClass's privacy model: anonymous students, no accounts, no tracking.

**Permissions** (checked in CI from the merged manifest, the same as the phone app):

- `android.permission.INTERNET`, plus the VR/OpenXR manifest entries Unity adds (`com.oculus.intent.category.VR`, `android.hardware.vr.headtracking`, the supported-devices list).
- `org.khronos.openxr.permission.OPENXR` and `OPENXR_SYSTEM`, from the Khronos OpenXR loader: they let the app find the headset's OpenXR runtime and carry no user data. Without them the app cannot start in VR.
- **Nothing else.** In particular:
  - no `RECORD_AUDIO`: never reference `Microphone`;
  - no passthrough camera (`horizonos.permission.HEADSET_CAMERA`), no scene/spatial data, no hand tracking in the pilot;
  - no storage permissions;
  - no eye tracking (`com.oculus.permission.EYE_TRACKING`). The OpenXR plug-in adds it, with a *required* `oculus.software.eye_tracking` feature, whenever Quest Pro is in the target-device list and foveation is on. A required feature would also stop the app installing on Quest 3. So the target devices are **Quest 2, Quest 3 and Quest 3S** (found in the phase 2 build, 2026-12-03).

`tools/check_manifest.sh` fails on any other permission and on an eye-tracking, camera or microphone feature.

**SDKs.**

- Only Unity's OpenXR Plug-in, XR Plug-in Management, XR Interaction Toolkit, Input System, URP and uGUI. On first open Unity adds its default packages to `Packages/manifest.json` (Analytics, In-App Purchasing, Collaborate and others); the project keeps a minimal manifest, and the lock file has no `com.unity.services.*`, analytics or purchasing package.
- **No** Meta Platform SDK (user ids, entitlements), Avatars, Voice SDK, Unity Analytics/Gaming Services, ads or crash-reporting SDKs.
- Unity's own *Cloud Diagnostics* and analytics settings must be off in Project Settings, checked at each Unity upgrade.

**Data sent.**

- Exactly what a phone student sends: the session token, random `submissionId` and `participantId`, the answer and its `lat`/`lon`.
- No head or hand poses, gaze, device id, Meta user id, or play time beyond what the answers imply.

**Data stored on the headset.**

- Bundled areas, and the answer queue until it is sent.
- On session end, the queue and the participant id are removed. The token is kept only while the app runs, never written to disk beyond the queue.

**Join-code endpoint.**

- Hashed codes, a sealed token that expires after 15 minutes, a dedicated rate limiter and owner checks on creation.
- It is a new attack surface, so it gets its own tests (brute force, expiry, a revoked token, someone else's session) and a security review before deploy.

**Platform realities** (outside the app's control; to be decided with the school):

- **A Quest needs a Meta account to set up.** Meta's minimum is 10 (10–12 only with a parent-managed account; the exact age varies by country). For a classroom, the headsets should be **school-owned, set up by the school**, never with student accounts.
- **Meta Horizon managed services (for business/education)** went off sale on 20 Feb 2026.
  - Meta says licences are free via sign-up from that date.
  - Existing customers and Quest 3/3S keep support until 4 Jan 2030.
  - That allows a "shared mode" without per-user login, but it has an end date: see risks.
- Horizon OS itself sends telemetry to Meta. The school's privacy notice must cover the device; GeoClass's policy covers what GeoClass receives.
- The privacy policy (`web/privacy/index.html`) and the in-app ⓘ text need a VR paragraph before any classroom use (phase 6).

---

## 10. Dependencies and development environment

**Software** (all free for this project's size; licences to be re-checked at setup):

| Tool | Version (at time of writing) | Notes |
|---|---|---|
| Unity Editor | **Unity 6.3 LTS, `6000.3.29f1`** with Android Build Support, Android SDK & NDK Tools and OpenJDK (installed with the Unity CLI) | Unity Personal: free under the revenue threshold; Unity 6 makes the splash screen optional. Works on the current Linux Mint 22.3 workstation |
| OpenXR Plug-in | `com.unity.xr.openxr` 1.16.1 (the version Unity 6.3 ships with) | Meta has deprecated the Oculus XR Plugin; OpenXR is the supported path. Its built-in *Meta Quest Support* feature is enough for the pilot |
| Unity OpenXR: Meta | **not used** | It pulls AR Foundation and Composition Layers, which the pilot does not need; the features we use are in the OpenXR Plug-in |
| XR Interaction Toolkit | `com.unity.xr.interaction.toolkit` 3.3.2, with the Starter Assets and XR Device Simulator samples | Rays, teleport, snap turn, XR Device Simulator for desktop testing |
| Input System | `com.unity.inputsystem` 1.20.1 | Needed by XRI 3; the old Input Manager is off |
| URP | 17.3.0, built into Unity 6.3 | |
| TextMeshPro | built in | Noto Sans Georgian SDF font asset (SIL OFL, already used by the app) |
| JSON | Unity `JsonUtility` for simple types, or `com.unity.nuget.newtonsoft-json` (MIT) | No third-party networking libraries: `UnityWebRequest` is enough |
| Android platform-tools | `adb`, from the SDK the Unity installer adds | Install, logs, `pm`/`dumpsys` checks. Meta Quest Developer Hub is Windows/macOS only, which is not needed on Linux |
| Profiling | Unity Profiler over USB, OVR Metrics Tool (on headset), RenderDoc | |

**Hardware:**

- **At least one Meta Quest 3** for development; two make it possible to test join and leave with two students. A classroom set later.
- A USB-C data cable (USB 3) and a charging station or cart for the class set.
- A developer workstation with a decent GPU. The existing Linux PC is enough for building; no VR-capable PC is needed, since everything runs standalone.

**Accounts:**

- A Meta developer account and organisation, to switch headsets to developer mode for sideloading.
- Later, a Meta Horizon Store release channel for distribution (an age-group self-certification is required).
- A Unity ID for the Editor licence.

**Repository:**

- **This repository, in `vr/`** (MIT). It began as a separate repository and was moved here on 2026-12-04, so the app, the backend and the VR client live in one place. The Flutter and Worker CI jobs do not touch `vr/`; the Unity project has its own toolchain and build (see `vr/README.md`).
- The **API contract and the shared test fixtures stay in this repository** (`docs/` and `test/fixtures/vr/`), and the VR client pins a GeoClass API version.
- Open-source note: the code can be MIT, but building it needs the proprietary Unity Editor. If a fully open toolchain ever matters, Godot 4 has OpenXR support and could be re-evaluated. Unity remains the safer choice for Quest today.

---

## 11. Testing

| Level | What | How |
|---|---|---|
| Unit (EditMode, Unity Test Framework) | DEM decode, sha256 check, no-data handling, UTM↔WGS84, flow accumulation, contour interval maths, task scoring for offline feedback | Fixtures generated from the **existing** Dart/GDAL code: export JSON with sample cells, heights, lat/lon and accumulation from `test/` helpers and `tool/areas/make_*_fixture.py`, so C# and Dart must agree |
| API contract | `join` / `submit` / `nickname` / `vr-code` request and response shapes, duplicate retries, 404 on a revoked token, 409 on a closed session | Run against a local Worker (`wrangler dev --persist-to` with a scratch D1 and the local test key, as for the web checks). In the Worker repo, Vitest tests for `terrain3d` and `vr-code` next to the existing ones |
| PlayMode | Join flow, task flow, queue retry offline → online, panel toggles | XR Device Simulator in the Editor; no headset needed |
| Device | 72/90 Hz stability, load time, memory, a 30-minute thermal/battery run, comfort | OVR Metrics Tool overlay, Unity Profiler over adb, a written checklist |
| Privacy | Merged manifest permissions; no unexpected hosts | `aapt dump permissions` in CI; a network capture on a dev setup to see that the app talks only to `geoclass.qgis.ge` |
| Classroom | A pilot lesson with a small group: time to join, tasks finished, discomfort | A teacher-led session with consent from the school; short anonymous comfort questions, no recordings |

The existing Flutter test suite and Worker tests keep running unchanged. The new Worker code adds tests, and the Flutter teacher page for `terrain3d` gets widget tests like the other session pages.

---

## 12. Risks and open questions

| Risk | Impact | Mitigation / what to decide first |
|---|---|---|
| **Headset accounts and management for children.** Quest needs a Meta account; HMS sales ended Feb 2026 (free licences, support to Jan 2030) | Could block classroom use | Decide with the school before buying: school-owned devices set up with a school Meta account in shared mode (HMS free licence) vs plain developer-mode devices for the pilot. Check the current HMS terms and Georgian legal requirements for minors |
| Age and Meta's rules (10+, 10–12 parent-managed) and the app's age self-certification | Store distribution and the target group (grades 6–9 ≈ 11–15) | Pilot via sideloading on school devices; Store listing only after review of Meta's youth requirements |
| VR comfort in a group of children | Nausea, refusal | Table mode by default, short sessions, teleport only, opt-out always possible; a paper alternative for anyone who can't use VR |
| C# and Dart diverge (UTM, flow, scoring) | Wrong scores or positions | Server-side scoring (the server is the single truth), shared fixtures, CI in both repos |
| Join-code endpoint | New attack surface | Short expiry, hashed codes, rate limit, tests, review; it can be turned off with a flag |
| DSM vs terrain (forest raises "ground" by 10–30 m) | Small errors in height questions | Tolerances like the existing games (±50 m), explain "surface model" in the info panel |
| Unity licence or SDK changes | Cost or forced upgrades | Pin Unity 6.3 LTS; only Unity's own XR packages; avoid Meta-specific SDKs beyond the OpenXR feature |
| Classroom networking (Wi-Fi with captive portals, blocked hosts) | Join fails | Areas bundled offline; the answer queue retries; test the school Wi-Fi early. Only `geoclass.qgis.ge` must be reachable |
| Georgian text rendering in TextMeshPro | Ugly or missing glyphs | Build the SDF atlas from Noto Sans Georgian with the Georgian Unicode range; check early in phase 2 |

Open questions for the owner:

1. Are the pilot headsets school-owned? How many, and who manages them?
2. Pilot audience: grades 6–9 directly, or university students and teachers first, to sidestep the child-account question during the pilot?
3. Is a short VR join code (backend change) acceptable, or should phase 5 wait?
4. ~~Which areas first?~~ **Decided 2026-12-02: the pilot starts with Kazbegi** (`kazbegi`, version 1). Mestia and Rioni near Kutaisi can follow.
5. Should phones and browsers in the same session get a 2D version of the terrain tasks (more Flutter work), or is VR-only acceptable for the pilot?

---

## 13. Phases and estimates

Estimates are for one developer who knows C# and has some Unity experience, working full time. Part-time, double them.

```mermaid
gantt
  dateFormat  X
  axisFormat %s
  section Plan
  1 Audit (this document)           :done, a1, 0, 1
  section VR client
  2 Starter project on Quest 3       :a2, 1, 2
  3 Terrain visualisation            :a3, 3, 3
  4 Interaction + offline tasks      :a4, 6, 4
  section GeoClass
  5 Backend module + join code + teacher page :a5, 10, 3
  6 Dashboard polish + classroom pilot        :a6, 13, 3
```

(The axis is in weeks.)

| Phase | Weeks | Deliverable | Done when |
|---|---|---|---|
| 1. Architecture audit | done | This document | Owner has read and answered section 12's questions |
| 2. Starter project | done (2026-12-03), headset run pending | Unity 6.3 + OpenXR + XRI project in `vr/` of this repository; a grey room, controllers, snap turn, teleport; a scripted command-line APK build (GitHub CI not set up yet); manifest permission check; 9 EditMode tests | Done: the APK builds and asks only for INTERNET and the OpenXR loader's two permissions. Pending: running on a Quest 3 at 72+ Hz |
| 3. Terrain | 2–3 | Bundled Kazbegi area loaded from `dem.u16.gz` with sha256 check; chunked mesh, LOD, exaggeration; contour shader; hypsometric tint; rivers from `flow.u8`; attribution panel | Heights match Dart fixtures; profile shows stable 72/90 Hz |
| 4. Interaction + tasks (offline) | 3–4 | Table mode, teleport-to-point, picking with height readout, labels, info panels ka/en, 4–5 task types with local feedback, comfort settings | A first in-class trial with a few volunteers, no server |
| 5. Backend integration | 2–3 | Worker: `terrain3d` module + `vr-code` endpoints + tests (in this repo, reviewed, D1 export before migration). Flutter: create-session setup for `terrain3d`, VR code display, session page (map of picks, scores) | A session created in Flutter receives VR answers on the dashboard, alongside phone answers |
| 6. Classroom | 2–3 | Pilot lesson; privacy policy + ⓘ text for VR; teacher guide; fixes | A full lesson runs without the developer in the room |

Total: about **10–15 weeks** of one developer for a classroom-ready pilot.

---

## 14. The first terrain pilot, step by step

**Scope:** one area (Kazbegi), table mode plus teleport-to-point, contours, rivers, labels and five tasks. Offline first, then joined to a GeoClass session. Nothing else.

1. **Project.**
   - Unity 6.3 LTS, URP; Android build target; IL2CPP, ARM64, Vulkan; minimum API level 32 (Android 12L).
   - XR Plug-in Management → OpenXR with Meta Quest Support, Foveated Rendering, and the Touch and Touch Plus controller profiles; target devices Quest 2/3/3S.
   - Done in phase 2: `ProjectSetup.cs` applies all of this from code, and EditMode tests check it.
   - Disable: Unity Analytics, Cloud Diagnostics, splash. Add a CI script that fails if the merged manifest asks for more than INTERNET and the VR entries.
2. **Area package reader** (`Terrain/AreaPackage.cs`):
   - read `area.json`;
   - check `crs` = EPSG:326xx, size limits (≤ 4000×4000, as `elevation.dart`), and bounds = size × cell;
   - gunzip `dem.u16.gz` (`System.IO.Compression.GZipStream`), check the length and the sha256;
   - expose `Height(col, row)` in metres with `NaN` for no data.

   The same code handles `flow.u8.gz`.
3. **Mesh builder** (`Terrain/TerrainMeshBuilder.cs`):
   - 128×128-cell chunks and two LODs, positions in local metres, normals from central differences;
   - UVs = normalised grid position (for the tint/legend);
   - built in a background thread, uploaded on the main thread.
4. **Terrain shader** (Shader Graph or HLSL, URP Unlit + custom lighting):
   - hypsometric gradient texture (1D);
   - contours from world-space height with `fwidth` for even width, `_ContourInterval` and `_IndexEvery`;
   - `_Exaggeration` applied in the vertex stage.
5. **Rivers** (`Terrain/Rivers.cs`):
   - D8 accumulation from `flow.u8`, threshold from `watershed.json`;
   - trace cells into polylines, then a ribbon mesh slightly above the surface, in one material.
6. **Coordinates** (`Geo/Utm.cs`): grid ↔ UTM ↔ WGS84, tested against fixtures exported from `lib/coords.dart` (proj4).
7. **Interaction:**
   - XRI ray interactor with a custom `TerrainPicker` that returns cell, height and lat/lon;
   - a grab transformer on the table (rotate, tilt, scale with clamps);
   - teleport anchors created from picks; a "back to table" button.
8. **Panels and localisation:**
   - one world-space canvas: task, legend, toggles, language, attribution;
   - strings in ka/en JSON, the same wording style as `lib/l10n.dart`.
9. **Tasks** (`Learning/`): each task has a type, a prompt and a target (hidden offline, from the server later), giving local feedback offline. Five types to start:
   - highest point;
   - A-or-B higher;
   - height estimate;
   - river exit;
   - landform choice.
10. **Offline trial:** a short session with volunteers. Measure time to understand the controls, task completion and comfort; fix before backend work.
11. **Backend** (in this repository, its own branch and review, D1 export before any migration):
    - `worker/src/games/terrain3d.ts`:
      - settings: `area {id, version}` + `tasks[]` with kinds and targets;
      - `studentView` without the targets;
      - `validateAnswer` with known fields only (`kind`, `choice`, `height`, `client: 'vr'|'phone'|'web'`);
      - `score` by distance / height error / choice, like `profile.ts`;
      - `answers: 'first'`.
    - `vr-code` create/redeem, with a migration for a `join_codes` table, a rate-limit binding, a sealing secret and tests.
12. **VR networking** (`Api/GeoClassClient.cs`):
    - `redeem` → `join` → render `settings`;
    - each answer gets a `submissionId` and goes into a persistent queue, retried with back-off (same semantics as `lib/queue.dart`);
    - `duplicate: true` is treated as success.
13. **Teacher side** (Flutter, its own task and approval):
    - a `terrain3d` card;
    - a setup page (area picker from `/areas/catalog.json`, task checklist);
    - the VR code next to the QR;
    - a session page: picks on the existing map with hillshade, a score table, a VR/phone tag.
14. **Classroom pilot and docs:**
    - privacy policy and ⓘ text for VR, README section, teacher guide;
    - a pilot lesson; collect anonymous feedback; plan the next areas.

---

## 15. Proposed Unity project structure

```
vr/                                  in this repository, MIT
├── Assets/
│   └── GeoClassVR/
│       ├── Scenes/
│       │   ├── Boot.unity           permission-free start, loads settings, language
│       │   ├── Lobby.unity          join code, practice scene, language, comfort settings
│       │   └── Explorer.unity       terrain table, teleport, panels, tasks
│       ├── Scripts/
│       │   ├── Core/                AppState, SceneFlow, Settings (comfort, hand, language)
│       │   ├── Api/                 GeoClassClient (redeem/join/submit/nickname), AnswerQueue, Dto/
│       │   ├── Geo/                 Utm, LatLon, GridTransform
│       │   ├── Terrain/             AreaPackage, AreaCatalog, TerrainMeshBuilder, TerrainChunk,
│       │   │                        Rivers (D8 accumulation), Peaks, Labels
│       │   ├── Interaction/         TerrainPicker, TableManipulator, TeleportToPick, WristMenu
│       │   ├── Learning/            TaskRunner, Tasks/ (HighestPoint, CompareHeights, EstimateHeight,
│       │   │                        RiverExit, Landform), Feedback
│       │   └── UI/                  Panels, Legend, Localization (ka/en JSON), Attribution
│       ├── Shaders/                 TerrainContours (HLSL/Shader Graph), RiverRibbon
│       ├── Materials/, Prefabs/, Textures/ (height gradients, colour-blind-safe)
│       ├── Fonts/                   NotoSansGeorgian SDF (OFL) + licence file
│       └── Localization/            ka.json, en.json
├── Assets/StreamingAssets/areas/    catalog.json + <id>/<version>/{area.json, dem.u16.gz, flow.u8.gz, watershed.json}
│                                    copied from the GeoClass build (tool/areas), never edited by hand
├── Tests/
│   ├── EditMode/                    AreaPackage, Utm, Rivers, scoring; fixtures from GeoClass (test/fixtures/vr/)
│   └── PlayMode/                    join flow with a fake server, task flow with XR Device Simulator
├── Packages/manifest.json           pinned, minimal: openxr, xr.management, xr.interaction.toolkit, inputsystem, urp, ugui, test-framework
├── ProjectSettings/                 OpenXR features, Android player settings (IL2CPP, ARM64, Vulkan)
├── tools/
│   ├── check_manifest.sh            fails on any permission beyond INTERNET + the OpenXR loader's, or an eye/camera/mic feature
│   └── sync_areas.sh                copies built area packages + verifies sha256
├── docs/                            setup on Linux, classroom guide, API version pinned
├── THIRD_PARTY.md                   Unity packages, fonts, Copernicus DEM, GeoNames, OSM (if used)
└── LICENSE                          MIT
```

In this repository, later and only with approval:

- `worker/src/games/terrain3d.ts` and `worker/src/vrcode.ts`, with tests;
- a migration for `join_codes`;
- `lib/terrain/terrain3d_*` (setup page and session page);
- `test/fixtures/vr/`, fixtures exported for the C# tests;
- this document, updated as decisions are made.

---

### Sources consulted (2026-12-02)

- Meta, Unity project setup and OpenXR on Quest: https://developers.meta.com/horizon/documentation/unity/unity-project-setup/ , https://developers.meta.com/horizon/documentation/unity/unity-openxr/
- Unity OpenXR: Meta package (considered, not used): https://docs.unity3d.com/Packages/com.unity.xr.meta-openxr@2.1/manual/install.html
- Meta, Quest device performance targets: https://developers.meta.com/vr/resources/device-optimization-comparison/ , https://developers.meta.com/horizon/documentation/unity/po-perf-opt-mobile/
- Meta, accounts and age: https://www.meta.com/help/734738691458324/ , https://www.meta.com/quest/parent-info/
- Meta for Work / Horizon managed services end of sale: https://forwork.meta.com/ca/blog/an-update-on-meta-for-work/ , https://www.meta.com/meta-for-work/
- Copernicus DEM licence: link in every `area.json` (`licence` field)
