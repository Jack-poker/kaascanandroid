import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaascan/screens/waiting_room_screen.dart';
import 'package:kaascan/services/waiting_room.dart';

/// Renders the waiting room. Set SAVINGS_SHOTS to a folder to save PNGs.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final ch in ['xyz.luan/audioplayers', 'xyz.luan/audioplayers.global', 'xyz.luan/audioplayers.global/events']) {
      m.setMockMethodCallHandler(MethodChannel(ch), (_) async => null);
    }
  });

  Future<void> render(WidgetTester tester, QueueState state, String name) async {
    await tester.runAsync(() async {
      await (FontLoader('gilroy')..addFont(rootBundle.load('fonts/gilroy-semibold.ttf'))).load();
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, home: RepaintBoundary(key: key, child: WaitingRoomScreen(state: state))));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final e = tester.takeException();
    if (e != null && !'$e'.contains('audioplayers')) fail('$e');
    final dir = Platform.environment['SAVINGS_SHOTS'];
    if (dir != null) {
      await tester.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }
  }

  testWidgets('waiting: place in line, people ahead and the wait', (tester) async {
    await render(tester, const QueueState.waiting(position: 12, etaSeconds: 38, totalWaiting: 30), 'queue_waiting');
    expect(find.text("You're in line"), findsOneWidget);
    expect(find.text('#12'), findsOneWidget);
    expect(find.text('11 people ahead of you'), findsOneWidget);
    expect(find.text('about 40 seconds'), findsOneWidget);
  });

  testWidgets('blocked: a plain notice with what to do', (tester) async {
    await render(tester, const QueueState.blocked(), 'queue_blocked');
    expect(find.text("We can't let this network in"), findsOneWidget);
  });
}
