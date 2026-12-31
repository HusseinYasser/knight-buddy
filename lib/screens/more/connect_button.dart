import 'package:material_ui/material_ui.dart';

import '../../data/app_session.dart';
import 'username_dialog.dart';

/// Connects a chess.com account right where one is needed.
class ConnectButton extends StatelessWidget {
  const ConnectButton({super.key});

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: () => askForUsername(context, SessionScope.of(context)),
    child: const Text('Connect chess.com'),
  );
}
