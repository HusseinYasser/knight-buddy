import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../look.dart';

/// The asset behind the logo: the Knight Buddy knight, cut out, facing left.
const knightAsset = 'assets/brand/knight.png';

/// The Knight Buddy logo: the knight with the name beside it, like a header
/// lockup. With [compact] only the knight is shown, for tight spots.
///
/// [size] is the knight's height. The lockup scales down instead of
/// overflowing when the space is narrow.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 30, this.compact = false});

  final double size;
  final bool compact;

  /// Loads the knight into the image cache so it is there on the first frame.
  static void precache(BuildContext context) {
    unawaited(
      precacheImage(
        const AssetImage(knightAsset),
        context,
      ).then<void>((_) {}, onError: (Object _) {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final knight = Image.asset(
      knightAsset,
      key: const Key('app-logo-knight'),
      height: size,
      filterQuality: FilterQuality.medium,
      semanticLabel: compact ? 'Knight Buddy' : null,
    );
    if (compact) return KeyedSubtree(key: const Key('app-logo'), child: knight);
    final fontSize = size * 0.68;
    final base = TextStyle(
      fontFamily: Look.headFont,
      fontFamilyFallback: Look.headFallback,
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.4,
      height: 1.1,
    );
    return FittedBox(
      key: const Key('app-logo'),
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ExcludeSemantics(child: knight),
          SizedBox(width: size * 0.3),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Knight ',
                  style: base.copyWith(color: look.text),
                ),
                TextSpan(
                  text: 'Buddy',
                  style: base.copyWith(color: look.accent),
                ),
              ],
            ),
            maxLines: 1,
            softWrap: false,
            semanticsLabel: 'Knight Buddy',
          ),
        ],
      ),
    );
  }
}
