import 'package:material_ui/material_ui.dart';

import '../../widgets/section_card.dart';
import '../../analysis/analysis_cache.dart';
import '../../analysis/analysis_cache_scope.dart';
import '../../theme.dart';

/// How much room the analysis cache takes, and a way to empty it. Hidden when
/// the app has no cache.
class StorageSection extends StatefulWidget {
  const StorageSection({super.key});

  @override
  State<StorageSection> createState() => _StorageSectionState();
}

class _StorageSectionState extends State<StorageSection> {
  AnalysisCache? _cache;
  CacheStats? _stats;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cache = AnalysisCacheScope.maybeOf(context);
    if (cache == _cache) return;
    _cache = cache;
    _refresh();
  }

  Future<void> _refresh() async {
    final cache = _cache;
    if (cache == null) return;
    final stats = await cache.stats();
    if (mounted && cache == _cache) setState(() => _stats = stats);
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('more-cache-dialog'),
        title: const Text('Clear the analysis cache?'),
        content: const Text(
          'Games you open next will be analyzed again (a few seconds each). '
          'Your profile and puzzles are not affected.',
        ),
        actions: [
          TextButton(
            key: const Key('more-cache-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('more-cache-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _cache?.clear();
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    // Nothing to show when the app keeps no cache.
    if (_cache == null || _cache is NoAnalysisCache) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final stats = _stats;
    return SectionCard(
      title: 'Storage',
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Analysis cache', style: theme.textTheme.titleSmall),
                const SizedBox(height: Space.xs),
                Text(
                  stats == null
                      ? 'Checking...'
                      : '${stats.games} ${stats.games == 1 ? 'game' : 'games'}'
                            ', ${formatBytes(stats.bytes)}',
                  key: const Key('more-cache-size'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Palette.textMuted,
                  ),
                ),
                const SizedBox(height: Space.xs),
                Text(
                  'Opening a game you analyzed before is instant.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Palette.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.md),
          OutlinedButton(
            key: const Key('more-cache-clear'),
            onPressed: stats == null || stats.games == 0 ? null : _clear,
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }
}

/// `0 B`, `812 KB`, `1.4 MB`.
String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
