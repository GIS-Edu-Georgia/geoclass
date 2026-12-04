using System.IO;
using System.Linq;
using GeoClassVR.Core;
using TMPro;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;
using UnityEngine.SceneManagement;
using UnityEngine.XR.Interaction.Toolkit.Locomotion.Teleportation;

namespace GeoClassVR.EditorTools
{
    /// <summary>
    /// Builds the phase 2 grey room from code, so the scene can be rebuilt and reviewed as text:
    ///
    ///   Unity -batchmode -quit -projectPath . -executeMethod GeoClassVR.EditorTools.SceneBuilder.Build
    ///
    /// A floor you can teleport on, a table where the terrain will stand in phase 3, three teleport pads, and a panel
    /// with Georgian and English text and the frame rate. The player is the XR Origin from the XR Interaction Toolkit's
    /// Starter Assets, set to teleport and snap turn only: no smooth movement, which is what causes VR sickness.
    /// </summary>
    public static class SceneBuilder
    {
        public const string ScenePath = "Assets/GeoClassVR/Scenes/GreyRoom.unity";
        const string FontPath = "Assets/GeoClassVR/Fonts/NotoSansGeorgian-Regular.ttf";
        const string FontAssetPath = "Assets/GeoClassVR/Fonts/NotoSansGeorgian SDF.asset";
        const string MaterialFolder = "Assets/GeoClassVR/Materials";

        public static void Build()
        {
            var scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);

            var light = new GameObject("Sun").AddComponent<Light>();
            light.type = LightType.Directional;
            light.shadows = LightShadows.None;
            light.intensity = 1.1f;
            light.transform.rotation = Quaternion.Euler(50f, -30f, 0f);
            RenderSettings.ambientMode = AmbientMode.Flat;
            RenderSettings.ambientLight = new Color(0.55f, 0.57f, 0.6f);

            var floorMat = Material("Floor", new Color(0.42f, 0.44f, 0.46f));
            var wallMat = Material("Wall", new Color(0.7f, 0.72f, 0.74f));
            var tableMat = Material("Table", new Color(0.36f, 0.3f, 0.25f));
            var padMat = Material("Pad", new Color(0f, 0.47f, 0.42f)); // GeoClass teal

            var floor = GameObject.CreatePrimitive(PrimitiveType.Plane);
            floor.name = "Floor";
            floor.transform.localScale = new Vector3(1.2f, 1f, 1.2f); // 12 m × 12 m
            floor.GetComponent<Renderer>().sharedMaterial = floorMat;
            floor.AddComponent<TeleportationArea>();

            Wall("Wall N", new Vector3(0f, 1.5f, 6f), new Vector3(12f, 3f, 0.2f), wallMat);
            Wall("Wall S", new Vector3(0f, 1.5f, -6f), new Vector3(12f, 3f, 0.2f), wallMat);
            Wall("Wall E", new Vector3(6f, 1.5f, 0f), new Vector3(0.2f, 3f, 12f), wallMat);
            Wall("Wall W", new Vector3(-6f, 1.5f, 0f), new Vector3(0.2f, 3f, 12f), wallMat);

            // The terrain table of phase 3: about 1 m across, at waist height.
            var table = GameObject.CreatePrimitive(PrimitiveType.Cube);
            table.name = "Terrain Table";
            table.transform.position = new Vector3(0f, 0.4f, 1.6f);
            table.transform.localScale = new Vector3(1.4f, 0.8f, 1.1f);
            table.GetComponent<Renderer>().sharedMaterial = tableMat;

            Pad("Pad Front", new Vector3(0f, 0.01f, 0.4f), padMat);
            Pad("Pad Left", new Vector3(-1.6f, 0.01f, 1.6f), padMat, 90f);
            Pad("Pad Right", new Vector3(1.6f, 0.01f, 1.6f), padMat, -90f);

            var font = FontAsset();
            Panel(font);
            XrOrigin();

            ProjectSetup.EnsureFolder(Path.GetDirectoryName(ScenePath).Replace('\\', '/'));
            EditorSceneManager.SaveScene(scene, ScenePath);
            EditorBuildSettings.scenes = new[] { new EditorBuildSettingsScene(ScenePath, true) };
            AssetDatabase.SaveAssets();
            Debug.Log("GeoClassVR scene: built " + ScenePath);
        }

        static Material Material(string name, Color color)
        {
            ProjectSetup.EnsureFolder(MaterialFolder);
            var path = $"{MaterialFolder}/{name}.mat";
            var mat = AssetDatabase.LoadAssetAtPath<Material>(path);
            if (mat == null)
            {
                mat = new Material(Shader.Find("Universal Render Pipeline/Simple Lit"));
                AssetDatabase.CreateAsset(mat, path);
            }
            mat.SetColor("_BaseColor", color);
            EditorUtility.SetDirty(mat);
            return mat;
        }

        static void Wall(string name, Vector3 position, Vector3 size, Material mat)
        {
            var wall = GameObject.CreatePrimitive(PrimitiveType.Cube);
            wall.name = name;
            wall.transform.position = position;
            wall.transform.localScale = size;
            wall.GetComponent<Renderer>().sharedMaterial = mat;
        }

        /// <summary>A round pad that teleports the user onto it, facing the table.</summary>
        static void Pad(string name, Vector3 position, Material mat, float yaw = 0f)
        {
            var pad = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
            pad.name = name;
            pad.transform.position = position;
            pad.transform.rotation = Quaternion.Euler(0f, yaw, 0f);
            pad.transform.localScale = new Vector3(0.7f, 0.01f, 0.7f);
            pad.GetComponent<Renderer>().sharedMaterial = mat;
            var anchor = pad.AddComponent<TeleportationAnchor>();
            anchor.matchOrientation = MatchOrientation.TargetUpAndForward;
        }

        /// <summary>
        /// A TextMeshPro font asset from Noto Sans Georgian (SIL OFL), dynamic, so the atlas fills with the glyphs used
        /// at run time: Georgian and Latin from one font.
        /// </summary>
        static TMP_FontAsset FontAsset()
        {
            var existing = AssetDatabase.LoadAssetAtPath<TMP_FontAsset>(FontAssetPath);
            if (existing != null) return existing;
            var font = AssetDatabase.LoadAssetAtPath<Font>(FontPath);
            var asset = TMP_FontAsset.CreateFontAsset(font, 90, 9, UnityEngine.TextCore.LowLevel.GlyphRenderMode.SDFAA, 1024, 1024, AtlasPopulationMode.Dynamic, true);
            asset.name = "NotoSansGeorgian SDF";
            AssetDatabase.CreateAsset(asset, FontAssetPath);
            AssetDatabase.AddObjectToAsset(asset.atlasTexture, asset);
            AssetDatabase.AddObjectToAsset(asset.material, asset);
            AssetDatabase.SaveAssets();
            return asset;
        }

        /// <summary>A world-space panel on the far wall: title, a line in each language, and the frame rate.</summary>
        static void Panel(TMP_FontAsset font)
        {
            var canvasGo = new GameObject("Info Panel", typeof(Canvas));
            var canvas = canvasGo.GetComponent<Canvas>();
            canvas.renderMode = RenderMode.WorldSpace;
            var rect = canvasGo.GetComponent<RectTransform>();
            rect.sizeDelta = new Vector2(1600f, 900f);
            rect.localScale = Vector3.one * 0.001f; // 1.6 m × 0.9 m
            rect.position = new Vector3(0f, 1.7f, 5.85f);

            var background = new GameObject("Background", typeof(RectTransform), typeof(UnityEngine.UI.Image));
            background.transform.SetParent(canvasGo.transform, false);
            Stretch(background.GetComponent<RectTransform>());
            background.GetComponent<UnityEngine.UI.Image>().color = new Color(0.08f, 0.1f, 0.12f, 1f);

            Text(canvasGo.transform, font, "Title", "GeoClass VR", 120f, new Vector2(0f, 260f));
            Text(canvasGo.transform, font, "Georgian", "საცდელი ოთახი: ტელეპორტი სტიკით, მობრუნება 30°-ით.", 56f, new Vector2(0f, 60f));
            Text(canvasGo.transform, font, "English", "Test room: teleport with the thumbstick, turn in 30° steps.", 48f, new Vector2(0f, -60f));
            var fps = Text(canvasGo.transform, font, "Frame Rate", "FPS", 64f, new Vector2(0f, -260f));
            fps.gameObject.AddComponent<FrameRateLabel>();
        }

        static TextMeshProUGUI Text(Transform parent, TMP_FontAsset font, string name, string value, float size, Vector2 position)
        {
            var go = new GameObject(name, typeof(RectTransform), typeof(TextMeshProUGUI));
            go.transform.SetParent(parent, false);
            var rect = go.GetComponent<RectTransform>();
            rect.sizeDelta = new Vector2(1500f, 160f);
            rect.anchoredPosition = position;
            var text = go.GetComponent<TextMeshProUGUI>();
            text.font = font;
            text.text = value;
            text.fontSize = size;
            text.alignment = TextAlignmentOptions.Center;
            text.color = Color.white;
            text.textWrappingMode = TextWrappingModes.Normal;
            return text;
        }

        static void Stretch(RectTransform rect)
        {
            rect.anchorMin = Vector2.zero;
            rect.anchorMax = Vector2.one;
            rect.offsetMin = Vector2.zero;
            rect.offsetMax = Vector2.zero;
        }

        /// <summary>
        /// The Starter Assets' XR Origin, with smooth movement and smooth turning off (teleport and 30° snap turn).
        /// </summary>
        static void XrOrigin()
        {
            var prefabPath = AssetDatabase.FindAssets("\"XR Origin (XR Rig)\" t:Prefab")
                .Select(AssetDatabase.GUIDToAssetPath)
                .FirstOrDefault(p => p.Contains("Starter Assets"));
            if (prefabPath == null) throw new FileNotFoundException("XR Interaction Toolkit Starter Assets are not imported; run ProjectSetup.Run first");
            var origin = (GameObject)PrefabUtility.InstantiatePrefab(AssetDatabase.LoadAssetAtPath<GameObject>(prefabPath));
            origin.transform.position = new Vector3(0f, 0f, 0.4f);

            foreach (var component in origin.GetComponentsInChildren<MonoBehaviour>(true))
            {
                var so = new SerializedObject(component);
                var changed = false;
                foreach (var field in new[] { "m_SmoothMotionEnabled", "m_SmoothTurnEnabled" })
                {
                    var property = so.FindProperty(field);
                    if (property != null && property.propertyType == SerializedPropertyType.Boolean && property.boolValue)
                    {
                        property.boolValue = false;
                        changed = true;
                    }
                }
                var snap = so.FindProperty("m_TurnAmount");
                if (snap != null && component.GetType().Name == "SnapTurnProvider")
                {
                    snap.floatValue = 30f;
                    changed = true;
                }
                if (changed) so.ApplyModifiedPropertiesWithoutUndo();
            }

            // The camera clears to a calm grey: no skybox to render.
            var camera = origin.GetComponentInChildren<Camera>(true);
            if (camera != null)
            {
                camera.clearFlags = CameraClearFlags.SolidColor;
                camera.backgroundColor = new Color(0.2f, 0.22f, 0.24f);
                var data = camera.GetUniversalAdditionalCameraData();
                data.renderPostProcessing = false;
                data.renderShadows = false;
            }
        }
    }
}
