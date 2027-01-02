import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../a11y.dart';
import '../l10n.dart';
import '../map_credit.dart';
import 'river_data.dart';
import 'river_map_view.dart';

Future<RiverData> loadRiverData([AssetBundle? bundle]) async {
  final from = bundle ?? rootBundle;
  Future<List<int>> bytes(String f) async => (await from.load('assets/rivers/$f')).buffer.asUint8List();
  return RiverData.decode((
    area: await from.loadString('assets/rivers/area.json', cache: false),
    dem: await bytes('dem.u16.gz'),
    rivers: await bytes('rivers.json.gz'),
    basins: await bytes('basins.u16.gz'),
  ));
}

/// The river map to look around in: which system, 3D or flat, names, moving water, and a card about the river
/// touched.
class RiverMapPage extends StatefulWidget {
  final S s;
  final Future<RiverData> Function() load;
  const RiverMapPage({super.key, required this.s, this.load = loadRiverData});

  @override
  State<RiverMapPage> createState() => _RiverMapPageState();
}

class _RiverMapPageState extends State<RiverMapPage> {
  late Future<RiverData> _data = widget.load();
  final _view = GlobalKey<RiverMapViewState>();
  River? system, picked;
  bool flat = false, names = true, flow = true, basin = true;
  S get s => widget.s;

  /// The systems to choose from: the largest, by what flows into them, that a teacher would name.
  static const _systems = [
    'მტკვარი', 'რიონი', 'ენგური', 'ალაზანი', 'იორი', 'არაგვი', 'დიდი ლიახვი', 'ხრამი', 'ყვირილა', 'ცხენისწყალი',
    'კოდორი', 'ბზიფი', 'ჭოროხი', 'სუფსა', 'ხობი', 'თერგი', //
  ];

  void _slow() {
    if (!mounted) return;
    setState(() => flat = true);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s['rivers_slow'])));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(s['rivers_title']),
      actions: [
        IconButton(
          key: const Key('rivers_reset'),
          tooltip: s['relief3d_reset'],
          icon: const Icon(Icons.restart_alt),
          onPressed: () => _view.currentState?.reset(),
        ),
        TextButton(
          key: const Key('rivers_flat'),
          onPressed: () => setState(() => flat = !flat),
          child: Text(flat ? '3D' : '2D', style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
        PopupMenuButton<String>(
          key: const Key('rivers_menu'),
          tooltip: s['rivers_menu'],
          icon: const Icon(Icons.layers_outlined),
          onSelected: (v) => setState(() {
            if (v == 'names') names = !names;
            if (v == 'flow') flow = !flow;
            if (v == 'basin') basin = !basin;
          }),
          itemBuilder: (_) => [
            CheckedPopupMenuItem(value: 'names', checked: names, child: Text(s['rivers_names'])),
            CheckedPopupMenuItem(value: 'flow', checked: flow, child: Text(s['rivers_flow'])),
            CheckedPopupMenuItem(value: 'basin', checked: basin, child: Text(s['rivers_basin'])),
          ],
        ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: FutureBuilder(
        future: _data,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(s['rivers_failed']),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: () => setState(() {
                      _data = widget.load()..ignore();
                    }),
                    child: Text(s['retry']),
                  ),
                ],
              ),
            );
          }
          final data = snap.data;
          if (data == null) return const Center(child: CircularProgressIndicator());
          return _body(data);
        },
      ),
    ),
  );

  Widget _body(RiverData data) {
    final choices = [for (final n in _systems) ...data.rivers.where((r) => r.ka == n && r.km > 20).take(1)];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Named(
            s['rivers_system'],
            child: DropdownButton<River?>(
              key: const Key('rivers_system'),
              isExpanded: true,
              value: system,
              items: [
                DropdownMenuItem(child: Text(s['rivers_all'])),
                for (final r in choices) DropdownMenuItem(value: r, child: Text(r.name(s.lang))),
              ],
              onChanged: (r) => setState(() {
                system = r;
                picked = r;
              }),
            ),
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: RiverMapView(
                  key: _view,
                  data: data,
                  s: s,
                  system: system,
                  picked: picked,
                  flat: flat,
                  names: names,
                  flow: flow,
                  basin: basin,
                  onPick: (r) => setState(() => picked = r),
                  onSlow: _slow,
                ),
              ),
              if (picked != null)
                Positioned(
                  left: 8,
                  top: 8,
                  child: RiverCard(data: data, river: picked!, s: s, onClose: () => setState(() => picked = null)),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: Column(
            children: [
              Text(
                s[flat ? 'rivers_hint_flat' : 'rivers_hint'],
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              MapCredit(riverCredits(data, flat: flat)),
            ],
          ),
        ),
      ],
    );
  }
}

/// A few words about one river. Every line comes from the catalogue.
class RiverCard extends StatelessWidget {
  final RiverData data;
  final River river;
  final S s;
  final VoidCallback? onClose;

  /// Left out where the way to the sea is told already.
  final bool way;
  const RiverCard({super.key, required this.data, required this.river, required this.s, this.onClose, this.way = true});

  @override
  Widget build(BuildContext context) {
    final r = river;
    final sea = s[r.sea == Sea.black ? 'rivers_black' : 'rivers_caspian'];
    final down = [for (final w in data.wayDown(r)) w.name(s.lang), sea];
    final joins = data.tributaries(r).length;
    final lines = [
      s.f('rivers_length', [r.km.round()]),
      if (r.to != null)
        s.f('rivers_into', [data.rivers[r.to!].name(s.lang)])
      else
        s.f(r.mouth == EndKind.border ? 'rivers_abroad' : 'rivers_reaches', [sea]),
      if (way && r.to != null) s.f('rivers_way', [down.join(' > ')]),
      if (joins > 0) s.f('rivers_tributaries', [joins]),
    ];
    return Card(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 260),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(child: Text(r.name(s.lang), style: Theme.of(context).textTheme.titleMedium)),
                  if (onClose != null)
                    IconButton(
                      key: const Key('rivers_card_close'),
                      tooltip: s['close'],
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: onClose,
                    ),
                ],
              ),
              for (final l in lines) Text(l, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
