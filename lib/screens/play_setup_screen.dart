import 'dart:async';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:material_ui/material_ui.dart';

import '../widgets/button_styles.dart';
import '../data/app_session.dart';
import '../play/coach_level.dart';
import '../theme.dart';
import '../widgets/coach_avatar.dart';
import 'play_coach_screen.dart';
import '../look.dart';

enum _Colour { white, random, black }

/// Before a game against the coach: how strong, and which colour.
class PlaySetupScreen extends StatefulWidget {
  const PlaySetupScreen({super.key});

  @override
  State<PlaySetupScreen> createState() => _PlaySetupScreenState();
}

class _PlaySetupScreenState extends State<PlaySetupScreen> {
  _Colour _colour = _Colour.random;

  void _start(AppSession session, CoachLevel level) {
    final side = switch (_colour) {
      _Colour.white => Side.white,
      _Colour.black => Side.black,
      _Colour.random => math.Random().nextBool() ? Side.white : Side.black,
    };
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayCoachScreen(user: side, level: level),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = SessionScope.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: Palette.textMuted,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Play with the coach')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: session.coachLevel,
          builder: (context, _) {
            final store = session.coachLevel;
            final level = store.levelFor(session.rapidRating);
            void move(int by) =>
                unawaited(store.set(CoachLevel(level.value + by)));
            return Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(Space.lg),
                    children: [
                      const Center(child: CoachAvatar(size: 104)),
                      const SizedBox(height: Space.xl),
                      _Card(
                        title: 'Coach level',
                        children: [
                          Row(
                            children: [
                              IconButton.filledTonal(
                                key: const Key('coach-easier'),
                                tooltip: 'Easier',
                                onPressed: level.value <= CoachLevel.min
                                    ? null
                                    : () => move(-CoachLevel.step),
                                icon: const Icon(Icons.remove_rounded),
                              ),
                              Expanded(
                                child: Text(
                                  'About ${level.value}',
                                  key: const Key('coach-level'),
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: tabularFigures,
                                  ),
                                ),
                              ),
                              IconButton.filledTonal(
                                key: const Key('coach-harder'),
                                tooltip: 'Harder',
                                onPressed: level.value >= CoachLevel.max
                                    ? null
                                    : () => move(CoachLevel.step),
                                icon: const Icon(Icons.add_rounded),
                              ),
                            ],
                          ),
                          const SizedBox(height: Space.sm),
                          Text(
                            'An estimate. It goes up when you win and down '
                            'when you lose.',
                            textAlign: TextAlign.center,
                            style: muted?.copyWith(fontSize: Type.caption),
                          ),
                        ],
                      ),
                      const SizedBox(height: Space.lg),
                      _Card(
                        title: 'You play',
                        children: [
                          SegmentedButton<_Colour>(
                            key: const Key('coach-colour'),
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(
                                value: _Colour.white,
                                label: _OneLine('White'),
                              ),
                              ButtonSegment(
                                value: _Colour.random,
                                label: _OneLine('Random'),
                              ),
                              ButtonSegment(
                                value: _Colour.black,
                                label: _OneLine('Black'),
                              ),
                            ],
                            selected: {_colour},
                            onSelectionChanged: (s) =>
                                setState(() => _colour = s.first),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Space.lg,
                    Space.sm,
                    Space.lg,
                    Space.lg,
                  ),
                  child: FilledButton(
                    key: const Key('coach-start'),
                    onPressed: () => _start(session, level),
                    style: mainButtonStyle(height: 48),
                    child: const Text('Start game'),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainer,
        shape: look.cardShape,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Space.md),
          ...children,
        ],
      ),
    );
  }
}

/// A word that gets smaller rather than breaking in two.
class _OneLine extends StatelessWidget {
  const _OneLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));
}
