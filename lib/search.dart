import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'lamps.dart';

/// Where lamps, probes and doser (80), Commander (8790) and Shoalgaze (8080) answer.
const ports = [80, 8790, 8080];

/// The phone network, VPNs and the like: nobody of the house is there.
final _notHome = RegExp(r'^(rmnet|ccmni|pdp_ip|tun|utun|ppp|ipsec|wg|docker|lo)');

String _range(String host) => host.substring(0, host.lastIndexOf('.'));

Set<String> _hosts(Iterable<String> ranges) => {
  for (final r in ranges)
    for (var i = 1; i < 255; i++) '$r.$i',
};

Future<Set<String>> _ownRanges() async => {
  for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4))
    if (!_notHome.hasMatch(i.name))
      for (final a in i.addresses)
        if (isHome(a.address)) _range(a.address),
};

/// Lamps announce themselves (mDNS): also those on another range of the same network. iOS does not let apps ask, there the range is enough.
Future<Set<String>> _announced() async {
  final found = <String>{};
  RawDatagramSocket? socket;
  try {
    socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    socket.listen((_) {
      final d = socket?.receive();
      if (d != null && isHome(d.address.address)) found.add(d.address.address);
    }, onError: (_) {});
    final question = BytesBuilder()..add([0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0]);
    for (final part in ['_arduino', '_tcp', 'local']) {
      question
        ..addByte(part.length)
        ..add(part.codeUnits);
    }
    question.add([0, 0, 12, 0x80, 1]); // PTR, with an answer only to who asks
    final bytes = question.toBytes();
    for (var i = 0; i < 2; i++) {
      socket.send(bytes, InternetAddress('224.0.0.251'), 5353);
      await Future<void>.delayed(const Duration(milliseconds: 700));
    }
  } catch (_) {
    // no multicast here
  } finally {
    socket?.close();
  }
  return found;
}

Future<bool> _answers(String host, int port) async {
  try {
    (await Socket.connect(host, port, timeout: const Duration(milliseconds: 700))).destroy();
    return true;
  } catch (_) {
    return false;
  }
}

/// The devices of the home network, as they are found. It only reads. Whoever is [near] a known device may be on another range.
Stream<Place> search({Get get = getJson, Set<String> near = const {}, Future<Set<String>> Function()? hosts, List<int> at = ports}) {
  final out = StreamController<Place>(), seen = <String>{};
  Future<void> look(Set<String> list) async {
    final todo = list.where(seen.add).toList();
    Future<void> worker() async {
      while (todo.isNotEmpty && !out.isClosed) {
        final host = todo.removeLast();
        Future<void> knock(int port) async {
          if (!await _answers(host, port)) return;
          try {
            final place = await identify(
              Uri(scheme: 'http', host: host, port: port == 80 ? null : port, path: '/'),
              get: get,
            );
            if (place != null && !out.isClosed) out.add(place);
          } catch (_) {
            // something else of the house, with a login or too slow
          }
        }

        await Future.wait(at.map(knock));
      }
    }

    await Future.wait([for (var i = 0; i < 48; i++) worker()]);
  }

  out.onListen = () async {
    if (hosts != null) {
      await look(await hosts());
    } else {
      final own = (await _ownRanges()).take(2).toSet(), said = _announced();
      await Future.wait([look(_hosts(own)), said.then(look)]);
      final others = {
        for (final h in {...near, ...await said})
          if (InternetAddress.tryParse(h)?.type == InternetAddressType.IPv4 && isHome(h)) _range(h),
      };
      await look(_hosts(others.difference(own).take(2)));
    }
    if (!out.isClosed) await out.close();
  };
  out.onCancel = () {
    if (!out.isClosed) out.close();
  };
  return out.stream;
}
