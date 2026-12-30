import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kosmurge/coralchemy.dart';
import 'package:kosmurge/lamps.dart';
import 'package:kosmurge/words.dart';

Map<String, dynamic> probe(Map<String, dynamic> x) => {'key': 'temp', 'name': 'Temp', 'unit': '°C', 'dec': 1, 'on': true, 'fault': false, 'alarm': 0, 'value': 25.42606, ...x};
Map<String, dynamic> pump(Map<String, dynamic> x) => {'name': 'KH', 'on': true, 'fault': 0, 'used': 12.5, 'daily': 20, 'tank': 500, 'tank_left': 310, 'running': false, ...x};

void main() {
  final url = Uri.parse('http://192.168.1.30/');
  Coralchemy probes(Map<String, dynamic> x, {bool cal = false}) => probesOf({
    'probes': [probe(x)],
    'cal': {'on': cal},
  });
  Coralchemy doser(Map<String, dynamic> x, [Map<String, dynamic> state = const {}]) => doserOf({
    'time_ok': true,
    'ina': true,
    'paused_s': 0,
    'pumps': [pump(x)],
    ...state,
  });

  test('probes: value, thresholds, fault, off, calibration', () {
    expect(probes({}).values.single.value, '25${t('.')}4 °C');
    expect(probes({}).notices, isEmpty);
    expect(probes({'alarm': 1}).notices, [(text: t('{0}: too high', 'Temp'), serious: true)]);
    expect(probes({'alarm': -1}).notices, [(text: t('{0}: too low', 'Temp'), serious: true)]);
    for (final broken in [
      {'fault': true},
      {'value': null},
    ]) {
      expect(probes(broken).notices, [(text: t('{0}: probe fault', 'Temp'), serious: true)]);
      expect(probes(broken).values.single.value, '–');
    }
    final off = probes({'on': false, 'fault': true, 'alarm': 1});
    expect((off.on, off.values.length, off.notices.length), (false, 0, 0));
    expect(probes({'key': 'ph', 'alarm': 1}, cal: true).notices.single.serious, isFalse);
  });

  test('doser: dose of the day, fault of a pump it switched off, bottles, pause, time', () {
    expect(doser({}).values.single.value, '12${t('.')}5 / 20 ml');
    expect(doser({}).notices, isEmpty);
    expect(doser({'on': false}).values, isEmpty);
    expect(doser({'on': false, 'fault': 2}).notices, [(text: t('{0}: pump fault, stopped', 'KH'), serious: true)]);
    expect(doser({'tank_left': 50}).notices, [(text: t('{0}: bottle almost empty', 'KH'), serious: false)]);
    expect(doser({'tank_left': 0}).notices, [(text: t('{0}: bottle empty', 'KH'), serious: true)]);
    expect(doser({'tank': 0, 'tank_left': 0}).notices, isEmpty);
    expect(doser({}, {'paused_s': -1}).notices.single.serious, isFalse);
    expect(doser({}, {'time_ok': false}).notices.single.serious, isTrue);
    expect(doser({'on': false}, {'time_ok': false}).notices, isEmpty);
  });

  test('recognised, and only by GET of /api/state', () async {
    Future<Object?> answer(Uri u, String key) async => u.path == '/api/state' ? {key: []} : throw const HttpException('404');
    expect((await identify(url, get: (u) => answer(u, 'probes')))!.kind, Kind.probes);
    expect((await identify(url, get: (u) => answer(u, 'pumps')))!.kind, Kind.doser);
    final moved = Place(url: url, name: 'x', kind: Kind.doser);
    expect((await read(moved, get: (u) => answer(u, 'probes'))).status, Status.offline);
    expect((await read(moved, get: (u) => answer(u, 'pumps'))).status, Status.off);
  });
}
