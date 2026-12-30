import 'package:knight_buddy/play/coach_level.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('starts at the rapid rating, or 700, inside the range', () {
    expect(CoachLevel.start(620).value, 620);
    expect(CoachLevel.start(null).value, 700);
    expect(CoachLevel.start(100).value, 400);
    expect(CoachLevel.start(2600).value, 2000);
  });

  test('follows the results; take-backs never raise it', () {
    final l = CoachLevel(620);
    expect(l.after(CoachResult.win, helped: false).value, 670);
    expect(l.after(CoachResult.win, helped: true).value, 620);
    expect(l.after(CoachResult.draw, helped: false).value, 620);
    expect(l.after(CoachResult.loss, helped: false).value, 570);
    expect(l.after(CoachResult.loss, helped: true).value, 570);
    expect(CoachLevel(400).after(CoachResult.loss, helped: false).value, 400);
  });

  test('each account keeps its own level', () async {
    SharedPreferences.setMockInitialValues({});
    final store = CoachLevelStore();
    await store.switchTo('alice');
    expect(store.levelFor(620).value, 620);
    await store.set(CoachLevel(800));
    await store.switchTo('bob');
    expect(store.levelFor(null).value, 700);
    await store.switchTo('Alice');
    expect(store.levelFor(620).value, 800);
    final again = CoachLevelStore();
    await again.switchTo('alice');
    expect(again.levelFor(620).value, 800);
  });
}
