import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:flutter/material.dart';

/// Displays the TV account avatar. Its parent owns focus and actions.
class TvAccountAvatar extends StatelessWidget {
  const TvAccountAvatar({super.key, this.face, this.size = 52});

  final String? face;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = (face ?? '').trim().http2https;
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: face == null
            ? Image.asset(
                'assets/images/flora_guest_avatar.jpg',
                fit: BoxFit.cover,
                excludeFromSemantics: true,
              )
            : url.isEmpty
            ? _placeholder(context)
            : Image.network(
                url,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                frameBuilder: (context, child, frame, _) =>
                    frame == null ? _placeholder(context) : child,
                errorBuilder: (context, _, _) => _placeholder(context),
              ),
      ),
    );
  }

  Widget _placeholder(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.person_outline,
          size: size * 0.55,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
  }
}
