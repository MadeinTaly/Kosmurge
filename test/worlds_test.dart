import 'package:flutter_test/flutter_test.dart';
import 'package:kosmurge/worlds.dart';

void main() {
  final lamp = Uri.parse('http://192.168.1.20:8790/lamps/l1/'), camera = Uri.parse('http://192.168.1.60:8080/');
  final two = const Worlds().add((name: 'Marine', land: false)).add((name: 'Frogs', land: true)).put(camera, {Worlds.all});

  test('one, more or all worlds, also those still to come', () {
    final w = two.put(lamp, {'Marine'}).add((name: 'Discus', land: false));
    expect([w.has('Marine', lamp), w.has('Frogs', lamp), w.has('Discus', camera)], [true, false, true]);
    expect(two.loose(lamp), isTrue);
    expect(two.free('marine'), isFalse);
  });

  test('a new name keeps the devices, a world removed leaves them loose', () {
    final w = two.put(lamp, {'Marine'}).change('Marine', (name: 'Reef', land: false));
    expect(w.has('Reef', lamp), isTrue);
    expect(w.remove('Reef').loose(lamp), isTrue);
    expect(w.remove('Reef').has('Frogs', camera), isTrue);
  });

  test('a device of all worlds that leaves one stays in the others', () {
    final w = two.fill('Marine', [lamp, camera], {lamp});
    expect([w.has('Marine', camera), w.has('Frogs', camera), w.has('Marine', lamp)], [false, true, true]);
  });

  test('saved and read again', () {
    final w = Worlds.parse(two.text);
    expect(w.text, two.text);
    expect(w.list.last.land, isTrue);
    expect(Worlds.parse(null).list, isEmpty);
  });
}
