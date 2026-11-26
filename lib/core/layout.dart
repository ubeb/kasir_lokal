import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Phone < 600 <= tablet < 1024 <= desktop / big tablet landscape.
enum SizeClass { compact, medium, expanded }

SizeClass sizeClassFor(double width) {
  if (width < 600) return SizeClass.compact;
  if (width < 1024) return SizeClass.medium;
  return SizeClass.expanded;
}

extension ResponsiveContext on BuildContext {
  SizeClass get sizeClass => sizeClassFor(MediaQuery.sizeOf(this).width);
  bool get isCompact => sizeClass == SizeClass.compact;
}

/// Bottom sheet on phones, centered dialog on wider screens.
Future<T?> showAdaptiveSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  double maxWidth = 520,
}) {
  if (context.isCompact) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
        child: builder(c),
      ),
    );
  }
  return showDialog<T>(
    context: context,
    builder: (c) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: MediaQuery.sizeOf(c).height * 0.9),
        child: builder(c),
      ),
    ),
  );
}

/// Lays children out in as many equal columns as fit.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({
    super.key,
    required this.children,
    this.minItemWidth = 320,
    this.maxColumns = 3,
    this.spacing = 12,
  });

  final List<Widget> children;
  final double minItemWidth;
  final int maxColumns;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final fit = ((box.maxWidth + spacing) / (minItemWidth + spacing)).floor();
        final cols = math.max(1, math.min(maxColumns, fit));
        final width = (box.maxWidth - spacing * (cols - 1)) / cols;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [for (final c in children) SizedBox(width: width, child: c)],
        );
      },
    );
  }
}
