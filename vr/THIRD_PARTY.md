# Third-party components

GeoClass VR's own code is MIT licensed (see `LICENSE`). It ships with these components:

| Component | Where | Licence |
|---|---|---|
| Noto Sans Georgian | `Assets/GeoClassVR/Fonts/` | SIL Open Font License 1.1 (`NotoSansGeorgian-OFL.txt`) |
| Unity Engine 6.3 LTS runtime | built into the APK | Unity Terms of Service |
| OpenXR Plugin (`com.unity.xr.openxr`) | `Packages/manifest.json` | Unity Companion License |
| XR Interaction Toolkit and its Starter Assets sample (`com.unity.xr.interaction.toolkit`) | `Packages/manifest.json`, `Assets/Samples/` | Unity Companion License |
| XR Plugin Management (`com.unity.xr.management`) | `Packages/manifest.json` | Unity Companion License |
| Input System (`com.unity.inputsystem`) | `Packages/manifest.json` | Unity Companion License |
| Universal Render Pipeline, uGUI, TextMeshPro | built into the Unity 6.3 editor | Unity Companion License |

Later phases add terrain from the Copernicus DEM GLO-30, downloaded at run time from the GeoClass server. Each area's
`area.json` carries the required attribution string and licence link, and the app will show that string wherever the
terrain appears.

No analytics, advertising, crash-reporting or account SDKs are included.
