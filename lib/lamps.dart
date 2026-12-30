import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'coralchemy.dart';
import 'words.dart';

enum Kind { lamp, commander, probes, doser, camera }

/// Something the app opens: a lamp with Heliarch, a Commander with the lamps of the house, the probes or the doser of Coralchemy, the camera of Shoalgaze.
class Place {
  const Place({required this.url, required this.name, this.kind = Kind.lamp});
  Place.fromJson(Map<String, dynamic> j) : this(url: Uri.parse(j['url'] as String), name: j['name'] as String, kind: Kind.values.asNameMap()[j['kind']] ?? Kind.lamp);

  final Uri url;
  final String name;
  final Kind kind;

  bool get commander => kind == Kind.commander;

  Map<String, dynamic> toJson() => {'url': '$url', 'name': name, 'kind': kind.name};
  Place named(String name) => Place(url: url, name: name, kind: kind);
}

/// The states of Commander, and the login that may stand in front of a place reached from outside.
enum Status { checking, fine, online, day, hand, off, empty, failed, login, offline }

/// A device as it is shown: one of this phone, or a lamp behind a Commander.
class Lamp {
  const Lamp({required this.name, required this.url, required this.status, this.kind = Kind.lamp, this.values = const [], this.notices = const []});

  final String name;
  final Uri url;
  final Status status;
  final Kind kind;
  final List<Gauge> values;
  final List<Notice> notices;
}

/// What a place answered: its own status, the lamps behind it when it is a Commander, values and notices of a single device.
class Reading {
  const Reading(this.status, {this.lamps = const [], this.values = const [], this.notices = const []});

  final Status status;
  final List<Lamp> lamps;
  final List<Gauge> values;
  final List<Notice> notices;
}

typedef Get = Future<Object?> Function(Uri url);

/// There is a login in front, for example outside the house: the page asks for it.
class NeedsLogin implements Exception {}

final _http = HttpClient()..connectionTimeout = const Duration(seconds: 4);

/// The app only reads. Every change is made by the page of the lamp, which has its own checks and password.
Future<Object?> getJson(Uri url) async {
  Future<Object?> ask() async {
    final request = await _http.getUrl(url)
      ..followRedirects = false;
    final response = await request.close(), text = await response.transform(utf8.decoder).join();
    if (response.isRedirect || response.statusCode == 401 || response.statusCode == 403) throw NeedsLogin();
    if (response.statusCode != 200) throw HttpException('${response.statusCode}', uri: url);
    return jsonDecode(text);
  }

  return ask().timeout(const Duration(seconds: 6));
}

bool isHome(String host) {
  final ip = InternetAddress.tryParse(host);
  if (ip == null) return !host.contains('.') || RegExp(r'\.(local|lan|home\.arpa)$').hasMatch(host);
  final b = ip.rawAddress;
  return ip.type == InternetAddressType.IPv4 && (b[0] == 10 || b[0] == 127 || (b[0] == 172 && b[1] >= 16 && b[1] < 32) || (b[0] == 192 && b[1] == 168) || (b[0] == 169 && b[1] == 254));
}

/// The address as people type it: `192.168.1.50`, `lamp.local`, `192.168.1.20:8790`, `https://lamp.example.org`.
Uri? addressOf(String typed) {
  final text = typed.trim();
  if (text.isEmpty || text.contains(RegExp(r'\s'))) return null;
  var url = Uri.tryParse(text.contains('://') ? text : 'http://$text');
  if (url == null || !const {'http', 'https'}.contains(url.scheme) || url.host.isEmpty || url.userInfo.isNotEmpty) return null;
  if (!text.contains('://') && !isHome(url.host)) url = url.replace(scheme: 'https');
  return Uri(scheme: url.scheme, host: url.host, port: url.hasPort ? url.port : null, path: url.path.endsWith('/') ? url.path : '${url.path}/');
}

String? _text(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
Map<String, dynamic> _map(Object? v) => v is Map<String, dynamic> ? v : const {};

/// Asks an address what it is. Null when it answers but is nothing this app knows.
Future<Place?> identify(Uri url, {Get get = getJson}) async {
  Future<Map<String, dynamic>> maybe(String path) async {
    try {
      return _map(await get(url.resolve(path)));
    } on NeedsLogin {
      rethrow;
    } on SocketException {
      rethrow;
    } on TimeoutException {
      rethrow;
    } on TlsException {
      rethrow;
    } catch (_) {
      return const {}; // another device, or a firmware that does not have it
    }
  }

  if ((await maybe('api/lamps'))['lamps'] is List) return Place(url: url, name: 'Commander', kind: Kind.commander);
  final state = await maybe('api/state');
  if (state['probes'] is List) return Place(url: url, name: t('Probes'), kind: Kind.probes);
  if (state['pumps'] is List) return Place(url: url, name: t('Doser'), kind: Kind.doser);
  if (state['mode'] is! String && state['configured'] != false) {
    return _camera(await maybe('api/status')) ? Place(url: url, name: 'Shoalgaze', kind: Kind.camera) : null;
  }
  final look = {...await maybe('api/device'), ...await maybe('api/config')}, profile = _map((await maybe('api/profile'))['profile']);
  return Place(url: url, name: _text(look['nickname']) ?? _text(look['name']) ?? _text(profile['name']) ?? 'Heliarch');
}

/// Shoalgaze has GETs that move the camera or wake the video: only api/status is ever asked.
bool _camera(Map<String, dynamic> status) => const {'H96 HW Stream', 'Shoalgaze'}.contains(status['app']);

/// How much of each channel is lit now.
List<Gauge> _light(Map<String, dynamic> state) => [
  for (final e in _map(state['out']).entries)
    if (e.value is num) (name: e.key, value: '${(e.value as num).round()}%'),
];

/// As Commander reads it.
Status statusOf(Map<String, dynamic> state) {
  final mode = '${state['mode']}'.toLowerCase();
  if (state['configured'] == false) return Status.empty;
  if (mode == 'off') return Status.off;
  return mode == 'manual' || _map(state['manual']).isNotEmpty ? Status.hand : Status.day;
}

Status _commanderStatus(Object? state) => Status.values.asNameMap()[state] ?? Status.checking;

Future<Reading> read(Place place, {Get get = getJson}) async {
  try {
    if (place.kind == Kind.camera) return Reading(_camera(_map(await get(place.url.resolve('api/status')))) ? Status.online : Status.offline);
    if (!place.commander) {
      final state = _map(await get(place.url.resolve('api/state')));
      if (place.kind == Kind.lamp) return Reading(statusOf(state), values: _light(state));
      // another device took this address
      if (state[place.kind == Kind.probes ? 'probes' : 'pumps'] is! List) return const Reading(Status.offline);
      final c = place.kind == Kind.probes ? probesOf(state) : doserOf(state);
      return Reading(c.on ? Status.fine : Status.off, values: c.values, notices: c.notices);
    }
    final lamps = [
      for (final l in (_map(await get(place.url.resolve('api/lamps')))['lamps'] as List).whereType<Map<String, dynamic>>())
        if (l['id'] is String) Lamp(name: _text(l['name']) ?? l['id'] as String, url: place.url.resolve('lamps/${Uri.encodeComponent(l['id'] as String)}/'), status: _commanderStatus(l['state'])),
    ];
    return Reading(Status.day, lamps: lamps);
  } on NeedsLogin {
    return const Reading(Status.login);
  } catch (_) {
    return const Reading(Status.offline);
  }
}
