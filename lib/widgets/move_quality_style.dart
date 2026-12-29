import 'package:material_ui/material_ui.dart';

import '../analysis/move_review.dart';

/// Label, symbol and colour for each verdict: the one table every badge,
/// count and headline reads. The colours and symbols follow the conventions
/// players know from chess sites; the badges themselves are drawn by us (see
/// `MoveBadge`).
extension MoveMarkStyle on MoveMark {
  String get label => switch (this) {
    MoveMark.brilliant => 'Brilliant move',
    MoveMark.great => 'Great move',
    MoveMark.best => 'Best move',
    MoveMark.excellent => 'Excellent move',
    MoveMark.good => 'Good move',
    MoveMark.inaccuracy => 'Inaccuracy',
    MoveMark.mistake => 'Mistake',
    MoveMark.miss => 'Miss',
    MoveMark.blunder => 'Blunder',
  };

  /// Chess annotation drawn as text; null for the marks drawn as a shape.
  String? get symbol => switch (this) {
    MoveMark.brilliant => '!!',
    MoveMark.great => '!',
    MoveMark.inaccuracy => '?!',
    MoveMark.mistake => '?',
    MoveMark.blunder => '??',
    MoveMark.best ||
    MoveMark.excellent ||
    MoveMark.good ||
    MoveMark.miss => null,
  };

  /// [color] for words and numbers: darker on light pages, to stay readable.
  Color get textColor => Color.lerp(color, Colors.black, 0.38)!;

  Color get color => switch (this) {
    MoveMark.brilliant => const Color(0xFF26C2A3),
    MoveMark.great => const Color(0xFF749BBF),
    MoveMark.best || MoveMark.excellent => const Color(0xFF81B64C),
    MoveMark.good => const Color(0xFF95B776),
    MoveMark.inaccuracy => const Color(0xFFF7C631),
    MoveMark.mistake => const Color(0xFFFFA459),
    MoveMark.miss => const Color(0xFFFF7769),
    MoveMark.blunder => const Color(0xFFFA412D),
  };
}

/// Opening moves are neither praised nor faulted: a word and a neutral gray,
/// never a badge.
const bookLabel = 'Opening move';
const bookColor = Color(0xFF9B9A96);
