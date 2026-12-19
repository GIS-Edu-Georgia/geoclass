# Working without internet: design

Owner's request (2026-12-19), with the plan approved:
- Keep the terrain areas on the phone, with a button that saves all of them at once.
- Show which parts work online and which work offline.
- When there is no connection, the app says so and asks to connect.

## Why

GeoClass depends mostly on the internet. On Android, a terrain area loaded once was kept only while one page was open, so every terrain game needed the network again. A teacher with weak Wi-Fi had no way to prepare before class, and the app didn't say what was going on.

## What changes

1. **Terrain areas on the phone (Android; the web already has this through `web/sw.js`).**
   - Each verified file of an area is saved in the app's support folder: `area.json`, the height grid, `watershed.json` and the flow grid.
   - An area version never changes; new data comes as a new version. Saved files therefore never go out of date, and the next load reads them first.
   - A saved file that fails its check (size, sha256, or the area named in it) is deleted and loaded again from the server.
   - The area list (`catalog.json`) always comes from the server when there is a connection, and is saved. Without one, the saved list is shown.
   - When the list shows a newer version of an area, the newest older saved version stays, because a session made earlier may use it. Anything older is deleted.
   - Areas no longer in the list are deleted, and so are files cut short by an unfinished write.
   - Storage problems, such as a full disk, are ignored: the app behaves as before.
2. **"Save all areas on this phone".**
   - A button on a new Settings page, "Online and offline", which everyone can open.
   - It shows the size still to download (from each area's description: width × height × 3 bytes), its progress, and a "Stop" button. It marks each area "saved on this phone" once every file its games need is kept.
   - Leaving the page stops the saving after the file in progress.
   - Android only. On the web, the page says the browser keeps an area once it has been opened.
   - My call: it lives on this page, not on the terrain areas page, because the areas page is not linked from the app.
3. **No-connection bar.**
   - Whenever a request to the server fails for lack of a connection (the API, the queue, terrain data), a bar appears under every screen: "Can't reach the server. Connect to Wi-Fi or mobile internet. What is already loaded keeps working; answers are kept and sent later." It has a "Try again" button.
   - While the bar shows, the app asks `/api/health` every 10 seconds. The bar goes as soon as any request succeeds.
   - While the keyboard is open the bar waits, because it would sit under the keyboard. While it shows, the page loses its bottom safe-area padding, which the bar takes instead.
   - Messages pages already show (the student's "could not connect", the session chip) stay as they are.
4. **Hints.**
   - The Settings page "Online and offline" lists:
     - what works without internet;
     - what needs internet once;
     - what always needs it.
   - The order game's choice between "on the big screen" and "on the students' phones" says which one works without internet.
   - The teacher guide gets a section, "Without internet", with the same list and the tip to save the areas on Wi-Fi before class.

## Not changing

The server, the database, the games' rules, the map tile cache, and APK size: no areas are bundled into the APK.
`path_provider` becomes a direct dependency. It is already in the build through `flutter_map`.

## Approaches

- **Files in the app's folder (chosen).** Small, at about 5 MB for all areas. Versioned paths make it simple.
- **Areas bundled into the APK.** Works offline from the first launch. Rejected: about 5 MB more, and a new area would need an app update.
- **shared_preferences.** Not meant for megabytes.
