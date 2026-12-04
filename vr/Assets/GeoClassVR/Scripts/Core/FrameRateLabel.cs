using TMPro;
using UnityEngine;

namespace GeoClassVR.Core
{
    /// <summary>
    /// Shows the frame rate on a panel in the room, averaged over half a second, so a headset test shows at a glance
    /// whether the app holds the 72 Hz the Quest needs. Nothing is logged or sent anywhere.
    /// </summary>
    [RequireComponent(typeof(TMP_Text))]
    public class FrameRateLabel : MonoBehaviour
    {
        [SerializeField] string prefix = "FPS";
        [SerializeField] float interval = 0.5f;

        TMP_Text _label;
        int _frames;
        float _elapsed;

        void Awake() => _label = GetComponent<TMP_Text>();

        void Update()
        {
            _frames++;
            _elapsed += Time.unscaledDeltaTime;
            if (_elapsed < interval) return;
            _label.text = $"{prefix} {FramesPerSecond(_frames, _elapsed):0}";
            _frames = 0;
            _elapsed = 0f;
        }

        /// <summary>Frames per second over a span; 0 for an empty span.</summary>
        public static float FramesPerSecond(int frames, float seconds) => seconds > 0f ? frames / seconds : 0f;
    }
}
