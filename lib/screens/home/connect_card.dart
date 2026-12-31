import 'package:material_ui/material_ui.dart';

import '../../data/app_session.dart';
import '../../theme.dart';
import '../../look.dart';

class ConnectCard extends StatefulWidget {
  const ConnectCard({super.key, required this.session});

  final AppSession session;

  @override
  State<ConnectCard> createState() => _ConnectCardState();
}

class _ConnectCardState extends State<ConnectCard> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final name = _controller.text.trim();
    if (name.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.session.connect(name);
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('connect-card'),
      padding: const EdgeInsets.all(Space.lg),
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainer,
        shape: look.cardShape,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Connect chess.com', style: theme.textTheme.titleSmall),
          SizedBox(height: Space.xs),
          Text(
            "We'll turn your mistakes into practice.",
            style: theme.textTheme.bodySmall?.copyWith(
              color: Palette.textMuted,
            ),
          ),
          SizedBox(height: Space.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  key: Key('home-username'),
                  controller: _controller,
                  autocorrect: false,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _connect(),
                  decoration: InputDecoration(
                    isDense: true,
                    border: OutlineInputBorder(),
                    hintText: 'chess.com username',
                    errorText: _error,
                    errorMaxLines: 2,
                  ),
                ),
              ),
              SizedBox(width: Space.sm),
              FilledButton.tonal(
                key: Key('home-connect'),
                onPressed: _busy ? null : _connect,
                child: Text(_busy ? '...' : 'Connect'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
