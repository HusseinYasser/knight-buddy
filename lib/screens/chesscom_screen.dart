import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_session.dart';
import '../models/chesscom_game.dart';
import '../models/parsed_game.dart';
import '../services/chesscom_client.dart';
import '../theme.dart';
import '../widgets/game_row.dart';
import 'open_game.dart';

/// Enter a chess.com username, list recent games, pick one to analyze.
class ChessComScreen extends StatefulWidget {
  const ChessComScreen({
    super.key,
    this.client,
    this.initialUsername,
    this.title = 'Import from chess.com',
    this.actions,
  });

  /// Injectable for tests; defaults to the real API client (or the app
  /// session's, when there is one).
  final ChessComClient? client;

  /// When set, the field is filled in and the games load straight away. If it
  /// changes later (the user switched account elsewhere), the list reloads.
  final String? initialUsername;
  final String title;

  /// Buttons beside the title.
  final List<Widget>? actions;

  @override
  State<ChessComScreen> createState() => _ChessComScreenState();
}

class _ChessComScreenState extends State<ChessComScreen> {
  final _username = TextEditingController();
  late final ChessComClient _client =
      widget.client ??
      SessionScope.maybeOf(context)?.client ??
      ChessComClient();

  /// Counts the loads, so an answer that a newer one overtook is dropped.
  int _request = 0;
  bool _loading = false;
  String? _error;
  String _loadedFor = '';
  List<ChessComGame>? _games;

  @override
  void initState() {
    super.initState();
    final name = widget.initialUsername;
    if (name != null && name.isNotEmpty) {
      _username.text = name;
      // Wait for the first frame so the session scope can be read.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
  }

  @override
  void didUpdateWidget(ChessComScreen old) {
    super.didUpdateWidget(old);
    final name = widget.initialUsername;
    if ((name ?? '').isEmpty && (old.initialUsername ?? '').isNotEmpty) {
      // Disconnected: nothing of the old account stays on the screen.
      _request++;
      _username.clear();
      _loadedFor = '';
      _loading = false;
      _error = null;
      _games = null;
      return;
    }
    if (name != null &&
        name.isNotEmpty &&
        name != old.initialUsername &&
        name.toLowerCase() != _loadedFor.toLowerCase()) {
      _username.text = name;
      _load();
    }
  }

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final name = _username.text.trim();
    final request = ++_request;
    bool current() => mounted && request == _request;
    setState(() {
      _loading = true;
      _error = null;
      _games = null;
    });
    try {
      final games = await _client.fetchRecentGames(name);
      if (!current()) return;
      setState(() {
        _games = games;
        _loadedFor = name;
      });
    } on ChessComException catch (e) {
      if (current()) setState(() => _error = e.message);
    } finally {
      if (current()) setState(() => _loading = false);
    }
  }

  void _open(ChessComGame g) {
    try {
      final parsed = ParsedGame.fromPgn(g.pgn);
      openGameViewer(
        context,
        fromChessCom: true,
        game: parsed,
        pgn: g.pgn,
        profileLoader: _client.fetchProfile,
        // Always show the board from the user's own side.
        orientation: g.isWhite(_loadedFor) ? Side.white : Side.black,
      );
    } on FormatException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cannot open this game: ${e.message}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title), actions: widget.actions),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('username-input'),
                    controller: _username,
                    autocorrect: false,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _loading ? null : _load(),
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      labelText: 'chess.com username',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  key: const Key('load-games'),
                  onPressed: _loading ? null : _load,
                  child: const Text('Load games'),
                ),
              ],
            ),
          ),
          if (_games != null) _whose(context),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  /// Looking somebody up never changes the connected account. When the games
  /// shown are not the connected account's, this says so and offers to connect.
  Widget _whose(BuildContext context) {
    final session = SessionScope.maybeOf(context);
    final name = _loadedFor;
    if (session == null ||
        name.isEmpty ||
        session.username?.toLowerCase() == name.toLowerCase()) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    return Padding(
      key: const Key('lookup-note'),
      padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.sm, Space.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(
              session.username == null
                  ? 'Is this you? Connect to build your profile.'
                  : "Just looking: $name isn't your connected account.",
              style: theme.textTheme.bodySmall?.copyWith(
                color: Palette.textMuted,
              ),
            ),
          ),
          TextButton(
            key: const Key('lookup-connect'),
            onPressed: () => session.setUsername(name),
            child: const Text('Connect'),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return ListView.separated(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(Space.lg),
        itemCount: 6,
        separatorBuilder: (_, _) => const SizedBox(height: Space.sm),
        itemBuilder: (_, _) => const GameRowSkeleton(),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error!,
                key: const Key('error'),
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: Space.md),
              FilledButton.tonal(
                key: const Key('retry-games'),
                onPressed: _load,
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }
    final games = _games;
    if (games == null) {
      return const Center(child: Text('Enter your username to see your games'));
    }
    if (games.isEmpty) {
      return const Center(child: Text('No recent games found'));
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        Space.lg,
        Space.sm,
        Space.lg,
        Space.lg,
      ),
      itemCount: games.length,
      separatorBuilder: (_, _) => const SizedBox(height: Space.sm),
      itemBuilder: (_, i) => GameRow(
        key: Key('game-${games[i].url}'),
        game: games[i],
        username: _loadedFor,
        onTap: () => _open(games[i]),
      ),
    );
  }
}
