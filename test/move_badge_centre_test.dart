import 'dart:io';
import 'dart:ui' as ui;

import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/widgets/move_badge.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The badge's symbol must sit in the middle of its circle, whatever the mark
/// and size. Measured on the pixels, so it also covers what fonts or shadows
/// would do.
void main() {
  Future<ui.Image> raster(
    WidgetTester tester,
    Widget child,
    Size size,
    double pixelRatio,
  ) async {
    await tester.pumpWidget(
      Center(
        child: RepaintBoundary(
          child: SizedBox.fromSize(size: size, child: child),
        ),
      ),
    );
    final box = tester.renderObject<RenderRepaintBoundary>(
      find
          .descendant(
            of: find.byType(Center).first,
            matching: find.byType(RepaintBoundary),
          )
          .first,
    );
    return (await tester.runAsync(() => box.toImage(pixelRatio: pixelRatio)))!;
  }

  // Alpha-weighted edges would be overkill: at 3x (a phone) a pixel is under
  // 2% of the small badge.
  for (final (size, ratio) in [(18.0, 3.0), (180.0, 1.0)]) {
    for (final mark in MoveMark.values) {
      testWidgets('${mark.name} is centred at $size', (tester) async {
        final image = await raster(
          tester,
          Directionality(
            textDirection: TextDirection.ltr,
            child: MoveBadge(mark, size: size),
          ),
          Size.square(size),
          ratio,
        );
        final data = (await tester.runAsync(image.toByteData))!;
        final n = image.width;
        final dark = mark == MoveMark.inaccuracy;
        var (l, t, r, b) = (n, n, -1, -1);
        for (var y = 0; y < n; y++) {
          for (var x = 0; x < n; x++) {
            final o = (y * n + x) * 4;
            final (red, green, blue, a) = (
              data.getUint8(o),
              data.getUint8(o + 1),
              data.getUint8(o + 2),
              data.getUint8(o + 3),
            );
            if (a < 255) continue; // the rim
            final ink = dark
                ? red < 150
                : red > 225 && green > 225 && blue > 225;
            if (!ink) continue;
            if (x < l) l = x;
            if (x > r) r = x;
            if (y < t) t = y;
            if (y > b) b = y;
          }
        }
        expect(r, greaterThan(l), reason: 'no symbol found');
        final dx = ((l + r + 1) / 2 - n / 2) / n;
        final dy = ((t + b + 1) / 2 - n / 2) / n;
        expect(dx.abs(), lessThan(0.03), reason: 'off by $dx sideways');
        expect(dy.abs(), lessThan(0.03), reason: 'off by $dy up or down');
        // And it is neither tiny nor touching the rim.
        expect((b - t + 1) / n, inInclusiveRange(0.3, 0.72));
        expect((r - l + 1) / n, inInclusiveRange(0.1, 0.8));
      });
    }
  }

  testWidgets('render', (tester) async {
    final dir = Platform.environment['RENDER_DIR']!;
    for (final size in [13.0, 18.0, 26.0]) {
      final image = await raster(
        tester,
        Directionality(
          textDirection: TextDirection.ltr,
          child: ColoredBox(
            color: const Color(0xFF262522),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final m in MoveMark.values) MoveBadge(m, size: size),
              ],
            ),
          ),
        ),
        Size(size * 12, size * 1.4),
        3,
      );
      final png = (await tester.runAsync(
        () => image.toByteData(format: ui.ImageByteFormat.png),
      ))!;
      File('$dir/badges-${size.round()}.png')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(png.buffer.asUint8List());
    }
  }, skip: Platform.environment['RENDER_DIR'] == null);
}
