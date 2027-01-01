import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'add.dart';
import 'coralchemy.dart';
import 'lamp_page.dart';
import 'lamps.dart';
import 'main.dart';
import 'scene.dart';
import 'tank.dart';
import 'words.dart';
import 'worlds.dart';

const _states = {
  Status.checking: 'Checking',
  Status.fine: 'All in order',
  Status.online: 'Online',
  Status.day: 'Day in progress',
  Status.hand: 'By hand',
  Status.off: 'All off',
  Status.empty: 'Not configured yet',
  Status.failed: 'Cannot start',
  Status.login: 'Touch to sign in',
  Status.offline: 'Not reachable',
};
const _wrong = {Status.failed, Status.offline};
const _icons = {Kind.lamp: Icons.lightbulb_outline, Kind.probes: Icons.thermostat, Kind.doser: Icons.science_outlined, Kind.camera: Icons.videocam_outlined, Kind.commander: Icons.hub_outlined};
IconData _worldIcon(bool land) => land ? Icons.grass : Icons.water;

/// The worlds of this phone, their devices and how they are doing.
class Home extends StatefulWidget {
  const Home({super.key, this.get = getJson});

  final Get get;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  List<Place>? places;
  var worlds = const Worlds();
  final tanks = Tanks();
  final readings = <Uri, Reading>{};
  final missed = <Uri>{};
  Timer? timer;
  bool asking = false, away = false;

  /// The page of a world is another route: it follows this.
  final changed = ValueNotifier(0);

  void _set(VoidCallback change) {
    setState(change);
    changed.value++;
  }

  /// What the house has, the lamps behind a Commander one by one.
  List<Lamp> get devices => [
    for (final p in places ?? const <Place>[])
      if (p.commander)
        ...?readings[p.url]?.lamps
      else
        Lamp(name: p.name, url: p.url, kind: p.kind, status: readings[p.url]?.status ?? Status.checking, values: readings[p.url]?.values ?? const [], notices: readings[p.url]?.notices ?? const []),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    timer = Timer.periodic(const Duration(seconds: 5), (_) => _look());
  }

  @override
  void dispose() {
    timer?.cancel();
    changed.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    missed.addAll(readings.keys); // what was read before the pause is old
    _look();
  }

  Future<void> _load() async {
    final kept = await SharedPreferences.getInstance(), saved = kept.getString('places');
    if (!mounted) return;
    worlds = Worlds.parse(kept.getString('worlds'));
    _set(() => places = [for (final p in saved == null ? const [] : jsonDecode(saved) as List) Place.fromJson(p as Map<String, dynamic>)]);
    unawaited(tanks.load(kept).then((_) => mounted ? _set(() {}) : null));
    await _look();
  }

  /// The tank of a lamp that answers, for the card of its world.
  Future<void> _askTanks() async {
    final before = tanks.of.toString();
    for (final d in devices) {
      if (d.kind != Kind.lamp || !const {Status.day, Status.hand, Status.off}.contains(d.status) || !tanks.asked.add(d.url)) continue;
      try {
        tanks.of[d.url] = await tankOf(d.url, widget.get);
      } catch (_) {} // the drawing stays
    }
    if (!mounted || tanks.of.toString() == before) return;
    _set(() {});
    await tanks.save();
  }

  Future<void> _keep(List<Place> next) async {
    _set(() => places = next);
    unawaited(_look());
    await (await SharedPreferences.getInstance()).setString('places', jsonEncode(next));
  }

  Future<void> _settle(Worlds next) async {
    _set(() => worlds = next);
    await (await SharedPreferences.getInstance()).setString('worlds', next.text);
  }

  /// Only while someone is looking: a lamp is a small computer.
  Future<void> _look() async {
    final life = WidgetsBinding.instance.lifecycleState;
    if (asking || away || !mounted || (life != null && life != AppLifecycleState.resumed)) return;
    asking = true;
    await Future.wait([
      for (final p in places ?? const <Place>[])
        read(p, get: widget.get).then((r) {
          if (!mounted) return;
          // one missed answer is normal for a small computer on the Wi-Fi, two are not
          if (r.status != Status.offline) {
            missed.remove(p.url);
          } else if (missed.add(p.url) && readings[p.url] != null) {
            return;
          }
          final before = readings[p.url]?.lamps ?? const <Lamp>[];
          // the lamps of a Commander that went away stay in their worlds
          final lost = r.status == Status.offline && before.isNotEmpty;
          _set(
            () => readings[p.url] = lost
                ? Reading(
                    r.status,
                    lamps: [for (final l in before) Lamp(name: l.name, url: l.url, status: Status.offline)],
                  )
                : r,
          );
        }),
    ]);
    asking = false;
    if (mounted) unawaited(_askTanks());
  }

  Future<void> _open(String name, Uri url) async {
    away = true;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LampPage(name: name, url: url),
      ),
    );
    away = false;
    tanks.asked.clear(); // it may have been rebuilt there
    await _look();
  }

  Future<void> _add({required bool searching}) async {
    away = true;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => AddSheet(searching: searching, get: widget.get, known: () => {for (final p in places ?? const <Place>[]) p.url}, add: _welcome),
    );
    away = false;
    await _look();
  }

  /// A camera looks at every world until told otherwise.
  Future<void> _welcome(Place p) async {
    if (p.kind == Kind.camera) await _settle(worlds.put(p.url, {Worlds.all}));
    await _keep([...?places, p]);
  }

  Future<void> _rename(Place p) async {
    final field = TextEditingController(text: p.name);
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('Rename')),
        content: TextField(
          controller: field,
          autofocus: true,
          maxLength: 40,
          decoration: InputDecoration(labelText: t('Name')),
          onSubmitted: (v) => Navigator.pop(c, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(t('Cancel'))),
          TextButton(onPressed: () => Navigator.pop(c, field.text), child: Text(t('Save'))),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    await _keep([for (final x in places!) x.url == p.url ? x.named(name.trim()) : x]);
  }

  Future<bool> _sure(String name, String why) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(t('Remove {0}?', name)),
          content: Text(why),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: Text(t('Cancel'))),
            TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('Remove'))),
          ],
        ),
      ) ??
      false;

  Future<void> _remove(Place p) async {
    if (!await _sure(p.name, t('Only from this app: the device stays as it is.'))) return;
    await _settle(worlds.forget((d) => d == p.url || (p.commander && d.origin == p.url.origin)));
    await _keep([
      for (final x in places!)
        if (x.url != p.url) x,
    ]);
  }

  Future<World?> _askWorld({World? from}) => showDialog<World>(
    context: context,
    builder: (_) => _WorldDialog(from: from, free: worlds.free),
  );

  Future<void> _newWorld({Uri? device}) async {
    final w = await _askWorld();
    if (w == null) return;
    var next = worlds.add(w);
    if (device != null) next = next.put(device, {...?worlds.homes[device], w.name});
    await _settle(next);
    if (device != null) return;
    if (devices.isNotEmpty && mounted) await _fill(w.name);
    if (mounted) await _enter(w.name);
  }

  Future<void> _fill(String world) async {
    final all = devices;
    final chosen = await showDialog<Set<Uri>>(
      context: context,
      builder: (_) => _Choice<Uri>(
        title: t('Devices in {0}', world),
        options: {for (final d in all) d.url: d.name},
        chosen: {
          for (final d in all)
            if (worlds.has(world, d.url)) d.url,
        },
      ),
    );
    if (chosen != null) await _settle(worlds.fill(world, [for (final d in all) d.url], chosen));
  }

  Future<void> _settleDevice(Lamp d) async {
    if (worlds.list.isEmpty) return _newWorld(device: d.url);
    final chosen = await showDialog<Set<String>>(
      context: context,
      builder: (_) => _Choice<String>(
        title: t('Where is {0}?', d.name),
        options: {for (final w in worlds.list) w.name: w.name, Worlds.all: t('In all, also new ones')},
        chosen: worlds.homes[d.url] ?? const {},
        all: Worlds.all,
      ),
    );
    if (chosen != null) await _settle(worlds.put(d.url, chosen));
  }

  Future<void> _enter(String name) async {
    var here = name;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (page) => ListenableBuilder(
          listenable: changed,
          builder: (_, _) {
            final w = worlds.list.where((w) => w.name == here).firstOrNull;
            if (w == null) return const Scaffold();
            final inside = [
              for (final d in devices)
                if (worlds.has(here, d.url)) d,
            ];
            return Scaffold(
              appBar: AppBar(
                title: Text(w.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600)),
                actions: [
                  PopupMenuButton<Future<void> Function()>(
                    tooltip: t('Options'),
                    onSelected: (f) => f(),
                    itemBuilder: (_) => [
                      PopupMenuItem(value: () => _fill(here), child: Text(t('Devices'))),
                      PopupMenuItem(
                        value: () async {
                          final next = await _askWorld(from: w);
                          if (next == null) return;
                          final old = here;
                          here = next.name;
                          await _settle(worlds.change(old, next));
                        },
                        child: Text(t('Change')),
                      ),
                      PopupMenuItem(
                        value: () async {
                          if (!await _sure(w.name, t('The devices stay, without this world.')) || !page.mounted) return;
                          Navigator.pop(page);
                          await _settle(worlds.remove(here));
                        },
                        child: Text(t('Remove')),
                      ),
                    ],
                  ),
                ],
              ),
              body: _page([
                for (final d in inside) _card(d),
                if (inside.isEmpty) ...[
                  const SizedBox(height: 48),
                  Icon(_worldIcon(w.land), size: 56, color: muted),
                  const SizedBox(height: 16),
                  Text(
                    t('No devices here yet.'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: muted),
                  ),
                  const SizedBox(height: 20),
                  Center(
                    child: FilledButton(onPressed: () => _fill(here), child: Text(t('Choose the devices'))),
                  ),
                ],
              ]),
            );
          },
        ),
      ),
    );
  }

  Widget _page(List<Widget> children) => SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: RefreshIndicator(
          onRefresh: _look,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), physics: const AlwaysScrollableScrollPhysics(), children: children),
        ),
      ),
    ),
  );

  Widget _menu(Place? p, [Lamp? d]) => PopupMenuButton<VoidCallback>(
    tooltip: t('Options'),
    icon: const Icon(Icons.more_vert, color: muted),
    onSelected: (f) => f(),
    itemBuilder: (_) => [
      if (d != null) PopupMenuItem(value: () => _settleDevice(d), child: Text(t('Worlds'))),
      if (p != null) ...[PopupMenuItem(value: () => _rename(p), child: Text(t('Rename'))), PopupMenuItem(value: () => _remove(p), child: Text(t('Remove')))],
    ],
  );

  Widget _card(Lamp d) => LampCard(lamp: d, menu: _menu(places!.where((p) => p.url == d.url).firstOrNull, d), open: () => _open(d.name, d.url));

  /// Only what cannot wait. When nobody answers it is the phone that is elsewhere.
  List<Widget> _urgent() {
    final all = places!, offline = all.where((p) => readings[p.url]?.status == Status.offline).length;
    if (all.length > 1 && offline == all.length) return [_Urgent(t('Nothing answers. Is the phone on the same Wi-Fi?'))];
    return [
      for (final p in all) ...[
        if (_wrong.contains(readings[p.url]?.status)) _Urgent('${p.name}: ${t(_states[readings[p.url]!.status]!).toLowerCase()}', open: () => _open(p.name, p.url)),
        for (final n in readings[p.url]?.notices ?? const <Notice>[])
          if (n.serious) _Urgent('${p.name} · ${n.text}', open: () => _open(p.name, p.url)),
        for (final l in readings[p.url]?.lamps ?? const <Lamp>[])
          if (_wrong.contains(l.status) && !_wrong.contains(readings[p.url]!.status)) _Urgent('${l.name}: ${t(_states[l.status]!).toLowerCase()}', open: () => _open(l.name, l.url)),
      ],
    ];
  }

  List<Widget> _commander(Place p) {
    final r = readings[p.url];
    return [
      Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Row(
          children: [
            Expanded(child: Text(p.name, style: Theme.of(context).textTheme.titleMedium)),
            TextButton(onPressed: () => _open(p.name, p.url), child: Text(t('Open Commander'))),
            _menu(p),
          ],
        ),
      ),
      if (r?.status != Status.day) _StateLine(r?.status ?? Status.checking) else if (r!.lamps.isEmpty) Text(t('No lamps in this Commander.'), style: const TextStyle(color: muted)),
    ];
  }

  List<Widget> _all() {
    final all = devices,
        loose = [
          for (final d in all)
            if (worlds.loose(d.url)) d,
        ];
    return [
      if (tanks.missing.isNotEmpty)
        TankCamera(
          key: const ValueKey('camera'),
          missing: () => tanks.missing,
          taken: (tank, picture) async {
            await tanks.add(tank, picture);
            if (mounted) _set(() {});
            await tanks.save();
          },
        ),
      ..._urgent(),
      for (final w in worlds.list)
        _WorldCard(
          world: w,
          devices: [
            for (final d in all)
              if (worlds.has(w.name, d.url)) d,
          ],
          picture:
              tanks.pictures[tankFor(w.land, [
                for (final d in all)
                  if (worlds.has(w.name, d.url)) tanks.of[d.url],
              ])],
          open: () => _enter(w.name),
        ),
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
          onPressed: _newWorld,
          icon: const Icon(Icons.add),
          label: Text(t('New world')),
        ),
      ),
      if (loose.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Text(t('Not in a world yet'), style: Theme.of(context).textTheme.titleMedium),
        ),
        for (final d in loose) _card(d),
      ],
      for (final p in places!)
        if (p.commander) ..._commander(p),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final list = places;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kosmurge', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
        actions: [
          if (list != null && (list.isNotEmpty || worlds.list.isNotEmpty)) IconButton(tooltip: t('Add'), icon: const Icon(Icons.add), onPressed: () => _add(searching: true)),
          IconButton(
            tooltip: t('About'),
            icon: const Icon(Icons.info_outline),
            onPressed: () => showAboutDialog(context: context, applicationName: 'Kosmurge', applicationLegalese: 'Copyright © 2026 MadeinTaly\nAGPL-3.0\ngithub.com/MadeinTaly/Kosmurge'),
          ),
        ],
      ),
      body: list == null
          ? const SizedBox()
          : list.isEmpty && worlds.list.isEmpty
          ? SafeArea(
              child: _Empty(search: () => _add(searching: true), write: () => _add(searching: false)),
            )
          : _page(_all()),
    );
  }
}

class _StateLine extends StatelessWidget {
  const _StateLine(this.status);

  final Status status;

  @override
  Widget build(BuildContext context) => Text(t(_states[status]!), style: TextStyle(color: _wrong.contains(status) ? bad : muted));
}

class _Urgent extends StatelessWidget {
  const _Urgent(this.text, {this.open});

  final String text;
  final VoidCallback? open;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Material(
      color: const Color(0xff4a1f2e),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: bad),
              const SizedBox(width: 12),
              Expanded(
                child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Measures side by side.
class _Values extends StatelessWidget {
  const _Values(this.values, {this.color = muted});

  final List<Gauge> values;
  final Color color;

  @override
  Widget build(BuildContext context) => values.isEmpty
      ? const SizedBox()
      : Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Wrap(
            spacing: 28,
            runSpacing: 12,
            children: [
              for (final v in values)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(v.name, style: TextStyle(color: color)),
                    Text(v.value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600)),
                  ],
                ),
            ],
          ),
        );
}

/// A world at a glance: its scene by day or by night, what the probes measure, the devices. A state is written only when there is something to know.
class _WorldCard extends StatelessWidget {
  const _WorldCard({required this.world, required this.devices, required this.open, this.picture});

  final World world;
  final List<Lamp> devices;
  final VoidCallback open;
  final ui.Image? picture;

  /// Dark only when its lamps say so: without lamps, or when they do not answer, it is day.
  bool get lit {
    final lamps = devices.where((d) => d.kind == Kind.lamp && const {Status.day, Status.hand, Status.off}.contains(d.status));
    return lamps.isEmpty || lamps.any((d) => d.status != Status.off && (d.values.isEmpty || d.values.any((v) => v.value != '0%')));
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Material(
      color: card,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open,
        child: CustomPaint(
          painter: Scene(name: world.name, land: world.land, lit: lit, picture: picture),
          child: Container(
            constraints: const BoxConstraints(minHeight: 196),
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                DefaultTextStyle.merge(
                  style: const TextStyle(shadows: [Shadow(color: night, blurRadius: 10)]),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        world.name,
                        semanticsLabel: '${world.name}, ${t(world.land ? 'Terrarium' : 'Aquarium')}',
                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
                      ),
                      _Values([
                        for (final d in devices)
                          if (d.kind == Kind.probes) ...d.values,
                      ], color: ink),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
                if (devices.isEmpty) Text(t('No devices here yet.')) else Wrap(spacing: 6, runSpacing: 6, children: [for (final d in devices) _Tag(d)]),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Tag extends StatelessWidget {
  const _Tag(this.device);

  final Lamp device;

  @override
  Widget build(BuildContext context) {
    final d = device, n = d.notices.where((n) => n.serious).firstOrNull ?? d.notices.firstOrNull;
    final state = n?.text ?? t(_states[d.status]!), calm = n == null && const {Status.fine, Status.online, Status.day, Status.checking}.contains(d.status);
    final color = (n?.serious ?? _wrong.contains(d.status)) ? bad : (calm ? ink : amber);
    return Semantics(
      label: '${d.name}, $state',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(color: night.withValues(alpha: .62), borderRadius: BorderRadius.circular(16)),
        child: Text.rich(
          TextSpan(
            children: [
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(_icons[d.kind], size: 16, color: color),
                ),
              ),
              TextSpan(text: d.name),
              if (!calm)
                TextSpan(
                  text: '  $state',
                  style: TextStyle(color: color),
                ),
            ],
          ),
          style: const TextStyle(fontSize: 13.5),
        ),
      ),
    );
  }
}

/// Name and nature of a world.
class _WorldDialog extends StatefulWidget {
  const _WorldDialog({required this.free, this.from});

  final World? from;
  final bool Function(String name) free;

  @override
  State<_WorldDialog> createState() => _WorldDialogState();
}

class _WorldDialogState extends State<_WorldDialog> {
  late final field = TextEditingController(text: widget.from?.name);
  late bool land = widget.from?.land ?? false;
  String? wrong;

  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  void _save() {
    final name = field.text.trim();
    if (name.isEmpty) return;
    final same = name.toLowerCase() == widget.from?.name.toLowerCase();
    if (!same && !widget.free(name)) return setState(() => wrong = t('This name is already used.'));
    Navigator.pop(context, (name: name, land: land));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(t(widget.from == null ? 'New world' : 'Change')),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<bool>(
          segments: [
            for (final l in [false, true]) ButtonSegment(value: l, icon: Icon(_worldIcon(l)), label: Text(t(l ? 'Terrarium' : 'Aquarium'))),
          ],
          selected: {land},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => land = s.first),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: field,
          autofocus: true,
          maxLength: 30,
          decoration: InputDecoration(labelText: t('Name'), errorText: wrong),
          onSubmitted: (_) => _save(),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(t('Cancel'))),
      TextButton(onPressed: _save, child: Text(t('Save'))),
    ],
  );
}

/// Some of these. Choosing [all] stands for every other.
class _Choice<T extends Object> extends StatefulWidget {
  const _Choice({required this.title, required this.options, required this.chosen, this.all});

  final String title;
  final Map<T, String> options;
  final Set<T> chosen;
  final T? all;

  @override
  State<_Choice<T>> createState() => _ChoiceState<T>();
}

class _ChoiceState<T extends Object> extends State<_Choice<T>> {
  late var chosen = {...widget.chosen};

  @override
  Widget build(BuildContext context) {
    final every = widget.all != null && chosen.contains(widget.all);
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      contentPadding: const EdgeInsets.symmetric(vertical: 16),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final o in widget.options.entries)
            CheckboxListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              title: Text(o.value),
              value: every || chosen.contains(o.key),
              onChanged: every && o.key != widget.all
                  ? null
                  : (on) => setState(() {
                      if (o.key == widget.all) {
                        chosen = on! ? {o.key} : {};
                      } else {
                        on! ? chosen.add(o.key) : chosen.remove(o.key);
                      }
                    }),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t('Cancel'))),
        TextButton(onPressed: () => Navigator.pop(context, chosen), child: Text(t('Save'))),
      ],
    );
  }
}

class LampCard extends StatelessWidget {
  const LampCard({super.key, required this.lamp, required this.open, this.menu});

  final Lamp lamp;
  final VoidCallback open;
  final Widget? menu;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Material(
      color: card,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 8, 16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(_icons[lamp.kind], size: 20, color: amber),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(lamp.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    if (lamp.notices.isEmpty) _StateLine(lamp.status),
                    for (final n in lamp.notices) Text(n.text, style: TextStyle(color: n.serious ? bad : amber)),
                    _Values(lamp.values),
                  ],
                ),
              ),
              ?menu,
            ],
          ),
        ),
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.search, required this.write});

  final VoidCallback search, write;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 48),
        Center(child: Image.asset('assets/icon.png', width: 112, height: 112)),
        const SizedBox(height: 28),
        Text(
          t('Nothing here yet'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Text(
          t('The phone must be on the same Wi-Fi as the devices.'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: muted),
        ),
        const SizedBox(height: 28),
        FilledButton(onPressed: search, child: Text(t('Search at home'))),
        const SizedBox(height: 8),
        TextButton(onPressed: write, child: Text(t('Write the address'))),
      ],
    ),
  );
}
