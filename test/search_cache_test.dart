import 'package:test/test.dart';

import 'package:musicaly/models/track.dart';
import 'package:musicaly/state/search_cache.dart';

void main() {
  test('SearchResultCache TTL miss after expiry', () async {
    final c = SearchResultCache(maxEntries: 8, ttl: const Duration(milliseconds: 5));
    const t = Track(id: 'x', title: 't', author: 'a');
    c.put('q', [t]);
    expect(c.get('q'), isNotNull);
    await Future<void>.delayed(const Duration(milliseconds: 12));
    expect(c.get('q'), isNull);
  });

  test('SearchResultCache LRU eviction', () {
    final c = SearchResultCache(maxEntries: 2, ttl: const Duration(minutes: 10));
    c.put('a', [const Track(id: '1', title: '1', author: 'a')]);
    c.put('b', [const Track(id: '2', title: '2', author: 'b')]);
    c.put('c', [const Track(id: '3', title: '3', author: 'c')]);
    expect(c.get('a'), isNull);
    expect(c.get('c'), isNotNull);
  });
}
