import 'package:flutter/material.dart';

/// Width-driven layout. No user toggle — the window size decides.
class AppLayout {
  AppLayout._(this.width, this.height, this.padding);

  final double width;
  final double height;
  final EdgeInsets padding;

  /// Phone / narrow window.
  static const compactMax = 600.0;

  /// Desktop / large tablet landscape: side rail.
  static const expandedMin = 900.0;

  factory AppLayout.of(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return AppLayout._(size.width, size.height, MediaQuery.paddingOf(context));
  }

  bool get isCompact => width < compactMax;
  bool get isExpanded => width >= expandedMin;
  bool get isMedium => !isCompact && !isExpanded;

  /// Phone-sized bottom navigation; otherwise a side rail.
  bool get useRail => isExpanded;

  EdgeInsets get pageInsets => EdgeInsets.fromLTRB(
        isCompact ? 12 : 16,
        isCompact ? 8 : 16,
        isCompact ? 12 : 16,
        isCompact ? 8 : 16,
      );

  int get dashboardColumns {
    if (width < 360) return 1;
    if (isCompact) return 2;
    if (width < 1200) return 3;
    return 4;
  }

  double get dashboardAspect => isCompact ? 1.45 : 1.6;

  int get chipWrapLimit => isCompact ? 8 : 12;
}
