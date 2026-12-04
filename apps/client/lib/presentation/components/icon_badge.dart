import 'package:flutter/material.dart';

import '../theme/memuki_colors.dart';
import '../theme/spacing.dart';

/// An icon in a soft circle of [tone].
class IconBadge extends StatelessWidget {
  const IconBadge({super.key, required this.icon, required this.tone});

  final IconData icon;
  final ToneColors tone;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: tone.soft, shape: BoxShape.circle),
    child: Padding(
      padding: const EdgeInsets.all(Spacing.sm),
      child: Icon(icon, color: tone.onSoft),
    ),
  );
}
