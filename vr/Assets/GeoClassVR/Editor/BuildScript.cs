using System;
using System.IO;
using UnityEditor;
using UnityEditor.Build.Reporting;
using UnityEngine;

namespace GeoClassVR.EditorTools
{
    /// <summary>
    /// Builds the Quest APK from the command line:
    ///
    ///   Unity -batchmode -quit -projectPath . -buildTarget Android -executeMethod GeoClassVR.EditorTools.BuildScript.Android
    ///
    /// The APK goes to Builds/GeoClassVR-&lt;version&gt;.apk, signed with Unity's debug key: enough for sideloading to a
    /// developer-mode headset. A store build needs its own upload key, which never goes into the repository.
    /// </summary>
    public static class BuildScript
    {
        public static void Android()
        {
            if (EditorUserBuildSettings.activeBuildTarget != BuildTarget.Android)
            {
                EditorUserBuildSettings.SwitchActiveBuildTarget(BuildTargetGroup.Android, BuildTarget.Android);
            }
            Directory.CreateDirectory("Builds");
            var output = $"Builds/GeoClassVR-{PlayerSettings.bundleVersion}.apk";
            var report = BuildPipeline.BuildPlayer(new BuildPlayerOptions
            {
                scenes = new[] { SceneBuilder.ScenePath },
                locationPathName = output,
                target = BuildTarget.Android,
                options = BuildOptions.None,
            });
            var summary = report.summary;
            Debug.Log($"GeoClassVR build: {summary.result}, {summary.totalSize / 1048576f:0.0} MB, {summary.totalErrors} errors, {summary.totalTime}");
            if (summary.result != BuildResult.Succeeded)
            {
                // A failed build must fail the command, not only print to the log.
                EditorApplication.Exit(1);
                throw new Exception("build failed");
            }
        }
    }
}
