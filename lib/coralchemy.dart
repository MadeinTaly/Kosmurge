import 'words.dart';

/// A measure or a pump, as shown on the card.
typedef Gauge = ({String name, String value});

/// Something to know. The serious ones are also at the top of the first page.
typedef Notice = ({String text, bool serious});

typedef Coralchemy = ({bool on, List<Gauge> values, List<Notice> notices});

String _number(num v, int decimals) => v.toStringAsFixed(decimals).replaceFirst('.', t('.'));
String _ml(num v) => _number(v, v == v.roundToDouble() ? 0 : 1);
num _num(Object? v) => v is num ? v : 0;
List<Map<String, dynamic>> _list(Object? v) => v is List ? v.whereType<Map<String, dynamic>>().toList() : const [];

/// A probe switched off on purpose is neither shown nor reported.
Coralchemy probesOf(Map<String, dynamic> state) {
  final on = _list(state['probes']).where((p) => p['on'] == true).toList(), cal = state['cal'];
  final calibrating = cal is Map && cal['on'] == true;
  final values = <Gauge>[], notices = <Notice>[];
  for (final p in on) {
    final name = '${p['name']}', value = p['value'], alarm = _num(p['alarm']);
    final busy = calibrating && p['key'] == 'ph', broken = p['fault'] == true || value is! num;
    values.add((name: name, value: busy || broken ? '–' : '${_number(value, _num(p['dec']).toInt())} ${p['unit'] ?? ''}'.trim()));
    if (busy) {
      notices.add((text: t('{0}: calibration in progress', name), serious: false));
    } else if (broken) {
      notices.add((text: t('{0}: probe fault', name), serious: true));
    } else if (alarm != 0) {
      notices.add((text: t(alarm > 0 ? '{0}: too high' : '{0}: too low', name), serious: true));
    }
  }
  return (on: on.isNotEmpty, values: values, notices: notices);
}

/// The doser switches off a pump with a fault: the fault counts also when the pump is off.
Coralchemy doserOf(Map<String, dynamic> state) {
  final pumps = _list(state['pumps']), on = pumps.any((p) => p['on'] == true);
  final values = <Gauge>[], notices = <Notice>[];
  if (on && state['time_ok'] == false) notices.add((text: t('Dosing stopped: the time is unknown'), serious: true));
  if (_num(state['paused_s']) != 0) notices.add((text: t('Dosing paused'), serious: false));
  if (state['ina'] == false) notices.add((text: t('Pump current not measured'), serious: false));
  for (final p in pumps) {
    final name = '${p['name']}', tank = _num(p['tank']), left = _num(p['tank_left']);
    final fault = _num(p['fault']) != 0;
    if (fault) notices.add((text: t('{0}: pump fault, stopped', name), serious: true));
    if (p['on'] != true && !fault) continue;
    values.add((name: name, value: p['running'] == true ? t('Running') : '${_ml(_num(p['used']))} / ${_ml(_num(p['daily']))} ml'));
    // as the doser itself: a tenth is almost empty
    if (tank > 0 && left <= tank / 10) notices.add((text: t(left > 0 ? '{0}: bottle almost empty' : '{0}: bottle empty', name), serious: left <= 0));
  }
  return (on: on, values: values, notices: notices);
}
