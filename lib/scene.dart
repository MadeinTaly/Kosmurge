import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'main.dart';

/// What is behind the name of a world: the picture of its tank or, without one, a drawing. The name decides what grows in it, the lamps whether it is day.
class Scene extends CustomPainter {
  const Scene({required this.name, required this.land, required this.lit, this.picture});

  final String name;
  final bool land, lit;
  final ui.Image? picture;

  static const _reef = [Color(0xffff7f8a), Color(0xffb07cf0), Color(0xfff2a541), Color(0xff3fd0b6), Color(0xffff9fcf)];
  static const _leaves = [Color(0xff58c477), Color(0xff2f9a63), Color(0xff9bd45f), Color(0xff1f7f5c)];

  /// By night the same colours, darker.
  Color _c(Color c, [double alpha = 1]) => (lit ? c : Color.lerp(c, night, .62)!).withValues(alpha: alpha);
  Paint _fill(Color c, [double alpha = 1]) => Paint()..color = _c(c, alpha);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    if (picture case final p?) {
      paintImage(canvas: canvas, rect: Offset.zero & size, image: p, fit: BoxFit.cover, filterQuality: FilterQuality.medium);
      if (!lit) canvas.drawRect(Offset.zero & size, Paint()..color = night.withValues(alpha: .66));
    } else {
      _draw(canvas, size);
    }
    // the words are on the left
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(size.width * .72, 0), [night.withValues(alpha: picture == null ? .62 : .8), night.withValues(alpha: 0)]),
    );
    canvas.drawRect(Offset.zero & size, Paint()..shader = ui.Gradient.linear(Offset(0, size.height * .6), Offset(0, size.height), [night.withValues(alpha: 0), night.withValues(alpha: .55)]));
  }

  void _draw(Canvas canvas, Size size) {
    final r = Random(name.toLowerCase().codeUnits.fold<int>(land ? 7 : 3, (a, b) => (a * 31 + b) & 0xffffff));
    final w = size.width, h = size.height, k = min(h / 190, w / 330);
    final sky = land ? const [Color(0xff3f9a63), Color(0xff1b5a45), Color(0xff123a38)] : const [Color(0xff35a4dc), Color(0xff1a62a8), Color(0xff123a78)];
    canvas.drawRect(Offset.zero & size, Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [for (final c in sky) _c(c)], const [0, .5, 1]));
    if (lit) _light(canvas, w, h, r);
    _hill(canvas, w, h, h * .66, _fill(land ? const Color(0xff17503f) : const Color(0xff174f90), .8), r);
    final ground = h - 26 * k;
    if (land) {
      for (var i = 0; i < 4; i++) {
        _fern(canvas, Offset(w * (.4 + .19 * i + r.nextDouble() * .06), ground + 6), (70 + r.nextInt(50)) * k, _leaves[(i + r.nextInt(2)) % 4], r);
      }
    } else {
      for (var i = 0; i < 5; i++) {
        final foot = Offset(w * (.44 + .13 * i + r.nextDouble() * .05), ground + 6), tall = (44 + r.nextInt(40)) * k;
        i.isEven ? _coral(canvas, foot, tall, _reef[r.nextInt(5)], r) : _grass(canvas, foot, tall * 1.3, _leaves[r.nextInt(4)], r);
      }
    }
    _hill(canvas, w, h, ground, _fill(land ? const Color(0xff4a3a2c) : const Color(0xffd9c49a)), r);
    if (land) {
      _gecko(canvas, Offset(w * (.66 + r.nextDouble() * .22), h * .34), .085 * k, r.nextDouble() * 1.4 - .9);
    } else {
      for (var i = 0; i < 4; i++) {
        final at = Offset(w * (.52 + .4 * ((i * .37 + r.nextDouble() * .3) % 1)), h * (.12 + .09 * i + r.nextDouble() * .05));
        _fish(canvas, at, (i == 1 ? .085 : .045) * k, r.nextBool(), i == 1 ? const Color(0xfff2a541) : _reef[r.nextInt(5)]);
      }
    }
  }

  void _light(Canvas canvas, double w, double h, Random r) {
    for (var i = 0; i < 5; i++) {
      final x = w * (.3 + .16 * i + r.nextDouble() * .06), wide = w * (.03 + r.nextDouble() * .05);
      canvas.drawPath(
        Path()..addPolygon([Offset(x, 0), Offset(x + wide, 0), Offset(x + wide * 2.4 - w * .12, h), Offset(x - w * .16, h)], true),
        Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, h * .66), [(land ? const Color(0xfffff0b8) : Colors.white).withValues(alpha: .26), Colors.white.withValues(alpha: 0)]),
      );
    }
  }

  void _hill(Canvas canvas, double w, double h, double top, Paint paint, Random r) {
    double y() => top + (r.nextDouble() - .5) * h * .1;
    canvas.drawPath(
      Path()
        ..moveTo(0, y())
        ..cubicTo(w * .3, y(), w * .35, y(), w * .55, y())
        ..cubicTo(w * .75, y(), w * .8, y(), w, y())
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      paint,
    );
  }

  void _coral(Canvas canvas, Offset foot, double tall, Color color, Random r) {
    void branch(Offset from, double angle, double long, double thick, int left) {
      final to = from + Offset(sin(angle), -cos(angle)) * long;
      canvas.drawLine(
        from,
        to,
        _fill(color)
          ..strokeWidth = thick
          ..strokeCap = StrokeCap.round,
      );
      if (left == 0) return;
      for (final side in const [-1, 1]) {
        branch(to, angle + side * (.22 + r.nextDouble() * .3), long * (.68 + r.nextDouble() * .14), thick * .76, left - 1);
      }
    }

    branch(foot, (r.nextDouble() - .5) * .2, tall * .3, tall * .1, 4);
  }

  void _grass(Canvas canvas, Offset foot, double tall, Color color, Random r) {
    for (var i = -2; i <= 2; i++) {
      final up = tall * (.6 + r.nextDouble() * .4), lean = i * tall * .1 + (r.nextDouble() - .5) * tall * .2, x = foot.dx + i * tall * .05, half = tall * .035;
      canvas.drawPath(
        Path()
          ..moveTo(x - half, foot.dy)
          ..quadraticBezierTo(x - half - lean, foot.dy - up * .5, x + lean, foot.dy - up)
          ..quadraticBezierTo(x + half - lean * .5, foot.dy - up * .5, x + half, foot.dy)
          ..close(),
        _fill(color, .9),
      );
    }
  }

  void _fern(Canvas canvas, Offset foot, double tall, Color color, Random r) {
    for (var i = 0; i < 5; i++) {
      final lean = (i - 2) * .5 + (r.nextDouble() - .5) * .2, top = foot + Offset(sin(lean), -cos(lean)) * tall, bend = foot + Offset(sin(lean) * .25, -.75) * tall;
      for (var s = 2; s <= 14; s++) {
        final t = s / 14, at = foot * ((1 - t) * (1 - t)) + bend * (2 * t * (1 - t)) + top * (t * t), way = (bend - foot) * (1 - t) + (top - bend) * t, long = tall * .15 * sin(pi * (t * .85 + .1));
        for (final side in const [-1, 1]) {
          canvas.save();
          canvas.translate(at.dx, at.dy);
          canvas.rotate(way.direction + side * .95);
          canvas.drawOval(Rect.fromLTWH(0, -long * .19, long, long * .38), _fill(color, .92));
          canvas.restore();
        }
      }
    }
  }

  // The fish and the gecko of the icon, on its grid of a thousand.
  void _fish(Canvas canvas, Offset at, double k, bool right, Color color) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(right ? -k : k, k);
    final body = _fill(color);
    canvas.drawPath(
      Path()
        ..moveTo(-250, 0)
        ..cubicTo(-150, -190, 90, -190, 210, -20)
        ..lineTo(210, 20)
        ..cubicTo(90, 190, -150, 190, -250, 0),
      body,
    );
    canvas.drawPath(
      Path()
        ..moveTo(170, 0)
        ..cubicTo(260, -60, 300, -150, 370, -170)
        ..cubicTo(310, -50, 310, 50, 370, 170)
        ..cubicTo(300, 150, 260, 60, 170, 0),
      body,
    );
    canvas.drawPath(
      Path()
        ..moveTo(-90, -120)
        ..cubicTo(0, -260, 130, -270, 200, -230)
        ..cubicTo(140, -170, 140, -120, 150, -60),
      body,
    );
    canvas.drawPath(
      Path()
        ..moveTo(-40, 130)
        ..cubicTo(20, 250, 110, 260, 170, 220)
        ..cubicTo(130, 170, 130, 120, 150, 60),
      body,
    );
    canvas.drawCircle(const Offset(-158, -32), 24, Paint()..color = night);
    canvas.restore();
  }

  void _gecko(Canvas canvas, Offset at, double k, double turn) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(turn);
    canvas.scale(k);
    canvas.translate(-540, -500);
    final skin = _fill(const Color(0xffc9ec6a));
    void limb(Offset a, Offset b, Offset c, Offset d, double from, double to) {
      for (var i = 0; i <= 60; i++) {
        final t = i / 60, u = 1 - t;
        canvas.drawCircle(a * (u * u * u) + b * (3 * u * u * t) + c * (3 * u * t * t) + d * (t * t * t), (from + (to - from) * t) / 2, skin);
      }
    }

    void leg(Offset a, Offset b, Offset c, Offset d, double way) {
      limb(a, b, c, d, 62, 40);
      for (final turn in const [-62, -20, 22, 64]) {
        final tip = d + Offset.fromDirection((way + turn) * pi / 180, 68);
        canvas.drawLine(d, tip, _fill(const Color(0xffc9ec6a))..strokeWidth = 22);
        canvas.drawCircle(tip, 19, skin);
      }
    }

    limb(const Offset(560, 330), const Offset(400, 440), const Offset(620, 540), const Offset(500, 680), 120, 95);
    limb(const Offset(500, 680), const Offset(380, 850), const Offset(640, 930), const Offset(700, 730), 85, 12);
    canvas.drawPath(
      Path()
        ..moveTo(500, 330)
        ..cubicTo(470, 220, 560, 110, 650, 90)
        ..cubicTo(710, 170, 690, 300, 610, 370)
        ..close(),
      skin,
    );
    leg(const Offset(530, 400), const Offset(420, 400), const Offset(350, 350), const Offset(330, 270), -100);
    leg(const Offset(570, 440), const Offset(680, 470), const Offset(760, 430), const Offset(800, 360), -70);
    leg(const Offset(500, 640), const Offset(390, 620), const Offset(310, 660), const Offset(260, 740), 125);
    leg(const Offset(530, 660), const Offset(640, 680), const Offset(700, 640), const Offset(790, 650), 10);
    for (final eye in const [Offset(548, 212), Offset(648, 232)]) {
      canvas.drawCircle(eye, 17, Paint()..color = night);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(Scene old) => old.name != name || old.land != land || old.lit != lit || old.picture != picture;
}
