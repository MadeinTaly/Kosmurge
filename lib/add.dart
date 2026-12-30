import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'lamps.dart';
import 'main.dart';
import 'search.dart';
import 'words.dart';

/// Devices found at home, and the address by hand.
class AddSheet extends StatefulWidget {
  const AddSheet({super.key, required this.searching, required this.known, required this.add, this.get = getJson, this.find = search});

  final bool searching;
  final Set<Uri> Function() known;
  final Future<void> Function(Place) add;
  final Get get;
  final Stream<Place> Function({Get get, Set<String> near}) find;

  @override
  State<AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<AddSheet> {
  final field = TextEditingController();
  final found = <Uri, Place>{};
  late final before = widget.known();
  StreamSubscription<Place>? looking;
  bool testing = false;
  String? wrong;

  @override
  void initState() {
    super.initState();
    if (widget.searching) _search();
  }

  @override
  void dispose() {
    looking?.cancel();
    field.dispose();
    super.dispose();
  }

  void _search() {
    setState(() {
      looking = widget.find(get: widget.get, near: {for (final u in before) u.host}).listen((p) => setState(() => found.putIfAbsent(p.url, () => p)), onDone: () => setState(() => looking = null));
    });
  }

  Future<void> _write() async {
    final url = addressOf(field.text);
    if (url == null) return setState(() => wrong = t('Write an address such as 192.168.1.50.'));
    setState(() {
      testing = true;
      wrong = null;
    });
    Place? place;
    String? problem;
    try {
      place = await _ask(url);
      if (place == null) problem = t('It answers, but this app does not know it. Other lamps are added in Commander.');
    } on NeedsLogin {
      place = Place(url: url, name: url.host.split('.').first);
    } catch (_) {
      problem = t('It does not answer. Is the phone on the same Wi-Fi?');
    }
    if (place != null && !widget.known().contains(place.url)) await widget.add(place);
    if (!mounted) return;
    if (place != null) return Navigator.pop(context);
    setState(() {
      testing = false;
      wrong = problem;
    });
  }

  /// Without a port, Commander and Shoalgaze are also looked for at their own.
  Future<Place?> _ask(Uri url) async {
    final bare = !url.hasPort && url.scheme == 'http';
    var answered = false;
    Object? failure;
    for (final u in [
      url,
      if (bare)
        for (final port in ports.skip(1)) url.replace(port: port),
    ]) {
      try {
        final place = await identify(u, get: widget.get);
        if (place != null) return place;
        answered = true;
      } on NeedsLogin {
        if (u == url) rethrow;
      } catch (e) {
        failure = e;
      }
    }
    if (!answered && failure != null) throw failure;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final fresh = [
          for (final p in found.values)
            if (!before.contains(p.url)) p,
        ],
        known = widget.known(),
        left = [
          for (final p in fresh)
            if (!known.contains(p.url)) p,
        ];
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.searching) ...[
            for (final p in fresh)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(p.name),
                subtitle: Text(p.url.authority, style: const TextStyle(color: muted)),
                trailing: known.contains(p.url)
                    ? Text(t('Added'), style: const TextStyle(color: muted))
                    : FilledButton(
                        onPressed: () async {
                          await widget.add(p);
                          if (mounted) setState(() {});
                        },
                        child: Text(t('Add')),
                      ),
              ),
            if (left.length > 1)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () async {
                    for (final p in left) {
                      await widget.add(p);
                    }
                    if (mounted) setState(() {});
                  },
                  child: Text(t('Add all')),
                ),
              ),
            if (looking != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                    const SizedBox(width: 14),
                    Expanded(child: Text(t('Searching the home network…'))),
                  ],
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: Text(fresh.isEmpty ? t('Nothing new found.') : '', style: const TextStyle(color: muted)),
                  ),
                  TextButton(onPressed: _search, child: Text(t('Try again'))),
                ],
              ),
            const SizedBox(height: 16),
          ],
          TextField(
            controller: field,
            autofocus: !widget.searching,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.url,
            enabled: !testing,
            decoration: InputDecoration(
              labelText: t('Address'),
              helperText: t('A lamp, a doser, the probes, a camera or Commander'),
              helperMaxLines: 2,
              hintText: '192.168.1.50',
              errorText: wrong,
              errorMaxLines: 3,
            ),
            onSubmitted: (_) => _write(),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: testing ? null : _write, child: Text(testing ? t('Checking') : t('Add'))),
        ],
      ),
    );
  }
}
