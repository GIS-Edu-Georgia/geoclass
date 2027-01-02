import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'a11y.dart';
import 'settings.dart';

const _contact = 'aigroegsig@gmail.com';

/// How far a feature goes. [full] only after its tests and a check on a real device (test/accessibility_page_test.dart);
/// [unused] where the app has nothing that needs it.
enum Support { full, partly, limited, planned, unused }

typedef Feature = ({String name, Support support, String about});
typedef FeatureGroup = ({IconData icon, String name, List<Feature> features});
typedef AccessibilityText = ({
  String intro,
  String untested,
  List<FeatureGroup> groups,
  List<String> tips,
  String closing,
});

/// Games of which a part can be done by a screen reader: the task or the answer is text.
const partlyWithoutSight = ['travel', 'order', 'evidence', 'profile', 'thematic', 'zones', 'mystery', 'spin'];

/// Games whose task is seen on a map or a picture, with no text instead of it yet.
const needSight = [
  'coordinates',
  'aerial',
  'mapping',
  'cards',
  'plates',
  'puzzle',
  'layout',
  'slope',
  'viewshed',
  'watershed',
  'hydro',
  'least-cost',
  'emergency',
  'timelapse',
  'duel',
  'turning',
  'rings',
  'mountains',
  'rivers',
];

/// Said only as far as it is true. When something is added or found missing, change it here too, in both languages.
const accessibilityTexts = <String, AccessibilityText>{
  'ka': (
    intro:
        'GeoClass ცდილობს, გეოგრაფიული განათლება ყველა მოსწავლისთვის უფრო ხელმისაწვდომი და თანაბარი გახადოს.\n\n'
        'აქ შეგიძლია მოირგო აპლიკაციის გამოყენების პირობები შენი საჭიროებების მიხედვით. ჩვენ ეტაპობრივად '
        'ვაუმჯობესებთ ხელმისაწვდომობის შესაძლებლობებს, რათა თითოეულ მოსწავლეს შეეძლოს გეოგრაფიული ცოდნის მიღება, '
        'თამაშებში მონაწილეობა და დავალებების შესრულება მისთვის მოსახერხებელი გზით.',
    untested:
        'შშმ მოსწავლეებთან და ეკრანის წამკითხველის ხმით აპი ჯერ არ გამოგვიცდია. ამიტომ „სრულად მხარდაჭერილია“ ჯერ '
        'არაფერს აწერია.',
    groups: [
      (
        icon: Icons.visibility_outlined,
        name: 'მხედველობა',
        features: [
          (
            name: 'ტექსტის გაზრდა',
            support: Support.partly,
            about: 'ტექსტი ორჯერ დიდი შეიძლება გახდეს. რუკის სურათზე დაწერილი სახელები არ იზრდება.',
          ),
          (
            name: 'მაღალი კონტრასტი',
            support: Support.partly,
            about: 'მოქმედებს ტექსტზე, ღილაკებსა და ჩარჩოებზე. რუკების, ფოტოებისა და თამაშის ფერები იგივე რჩება.',
          ),
          (
            name: 'ეკრანის წამკითხველი',
            support: Support.limited,
            about: 'ღილაკებსა და ველებს სახელი აქვს. რუკა და ფოტო არ იკითხება.',
          ),
          (
            name: 'სურათის აღწერა',
            support: Support.limited,
            about: 'ფოტოს სახელი აქვს, მაგრამ რა ჩანს მასზე, არ წერია.',
          ),
          (
            name: 'რუკა და დიაგრამა ტექსტად',
            support: Support.limited,
            about: 'აღწერა მხოლოდ „რელიეფის პროფილის“ გრაფიკსა და თამაშ „რომელი ზონაა?“-ს რუკას აქვს.',
          ),
        ],
      ),
      (
        icon: Icons.hearing_outlined,
        name: 'სმენა',
        features: [
          (
            name: 'შეტყობინებები ეკრანზე',
            support: Support.partly,
            about: 'აპში ყველა შეტყობინება იწერება. თამაშში „რუკის დუელი“ მოსწავლე პასუხს ხმამაღლა ამბობს.',
          ),
          (name: 'ხმის ტექსტური შესატყვისი', support: Support.unused, about: 'აპი ხმას არ უშვებს.'),
          (name: 'ვიდეოს სუბტიტრები', support: Support.unused, about: 'აპში ვიდეო არ არის.'),
        ],
      ),
      (
        icon: Icons.touch_app_outlined,
        name: 'მართვა და მოძრაობა',
        features: [
          (
            name: 'კლავიატურით მართვა',
            support: Support.partly,
            about:
                'ღილაკებზე Tab-ით გადადიხარ და არჩეულს ჩარჩო აქვს. რუკაზე წერტილის დასმა მხოლოდ შეხებით ან '
                'მაუსით შეიძლება. შემოწმებულია საიტზე, Android-ზე ჯერ არა.',
          ),
          (
            name: 'დიდი ღილაკები',
            support: Support.partly,
            about: 'მთავარი ღილაკები დიდია, ზოგი ხატულა და ბმული კი პატარა.',
          ),
          (
            name: 'გადათრევის ნაცვლად სხვა გზა',
            support: Support.limited,
            about: 'თამაშს „დაალაგე რიგზე“ ისრებიც აქვს. „რუკის ფაზლი“ და „რუკის გაფორმება“ გადათრევას მოითხოვს.',
          ),
          (
            name: 'რთული ჟესტების გარეშე',
            support: Support.partly,
            about: 'რუკა ღილაკებით დიდდება და პატარავდება, ორი თითი საჭირო არ არის.',
          ),
        ],
      ),
      (
        icon: Icons.lightbulb_outline,
        name: 'სწავლა და აღქმა',
        features: [
          (
            name: 'მარტივი ინსტრუქციები',
            support: Support.partly,
            about: 'დავალებები მოკლედ არის ახსნილი. მოსწავლეებთან ეს ჯერ არ შეგვიმოწმებია.',
          ),
          (
            name: 'დამატებითი დრო',
            support: Support.limited,
            about: 'დროიან თამაშებში მასწავლებელი დროს მთელ კლასს უცვლის, ერთ მოსწავლეს ვერა.',
          ),
          (name: 'ეტაპობრივი ჩვენება', support: Support.limited, about: 'ნაბიჯებად მხოლოდ ზოგი გვერდია დაყოფილი.'),
          (
            name: 'შეცდომის ახსნა',
            support: Support.partly,
            about: 'შეცდომა ტექსტით იწერება. ბარათებში ის ძალიან მალე ქრება.',
          ),
          (
            name: 'ნაკლები ანიმაცია',
            support: Support.partly,
            about: 'გვერდები, ფანჯრები და მენიუ მაშინვე იხსნება. ჩატვირთვის რგოლი მაინც ტრიალებს.',
          ),
        ],
      ),
      (
        icon: Icons.map_outlined,
        name: 'რუკები',
        features: [
          (name: 'ობიექტების სია', support: Support.planned, about: 'რუკაზე რა არის და სად, ტექსტად წაიკითხავ.'),
          (name: 'მონაცემები სხვა სახით', support: Support.limited, about: 'ზოგ თამაშში რიცხვები რუკის გარეთაც წერია.'),
          (
            name: 'სახელით ძებნა',
            support: Support.partly,
            about: 'მოსწავლეს ძებნა მხოლოდ თამაშში „სად გსურს მოგზაურობა?“ აქვს.',
          ),
          (
            name: 'დავალების სხვა გზა',
            support: Support.limited,
            about: 'ადგილის არჩევა ძებნით და დალაგება ისრებით უკვე შეიძლება. სხვა რუკებზე ჯერ არა.',
          ),
        ],
      ),
    ],
    tips: [
      'გაკვეთილამდე თამაში თვითონ სცადე იმავე მოწყობილობით, რომელსაც მოსწავლე გამოიყენებს.',
      'დროიან თამაშში მთელ კლასს მეტი დრო მიეცი. ასე არავინ გამოირჩევა.',
      'სადაც რუკის დანახვაა საჭირო, მოსწავლეებმა წყვილში იმუშაონ: ერთი აღწერს, მეორე წყვეტს.',
      'ყველა თამაში ყველასთვის ღიაა. აპი არავის არაფერს უმალავს და შეზღუდვის შესახებ არ ეკითხება.',
    ],
    closing: 'ყველას აქვს სწავლისა და აღმოჩენის თანაბარი შესაძლებლობის უფლება.',
  ),
  'en': (
    intro:
        'GeoClass strives to make geography education more accessible and equal for every student.\n\n'
        'Here you can adapt how you use the app to your needs. We are improving accessibility step by step, so that '
        'every student can learn geography, take part in games and complete tasks in the way that suits them.',
    untested:
        'The app has not been tried with students with disabilities, or with the voice of a screen reader, yet. '
        'That is why nothing here says “Fully supported” so far.',
    groups: [
      (
        icon: Icons.visibility_outlined,
        name: 'Vision',
        features: [
          (
            name: 'Larger text',
            support: Support.partly,
            about: 'Text can be up to twice as large. Names drawn into a map picture do not grow.',
          ),
          (
            name: 'High contrast',
            support: Support.partly,
            about: 'Works for text, buttons and borders. The colours of maps, photos and games stay the same.',
          ),
          (
            name: 'Screen reader',
            support: Support.limited,
            about: 'Buttons and fields have names. Maps and photos cannot be read.',
          ),
          (
            name: 'Descriptions of pictures',
            support: Support.limited,
            about: 'A photo has a name, but nothing says what is in it.',
          ),
          (
            name: 'Maps and charts as text',
            support: Support.limited,
            about: 'Only the chart in “Terrain profile” and the map in “Which zone is it?” have a description.',
          ),
        ],
      ),
      (
        icon: Icons.hearing_outlined,
        name: 'Hearing',
        features: [
          (
            name: 'Messages on the screen',
            support: Support.partly,
            about: 'Every message in the app is written. In “Map duel” the student says the answer aloud.',
          ),
          (name: 'Text instead of sound', support: Support.unused, about: 'The app plays no sound.'),
          (name: 'Video captions', support: Support.unused, about: 'There is no video in the app.'),
        ],
      ),
      (
        icon: Icons.touch_app_outlined,
        name: 'Control and movement',
        features: [
          (
            name: 'Keyboard',
            support: Support.partly,
            about:
                'Tab moves between the buttons, and the chosen one has a frame. Placing a point on a map needs touch '
                'or a mouse. Checked on the website, not on Android yet.',
          ),
          (
            name: 'Large buttons',
            support: Support.partly,
            about: 'The main buttons are large; some icons and links are small.',
          ),
          (
            name: 'Another way than dragging',
            support: Support.limited,
            about: '“Put in order” has arrows too. “Map puzzle” and “Map layout” need dragging.',
          ),
          (
            name: 'No difficult gestures',
            support: Support.partly,
            about: 'Maps zoom in and out with buttons; two fingers are not needed.',
          ),
        ],
      ),
      (
        icon: Icons.lightbulb_outline,
        name: 'Learning and perception',
        features: [
          (
            name: 'Simple instructions',
            support: Support.partly,
            about: 'Tasks are explained briefly. We have not checked this with students yet.',
          ),
          (
            name: 'Extra time',
            support: Support.limited,
            about: 'In timed games the teacher changes the time for the whole class, not for one student.',
          ),
          (name: 'Step by step', support: Support.limited, about: 'Only some pages are divided into steps.'),
          (
            name: 'Explained mistakes',
            support: Support.partly,
            about: 'A mistake is shown in words. In the cards game it disappears very quickly.',
          ),
          (
            name: 'Less animation',
            support: Support.partly,
            about: 'Pages, windows and menus open at once. The loading circle still turns.',
          ),
        ],
      ),
      (
        icon: Icons.map_outlined,
        name: 'Maps',
        features: [
          (
            name: 'List of objects',
            support: Support.planned,
            about: 'You will be able to read what is on the map, and where.',
          ),
          (
            name: 'Data in another form',
            support: Support.limited,
            about: 'In some games the numbers are written outside the map too.',
          ),
          (
            name: 'Search by name',
            support: Support.partly,
            about: 'Students can search only in “Where would you travel?”.',
          ),
          (
            name: 'Another way to do the task',
            support: Support.limited,
            about: 'Choosing a place by search and ordering with arrows already work. On other maps, not yet.',
          ),
        ],
      ),
    ],
    tips: [
      'Before the lesson, try the game yourself on the same kind of device the student will use.',
      'In a timed game, give the whole class more time. Then nobody stands out.',
      'Where the map must be seen, let students work in pairs: one describes, the other decides.',
      'Every game is open to everyone. The app hides nothing from anyone and does not ask about disabilities.',
    ],
    closing: 'Everyone has the right to an equal chance to learn and discover.',
  ),
};

/// Settings → Accessibility: three settings for the whole app, then what is supported and how far.
class AccessibilityPage extends StatelessWidget {
  final Settings settings;
  const AccessibilityPage({super.key, required this.settings});

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: settings, builder: (context, _) => _page(context));

  Widget _page(BuildContext context) {
    final s = settings.s;
    final t = accessibilityTexts[s.lang] ?? accessibilityTexts['en']!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final quiet = theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant);
    // Large text needs the whole width, or its words are broken.
    final large = textGrowth(context) > 1.4;
    final wide = MediaQuery.sizeOf(context).width >= 720;

    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Semantics(header: true, child: Text(text, style: theme.textTheme.titleMedium)),
    );

    Widget row(IconData icon, Color color, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ],
      ),
    );

    Widget toggle(String key, IconData icon, bool value, ValueChanged<bool> onChanged) => SwitchListTile(
      key: Key(key),
      contentPadding: EdgeInsets.zero,
      secondary: large ? null : Icon(icon),
      title: Text(s[key]),
      subtitle: Text('${s['${key}_hint']} ${s['${key}_limit']}'),
      value: value,
      onChanged: onChanged,
    );

    // The word always stands beside the colour and the icon.
    Widget support(Support support) {
      final (icon, color) = switch (support) {
        Support.full => (Icons.check_circle, goodColour(context)),
        Support.partly => (Icons.contrast, colors.primary),
        Support.limited => (Icons.error_outline, halfColour(context)),
        Support.planned => (Icons.schedule, colors.onSurfaceVariant),
        Support.unused => (Icons.remove_circle_outline, colors.onSurfaceVariant),
      };
      return Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 6),
          Expanded(
            child: Text(s['access_${support.name}'], style: theme.textTheme.labelLarge?.copyWith(color: color)),
          ),
        ],
      );
    }

    Widget feature(Feature f) => MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(f.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            support(f.support),
            const SizedBox(height: 2),
            Text(f.about),
          ],
        ),
      ),
    );

    Widget fold(String key, IconData icon, String name, List<Widget> children) => Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: Key('access_group_$key'),
        initiallyExpanded: wide,
        shape: const Border(),
        leading: large ? null : Icon(icon, color: colors.primary),
        title: Text(name),
        childrenPadding: EdgeInsets.fromLTRB(large ? 8 : 16, 0, large ? 8 : 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );

    Widget games(String name, List<String> ids) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
          for (final id in ids) Padding(padding: const EdgeInsets.only(top: 2), child: Text('• ${s['game_$id']}')),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: FittedBox(fit: BoxFit.scaleDown, child: Text(s['access_title'])),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            // Not a ListView: the page's height changes under the finger when the text size does.
            child: _SteadyScroll(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    margin: EdgeInsets.zero,
                    color: colors.primaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(t.intro, style: TextStyle(color: colors.onPrimaryContainer)),
                    ),
                  ),
                  title(s['access_mine']),
                  Text(s['text_size'], style: theme.textTheme.bodyLarge),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final size in textSizes)
                        Builder(
                          builder: (chip) => ChoiceChip(
                            key: Key('text_size_${(size * 100).round()}'),
                            label: Text('${(size * 100).round()}%'),
                            tooltip: s.f('text_size_name', [(size * 100).round()]),
                            selected: settings.textSize == size,
                            onSelected: (_) {
                              // The text above grows too, and would push the choice away.
                              _SteadyScroll.hold(chip);
                              settings.setTextSize(size);
                            },
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('${s['text_size_hint']} ${s['text_size_limit']}', style: quiet),
                  const SizedBox(height: 8),
                  toggle('high_contrast', Icons.contrast, settings.highContrast, settings.setHighContrast),
                  toggle(
                    'reduce_motion',
                    Icons.motion_photos_off_outlined,
                    settings.reduceMotion,
                    settings.setReduceMotion,
                  ),
                  Text(s['access_device'], style: quiet),
                  title(s['access_state']),
                  row(Icons.info_outline, colors.onSurfaceVariant, t.untested),
                  const SizedBox(height: 8),
                  for (final (i, g) in t.groups.indexed)
                    fold('$i', g.icon, g.name, [for (final f in g.features) feature(f)]),
                  fold('games', Icons.record_voice_over_outlined, s['access_games'], [
                    games(s['access_games_partly'], partlyWithoutSight),
                    games(s['access_games_sight'], needSight),
                  ]),
                  fold('tips', Icons.school_outlined, s['access_tips'], [
                    for (final tip in t.tips) row(Icons.arrow_right, colors.primary, tip),
                  ]),
                  title(s['access_write']),
                  Text(s['access_write_hint']),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.mail_outline),
                    title: const Text(_contact),
                    onTap: () => launchUrl(Uri(scheme: 'mailto', path: _contact)),
                  ),
                  const SizedBox(height: 16),
                  Text(t.closing, textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A scrolled page in which a held widget keeps its place on the screen while the text above it changes size.
///
/// The page is moved in the same frame that lays out the new text. A frame later is too late for a screen reader: it has
/// already seen its button jump, or leave the screen, and starts reading from another place.
class _SteadyScroll extends StatefulWidget {
  final Widget child;
  const _SteadyScroll({required this.child});

  /// Keeps [widget] where it is now, during the next frame only.
  static void hold(BuildContext widget) => widget.findAncestorStateOfType<_SteadyScrollState>()?._hold(widget);

  @override
  State<_SteadyScroll> createState() => _SteadyScrollState();
}

class _SteadyScrollState extends State<_SteadyScroll> {
  final _content = GlobalKey();
  late final _controller = _SteadyController(_heldOffset);
  BuildContext? _held;
  double _y = 0;

  void _hold(BuildContext widget) {
    _held = widget;
    _y = _top(widget)! - _controller.offset;
    WidgetsBinding.instance.addPostFrameCallback((_) => _held = null);
  }

  /// How far down the page [widget] is.
  double? _top(BuildContext widget) {
    final box = widget.mounted ? widget.findRenderObject() : null;
    return box == null
        ? null
        : MatrixUtils.transformPoint(box.getTransformTo(_content.currentContext!.findRenderObject()), Offset.zero).dy;
  }

  double? _heldOffset() {
    final held = _held;
    final top = held == null ? null : _top(held);
    return top == null ? null : top - _y;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    controller: _controller,
    child: Padding(key: _content, padding: const EdgeInsets.all(16), child: widget.child),
  );
}

class _SteadyController extends ScrollController {
  final double? Function() heldOffset;
  _SteadyController(this.heldOffset);

  @override
  ScrollPosition createScrollPosition(ScrollPhysics physics, ScrollContext context, ScrollPosition? oldPosition) =>
      _SteadyPosition(heldOffset, physics: physics, context: context, oldPosition: oldPosition);
}

class _SteadyPosition extends ScrollPositionWithSingleContext {
  final double? Function() heldOffset;
  _SteadyPosition(this.heldOffset, {required super.physics, required super.context, super.oldPosition});

  /// Called while the page is laid out, when its new height is known and nothing is drawn yet.
  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    if (heldOffset() case final offset?) correctPixels(offset.clamp(minScrollExtent, maxScrollExtent));
    return super.applyContentDimensions(minScrollExtent, maxScrollExtent);
  }
}
