import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/core/glass/glass_lens.dart';
import 'package:together/core/glass/glass_quality.dart';
import 'package:together/core/glass/glass_tab_bar.dart';

import '../../support/app.dart';

const _labels = ['Asosiy', 'Suhbat', 'Xarita', 'Kundalik', 'Xotiralar'];

class _Page extends StatefulWidget {
  const _Page({
    this.quality = GlassQuality.frosted,
    this.program,
    this.unread = 0,
    this.change = _any,
  });

  final GlassQuality quality;
  final ui.FragmentProgram? program;
  final int unread;
  final MediaQueryData Function(MediaQueryData media) change;

  static MediaQueryData _any(MediaQueryData media) => media;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  int selected = 0;
  final opened = <int>[];
  double room = 0;

  /// Where the part of the page that can be seen ends.
  double end = 0;

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: widget.change(MediaQuery.of(context)),
      child: Scaffold(
        extendBody: true,
        body: Builder(
          builder: (context) {
            room = MediaQuery.paddingOf(context).bottom;
            return LayoutBuilder(
              builder: (context, box) {
                end = box.maxHeight - room;
                return const SizedBox.expand();
              },
            );
          },
        ),
        bottomNavigationBar: GlassTabBar(
          quality: widget.quality,
          program: widget.program,
          selected: selected,
          onSelected: (tab) => setState(() {
            selected = tab;
            opened.add(tab);
          }),
          tabs: [
            for (final label in _labels)
              GlassTab(
                icon: Icons.circle_outlined,
                selectedIcon: Icons.circle,
                label: label,
                count: label == 'Suhbat' ? widget.unread : 0,
              ),
          ],
        ),
      ),
    );
  }
}

void main() {
  Offset tab(WidgetTester tester, int index) =>
      tester.getCenter(find.byKey(ValueKey('tab-$index')));

  Future<_PageState> open(WidgetTester tester, [Widget page = const _Page()]) {
    return tester.pumpWidget(testApp(page)).then((_) async {
      await tester.pumpAndSettle();
      return tester.state<_PageState>(find.byType(_Page));
    });
  }

  testWidgets('a tap opens a tab', (tester) async {
    useSmallPhone(tester);
    final page = await open(tester);
    for (final index in [4, 2, 0]) {
      await tester.tapAt(tab(tester, index));
      await tester.pumpAndSettle();
    }
    expect(page.opened, [4, 2, 0]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a finger that slides takes the bubble along', (tester) async {
    useSmallPhone(tester);
    final page = await open(tester);
    final buzzes = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') buzzes.add(call.arguments);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    final finger = await tester.startGesture(tab(tester, 0));
    for (var i = 1; i <= 12; i++) {
      await finger.moveTo(Offset.lerp(tab(tester, 0), tab(tester, 3), i / 12)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    // Nothing opens before the finger is gone.
    expect(page.opened, isEmpty);
    expect(buzzes, hasLength(3));
    await finger.up();
    await tester.pumpAndSettle();
    expect(page.opened, [3]);
  });

  testWidgets('a finger that slides off the end stays on the last tab', (
    tester,
  ) async {
    useSmallPhone(tester);
    final page = await open(tester);
    await tester.timedDragFrom(
      tab(tester, 3),
      const Offset(400, -200),
      const Duration(milliseconds: 200),
    );
    await tester.pumpAndSettle();
    expect(page.opened, [4]);
  });

  testWidgets('a held finger picks up the bubble', (tester) async {
    useSmallPhone(tester);
    final page = await open(tester);
    final finger = await tester.startGesture(tab(tester, 2));
    await tester.pump(const Duration(milliseconds: 400));
    await finger.moveTo(tab(tester, 1));
    await tester.pump(const Duration(milliseconds: 50));
    await finger.up();
    await tester.pumpAndSettle();
    expect(page.opened, [1]);
  });

  testWidgets('a screen reader hears names, news and the chosen one', (
    tester,
  ) async {
    useSmallPhone(tester);
    final handle = tester.ensureSemantics();
    final page = await open(tester, const _Page(unread: 3));

    expect(
      tester.getSemantics(find.byKey(const ValueKey('tab-0'))),
      isSemantics(label: 'Asosiy\n5 varaqdan 1', isSelected: true),
    );
    expect(
      tester.getSemantics(find.byKey(const ValueKey('tab-1'))),
      isSemantics(
        isSelected: false,
        isButton: true,
        hasTapAction: true,
        isFocusable: true,
      ),
    );
    expect(find.bySemanticsLabel(RegExp('^Suhbat\n3')), findsOneWidget);

    tester.semantics.tap(find.semantics.byLabel(RegExp('^Suhbat')));
    await tester.pumpAndSettle();
    expect(page.opened, [1]);
    handle.dispose();
  });

  testWidgets('the keyboard can choose a tab', (tester) async {
    useSmallPhone(tester);
    final page = await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(page.opened, [1]);
  });

  testWidgets('with less motion the bubble is there at once', (tester) async {
    useSmallPhone(tester);
    final page = await open(
      tester,
      _Page(change: (media) => media.copyWith(disableAnimations: true)),
    );
    await tester.tapAt(tab(tester, 3));
    await tester.pump();
    await tester.pump();
    expect(page.opened, [3]);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('fits large letters and keeps clear of the system bar', (
    tester,
  ) async {
    useSmallPhone(tester, textScale: 2);
    tester.view.viewPadding = const FakeViewPadding(bottom: 96);
    tester.view.padding = const FakeViewPadding(bottom: 96);
    final page = await open(tester, const _Page(unread: 120));
    expect(tester.takeException(), isNull);
    final bar = tester.getRect(find.byKey(const ValueKey('tab-0')));
    expect(bar.bottom, lessThanOrEqualTo(640 - 48));
    // The page knows how much of it is covered.
    expect(page.room, greaterThan(640 - bar.top));
  });

  testWidgets('makes way for the keyboard', (tester) async {
    useSmallPhone(tester);
    final page = await open(tester);
    expect(page.end, tester.getRect(find.byType(GlassTabBar)).top);
    // The low one is the row of tools above a real keyboard.
    for (final (keyboard, end) in [(48.0, 552.0), (250.0, 390.0)]) {
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 2);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tab-0')), findsNothing);
      expect(page.end, end);
    }
  });

  testWidgets('the lens bends what is behind the panel', (tester) async {
    useSmallPhone(tester);
    final program = await tester.runAsync(
      () => ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag'),
    );
    final page = await open(
      tester,
      _Page(quality: GlassQuality.liquid, program: program),
    );
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byType(GlassLens), findsNWidgets(2));
    await tester.dragFrom(tab(tester, 0), const Offset(150, 0));
    await tester.pumpAndSettle();
    expect(page.opened, [2]);
    expect(tester.takeException(), isNull);
  }, skip: !ui.ImageFilter.isShaderFilterSupported);

  testWidgets('high contrast gets the plain panel', (tester) async {
    useSmallPhone(tester);
    await open(tester);
    expect(find.byType(BackdropFilter), findsOneWidget);
    await open(
      tester,
      _Page(change: (media) => media.copyWith(highContrast: true)),
    );
    expect(find.byType(BackdropFilter), findsNothing);
  });
}
