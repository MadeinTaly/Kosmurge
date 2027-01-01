import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kosmurge/tank.dart';

void main() {
  final lamp = Uri.parse('http://192.168.1.50/');
  Future<String?> of(Map<String, Object?> api) => tankOf(lamp, (u) async => api.containsKey(u.path) ? api[u.path] : throw const HttpException('404'));

  test('the tank built by hand first, then the habitat, then the kind', () async {
    final profile = {
      'profile': {'kind': 'freshwater', 'habitat': 'planted'},
    };
    expect(
      await of({
        '/api/tank': {
          'tank': {'water': 'tea'},
        },
        '/api/profile': profile,
      }),
      '{"water":"tea"}',
    );
    expect(
      await of({
        '/api/tank': {
          'tank': {'icon': 'discus'},
        },
        '/api/profile': profile,
      }),
      'planted',
    );
    expect(
      await of({
        '/api/profile': {
          'profile': {'kind': 'marine'},
        },
      }),
      'reef',
    );
    expect(
      await of({
        '/api/profile': {
          'profile': {
            'kind': 'terrarium',
            'outputs': [
              {'role': 'mister'},
            ],
          },
        },
      }),
      'rainforest',
    );
    expect(await of({}), isNull);
  });

  test('a terrarium never shows the habitat of an aquarium', () {
    expect(tankFor(true, ['reef', null, 'gecko']), 'gecko');
    expect(tankFor(true, ['reef']), isNull);
    expect(tankFor(false, ['reef', '{"water":"tea"}']), '{"water":"tea"}');
  });
}
