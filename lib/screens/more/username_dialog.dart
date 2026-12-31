import 'package:material_ui/material_ui.dart';

import '../../data/app_session.dart';

/// Asks for a chess.com username and connects it. Shared by More and Home.
Future<void> askForUsername(BuildContext context, AppSession session) async {
  final name = await showDialog<String>(
    context: context,
    builder: (_) => const _UsernameDialog(),
  );
  if (name == null || name.isEmpty) return;
  final error = await session.connect(name);
  if (error != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
  }
}

class _UsernameDialog extends StatefulWidget {
  const _UsernameDialog();

  @override
  State<_UsernameDialog> createState() => _UsernameDialogState();
}

class _UsernameDialogState extends State<_UsernameDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('chess.com username'),
    content: TextField(
      key: const Key('username-dialog-input'),
      controller: _controller,
      autofocus: true,
      autocorrect: false,
      textInputAction: TextInputAction.done,
      onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
      decoration: const InputDecoration(labelText: 'Username'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('username-dialog-save'),
        onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
        child: const Text('Connect'),
      ),
    ],
  );
}
