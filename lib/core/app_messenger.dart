import 'package:flutter/material.dart';

/// One messenger for the whole app, so a part that is not a widget, such as the
/// arrival watch, can show a short message over whatever page is open.
final GlobalKey<ScaffoldMessengerState> appMessenger =
    GlobalKey<ScaffoldMessengerState>();
