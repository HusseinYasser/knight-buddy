import 'package:knight_buddy/learning/profile_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../learning/learning_support.dart';

void main() {
  test('a profile saved by a newer app is not overwritten', () async {
    final game = (await populatedStore()).games.first;
    const newer = '{"v":99,"games":[]}';
    final storage = MemoryProfileStorage()..byBucket['alice'] = newer;
    final store = ProfileStore(storage: storage);
    await store.switchTo('alice');
    await store.record(game, owner: 'alice');
    expect(store.games, hasLength(1), reason: 'it works for the session');
    expect(storage.byBucket['alice'], newer);

    // Another account is not held back, and a reset starts over.
    await store.switchTo('bob');
    await store.record(game, owner: 'bob');
    expect(storage.byBucket['bob'], isNotNull);
    await store.switchTo('alice');
    await store.clear();
    await store.record(game, owner: 'alice');
    expect(storage.byBucket['alice'], isNot(newer));
  });
}
