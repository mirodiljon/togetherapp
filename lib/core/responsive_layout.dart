import 'package:flutter/material.dart';

const double kMobileBreakpoint = 600.0;
const double kTabletBreakpoint = 1024.0;

enum ScreenSize { mobile, tablet, desktop }

extension ResponsiveContext on BuildContext {
  bool get isMobile =>
      MediaQuery.of(this).size.width < kMobileBreakpoint;

  bool get isTablet {
    final width = MediaQuery.of(this).size.width;
    return width >= kMobileBreakpoint && width < kTabletBreakpoint;
  }

  bool get isDesktop =>
      MediaQuery.of(this).size.width >= kTabletBreakpoint;

  ScreenSize get screenSize {
    final width = MediaQuery.of(this).size.width;
    if (width < kMobileBreakpoint) return ScreenSize.mobile;
    if (width < kTabletBreakpoint) return ScreenSize.tablet;
    return ScreenSize.desktop;
  }

  double get screenWidth => MediaQuery.of(this).size.width;

  double get screenHeight => MediaQuery.of(this).size.height;

  double get responsivePadding {
    switch (screenSize) {
      case ScreenSize.mobile:
        return 16.0;
      case ScreenSize.tablet:
        return 24.0;
      case ScreenSize.desktop:
        return 32.0;
    }
  }

  int get responsiveGridColumns {
    switch (screenSize) {
      case ScreenSize.mobile:
        return 2;
      case ScreenSize.tablet:
        return 4;
      case ScreenSize.desktop:
        return 6;
    }
  }
}

class ResponsiveBuilder extends StatelessWidget {
  const ResponsiveBuilder({
    super.key,
    required this.mobile,
    required this.tablet,
    required this.desktop,
  });

  final Widget Function(BuildContext) mobile;
  final Widget Function(BuildContext) tablet;
  final Widget Function(BuildContext) desktop;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final screenSize = _screenSize(width);
        switch (screenSize) {
          case ScreenSize.mobile:
            return mobile(context);
          case ScreenSize.tablet:
            return tablet(context);
          case ScreenSize.desktop:
            return desktop(context);
        }
      },
    );
  }

  static ScreenSize _screenSize(double width) {
    if (width < kMobileBreakpoint) return ScreenSize.mobile;
    if (width < kTabletBreakpoint) return ScreenSize.tablet;
    return ScreenSize.desktop;
  }
}

class ResponsiveScaffold extends StatelessWidget {
  const ResponsiveScaffold({
    super.key,
    required this.body,
    required this.currentIndex,
    required this.onIndexChanged,
    required this.items,
  });

  final Widget body;
  final int currentIndex;
  final ValueChanged<int> onIndexChanged;
  final List<BottomNavigationBarItem> items;

  @override
  Widget build(BuildContext context) {
    final screenSize = context.screenSize;
    switch (screenSize) {
      case ScreenSize.mobile:
        return Scaffold(
          body: body,
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: currentIndex,
            onTap: onIndexChanged,
            items: items,
          ),
        );
      case ScreenSize.tablet:
      case ScreenSize.desktop:
        return Scaffold(
          body: Row(
            children: [
              NavigationRail(
                selectedIndex: currentIndex,
                onDestinationSelected: onIndexChanged,
                destinations: items
                    .map(
                      (item) => NavigationRailDestination(
                        icon: item.icon,
                        label: Text(item.label ?? ''),
                      ),
                    )
                    .toList(),
              ),
              const VerticalDivider(thickness: 1, width: 1),
              Expanded(child: body),
            ],
          ),
        );
    }
  }
}

double responsiveCardAspectRatio(BuildContext context) {
  switch (context.screenSize) {
    case ScreenSize.mobile:
      return 1.35;
    case ScreenSize.tablet:
      return 1.6;
    case ScreenSize.desktop:
      return 2.0;
  }
}

double responsiveGridChildAspectRatio(BuildContext context) {
  switch (context.screenSize) {
    case ScreenSize.mobile:
      return 1.35;
    case ScreenSize.tablet:
      return 1.6;
    case ScreenSize.desktop:
      return 2.0;
  }
}

double maxContentWidth(BuildContext context) {
  switch (context.screenSize) {
    case ScreenSize.mobile:
      return double.infinity;
    case ScreenSize.tablet:
      return 900.0;
    case ScreenSize.desktop:
      return 1200.0;
  }
}
