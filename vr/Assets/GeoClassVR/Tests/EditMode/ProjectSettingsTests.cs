using System.Linq;
using GeoClassVR.Core;
using GeoClassVR.EditorTools;
using NUnit.Framework;
using UnityEditor;
using UnityEditor.Build;
using UnityEditor.SceneManagement;
using UnityEditor.XR.Management;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;
using UnityEngine.XR.Management;
using UnityEngine.XR.OpenXR;
using UnityEngine.XR.OpenXR.Features.MetaQuestSupport;

namespace GeoClassVR.Tests
{
    /// <summary>
    /// The settings the architecture document asks for, checked so a later change in the Editor can't undo them unseen.
    /// </summary>
    public class ProjectSettingsTests
    {
        [Test]
        public void AndroidPlayerIsSetUpForQuest()
        {
            Assert.AreEqual(ProjectSetup.BundleId, PlayerSettings.GetApplicationIdentifier(NamedBuildTarget.Android));
            Assert.AreEqual(ScriptingImplementation.IL2CPP, PlayerSettings.GetScriptingBackend(NamedBuildTarget.Android));
            Assert.AreEqual(AndroidArchitecture.ARM64, PlayerSettings.Android.targetArchitectures);
            Assert.GreaterOrEqual((int)PlayerSettings.Android.minSdkVersion, 32);
            CollectionAssert.AreEqual(new[] { GraphicsDeviceType.Vulkan }, PlayerSettings.GetGraphicsAPIs(BuildTarget.Android));
            Assert.AreEqual(ColorSpace.Linear, PlayerSettings.colorSpace);
            Assert.IsFalse(PlayerSettings.SplashScreen.show);
            Assert.AreEqual(1, ProjectSetup.PlayerProperty("activeInputHandler").intValue, "Input System only");
        }

        [Test]
        public void NothingIsReportedToUnityServices()
        {
            Assert.IsFalse(PlayerSettings.enableCrashReportAPI);
            Assert.IsFalse(ProjectSetup.PlayerProperty("submitAnalytics").boolValue);
        }

        [Test]
        public void UrpIsTheRenderPipelineWithMobileVrSettings()
        {
            var urp = GraphicsSettings.defaultRenderPipeline as UniversalRenderPipelineAsset;
            Assert.IsNotNull(urp);
            Assert.AreEqual(4, urp.msaaSampleCount);
            Assert.IsFalse(urp.supportsHDR);
            Assert.AreEqual(0f, urp.shadowDistance);
        }

        [Test]
        public void OpenXrIsTheAndroidLoader()
        {
            var settings = XRGeneralSettingsPerBuildTarget.XRGeneralSettingsForBuildTarget(BuildTargetGroup.Android);
            Assert.IsNotNull(settings);
            Assert.IsTrue(settings.Manager.activeLoaders.Any(l => l is OpenXRLoader));
        }

        [Test]
        public void OnlyTheAllowedOpenXrFeaturesAreOn()
        {
            var openxr = OpenXRSettings.GetSettingsForBuildTargetGroup(BuildTargetGroup.Android);
            var on = openxr.GetFeatures().Where(f => f.enabled).Select(f => f.GetType().Name).ToArray();
            CollectionAssert.IsSubsetOf(on, ProjectSetup.AllowedFeatures);
            CollectionAssert.Contains(on, "MetaQuestFeature");
            Assert.AreEqual(OpenXRSettings.RenderMode.SinglePassInstanced, openxr.renderMode);
        }

        [Test]
        public void QuestProIsNotTargetedSoNoEyeTrackingIsAsked()
        {
            var quest = OpenXRSettings.GetSettingsForBuildTargetGroup(BuildTargetGroup.Android).GetFeature<MetaQuestFeature>();
            var devices = new SerializedObject(quest).FindProperty("targetDevices");
            var on = Enumerable.Range(0, devices.arraySize)
                .Select(devices.GetArrayElementAtIndex)
                .Where(d => d.FindPropertyRelative("enabled").boolValue)
                .Select(d => d.FindPropertyRelative("manifestName").stringValue)
                .ToArray();
            CollectionAssert.AreEquivalent(ProjectSetup.TargetDevices, on);
        }

        [Test]
        public void TheGreyRoomIsTheOnlyScene()
        {
            CollectionAssert.AreEqual(new[] { SceneBuilder.ScenePath }, EditorBuildSettings.scenes.Select(s => s.path).ToArray());
        }

        [Test]
        public void TheGreyRoomMovesByTeleportAndSnapTurnOnly()
        {
            var scene = EditorSceneManager.OpenScene(SceneBuilder.ScenePath, OpenSceneMode.Single);
            var components = scene.GetRootGameObjects().SelectMany(g => g.GetComponentsInChildren<MonoBehaviour>(true)).ToArray();
            foreach (var component in components)
            {
                var so = new SerializedObject(component);
                foreach (var field in new[] { "m_SmoothMotionEnabled", "m_SmoothTurnEnabled" })
                {
                    var property = so.FindProperty(field);
                    if (property != null) Assert.IsFalse(property.boolValue, $"{component.name}.{field}");
                }
            }
            var snap = components.Single(c => c.GetType().Name == "SnapTurnProvider");
            Assert.AreEqual(30f, new SerializedObject(snap).FindProperty("m_TurnAmount").floatValue);
            Assert.AreEqual(3, components.Count(c => c.GetType().Name == "TeleportationAnchor"));
            Assert.AreEqual(1, components.Count(c => c.GetType().Name == "TeleportationArea"));
        }

        [Test]
        public void FrameRateIsFramesOverTime()
        {
            Assert.AreEqual(72f, FrameRateLabel.FramesPerSecond(36, 0.5f), 1e-4);
            Assert.AreEqual(0f, FrameRateLabel.FramesPerSecond(10, 0f));
        }
    }
}
