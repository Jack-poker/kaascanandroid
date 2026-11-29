import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaascan/components/agentic_ui.dart';
import 'package:kaascan/components/soma_chat_background.dart';
import 'package:kaascan/components/soma_robot.dart';

/// Soma's answer cards in every style the parent can pick. Set CARD_SHOTS to a
/// folder to also save PNG screenshots there.
final _blocks = [
  {
    'kind': 'balance',
    'student': {'student_name': 'Keza Uwase', 'school_name': 'GS Kimisagara', 'grade': 'S2'},
    'labels': {'balance': 'Balance', 'daily_limit': 'Daily limit'},
    'currency': 'RWF',
    'balance': 5000,
    'daily_limit': 2000,
  },
  {'kind': 'student_code_input', 'title': 'Add a child', 'hint': 'Student code', 'message': 'Add {code}', 'value': '12345678'},
  {
    'kind': 'transactions',
    'title': 'Latest',
    'labels': {'pending': 'Pending', 'failed': 'Failed'},
    'items': [
      {'title': 'Canteen GS', 'amount': 800, 'direction': 'out', 'status': 'success', 'timestamp': '2026-11-29T09:30:00'},
      {'title': 'Top-up', 'amount': 5000, 'direction': 'in', 'status': 'success', 'timestamp': '2026-11-28T18:02:00'},
    ],
  },
];

Future<void> _fonts() async {
  for (final (family, file) in [('gilroy', 'fonts/gilroy-semibold.ttf'), ('gilroy-light', 'fonts/Gilroy-Light.otf')]) {
    await (FontLoader(family)..addFont(rootBundle.load(file))).load();
  }
}

Future<void> _shot(WidgetTester tester, GlobalKey key, String name) async {
  final dir = Platform.environment['CARD_SHOTS'];
  if (dir == null) return;
  await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('every card style and accent draws the answers, and is remembered', (tester) async {
    await _fonts();
    tester.view.physicalSize = const Size(390, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await SomaRobotTheme.ensureLoaded();

    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      home: RepaintBoundary(
        key: key,
        child: Material(child: SomaChatBackground(
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: AgenticBlocks(blocks: _blocks, suggestions: const [], onSend: (_, [__]) {}),
            ),
          ),
        )),
      ),
    ));
    await tester.pumpAndSettle();

    for (final style in SomaCardStyle.values) {
      await SomaRobotTheme.setCardStyle(style);
      await tester.pumpAndSettle();
      expect(find.text('Keza Uwase'), findsOneWidget);
      expect(find.text('Canteen GS'), findsOneWidget);
      // Dark styles write in white; light ones in the dark ink.
      final name = tester.widget<Text>(find.text('Keza Uwase'));
      expect(name.style?.color == Colors.white, style.dark, reason: style.label);
      // A button is never the same colour as its words (Glass and Aurora used to give white on white).
      final button = tester.widget<ButtonStyleButton>(find.byWidgetPredicate((w) => w is ButtonStyleButton && w.style?.backgroundColor != null).first);
      final bg = button.style!.backgroundColor!.resolve({});
      final fg = button.style!.foregroundColor!.resolve({});
      expect(bg, isNot(fg), reason: '${style.label} button');
      await _shot(tester, key, 'cards_${style.name}');
    }

    await SomaRobotTheme.setCardAccent(SomaCardAccent.orange);
    await SomaRobotTheme.setCardStyle(SomaCardStyle.aurora);
    await tester.pumpAndSettle();
    await _shot(tester, key, 'cards_aurora_orange');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('soma_card_style'), 'aurora');
    expect(prefs.getString('soma_card_accent'), 'orange');

    // "Mine": any colour from the sliders, used at once and remembered.
    await SomaRobotTheme.setCardStyle(SomaCardStyle.dotted);
    await SomaRobotTheme.setCustomAccent(150, 0.9, 0.4, save: true);
    await tester.pumpAndSettle();
    expect(SomaRobotTheme.cardAccent.value, SomaCardAccent.custom);
    expect(SomaCardAccent.custom.color, SomaRobotTheme.accentColor(150, 0.9, 0.4));
    expect(prefs.getDouble('soma_accent_hue'), 150);
    expect(prefs.getString('soma_card_accent'), 'custom');
    await _shot(tester, key, 'cards_dotted_mine');
  });

  testWidgets('Personalise Soma shows the answer card styles', (tester) async {
    await _fonts();
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final ch in ['xyz.luan/audioplayers', 'xyz.luan/audioplayers.global', 'xyz.luan/audioplayers.global/events']) {
      m.setMockMethodCallHandler(MethodChannel(ch), (_) async => null);
    }
    await SomaRobotTheme.setCardStyle(SomaCardStyle.classic);
    await SomaRobotTheme.setCardAccent(SomaCardAccent.app);

    late BuildContext ctx;
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(home: Builder(builder: (c) {
      ctx = c;
      return const Scaffold();
    }))));
    showSomaColorPicker(ctx);
    await tester.pumpAndSettle();
    expect(find.text('ANSWER CARDS'), findsOneWidget);
    expect(find.text('CARD ACCENT'), findsOneWidget);

    await tester.ensureVisible(find.text('Dotted'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dotted'));
    await tester.pumpAndSettle();
    expect(SomaRobotTheme.cardStyle.value, SomaCardStyle.dotted);
    await tester.ensureVisible(find.text('Pink'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pink'));
    await tester.pumpAndSettle();
    expect(SomaRobotTheme.cardAccent.value, SomaCardAccent.pink);
    await tester.ensureVisible(find.text('ANSWER CARDS'));
    await tester.pumpAndSettle();
    await _shot(tester, key, 'personalise_cards');
  });
}
