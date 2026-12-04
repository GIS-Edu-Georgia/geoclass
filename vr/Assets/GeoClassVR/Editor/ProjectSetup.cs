using System;
using System.IO;
using System.Linq;
using UnityEditor;
using UnityEditor.Build;
using UnityEditor.PackageManager.UI;
using UnityEditor.XR.Management;
using UnityEditor.XR.Management.Metadata;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;
using UnityEngine.XR.Management;
using UnityEngine.XR.OpenXR;
using UnityEngine.XR.OpenXR.Features;
using UnityEngine.XR.OpenXR.Features.MetaQuestSupport;

namespace GeoClassVR.EditorTools
{
    /// <summary>
    /// Puts the project in the state the architecture document (geoclass/docs/geoclass-vr-architecture.md) asks for,
    /// from the command line, so it can be repeated and reviewed instead of clicked:
    ///
    ///   Unity -batchmode -quit -projectPath . -executeMethod GeoClassVR.EditorTools.ProjectSetup.Run
    ///
    /// Player settings for Quest 3, URP for mobile VR, OpenXR with only the Quest features we use, and the
    /// XR Interaction Toolkit samples the grey room is built from. Running it again changes nothing.
    /// </summary>
    public static class ProjectSetup
    {
        public const string BundleId = "ge.qgis.geoclass.vr";
        public const string SettingsFolder = "Assets/GeoClassVR/Settings";
        const string XrFolder = "Assets/XR";

        /// <summary>The OpenXR features that stay on; every other one is turned off.</summary>
        /// <summary>Manifest names of Quest 2, Quest 3 and Quest 3S.</summary>
        public static readonly string[] TargetDevices = { "quest2", "eureka", "quest3s" };

        public static readonly string[] AllowedFeatures =
        {
            "MetaQuestFeature", // Meta Quest support: the Quest manifest entries and device list
            "OculusTouchControllerProfile", // Quest 2 controllers
            "MetaQuestTouchPlusControllerProfile", // Quest 3 controllers
            "FoveatedRenderingFeature", // fixed foveation: fewer pixels at the edges, the main GPU saving on Quest
        };

        public static void Run()
        {
            Player();
            Urp();
            Xr();
            Samples();
            TextMeshProEssentials();
            AssetDatabase.SaveAssets();
            Debug.Log("GeoClassVR setup: done");
        }

        static void Player()
        {
            PlayerSettings.companyName = "GIS GEORGIA";
            PlayerSettings.productName = "GeoClass VR";
            PlayerSettings.bundleVersion = "0.1.0";
            PlayerSettings.Android.bundleVersionCode = 1;
            PlayerSettings.SetApplicationIdentifier(NamedBuildTarget.Android, BundleId);
            PlayerSettings.SetScriptingBackend(NamedBuildTarget.Android, ScriptingImplementation.IL2CPP);
            PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64;
            // Quest 3 runs Horizon OS on Android 12L or later; Meta asks for API 32 as the minimum.
            PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel32;
            PlayerSettings.Android.targetSdkVersion = AndroidSdkVersions.AndroidApiLevelAuto;
            // OpenXR on Quest needs the classic activity.
            PlayerSettings.Android.applicationEntry = AndroidApplicationEntry.Activity;
            PlayerSettings.SetUseDefaultGraphicsAPIs(BuildTarget.Android, false);
            PlayerSettings.SetGraphicsAPIs(BuildTarget.Android, new[] { GraphicsDeviceType.Vulkan });
            PlayerSettings.colorSpace = ColorSpace.Linear;
            PlayerSettings.Android.forceInternetPermission = true; // GeoClass API, later phases
            PlayerSettings.SplashScreen.show = false;
            PlayerSettings.enableCrashReportAPI = false;
            PlayerSettings.defaultInterfaceOrientation = UIOrientation.LandscapeLeft;
            // Two settings with no public setter. Nothing about the player leaves the device through Unity's own
            // services, and Active Input Handling is the Input System Package (new), as XRI 3 needs.
            SetPlayerProperty("submitAnalytics", false);
            SetPlayerProperty("activeInputHandler", 1);
        }

        /// <summary>The serialized ProjectSettings.asset field of that name, read back by the tests.</summary>
        public static SerializedProperty PlayerProperty(string name)
        {
            var player = AssetDatabase.LoadAllAssetsAtPath("ProjectSettings/ProjectSettings.asset").FirstOrDefault();
            return player == null ? null : new SerializedObject(player).FindProperty(name);
        }

        static void SetPlayerProperty(string name, int value)
        {
            var property = PlayerProperty(name) ?? throw new MissingMemberException("PlayerSettings", name);
            if (property.intValue == value) return;
            property.intValue = value;
            property.serializedObject.ApplyModifiedPropertiesWithoutUndo();
        }

        static void SetPlayerProperty(string name, bool value)
        {
            var property = PlayerProperty(name) ?? throw new MissingMemberException("PlayerSettings", name);
            if (property.boolValue == value) return;
            property.boolValue = value;
            property.serializedObject.ApplyModifiedPropertiesWithoutUndo();
        }

        static void Urp()
        {
            EnsureFolder(SettingsFolder);
            var path = $"{SettingsFolder}/URP-Quest.asset";
            var asset = AssetDatabase.LoadAssetAtPath<UniversalRenderPipelineAsset>(path);
            if (asset == null)
            {
                var renderer = ScriptableObject.CreateInstance<UniversalRendererData>();
                AssetDatabase.CreateAsset(renderer, $"{SettingsFolder}/URP-Quest-Renderer.asset");
                asset = UniversalRenderPipelineAsset.Create(renderer);
                AssetDatabase.CreateAsset(asset, path);
            }
            // Mobile VR: MSAA instead of post effects, no HDR, no real-time shadows (the terrain shader shades itself).
            asset.msaaSampleCount = 4;
            asset.supportsHDR = false;
            asset.renderScale = 1f;
            asset.shadowDistance = 0f;
            asset.supportsCameraDepthTexture = false;
            asset.supportsCameraOpaqueTexture = false;
            EditorUtility.SetDirty(asset);
            GraphicsSettings.defaultRenderPipeline = asset;
            for (var i = 0; i < QualitySettings.names.Length; i++)
            {
                QualitySettings.SetQualityLevel(i, false);
                QualitySettings.renderPipeline = asset;
            }
        }

        static void Xr()
        {
            EnsureFolder(XrFolder);
            if (!EditorBuildSettings.TryGetConfigObject(XRGeneralSettings.k_SettingsKey, out XRGeneralSettingsPerBuildTarget perTarget) || perTarget == null)
            {
                perTarget = ScriptableObject.CreateInstance<XRGeneralSettingsPerBuildTarget>();
                AssetDatabase.CreateAsset(perTarget, $"{XrFolder}/XRGeneralSettingsPerBuildTarget.asset");
                EditorBuildSettings.AddConfigObject(XRGeneralSettings.k_SettingsKey, perTarget, true);
            }
            var android = perTarget.SettingsForBuildTarget(BuildTargetGroup.Android);
            if (android == null)
            {
                android = ScriptableObject.CreateInstance<XRGeneralSettings>();
                android.name = "Android Settings";
                var manager = ScriptableObject.CreateInstance<XRManagerSettings>();
                manager.name = "Android Providers";
                android.Manager = manager;
                AssetDatabase.AddObjectToAsset(android, perTarget);
                AssetDatabase.AddObjectToAsset(manager, perTarget);
                perTarget.SetSettingsForBuildTarget(BuildTargetGroup.Android, android);
            }
            android.InitManagerOnStart = true;
            XRPackageMetadataStore.AssignLoader(android.Manager, "UnityEngine.XR.OpenXR.OpenXRLoader", BuildTargetGroup.Android);
            EditorUtility.SetDirty(perTarget);
            AssetDatabase.SaveAssets();

            var openxr = OpenXRSettings.GetSettingsForBuildTargetGroup(BuildTargetGroup.Android);
            if (openxr == null) throw new InvalidOperationException("OpenXR settings for Android were not created");
            openxr.renderMode = OpenXRSettings.RenderMode.SinglePassInstanced;
            openxr.depthSubmissionMode = OpenXRSettings.DepthSubmissionMode.Depth16Bit;
            // A fresh project has no feature objects until OpenXR scans for them.
            UnityEditor.XR.OpenXR.Features.FeatureHelpers.RefreshFeatures(BuildTargetGroup.Android);
            foreach (var feature in openxr.GetFeatures())
            {
                feature.enabled = AllowedFeatures.Contains(feature.GetType().Name);
                EditorUtility.SetDirty(feature);
            }
            TargetQuestDevices(openxr.GetFeature<MetaQuestFeature>());
            EditorUtility.SetDirty(openxr);
            AssetDatabase.SaveAssets();
            var on = openxr.GetFeatures().Where(f => f.enabled).Select(f => f.GetType().Name);
            Debug.Log($"GeoClassVR setup: OpenXR features for Android: {string.Join(", ", on)}");
        }

        /// <summary>
        /// The headsets the APK says it runs on. Quest Pro is left out on purpose: with it in the list, the OpenXR
        /// plugin adds the EYE_TRACKING permission and a required eye-tracking feature for foveation, which would ask
        /// students for eye data and stop the app installing on any other Quest. The first Quest is out of support.
        /// </summary>
        static void TargetQuestDevices(MetaQuestFeature quest)
        {
            var so = new SerializedObject(quest);
            var devices = so.FindProperty("targetDevices");
            for (var i = 0; i < devices.arraySize; i++)
            {
                var device = devices.GetArrayElementAtIndex(i);
                var name = device.FindPropertyRelative("manifestName").stringValue;
                device.FindPropertyRelative("enabled").boolValue = TargetDevices.Contains(name);
            }
            so.ApplyModifiedPropertiesWithoutUndo();
        }

        /// <summary>XR Interaction Toolkit's Starter Assets (XR Origin with teleport and snap turn) and the device simulator.</summary>
        static void Samples()
        {
            foreach (var sample in Sample.FindByPackage("com.unity.xr.interaction.toolkit", string.Empty))
            {
                if ((sample.displayName == "Starter Assets" || sample.displayName == "XR Device Simulator") && !sample.isImported)
                {
                    sample.Import(Sample.ImportOptions.HideImportWindow | Sample.ImportOptions.OverridePreviousImports);
                }
            }
            AssetDatabase.Refresh();
        }

        /// <summary>
        /// TextMeshPro's settings and default shaders, from the package uGUI ships. Unpacked synchronously, because
        /// SceneBuilder's font asset needs TMP_Settings (see UnityPackageReader for why not ImportPackage).
        /// </summary>
        static void TextMeshProEssentials()
        {
            if (File.Exists("Assets/TextMesh Pro/Resources/TMP Settings.asset")) return;
            var ugui = UnityEditor.PackageManager.PackageInfo.FindForAssetPath("Packages/com.unity.ugui");
            var count = UnityPackageReader.Extract($"{ugui.resolvedPath}/Package Resources/TMP Essential Resources.unitypackage", ".");
            AssetDatabase.Refresh(ImportAssetOptions.ForceSynchronousImport);
            Debug.Log($"GeoClassVR setup: TextMeshPro essentials, {count} files");
        }

        public static void EnsureFolder(string path)
        {
            if (AssetDatabase.IsValidFolder(path)) return;
            var parent = System.IO.Path.GetDirectoryName(path).Replace('\\', '/');
            EnsureFolder(parent);
            AssetDatabase.CreateFolder(parent, System.IO.Path.GetFileName(path));
        }
    }
}
