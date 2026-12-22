import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../a11y.dart';
import '../geo_map.dart';
import '../l10n.dart';
import '../models.dart';
import '../places.dart';
import '../queue.dart';
import '../session_page.dart';
import '../settings.dart';
import '../student_message.dart';
import '../travel/assignment.dart';
import '../travel/assignment_card.dart';
import '../travel/kept_answer.dart';
import 'game.dart';

/// Travel: each student pins a place they'd like to go and says why, how and with whom.
class TravelGame extends GameModule {
  const TravelGame();

  @override
  String get id => 'travel';
  @override
  IconData get icon => Icons.travel_explore;
  @override
  bool get hasSetup => false;

  @override
  Future<Map<String, dynamic>?> setup(BuildContext context, S s, String lang) async => const {};

  @override
  Widget teacherSession(Settings settings, SessionInfo session, {bool showQr = false}) =>
      TravelSessionPage(settings: settings, session: session, showQrOnOpen: showQr);

  @override
  Widget play(PlayContext ctx) => TravelPlay(ctx: ctx);

  // The presentation is prepared at home, often after the teacher has closed the session: the answer and the
  // assignment stay on screen.
  @override
  Widget playStopped(PlayContext ctx, String status) => TravelPlay(ctx: ctx, stopped: status);
}

enum _Stage { loading, form, sent, queued }

// How often the page with the answer asks whether the teacher sent an assignment or changed it.
const _follow = Duration(seconds: 15);
const _followSlow = Duration(minutes: 1);
const _followFastFor = Duration(minutes: 10);

/// The student's travel form. One answer per student: sending again replaces the earlier one. Then the answer
/// stays on screen, with the presentation assignment if the teacher sends one.
class TravelPlay extends StatefulWidget {
  final PlayContext ctx;

  /// 'paused' or 'closed' when the session takes no answers now; null while it is open.
  final String? stopped;
  const TravelPlay({super.key, required this.ctx, this.stopped});
  @override
  State<TravelPlay> createState() => _TravelPlayState();
}

class _TravelPlayState extends State<TravelPlay> with WidgetsBindingObserver {
  late final _queue = SubmissionQueue(widget.ctx.token, widget.ctx.api.submit);
  final _map = MapController();
  final _placeCtl = TextEditingController();
  final _reasonCtl = TextEditingController();
  final _searchCtl = TextEditingController();
  Timer? _retry, _poll;
  bool _visible = true;
  final _opened = DateTime.now();

  _Stage _stage = _Stage.loading;
  KeptAnswer? _kept;
  String? _error;
  bool _busy = false;

  LatLng? _point;
  String _country = '';
  String? _transport, _company;
  PlaceIndex? _index;
  List<Place> _results = const [];
  bool _searched = false;

  S get s => widget.ctx.s;
  String get _lang => widget.ctx.lang;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  // Opening the link again shows the answer already given; the teacher's reset starts everyone again.
  Future<void> _load() async {
    final kept = await KeptAnswer.load(widget.ctx.token, widget.ctx.resetAt);
    if (!mounted) return;
    setState(() {
      _kept = kept;
      _stage = kept == null ? _Stage.form : (kept.sent ? _Stage.sent : _Stage.queued);
    });
    if (kept != null && kept.country.isNotEmpty) _places().then((_) => mounted ? setState(() {}) : null);
    // An answer made offline last time goes out as soon as the page opens again.
    if (widget.stopped == null) _flush();
    _schedule();
  }

  @override
  void didUpdateWidget(TravelPlay old) {
    super.didUpdateWidget(old);
    if (old.ctx.resetAt != widget.ctx.resetAt) {
      _clearForm();
      KeptAnswer.save(widget.ctx.token, widget.ctx.resetAt, null);
      _kept = null;
      _stage = _Stage.form;
    } else if (old.stopped != null && widget.stopped == null && _stage != _Stage.loading) {
      _flush(); // open again: what waited goes now
    }
  }

  // A phone in a pocket doesn't keep asking.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    if (visible == _visible) return;
    _visible = visible;
    _poll?.cancel();
    if (visible) _ask();
  }

  void _schedule() {
    _poll?.cancel();
    if (!mounted || !_visible || widget.ctx.refresh == null) return;
    final slow = widget.stopped != null || DateTime.now().difference(_opened) > _followFastFor;
    _poll = Timer(slow ? _followSlow : _follow, _ask);
  }

  /// Asks for the session again. Not while the form is being filled in: there is nothing to show beside it.
  Future<void> _ask() async {
    if (_stage == _Stage.sent || _stage == _Stage.queued || widget.stopped != null) await widget.ctx.refresh?.call();
    _schedule();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _retry?.cancel();
    _poll?.cancel();
    _map.dispose();
    _placeCtl.dispose();
    _reasonCtl.dispose();
    _searchCtl.dispose();
    super.dispose();
  }

  Future<void> _flush() async {
    _retry?.cancel();
    final waiting = _kept;
    final refused = await _queue.flush();
    final pending = await _queue.pending();
    if (!mounted) return;
    // Paused: the answer waits in the queue and goes when the session is open again.
    if (refused == 'session_paused' || refused == 'session_closed') {
      if (refused == 'session_closed') await _settle(waiting, accepted: false);
      if (mounted) widget.ctx.onStopped(refused!.replaceFirst('session_', ''));
    } else if (pending > 0) {
      setState(() => _stage = _Stage.queued);
      _retry = Timer(const Duration(seconds: 15), _flush);
    } else if (refused != null) {
      await _settle(waiting, accepted: false);
      if (!mounted) return;
      setState(() {
        _stage = _Stage.form;
        _error = refused;
      });
    } else {
      await _settle(waiting, accepted: true);
      if (!mounted) return;
      if (_stage == _Stage.queued || _busy) {
        setState(() => _stage = _Stage.sent);
        // An assignment sent before this answer shows at once.
        await widget.ctx.refresh?.call();
      }
    }
  }

  /// The server has the answer that waited, or refused it for good.
  Future<void> _settle(KeptAnswer? waiting, {required bool accepted}) async {
    if (waiting == null || waiting.sent || !identical(waiting, _kept)) return;
    setState(() => _kept = accepted ? waiting.asSent : waiting.previous);
    await KeptAnswer.save(widget.ctx.token, widget.ctx.resetAt, _kept);
  }

  Future<PlaceIndex> _places() async => _index ??= await PlaceIndex.load();

  Future<void> _search(String query) async {
    final index = await _places();
    if (!mounted || _searchCtl.text != query) return;
    setState(() {
      _results = index.search(query);
      _searched = query.trim().length >= 2;
    });
  }

  void _choose(Place place) {
    setState(() {
      _point = LatLng(place.lat, place.lon);
      _country = place.country;
      _placeCtl.text = place.label(_lang);
      _results = const [];
      _searched = false;
      _searchCtl.clear();
    });
    FocusScope.of(context).unfocus();
    // After the results are gone and the map has its place again.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _point != null) _map.move(_point!, 9);
    });
  }

  Future<void> _tapMap(LatLng point) async {
    // The map repeats sideways, so a tap can land outside ±180°.
    final lon = (point.longitude + 180) % 360 - 180;
    final wrapped = LatLng(point.latitude, lon);
    setState(() => _point = wrapped);
    final index = await _places();
    final near = index.nearest(wrapped.latitude, wrapped.longitude);
    if (!mounted || near == null || _point != wrapped) return;
    setState(() {
      _country = near.country;
      _placeCtl.text = near.label(_lang);
    });
  }

  Future<void> _submit() async {
    final String? problem = _point == null
        ? 'need_location'
        : _placeCtl.text.trim().isEmpty
        ? 'need_place'
        : _transport == null
        ? 'need_transport'
        : _company == null
        ? 'need_company'
        : null;
    setState(() => _error = problem);
    if (problem != null) return;

    setState(() => _busy = true);
    final answer = KeptAnswer(
      place: _placeCtl.text.trim(),
      country: _country,
      reason: _reasonCtl.text.trim(),
      transport: _transport!,
      company: _company!,
      lat: _point!.latitude,
      lon: _point!.longitude,
      previous: _kept == null || _kept!.sent ? _kept : _kept!.previous,
    );
    await _queue.add({
      'token': widget.ctx.token,
      'submissionId': randomId(),
      'participantId': await participantId(widget.ctx.token),
      'answer': {
        'place': answer.place,
        'country': answer.country,
        'reason': answer.reason,
        'transport': answer.transport,
        'company': answer.company,
      },
      'lat': answer.lat,
      'lon': answer.lon,
    });
    _kept = answer;
    await KeptAnswer.save(widget.ctx.token, widget.ctx.resetAt, answer);
    await _flush();
    if (mounted) setState(() => _busy = false);
  }

  void _clearForm() {
    _point = null;
    _country = '';
    _transport = _company = _error = null;
    _placeCtl.clear();
    _reasonCtl.clear();
  }

  /// Back to the form, with the answer already given in it.
  void _change() {
    final a = _kept;
    setState(() {
      _error = null;
      _stage = _Stage.form;
      if (a == null) return;
      _point = LatLng(a.lat, a.lon);
      _country = a.country;
      _transport = a.transport;
      _company = a.company;
      _placeCtl.text = a.place;
      _reasonCtl.text = a.reason;
    });
  }

  @override
  Widget build(BuildContext context) {
    final stopped = widget.stopped;
    if (_stage == _Stage.loading) return const Center(child: CircularProgressIndicator());
    if (stopped != null) {
      final icon = stopped == 'paused' ? Icons.pause_circle : Icons.lock;
      final again = stopped == 'paused' ? widget.ctx.refresh : null;
      if (_kept != null) return _answered(icon, s['session_$stopped'], action: again, actionLabel: s['retry']);
      return StudentMessage(icon, s['session_$stopped'], action: again, actionLabel: s['retry']);
    }
    return switch (_stage) {
      _Stage.sent => _answered(
        Icons.check_circle,
        s['sent_title'],
        body: s['sent_body'],
        action: _change,
        actionLabel: s['change_answer'],
      ),
      _Stage.queued => _answered(
        Icons.cloud_upload,
        s['queued_title'],
        body: s['queued_body'],
        action: _flush,
        actionLabel: s['retry'],
      ),
      _ => _form(),
    };
  }

  /// The answer given, under what happened to it, and the presentation assignment if there is one.
  Widget _answered(IconData icon, String title, {String? body, VoidCallback? action, String? actionLabel}) {
    final kept = _kept;
    // An answer left from a version that kept none: the note alone, as it was.
    if (kept == null) return StudentMessage(icon, title, body: body, action: action, actionLabel: actionLabel);
    final assignment = Assignment.of(widget.ctx.settings);
    final text = Theme.of(context).textTheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(icon, size: 40, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 12),
                  Expanded(child: Text(title, style: text.titleLarge)),
                ],
              ),
              // With an assignment the next thing to do is the assignment itself.
              if (body != null && (assignment == null || _stage == _Stage.queued)) ...[
                const SizedBox(height: 8),
                Text(body),
              ],
              const SizedBox(height: 12),
              if (assignment != null) ...[
                AssignmentCard(
                  s: s,
                  assignment: assignment,
                  place: kept.place,
                  country: kept.country.isEmpty ? '' : _index?.countryName(kept.country, _lang) ?? '',
                ),
                const SizedBox(height: 8),
              ],
              _answerCard(kept),
              if (action != null) ...[
                const SizedBox(height: 16),
                assignment == null
                    ? FilledButton(onPressed: action, child: Text(actionLabel!))
                    : OutlinedButton(onPressed: action, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _answerCard(KeptAnswer a) {
    final text = Theme.of(context).textTheme;
    final country = a.country.isEmpty ? '' : _index?.countryName(a.country, _lang) ?? a.country;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s['travel_your_answer'], style: text.labelLarge),
            const SizedBox(height: 4),
            Text(
              country.isEmpty ? a.place : '${a.place}, $country',
              key: const Key('travel_place'),
              style: text.titleLarge,
            ),
            if (a.reason.isNotEmpty) ...[const SizedBox(height: 8), Text(a.reason)],
            const SizedBox(height: 8),
            Text('${s['transport_${a.transport}']} · ${s['company_${a.company}']}'),
          ],
        ),
      ),
    );
  }

  Widget _chips(List<String> values, String prefix, String? selected, ValueChanged<String> onSelected) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final v in values)
        ChoiceChip(
          label: Text(s['${prefix}_$v']),
          selected: selected == v,
          onSelected: (_) => setState(() => onSelected(v)),
        ),
    ],
  );

  Widget _form() {
    final text = Theme.of(context).textTheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        // Not a ListView: a lazy list throws the map away while the search results push it out of view, and the
        // map built again later never loads its tiles after _choose moves it (seen on a phone, 2026-11-25).
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(s['student_where'], style: text.headlineSmall),
              const SizedBox(height: 4),
              Text(s['student_pin_hint'], style: text.bodyMedium),
              const SizedBox(height: 12),
              TextField(
                controller: _searchCtl,
                decoration: InputDecoration(
                  labelText: s['search_place'],
                  prefixIcon: const Icon(Icons.search),
                  border: const OutlineInputBorder(),
                ),
                onChanged: _search,
              ),
              for (final p in _results)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.place),
                  title: Text(p.label(_lang)),
                  subtitle: Text(_index?.countryName(p.country, _lang) ?? p.country),
                  onTap: () => _choose(p),
                ),
              if (_searched && _results.isEmpty)
                Padding(padding: const EdgeInsets.all(8), child: Text(s['search_empty'])),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 300,
                  child: TouchSurface(
                    child: FlutterMap(
                      mapController: _map,
                      options: MapOptions(
                        initialCenter: _point ?? const LatLng(30, 30),
                        initialZoom: _point == null ? 2 : 9,
                        minZoom: 2,
                        onTap: (_, point) => _tapMap(point),
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                        ),
                      ),
                      children: [
                        ...baseLayers(BaseMap.osm, 1),
                        if (_point != null)
                          MarkerLayer(
                            markers: [
                              Marker(
                                point: _point!,
                                width: 44,
                                height: 44,
                                alignment: Alignment.topCenter,
                                child: Icon(Icons.location_pin, size: 44, color: Theme.of(context).colorScheme.error),
                              ),
                            ],
                          ),
                        ...mapFurniture(BaseMap.osm),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _placeCtl,
                maxLength: 120,
                decoration: InputDecoration(labelText: s['field_place'], border: const OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _reasonCtl,
                maxLength: 500,
                maxLines: 3,
                decoration: InputDecoration(labelText: s['field_reason'], border: const OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              Text(s['field_transport'], style: text.titleSmall),
              const SizedBox(height: 8),
              _chips(transports, 'transport', _transport, (v) => _transport = v),
              const SizedBox(height: 16),
              Text(s['field_company'], style: text.titleSmall),
              const SizedBox(height: 8),
              _chips(companies, 'company', _company, (v) => _company = v),
              const SizedBox(height: 20),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Live(
                    child: Text(s[_error!], style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ),
                ),
              FilledButton.icon(
                onPressed: _busy ? null : _submit,
                icon: const Icon(Icons.send),
                label: Padding(padding: const EdgeInsets.all(8), child: Text(s['submit'])),
              ),
              if (_kept != null) ...[
                const SizedBox(height: 8),
                TextButton(
                  key: const Key('travel_keep'),
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _clearForm();
                          _stage = _kept!.sent ? _Stage.sent : _Stage.queued;
                        }),
                  child: Text(s['cancel']),
                ),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
