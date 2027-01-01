import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'lamps.dart';
import 'main.dart';

const _land = {'desert', 'gecko', 'rainforest', 'crested', 'greenhouse'}, _water = {'reef', 'planted'};

/// The tank a Heliarch lamp stands over: the one its keeper built, as JSON, or the name of the habitat of its profile.
Future<String?> tankOf(Uri lamp, Get get) async {
  Future<Object?> ask(String path, String key) async {
    try {
      final answer = await get(lamp.resolve(path));
      return answer is Map ? answer[key] : null;
    } on HttpException {
      return null; // an older firmware
    }
  }

  final own = await ask('api/tank', 'tank');
  if (own is Map && own.keys.any((k) => k != 'icon')) return jsonEncode(own);
  final p = await ask('api/profile', 'profile');
  if (p is! Map) return null;
  final habitat = p['habitat'], roles = {if (p['outputs'] case final List o) ...o.whereType<Map<String, dynamic>>().map((x) => x['role'])};
  if (habitat is String) return _land.contains(habitat) || _water.contains(habitat) ? habitat : null;
  return switch (p['kind']) {
    'marine' => 'reef',
    'freshwater' => 'planted',
    'greenhouse' => 'greenhouse',
    'terrarium' => '${p['id']}'.contains('gecko') ? 'gecko' : (roles.contains('mister') && !roles.contains('heater') ? 'rainforest' : 'desert'),
    _ => null,
  };
}

/// Among the tanks of the lamps of a world, the one to show: first one built by hand, then a habitat of the right nature.
String? tankFor(bool land, Iterable<String?> tanks) {
  final all = tanks.nonNulls;
  return all.where((x) => x.startsWith('{')).firstOrNull ?? all.where((land ? _land : _water).contains).firstOrNull;
}

/// The tanks of the lamps and a picture of each, kept on the phone.
class Tanks {
  final of = <Uri, String?>{};
  final pictures = <String, ui.Image>{};
  final _bytes = <String, String>{};

  /// Asked again when the app starts, and after the page of the lamp was open.
  final asked = <Uri>{};

  Iterable<String> get missing => of.values.nonNulls.toSet().where((x) => !pictures.containsKey(x));

  Future<void> load(SharedPreferences kept) async {
    final saved = kept.getString('tanks');
    if (saved == null) return;
    final j = jsonDecode(saved) as Map<String, dynamic>;
    for (final e in (j['pictures'] as Map<String, dynamic>).entries) {
      await add(e.key, e.value as String);
    }
    (j['of'] as Map<String, dynamic>).forEach((k, v) => of.putIfAbsent(Uri.parse(k), () => v as String?));
  }

  Future<void> add(String tank, String picture) async {
    pictures[tank] = await decodeImageFromList(base64Decode(picture));
    _bytes[tank] = picture;
  }

  // Some 60 KB each: with dozens of them, files would be better than the preferences.
  Future<void> save() async => (await SharedPreferences.getInstance()).setString(
    'tanks',
    jsonEncode({
      'of': {for (final e in of.entries) '${e.key}': e.value},
      'pictures': {
        for (final e in _bytes.entries)
          if (of.containsValue(e.key)) e.key: e.value,
      },
    }),
  );
}

/// Takes the pictures with the 3D scene of Heliarch, from its site, in a page that nobody sees. The tank itself does not leave the phone.
class TankCamera extends StatefulWidget {
  const TankCamera({super.key, required this.missing, required this.taken});

  final Iterable<String> Function() missing;
  final Future<void> Function(String tank, String picture) taken;

  @override
  State<TankCamera> createState() => _TankCameraState();
}

class _TankCameraState extends State<TankCamera> {
  late final WebViewController web;
  final tried = <String>{};
  String? now;
  bool ready = false;

  static const _page = '''
<!doctype html><meta name="viewport" content="width=device-width"><body style="margin:0;background:#0a1230;overflow:hidden"><canvas id="c" style="width:500px;height:300px"></canvas>
<script type="module">
const say = (o) => Kosmurge.postMessage(JSON.stringify(o)), base = 'https://madeintaly.github.io/Heliarch/scene/', c = document.getElementById('c');
try {
  const { createHabitat } = await import(base + 'habitat.js'), view = createHabitat(c, { base, inside: true, compact: true });
  view.resize();
  window.shoot = async (tank) => {
    try {
      await view.setHabitat(tank);
      view.set({ lamp: true, rgb: [.78, .9, 1], level: 1, glow: .3, levels: {}, effect: 'none', flash: 0, warm: 0, mist: false, fog: false });
      for (let i = 0; i < 3; i++) view.render(20 + i / 10);
      say({ picture: c.toDataURL('image/jpeg', .82) });
    } catch (e) { say({}); }
  };
  say({ ready: true });
} catch (e) { }
</script>''';

  @override
  void initState() {
    super.initState();
    web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(night)
      ..addJavaScriptChannel('Kosmurge', onMessageReceived: (m) => _heard(jsonDecode(m.message) as Map<String, dynamic>))
      ..loadHtmlString(_page, baseUrl: 'https://madeintaly.github.io/Heliarch/');
  }

  @override
  void didUpdateWidget(TankCamera old) {
    super.didUpdateWidget(old);
    _next();
  }

  Future<void> _heard(Map<String, dynamic> said) async {
    const head = 'data:image/jpeg;base64,';
    final picture = said['picture'], tank = now;
    if (said['ready'] == true) ready = true;
    now = null;
    if (tank != null && picture is String && picture.startsWith(head)) await widget.taken(tank, picture.substring(head.length));
    if (mounted) _next();
  }

  void _next() {
    if (!ready || now != null) return;
    final tank = widget.missing().where(tried.add).firstOrNull;
    if (tank == null) return;
    now = tank;
    web.runJavaScript('shoot(${tank.startsWith('{') ? tank : jsonEncode(tank)})');
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IgnorePointer(
      child: Align(
        alignment: Alignment.topLeft,
        child: Opacity(
          opacity: .01,
          child: SizedBox.square(dimension: 1, child: WebViewWidget(controller: web)),
        ),
      ),
    ),
  );
}
