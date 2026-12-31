import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_session.dart';
import '../data/sample_pgn.dart';
import '../models/parsed_game.dart';
import 'chesscom_screen.dart';
import 'open_game.dart';

/// Paste a PGN (or load the sample) and open it in the viewer.
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _open() {
    try {
      final game = ParsedGame.fromPgn(_controller.text);
      setState(() => _error = null);
      openGameViewer(context, game: game, pgn: _controller.text);
    } on FormatException catch (e) {
      setState(() => _error = e.message);
    }
  }

  /// Whether [text] is short enough to show; says so when it is not. Checked
  /// before it reaches the text field, which would freeze on it.
  bool _fits(String text) {
    final fits = text.length <= ParsedGame.maxLength;
    setState(() => _error = fits ? null : ParsedGame.tooLong);
    return fits;
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || !mounted) return;
    if (_fits(text)) _controller.text = text;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Analyze a game')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: TextField(
                key: const Key('pgn-input'),
                controller: _controller,
                inputFormatters: [
                  TextInputFormatter.withFunction(
                    (before, after) => _fits(after.text) ? after : before,
                  ),
                ],
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  hintText: 'Paste a PGN here',
                  errorText: _error,
                ),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('chesscom'),
              icon: const Icon(Icons.cloud_download_outlined),
              label: const Text('Import from chess.com'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ChessComScreen(
                    initialUsername: SessionScope.maybeOf(context)?.username,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Side by side, and on a narrow screen under each other.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton(onPressed: _paste, child: const Text('Paste')),
                OutlinedButton(
                  key: const Key('sample'),
                  onPressed: () => _controller.text = samplePgn,
                  child: const Text('Sample game'),
                ),
                FilledButton(
                  key: const Key('open'),
                  onPressed: _open,
                  child: const Text('Analyze'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
