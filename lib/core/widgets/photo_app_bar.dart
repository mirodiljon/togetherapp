import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The phone's own buttons at the end of a black page. Goes around its body.
class PhotoBody extends StatelessWidget {
  const PhotoBody({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: const SystemUiOverlayStyle(
      systemNavigationBarColor: Colors.black,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
    child: SizedBox.expand(child: child),
  );
}

/// The bar above a photo on black, the same in the light and the dark theme.
class PhotoAppBar extends StatelessWidget implements PreferredSizeWidget {
  const PhotoAppBar({super.key, required this.title});

  final String title;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      // The theme's own title color is dark in the light theme.
      titleTextStyle: Theme.of(context).appBarTheme.titleTextStyle
          ?.copyWith(color: Colors.white),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }
}
