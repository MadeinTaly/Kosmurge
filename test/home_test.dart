import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kosmurge/home.dart';
import 'package:kosmurge/main.dart';
import 'package:kosmurge/scene.dart';
import 'package:kosmurge/words.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Object?> house(Uri url) async => switch ('$url') {
  'http://192.168.1.50/api/state' => {'mode': 'AUTO'},
  'http://192.168.1.50/api/config' => {'nickname': 'Reef'},
  'http://192.168.1.20:8790/api/lamps' => {
    'lamps': [
      {'id': 'l1', 'name': 'Discus', 'state': 'hand'},
      {'id': 'l2', 'name': 'Shrimps', 'state': 'day'},
    ],
  },
  'http://192.168.1.21:8790/api/lamps' => {
    'lamps': [
      {'id': 'l1', 'name': 'Frogs', 'state': 'off'},
    ],
  },
  'http://192.168.1.30/api/state' => {
    'probes': [
      {'key': 'ph', 'name': 'pH', 'unit': '', 'dec': 2, 'on': true, 'value': 8.914, 'fault': false, 'alarm': 1},
    ],
  },
  'http://192.168.1.60:8080/api/status' => {'app': 'H96 HW Stream'},
  _ => throw const HttpException('404'),
};

const saved =
    '[{"url":"http://192.168.1.50/","name":"Marine","kind":"lamp"},{"url":"http://192.168.1.20:8790/","name":"House","kind":"commander"},{"url":"http://192.168.1.21:8790/","name":"Office","kind":"commander"}]';

void main() {
  Future<void> open(WidgetTester tester, Map<String, Object> kept) async {
    tester.view.physicalSize = const Size(1200, 3600); // the whole list, without scrolling
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(kept);
    await tester.pumpWidget(const KosmurgeApp(home: Home(get: house)));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('a lamp and two Commanders with their lamps', (tester) async {
    await open(tester, {'places': saved});
    for (final s in ['Marine', 'House', 'Discus', 'Office', 'Frogs', t('By hand'), t('All off')]) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
  });

  testWidgets('an address by hand is checked, then kept', (tester) async {
    await open(tester, {});
    await tester.tap(find.text(t('Write the address')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'my lamp');
    await tester.tap(find.widgetWithText(FilledButton, t('Add')));
    await tester.pump();
    expect(find.text(t('Write an address such as 192.168.1.50.')), findsOneWidget);
    await tester.enterText(find.byType(TextField), '192.168.1.50');
    await tester.tap(find.widgetWithText(FilledButton, t('Add')));
    await tester.pumpAndSettle();
    expect(find.text('Reef'), findsOneWidget);
  });

  testWidgets('Commander is found without writing its port', (tester) async {
    await open(tester, {});
    await tester.tap(find.text(t('Write the address')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '192.168.1.20');
    await tester.tap(find.widgetWithText(FilledButton, t('Add')));
    await tester.pumpAndSettle();
    expect(find.text('Discus'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('places'), contains('192.168.1.20:8790'));
  });

  testWidgets('removed only after asking', (tester) async {
    await open(tester, {'places': saved});
    await tester.ensureVisible(find.text('Marine'));
    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('Remove')));
    await tester.pumpAndSettle();
    expect(find.text('Marine'), findsOneWidget);
    await tester.tap(find.text(t('Remove')));
    await tester.pumpAndSettle();
    expect(find.text('Marine'), findsNothing);
    expect(find.text('House'), findsOneWidget);
  });

  testWidgets('the probes with their value, the alarm also at the top', (tester) async {
    await open(tester, {'places': '[{"url":"http://192.168.1.30/","name":"Reef probes","kind":"probes"},{"url":"http://192.168.1.99/","name":"Gone","kind":"doser"}]'});
    expect(find.text('8${t('.')}91'), findsOneWidget);
    expect(find.text('Reef probes · ${t('{0}: too high', 'pH')}'), findsOneWidget);
    expect(find.textContaining('Gone: '), findsOneWidget);
  });

  testWidgets('one missed answer is not an alarm, two are; nobody at all is the phone', (tester) async {
    var there = true;
    SharedPreferences.setMockInitialValues({'places': saved});
    await tester.pumpWidget(KosmurgeApp(home: Home(get: (u) async => there ? house(u) : throw const SocketException('away'))));
    await tester.pump();
    await tester.pump();
    there = false;
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(find.text(t('Not reachable')), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(find.text(t('Not reachable'), skipOffstage: false), findsNWidgets(6), reason: 'a lamp, two Commanders and the three lamps behind them');
    expect(find.text(t('Nothing answers. Is the phone on the same Wi-Fi?')), findsOneWidget);
  });

  testWidgets('the lamps of one Commander live in different worlds, the camera looks at both', (tester) async {
    await open(tester, {
      'places': '[{"url":"http://192.168.1.20:8790/","name":"House","kind":"commander"},{"url":"http://192.168.1.60:8080/","name":"Eye","kind":"camera"}]',
      'worlds': '{"worlds":[{"name":"Amazon","land":false},{"name":"Asia","land":false}],"homes":{"http://192.168.1.20:8790/lamps/l1/":["Amazon"],"http://192.168.1.20:8790/lamps/l2/":["Asia"],"http://192.168.1.60:8080/":["*"]}}',
    });
    expect(find.textContaining('Eye'), findsNWidgets(2));
    expect(find.text(t('Not in a world yet')), findsNothing);
    await tester.tap(find.text('Amazon'));
    await tester.pumpAndSettle();
    expect(find.byType(LampCard), findsNWidgets(2));
    expect(find.text('Discus'), findsOneWidget);
    expect(find.text('Shrimps'), findsNothing);
  });

  testWidgets('a new world, its devices, a new name', (tester) async {
    await open(tester, {'places': '[{"url":"http://192.168.1.50/","name":"Marine","kind":"lamp"}]'});
    await tester.tap(find.text(t('New world')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Reef');
    await tester.tap(find.text(t('Save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxListTile));
    await tester.tap(find.text(t('Save')));
    await tester.pumpAndSettle();
    expect(find.byType(LampCard), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(AppBar), matching: find.byTooltip(t('Options'))));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('Change')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Lagoon');
    await tester.tap(find.text(t('Save')));
    await tester.pumpAndSettle();
    expect(find.text('Lagoon'), findsOneWidget);
    expect(find.byType(LampCard), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('worlds'), '{"worlds":[{"name":"Lagoon","land":false}],"homes":{"http://192.168.1.50/":["Lagoon"]}}');
  });

  testWidgets('a world is dark when its lamps are off, and says so', (tester) async {
    SharedPreferences.setMockInitialValues({
      'places': '[{"url":"http://192.168.1.50/","name":"Marine","kind":"lamp"}]',
      'worlds': '{"worlds":[{"name":"Reef","land":false},{"name":"Desert","land":true}],"homes":{"http://192.168.1.50/":["Reef"]}}',
    });
    await tester.pumpWidget(KosmurgeApp(home: Home(get: (u) async => {'mode': 'OFF'})));
    await tester.pump();
    await tester.pump();
    final lit = {
      for (final p in tester.widgetList<CustomPaint>(find.byType(CustomPaint)))
        if (p.painter case final Scene s) s.name: s.lit,
    };
    expect(lit, {'Reef': false, 'Desert': true});
    expect(find.textContaining(t('All off')), findsOneWidget);
  });
}
