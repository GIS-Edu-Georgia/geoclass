# Third-party components

GeoClass VR's own code is MIT licensed (see `LICENSE`). It ships with these components:

| Component | Where | Licence |
|---|---|---|
| Noto Sans Georgian | `Assets/GeoClassVR/Fonts/` | SIL Open Font License 1.1 (`NotoSansGeorgian-OFL.txt`) |
| Liberation Sans | `Assets/TextMesh Pro/Fonts/` | SIL Open Font License 1.1 (`LiberationSans - OFL.txt`); digitized data © 2010 Google Corporation, © 2012 Red Hat, Inc. |
| Unity Engine 6.3 LTS runtime | built into the APK | Unity Terms of Service |
| OpenXR Plugin (`com.unity.xr.openxr`) | `Packages/manifest.json` | Source code: Unity Companion License; the rest: Unity Package Distribution License. Others' parts are listed in the package's `Third Party Notices.md` |
| XR Interaction Toolkit 3.3.2 (`com.unity.xr.interaction.toolkit`) and its two samples, Starter Assets and XR Device Simulator | `Packages/manifest.json`, `Assets/Samples/XR Interaction Toolkit/3.3.2/` | Unity Companion License, © 2026 Unity Technologies. The package also has gesture code © 2017 Google Inc. under the Apache License 2.0 (its `Third Party Notices.md`) |
| XR Plugin Management (`com.unity.xr.management`) | `Packages/manifest.json` | Unity Companion License |
| Input System (`com.unity.inputsystem`) | `Packages/manifest.json` | Unity Companion License |
| Universal Render Pipeline, uGUI, TextMeshPro | built into the Unity 6.3 editor | Unity Companion License |
| TextMesh Pro essential resources, from the uGUI package | `Assets/TextMesh Pro/` | Unity Companion License, apart from Liberation Sans (above) |

Later phases add terrain from the Copernicus DEM GLO-30, downloaded at run time from the GeoClass server. Each area's
`area.json` carries the required attribution string and licence link, and the app will show that string wherever the
terrain appears.

No analytics, advertising, crash-reporting or account SDKs are included.
