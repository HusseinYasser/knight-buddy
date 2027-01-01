import 'package:material_ui/material_ui.dart';

import '../../data/app_session.dart';
import '../../theme.dart';

/// Asks for a chess.com username and connects it. Shared by every screen that
/// needs an account.
Future<void> askForUsername(BuildContext context, AppSession session) =>
    showDialog<void>(
      context: context,
      builder: (_) => _UsernameDialog(session: session),
    );

/// Stays open while the name is looked up, and when it is not found, so the
/// answer is where the user is looking and the name need not be typed again.
class _UsernameDialog extends StatefulWidget {
  const _UsernameDialog({required this.session});

  final AppSession session;

  @override
  State<_UsernameDialog> createState() => _UsernameDialogState();
}

class _UsernameDialogState extends State<_UsernameDialog> {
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
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('chess.com username'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const Key('username-dialog-input'),
          controller: _controller,
          autofocus: true,
          autocorrect: false,
          readOnly: _busy,
          textInputAction: TextInputAction.done,
          // The keyboard stays, in case the name has to be corrected.
          onEditingComplete: _connect,
          decoration: InputDecoration(
            labelText: 'Username',
            errorText: _error,
            errorMaxLines: 4,
          ),
        ),
        const SizedBox(height: Space.sm),
        // Always there, so the dialog does not change size.
        SizedBox(
          height: 4,
          child: _busy
              ? const LinearProgressIndicator(
                  key: Key('username-dialog-progress'),
                )
              : null,
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('username-dialog-save'),
        onPressed: _busy ? null : _connect,
        child: Text(_busy ? 'Connecting...' : 'Connect'),
      ),
    ],
  );
}
