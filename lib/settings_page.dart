import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';
import 'package:url_launcher/url_launcher.dart';

import 'a11y.dart';
import 'accessibility_page.dart';
import 'api.dart';
import 'citation.dart';
import 'files.dart';
import 'l10n.dart';
import 'licences_page.dart';
import 'map_data_page.dart';
import 'offline_page.dart';
import 'privacy_info.dart';
import 'rights_page.dart';
import 'settings.dart';
import 'teachers_page.dart';
import 'update_page.dart';
import 'usage_page.dart';

class SettingsPage extends StatefulWidget {
  final Settings settings;

  /// Students see language, theme and project info only.
  final bool teacherTools;
  const SettingsPage({super.key, required this.settings, required this.teacherTools});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Settings get settings => widget.settings;
  S get s => settings.s;
  Api get _api => Api(teacherKey: settings.teacherKey);

  /// Who the key on this device is, once known: the owner gets the teachers list, a teacher sees until when.
  Map<String, dynamic>? _me;

  @override
  void initState() {
    super.initState();
    if (widget.teacherTools) {
      _api.me().then((me) {
        if (mounted) setState(() => _me = me);
      }, onError: (_) {});
    }
  }

  bool get _owner => _me?['role'] == 'owner';

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  String _problem(Object e) => s.f('failed', [e is ApiError ? s[e.key] : s['no_connection']]);

  Future<void> _backup() async {
    try {
      final saved = await saveJsonBackup(await _api.backup(), _owner ? 'all' : 'mine');
      if (mounted && saved) _say(s['saved']);
    } on PlatformException {
      if (mounted) _say(s['save_failed']);
    } on Exception catch (e) {
      if (mounted) _say(_problem(e));
    }
  }

  Future<void> _restore() async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['json']);
    final bytes = await picked?.xFile.readAsBytes();
    if (bytes == null || !mounted) return;

    Map<String, dynamic> file;
    try {
      file = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      if (file['format'] != 'geoclass-backup') throw const FormatException();
    } on Exception catch (_) {
      _say(s['restore_bad']);
      return;
    } on TypeError catch (_) {
      _say(s['restore_bad']);
      return;
    }

    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s['restore']),
        content: Text(s.f('restore_confirm', [(file['sessions'] as List?)?.length ?? 0, (file['responses'] as List?)?.length ?? 0])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s['cancel'])),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(s['restore'])),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await _api.restore(file);
      if (mounted) _say(s['restore_done']);
    } on ApiError catch (e) {
      if (mounted) _say(e.key == 'bad_backup' ? s['restore_bad'] : (e.key == 'not_yours' ? s['not_yours'] : _problem(e)));
    } on NoConnection catch (e) {
      if (mounted) _say(_problem(e));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: settings,
        builder: (context, _) => Scaffold(
          appBar: AppBar(title: Text(s['settings'])),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                // Android draws its navigation bar over the app: the list ends above it.
                padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
                children: [
                  _title(s['language']),
                  Segments<String>(
                    segments: const [
                      ButtonSegment(value: 'ka', label: Text('ქართული')),
                      ButtonSegment(value: 'en', label: Text('English')),
                    ],
                    selected: {settings.lang},
                    onSelectionChanged: (v) => settings.setLang(v.first),
                  ),
                  _title(s['theme']),
                  Segments<ThemeMode>(
                    // The tick takes room the three words need on a phone; the filled segment shows the choice.
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: ThemeMode.system, label: Text(s['theme_system'])),
                      ButtonSegment(value: ThemeMode.light, label: Text(s['theme_light'])),
                      ButtonSegment(value: ThemeMode.dark, label: Text(s['theme_dark'])),
                    ],
                    selected: {settings.theme},
                    onSelectionChanged: (v) => settings.setTheme(v.first),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      key: const Key('accessibility'),
                      // Large text needs the whole width, or its words are broken.
                      leading: textGrowth(context) > 1.4
                          ? null
                          : Icon(Icons.accessibility_new, color: Theme.of(context).colorScheme.primary),
                      title: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(s['access_title']),
                      ),
                      subtitle: Text(s['access_hint']),
                      trailing: textGrowth(context) > 1.4 ? null : const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => AccessibilityPage(settings: settings)),
                      ),
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.wifi_off),
                    title: Text(s['offline_title']),
                    subtitle: Text(s['offline_hint']),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => OfflinePage(s: s)),
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.system_update_alt),
                    title: Text(s['update_title']),
                    subtitle: Text(s['update_hint']),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => UpdatePage(s: s)),
                    ),
                  ),
                  ListTile(
                    key: const Key('settings_privacy'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.privacy_tip_outlined),
                    title: Text(s['info_title']),
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (_) => PrivacyInfoDialog(s: s),
                    ),
                  ),
                  if (widget.teacherTools && _me != null) ...[
                    _title(s['account']),
                    if (_owner) ...[
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.group),
                        title: Text(s['teachers']),
                        subtitle: Text(s['teachers_hint']),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => TeachersPage(settings: settings)),
                        ),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.speed),
                        title: Text(s['usage']),
                        subtitle: Text(s['usage_hint']),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => UsagePage(settings: settings)),
                        ),
                      ),
                    ] else
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.person),
                        title: Text(_me!['name'] as String? ?? ''),
                        subtitle: Text(s.f('teacher_until', [dayOf(_me!['expiresAt'] as int)])),
                      ),
                  ],
                  if (widget.teacherTools) ...[
                    _title(s['data']),
                    Text(s['backup_note']),
                    const SizedBox(height: 8),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.download),
                      title: Text(_me != null && !_owner ? s['backup_mine'] : s['backup_all']),
                      onTap: _backup,
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.upload),
                      title: Text(s['restore']),
                      onTap: _restore,
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.logout),
                      title: Text(s['sign_out']),
                      onTap: () async {
                        await settings.setTeacherKey(null);
                        if (context.mounted) Navigator.of(context).pop();
                      },
                    ),
                  ],
                  _title(s['about']),
                  Text(s['about_text']),
                  const SizedBox(height: 8),
                  Text(s['about_author'], style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Text(s['about_ai']),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.format_quote),
                    title: Text(s['cite_title']),
                    onTap: () => showCitation(context, s),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.language),
                    title: Text(s['about_page']),
                    onTap: () => launchUrl(Uri.parse('$publicUrl/${s.lang == 'en' ? 'en/' : ''}about/')),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.map_outlined),
                    title: Text(s['mapdata_title']),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => MapDataPage(s: s)),
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.verified_user_outlined),
                    title: Text(s['rights_title']),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => RightsPage(s: s)),
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.description_outlined),
                    title: Text(s['licences_title']),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => LicencesPage(s: s)),
                    ),
                  ),
                  const SizedBox(height: 24),
                  GithubCard(s: s),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _title(String text) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );
}

/// The link to the code, at the bottom of the settings, with a playing cat.
class GithubCard extends StatelessWidget {
  final S s;
  const GithubCard({super.key, required this.s});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => launchUrl(Uri.parse(githubUrl)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          child: Column(
            children: [
              SizedBox(
                width: 260,
                height: 111, // the animation is 1070 × 456
                child: Lottie.asset(
                  'assets/lottie/playing_cat.json',
                  animate: MediaQuery.disableAnimationsOf(context) ? false : null,
                  // A still cat instead of nothing, where the animation can't load.
                  errorBuilder: (_, _, _) => Icon(Icons.pets, size: 64, color: theme.colorScheme.primary),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.code, size: 20, color: theme.colorScheme.primary),
                  const SizedBox(width: 6),
                  Flexible(child: Text(s['github'], style: theme.textTheme.titleMedium)),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                githubUrl.replaceFirst('https://', ''),
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
