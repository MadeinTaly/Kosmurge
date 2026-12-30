import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kosmurge/main.dart';
import 'package:kosmurge/words.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The whole app on a device: a lamp, a Commander, the probes and a doser answer from the device itself, over plain HTTP as at home.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<(HttpServer, List<String>)> serve(Map<String, Object> api) async {
    final asked = <String>[], server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) {
      asked.add(r.uri.path);
      final body = api[r.uri.path], page = r.uri.path.endsWith('/');
      r.response.statusCode = body == null && !page ? 404 : 200;
      r.response.headers.contentType = page ? ContentType.html : ContentType.json;
      r.response.write(
        page
            ? '<meta name=viewport content="width=device-width"><body style="background:#123;color:#fff;font:24px sans-serif">${r.uri.path}<script>fetch("said/"+(confirm("Really?")?"yes":"no"))</script>'
            : jsonEncode(body),
      );
      r.response.close();
    });
    return (server, asked);
  }

  Future<void> until(WidgetTester tester, bool Function() done, String what) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(done(), isTrue, reason: what);
  }

  testWidgets('adds every kind of device, opens their pages', (tester) async {
    await (await SharedPreferences.getInstance()).clear();
    final (lamp, askedLamp) = await serve({
      '/api/state': {'mode': 'AUTO'},
      '/api/config': {'nickname': 'Marine'},
    });
    final (house, askedHouse) = await serve({
      '/api/lamps': {
        'lamps': [
          {'id': 'l1', 'name': 'Discus', 'state': 'hand'},
        ],
      },
    });
    final (probes, askedProbes) = await serve({
      '/api/state': {
        'probes': [
          {'key': 'ph', 'name': 'pH', 'unit': '', 'dec': 2, 'on': true, 'value': 8.14, 'fault': false, 'alarm': 0},
          {'key': 'temp', 'name': 'Temp', 'unit': '°C', 'dec': 1, 'on': true, 'value': 28.3, 'fault': false, 'alarm': 1},
        ],
      },
    });
    final (doser, askedDoser) = await serve({
      '/api/state': {
        'time_ok': true,
        'ina': true,
        'paused_s': 0,
        'pumps': [
          {'name': 'All-For-Reef', 'on': true, 'fault': 0, 'used': 12.5, 'daily': 20, 'tank': 500, 'tank_left': 310, 'running': false},
          {'name': 'Vodka', 'on': true, 'fault': 0, 'used': 1.6, 'daily': 2.4, 'tank': 250, 'tank_left': 21, 'running': false},
        ],
      },
    });
    await tester.pumpWidget(const KosmurgeApp());
    await until(tester, () => find.text(t('Write the address')).evaluate().isNotEmpty, 'first page');

    Future<void> add(HttpServer s, String name) async {
      await tester.enterText(find.byType(TextField), '127.0.0.1:${s.port}');
      await tester.tap(find.widgetWithText(FilledButton, t('Add')).last);
      await until(tester, () => find.text(name).evaluate().isNotEmpty && find.byType(TextField).evaluate().isEmpty, name);
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text(t('Write the address')));
    await tester.pumpAndSettle();
    await add(lamp, 'Marine');
    await tester.tap(find.byTooltip(t('Add')));
    await until(tester, () => find.text(t('Try again')).evaluate().isNotEmpty, 'end of the search');
    await add(house, 'Discus');
    for (final (s, name) in [(probes, t('Probes')), (doser, t('Doser'))]) {
      await tester.tap(find.byTooltip(t('Add')));
      await until(tester, () => find.text(t('Try again')).evaluate().isNotEmpty, 'end of the search');
      await add(s, name);
    }
    expect(find.text('${t('Probes')} · ${t('{0}: too high', 'Temp')}'), findsOneWidget);
    expect(find.text('12${t('.')}5 / 20 ml'), findsOneWidget);
    expect(find.text(t('Day in progress')), findsOneWidget);
    expect(find.text(t('By hand')), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));

    Future<void> open(String name, List<String> asked, String answer) async {
      await tester.ensureVisible(find.text(name));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name));
      await until(tester, () => find.text('Really?').evaluate().isNotEmpty, 'the page of $name asks');
      await tester.pump(const Duration(seconds: 3));
      await tester.tap(find.text(t('OK')));
      await until(tester, () => asked.contains(answer), 'the page of $name got the answer');
      await tester.pump(const Duration(seconds: 3));
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
    }

    await open('Marine', askedLamp, '/said/yes');
    await open('Discus', askedHouse, '/lamps/l1/said/yes');
    await open(t('Probes'), askedProbes, '/said/yes');
    await open(t('Doser'), askedDoser, '/said/yes');
    for (final asked in [askedProbes, askedDoser]) {
      expect(asked.where((p) => p.startsWith('/api/')).toSet().difference({'/api/lamps', '/api/state'}), isEmpty);
    }
    await tester.drag(find.byType(ListView), const Offset(0, 2000));
    await tester.pumpAndSettle();
    await lamp.close(force: true);
    await until(tester, () => find.text(t('Not reachable')).evaluate().isNotEmpty, 'a lamp that went away');
  });
}
