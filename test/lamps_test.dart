import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kosmurge/lamp_page.dart';
import 'package:kosmurge/lamps.dart';
import 'package:kosmurge/search.dart';

/// A device that answers these paths, on this computer.
Future<HttpServer> device(Map<String, Object?> answers, {int status = 404}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((r) {
    final body = answers[r.uri.path];
    r.response.statusCode = body == null ? status : 200;
    if (body == null && status == 302) r.response.headers.set('location', 'https://team.cloudflareaccess.com/login');
    r.response.write(body == null ? '<html>' : jsonEncode(body));
    r.response.close();
  });
  addTearDown(() => server.close(force: true));
  return server;
}

Uri at(HttpServer s) => Uri.parse('http://127.0.0.1:${s.port}/');

final lamp = {
  '/api/state': {'fw': '1.10.0', 'mode': 'AUTO', 'configured': true},
  '/api/config': {'nickname': 'Marine'},
  '/api/profile': {
    'configured': true,
    'profile': {'name': 'Reef lamp'},
  },
};
final commander = {
  '/api/lamps': {
    'types': [],
    'lamps': [
      {'id': 'l1', 'name': 'Reef', 'state': 'hand'},
      {'id': 'l2', 'name': 'Plants', 'state': 'offline'},
      {'id': 'l3', 'name': 'New', 'state': 'something of tomorrow'},
    ],
  },
};

void main() {
  test('addresses as people type them', () {
    String? of(String s) => addressOf(s)?.toString();
    expect(of(' 192.168.1.50 '), 'http://192.168.1.50/');
    expect(of('192.168.1.20:8790'), 'http://192.168.1.20:8790/');
    expect(of('127.0.0.1:8790'), 'http://127.0.0.1:8790/');
    expect(of('lamp.local'), 'http://lamp.local/');
    expect(of('http://192.168.1.50/#/home?x=1'), 'http://192.168.1.50/');
    expect(of('lamp.example.org'), 'https://lamp.example.org/');
    expect(of('https://example.org/lamps/a'), 'https://example.org/lamps/a/');
    for (final s in ['', 'my lamp', 'ftp://192.168.1.5', 'javascript:alert(1)', 'http://a:b@192.168.1.5']) {
      expect(of(s), isNull, reason: s);
    }
  });

  test('a lamp, a Commander and something else', () async {
    final a = await identify(at(await device(lamp))), b = await identify(at(await device(commander)));
    expect((a!.name, a.commander), ('Marine', false));
    expect((b!.name, b.commander), ('Commander', true));
    expect(await identify(at(await device({}))), isNull);
    expect(
      (await identify(
        at(
          await device({
            '/api/state': {'fw': '1.10.0', 'configured': false},
          }),
        ),
      ))!.name,
      'Heliarch',
    );
  });

  test('the camera of Shoalgaze: only its status is asked', () async {
    final asked = <String>[];
    Future<Object?> get(Uri u) async {
      asked.add(u.path);
      return u.path == '/api/status' ? {'app': 'H96 HW Stream'} : throw const HttpException('404');
    }

    final p = (await identify(Uri.parse('http://192.168.1.60:8080/'), get: get))!;
    expect(p.kind, Kind.camera);
    asked.clear();
    expect((await read(p, get: get)).status, Status.online);
    expect(asked, ['/api/status']);
  });

  test('how much a lamp is lit', () async {
    final r = await read(
      Place(url: Uri.parse('http://192.168.1.50/'), name: 'x'),
      get: (_) async => {
        'mode': 'AUTO',
        'out': {'A': 11.1, 'W': 43.6},
      },
    );
    expect(r.values, [(name: 'A', value: '11%'), (name: 'W', value: '44%')]);
  });

  test('states, as Commander says them', () {
    expect(statusOf({'mode': 'AUTO'}), Status.day);
    expect(statusOf({'mode': 'MANUAL'}), Status.hand);
    expect(
      statusOf({
        'mode': 'auto',
        'manual': {'blue': 10},
      }),
      Status.hand,
    );
    expect(statusOf({'mode': 'off'}), Status.off);
    expect(statusOf({'configured': false}), Status.empty);
  });

  test('the lamps behind a Commander, also with a state this app does not know', () async {
    final url = at(await device(commander)), r = await read(Place(url: url, name: 'House', kind: Kind.commander));
    expect(r.lamps.map((l) => l.status), [Status.hand, Status.offline, Status.checking]);
    expect(r.lamps.first.url, url.resolve('lamps/l1/'));
  });

  test('a login in front, and nobody there', () async {
    final gate = at(await device({}, status: 302));
    expect((await read(Place(url: gate, name: 'x'))).status, Status.login);
    await expectLater(identify(gate), throwsA(isA<NeedsLogin>()));
    final gone = await device({}), url = at(gone);
    await gone.close(force: true);
    expect((await read(Place(url: url, name: 'x'))).status, Status.offline);
  });

  test('the search finds the lamp and leaves the rest alone', () async {
    final a = await device(lamp), other = await device({});
    final found = await search(hosts: () async => {'127.0.0.1'}, at: [a.port, other.port]).toList();
    expect(found.map((p) => p.name), ['Marine']);
  });

  test('saved and read again', () {
    final p = Place(url: Uri.parse('http://192.168.1.20:8790/'), name: 'House', kind: Kind.commander);
    expect(jsonEncode(Place.fromJson(jsonDecode(jsonEncode(p)) as Map<String, dynamic>)), jsonEncode(p));
  });

  test('links to other sites leave the app, the login of a lamp does not', () {
    bool stays(String a, String b) => staysHere(Uri.parse(a), Uri.parse(b));
    expect(stays('http://192.168.1.50/', 'http://192.168.1.50/mini'), isTrue);
    expect(stays('http://192.168.1.50/', 'https://github.com/MadeinTaly'), isFalse);
    expect(stays('https://lamp.example.org/', 'https://team.cloudflareaccess.com/login'), isTrue);
    expect(stays('http://192.168.1.50/', 'https://team.cloudflareaccess.com/login'), isFalse);
  });
}
