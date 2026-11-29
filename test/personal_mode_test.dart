import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaascan/components/payment_logos.dart';
import 'package:kaascan/screens/mode_chooser.dart';
import 'package:kaascan/screens/personal_home.dart';
import 'package:kaascan/services/personal_api.dart';

/// Renders the mode choice and the Personal home. Set PERSONAL_SHOTS to a
/// folder to save PNG screenshots.
Future<void> _fonts() async {
  final fonts = [
    ('gilroy', 'fonts/gilroy-semibold.ttf'),
    ('gilroy-light', 'fonts/Gilroy-Light.otf'),
    ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ('CupertinoIcons', 'packages/cupertino_icons/assets/CupertinoIcons.ttf'),
  ];
  for (final (family, file) in fonts) {
    try {
      await (FontLoader(family)..addFont(rootBundle.load(file))).load();
    } catch (_) {}
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'somakadi_mode': 'personal', 'personal_momo_numbers': ['0788123456', '0722111222']});
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final ch in ['xyz.luan/audioplayers', 'xyz.luan/audioplayers.global', 'xyz.luan/audioplayers.global/events']) {
      m.setMockMethodCallHandler(MethodChannel(ch), (_) async => null);
    }
  });

  Future<void> render(WidgetTester tester, Widget child, String name) async {
    await tester.runAsync(_fonts);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, home: RepaintBoundary(key: key, child: child)));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(seconds: 1));
    final e = tester.takeException();
    if (e != null && !'$e'.contains('audioplayers')) fail('$e');
    final dir = Platform.environment['PERSONAL_SHOTS'];
    if (dir != null) {
      await tester.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1);
        File('$dir/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }
  }

  testWidgets('the parent chooses: school card or paying for themselves', (tester) async {
    await render(tester, const ModeChooserScreen(), 'mode_chooser');
    expect(find.text('School card'), findsOneWidget);
    expect(find.text('Pay at markets'), findsOneWidget);
    expect(find.text('Last used'), findsOneWidget); // remembered: personal
  });

  testWidgets('personal home: wallet, scan & pay, recent payments', (tester) async {
    await render(
      tester,
      PersonalHome(preview: {
        'balance': 18500, 'main_balance': 42000, 'frozen': false, 'enabled': true,
        'payments': [
          {'seller_name': 'Mama Keza vegetables', 'seller_place': 'Kimironko market', 'total': 3500, 'at': '2026-11-28T09:14:00Z'},
          {'seller_name': 'Ikawa Coffee', 'seller_place': 'Expo 2026, stand 14', 'total': 1200, 'at': '2026-11-27T15:40:00Z'},
        ],
      }),
      'personal_home',
    );
    expect(find.text('Scan & pay'), findsOneWidget);
    expect(find.text('18,500 RWF'), findsOneWidget);
    expect(find.text('Mama Keza vegetables'), findsOneWidget);
  });

  testWidgets('personal home with nothing yet', (tester) async {
    await render(tester, const PersonalHome(preview: {'balance': 0, 'main_balance': 5000, 'enabled': true, 'payments': []}), 'personal_empty');
    expect(find.textContaining("scan the seller's QR code"), findsOneWidget);
  });

  test('the network comes from the number', () {
    expect(momoNetwork('0788123456'), MomoNetwork.mtn);
    expect(momoNetwork('+250 792 000 111'), MomoNetwork.mtn);
    expect(momoNetwork('0731234567'), MomoNetwork.airtel);
    expect(momoNetwork('0712345678'), isNull);
    expect(validMomo('078 812 3456'), isTrue);
    expect(validMomo('07881'), isFalse);
  });

  testWidgets('add money by MoMo: remembered numbers and the network logo', (tester) async {
    await render(tester, const PersonalHome(preview: {'balance': 18500, 'main_balance': 42000, 'enabled': true, 'payments': []}), 'personal_add_0');
    await tester.tap(find.text('Add money').first);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('0788 123 456'), findsWidgets); // remembered, newest first, already filled in
    expect(find.text('0722 111 222'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is PaymentLogo && w.brand == PaymentBrand.mtn), findsWidgets);
    // Typing an Airtel number swaps the logo in the field.
    await tester.enterText(find.byType(TextField).first, '0731234567');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byWidgetPredicate((w) => w is PaymentLogo && w.brand == PaymentBrand.airtel), findsNWidgets(2)); // field + saved chip
    await tester.enterText(find.byType(TextField).last, '5000');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Add 5,000 RWF'), findsOneWidget);
    final dir = Platform.environment['PERSONAL_SHOTS'];
    if (dir != null) {
      await tester.runAsync(() async {
        final img = await (tester.binding.renderView.layer! as OffsetLayer).toImage(const Offset(0, 0) & const Size(390, 844));
        File('$dir/personal_add_money.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }
  });
}
