import 'package:knight_buddy/look.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

void main() {
  test('good is green, a mistake yellow and a blunder red', () {
    double hue(Color c) => HSVColor.fromColor(c).hue;
    expect(hue(look.win), inInclusiveRange(100, 170));
    expect(hue(look.caution), inInclusiveRange(35, 60));
    expect(hue(look.loss), anyOf(lessThan(15), greaterThan(340)));
    for (final c in [look.win, look.caution, look.loss, look.info]) {
      expect(_contrast(c, look.card), greaterThan(3), reason: '$c');
    }
  });

  test('small colored words are readable', () {
    Color tint(Color c, double a) =>
        Color.alphaBlend(c.withValues(alpha: a), look.card);
    // On a card, and in a chip of their own color ("Due", "Win").
    for (final c in [look.win, look.cautionText, look.loss, look.draw]) {
      expect(_contrast(c, look.card), greaterThan(4.5), reason: '$c');
      expect(_contrast(c, tint(c, 0.16)), greaterThan(4), reason: '$c');
    }
    // The picture of a puzzle theme, and the names of the piece sets.
    expect(
      _contrast(look.accentDeep, tint(look.accent, 0.22)),
      greaterThan(4.5),
    );
    expect(_contrast(look.text, look.boardDark), greaterThan(4.5));
  });

  test('text is readable everywhere it sits', () {
    for (final bg in [look.page, look.card, look.cardHigh, ...look.tiles]) {
      expect(_contrast(look.text, bg), greaterThan(7), reason: 'text on $bg');
      expect(_contrast(look.muted, bg), greaterThan(3.5), reason: 'on $bg');
    }
    expect(_contrast(look.onAccent, look.accent), greaterThan(4.4));
    expect(_contrast(look.bubbleInk, look.bubble), greaterThan(7));
  });
}
