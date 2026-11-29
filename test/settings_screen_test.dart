import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaascan/dashboard/home.dart';
import 'package:kaascan/dashboard/profile.dart';
import 'package:kaascan/components/parent_avatar.dart';

/// Renders the settings screen. Set SAVINGS_SHOTS to a folder to save a PNG.
void main() {
  testWidgets('settings draws as iOS-style groups on the chat background', (tester) async {
    SharedPreferences.setMockInitialValues({'phonenumber': '+250788123456'});
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final ch in ['xyz.luan/audioplayers', 'xyz.luan/audioplayers.global', 'xyz.luan/audioplayers.global/events']) {
      m.setMockMethodCallHandler(MethodChannel(ch), (_) async => null);
    }
    await tester.runAsync(() async {
      for (final (family, file) in [('gilroy', 'fonts/gilroy-semibold.ttf')]) {
        await (FontLoader(family)..addFont(rootBundle.load(file))).load();
      }
    });
    tester.view.physicalSize = const Size(390, 1250);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, home: RepaintBoundary(key: key, child: const SettingsScreen())));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(seconds: 1));
    final e = tester.takeException();
    if (e != null && !'$e'.contains('audioplayers')) fail('$e');
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('+250788123456'), findsOneWidget);
    expect(find.text('Log out'), findsOneWidget);
    final dir = Platform.environment['SAVINGS_SHOTS'];
    if (dir != null) {
      await tester.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/settings.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }
  });

  testWidgets('profile shows the avatar, numbers, children and the avatar picker', (tester) async {
    SharedPreferences.setMockInitialValues({'parent_avatar': 0});
    ParentAvatarChoice.value.value = 0; // the choice is shared app-wide; an earlier test may have loaded it
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final ch in ['xyz.luan/audioplayers', 'xyz.luan/audioplayers.global', 'xyz.luan/audioplayers.global/events']) {
      m.setMockMethodCallHandler(MethodChannel(ch), (_) async => null);
    }
    await tester.runAsync(() async {
      await (FontLoader('gilroy')..addFont(rootBundle.load('fonts/gilroy-semibold.ttf'))).load();
    });
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: RepaintBoundary(
        key: key,
        child: const ProfileScreen(
          preview: {'name': 'Aline Mukamana', 'phone': '+250788123456', 'students_linked': 2, 'total_transactions': 48, 'days_active': 120, 'joined_date': '2026-08-01'},
          previewChildren: [
            {'student_name': 'Keza Uwase', 'student_photo_url': ''},
            {'student_name': 'Ganza Mugisha', 'student_photo_url': ''},
          ],
        ),
      ),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(seconds: 1));
    final e = tester.takeException();
    if (e != null && !'$e'.contains('audioplayers')) fail('$e');
    expect(find.text('Aline Mukamana'), findsWidgets);
    expect(find.text('48'), findsOneWidget);
    expect(find.text('Keza'), findsOneWidget);
    expect(find.byType(ParentAvatar), findsOneWidget);
    final dir = Platform.environment['SAVINGS_SHOTS'];
    Future<void> shot(String name) async {
      if (dir == null) return;
      await tester.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }
    await shot('profile');
    await tester.tap(find.byType(ParentAvatar).first);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Choose your avatar'), findsOneWidget);
    expect(find.descendant(of: find.byType(GridView), matching: find.byType(ParentAvatar)), findsNWidgets(ParentAvatar.count));
    await ParentAvatarChoice.set(3);
    await tester.pump(const Duration(milliseconds: 500));
    await shot('profile_picker');
  });
}
