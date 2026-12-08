# GeoClass VR

The Meta Quest 3 student client for [GeoClass](https://github.com/GIS-Edu-Georgia/geoclass): students stand around a 3D
terrain table of a Georgian area (the pilot is Kazbegi) and answer the teacher's questions. The teacher keeps using the
GeoClass app; the design is in [`docs/geoclass-vr-architecture.md`](../docs/geoclass-vr-architecture.md).

**Status: phase 2.** A grey test room: a floor you can teleport on, three teleport pads around the terrain table, 30°
snap turn, and a panel in Georgian and English that shows the frame rate. It has no terrain yet and no network calls.

## Privacy

No accounts, analytics, ads, crash reports, microphone, camera, eye, hand or scene data. The APK asks for `INTERNET`
and the two permissions of the Khronos OpenXR loader (`org.khronos.openxr.permission.OPENXR` and `OPENXR_SYSTEM`, which
let the app find the headset's VR runtime). `tools/check_manifest.sh` fails if any other permission, or an eye-tracking,
camera or microphone feature, appears.

The APK targets Quest 2, Quest 3 and Quest 3S. Quest Pro is left out: listing it makes the OpenXR plugin add the
eye-tracking permission and a required eye-tracking feature.

## Requirements

- Linux x86_64
- Unity 6.3 LTS `6000.3.29f1` with Android Build Support, Android SDK & NDK Tools, and OpenJDK
- About 15 GB of disk space for the editor and the project's `Library/`

Install the editor with the Unity CLI (it comes with Unity Hub):

```bash
unity install 6000.3.29f1 -c 96d2fe17529c -m android android-sdk-ndk-tools android-open-jdk-17.0.21+9 --cm
```

The Android SDK licence is Google's; the installer asks you to accept it.

## Build from the command line

Run every command from this `vr/` folder: the Unity project root.

```bash
U=~/Unity/Hub/Editor/6000.3.29f1/Editor/Unity
```

```bash
$U -batchmode -quit -projectPath . -executeMethod GeoClassVR.EditorTools.ProjectSetup.Run -logFile Logs/setup.log
```

```bash
$U -batchmode -quit -projectPath . -executeMethod GeoClassVR.EditorTools.SceneBuilder.Build -logFile Logs/scene.log
```

```bash
$U -batchmode -projectPath . -runTests -testPlatform EditMode -testResults Logs/editmode.xml -logFile Logs/tests.log
```

```bash
$U -batchmode -quit -projectPath . -buildTarget Android -executeMethod GeoClassVR.EditorTools.BuildScript.Android -logFile Logs/build.log
```

```bash
tools/check_manifest.sh Builds/GeoClassVR-0.1.0.apk
```

| Step | What it does | Why |
|---|---|---|
| `ProjectSetup.Run` | Player settings (IL2CPP, ARM64, Vulkan, Linear, Android 12L+), URP for mobile VR, OpenXR with only the Meta Quest features | Settings come from code, so they are reviewable and the same on every machine |
| `SceneBuilder.Build` | Builds `Assets/GeoClassVR/Scenes/GreyRoom.unity` | The scene is rebuilt from code instead of hand-edited YAML |
| EditMode tests | Check the settings above and that GreyRoom is the only scene | A later change in the Editor cannot undo them unseen |
| `BuildScript.Android` | Writes `Builds/GeoClassVR-<version>.apk`, signed with Unity's debug key | Enough for sideloading to a headset in developer mode |
| `check_manifest.sh` | Lists the APK's permissions and features and fails on anything outside the allowed list | The privacy rule above, checked on every build |

## Try it on a headset

Enable developer mode for the headset in the Meta Horizon phone app, connect it by USB, accept the debugging prompt in
the headset, then:

```bash
~/Unity/Hub/Editor/6000.3.29f1/Editor/Data/PlaybackEngines/AndroidPlayer/SDK/platform-tools/adb install -r Builds/GeoClassVR-0.1.0.apk
```

The app is under **Library → Unknown sources**. Point a controller's thumbstick forward to aim a teleport, release to
jump; left or right turns 30°.

Without a headset, open the project in the Editor and use the XR Device Simulator from the XR Interaction Toolkit
samples.

## Licence

MIT, see `LICENSE`. Third-party components are listed in `THIRD_PARTY.md`.
