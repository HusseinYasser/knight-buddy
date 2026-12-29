import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The words of [t] as they are written: a coach message with piece icons
/// keeps the original notation as its semantics label.
String plainOf(Text t) =>
    t.data ?? t.semanticsLabel ?? t.textSpan?.toPlainText() ?? '';

/// Text widgets whose words are exactly [words] (icons count as their letter).
Finder findPlain(String words) =>
    find.byWidgetPredicate((w) => w is Text && plainOf(w) == words);

/// Text widgets whose words contain [part].
Finder findPlainContaining(String part) =>
    find.byWidgetPredicate((w) => w is Text && plainOf(w).contains(part));
