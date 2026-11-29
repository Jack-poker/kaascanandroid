import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaascan/screens/savings_screen.dart';
import 'package:kaascan/screens/messages_screen.dart';
import 'package:kaascan/components/soma_chat_background.dart';
import 'package:kaascan/dashboard/transactions.dart';
import 'package:kaascan/services/student_messages.dart';

/// Renders the savings card and page with sample data. Set SAVINGS_SHOTS to a
/// folder to also save PNG screenshots there.
SavingsData sample({bool empty = false, bool on = true, String reason = ''}) {
  final now = DateTime.now().toUtc();
  return SavingsData({
    'student_id': 'S1',
    'student_name': 'Keza Uwase',
    'saved': empty ? 0 : 1850,
    'auto_save': {'on': on, 'reason': on ? '' : reason, 'rate': 5.0, 'rate_options': [2, 5, 10], 'min_purchase': 50, 'max_per_purchase': 500},
    'insight': {
      'spent_30d': 18400, 'purchases_30d': 23, 'children_saving': 12,
      'projections': [
        {'rate': 2, 'month': 368, 'term': 1104, 'year': 4416},
        {'rate': 5, 'month': 920, 'term': 2760, 'year': 11040},
        {'rate': 10, 'month': 1840, 'term': 5520, 'year': 22080},
      ],
    },
    'this_week': empty ? 0 : 350,
    'this_month': empty ? 0 : 900,
    'total_put_aside': empty ? 0 : 2050,
    'times_saved': empty ? 0 : 23,
    'weeks': [
      for (var i = 7; i >= 0; i--)
        {
          'week_start': now.subtract(Duration(days: 7 * i)).toIso8601String().substring(0, 10),
          'amount': empty ? 0 : [120, 300, 0, 260, 410, 180, 240, 350][7 - i],
        }
    ],
    'milestone': {'previous': 1000, 'next': 2500, 'progress': empty ? 0 : 0.5667},
    'events': empty
        ? []
        : [
            {'kind': 'saved', 'amount': 50, 'purchase': 1000, 'merchant': 'Canteen GS', 'rate': 5, 'at': now.toIso8601String()},
            {'kind': 'saved', 'amount': 75, 'purchase': 1500, 'merchant': 'Book shop', 'rate': 5, 'at': now.subtract(const Duration(days: 1)).toIso8601String()},
            {'kind': 'released', 'amount': 200, 'purchase': 0, 'merchant': 'Released to card', 'rate': 0, 'at': now.subtract(const Duration(days: 9)).toIso8601String()},
          ],
  });
}

Future<void> _loadFonts() async {
  for (final (family, file) in [('gilroy', 'fonts/gilroy-semibold.ttf'), ('gilroy-light', 'fonts/Gilroy-Light.otf')]) {
    final loader = FontLoader(family)..addFont(rootBundle.load(file));
    await loader.load();
  }
}

Future<void> _shot(WidgetTester tester, GlobalKey key, String name) async {
  final dir = Platform.environment['SAVINGS_SHOTS'];
  if (dir == null) return;
  await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // Soma's sound player: no audio in tests.
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final ch in ['xyz.luan/audioplayers', 'xyz.luan/audioplayers.global',
                      'xyz.luan/audioplayers.global/events']) {
      m.setMockMethodCallHandler(MethodChannel(ch), (_) async => null);
    }
  });

  Future<void> render(WidgetTester tester, Widget child, String name, {double height = 2000}) async {
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = Size(390, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: RepaintBoundary(key: key, child: child),
    ));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(seconds: 2));
    // The language service creates a sound player at start-up; tests have no audio plugin.
    final e = tester.takeException();
    if (e != null && !'$e'.contains('audioplayers')) fail('$e');
    await _shot(tester, key, name);
  }

  testWidgets('savings page draws with savings', (tester) async {
    await render(tester, SavingsScreen(studentId: 'S1', studentName: 'Keza Uwase', data: sample()), 'savings_page');
    // On the parent's chat background (colour + doodles), one top bar, then the
    // navy savings card and two white cards: saved, what is kept (Change / Pause), latest.
    expect(find.byType(SomaChatBackground), findsOneWidget);
    expect(find.text('Savings'), findsOneWidget);
    expect(find.text("Keza's savings"), findsOneWidget);
    expect(find.text('1,850 RWF'), findsOneWidget);
    expect(find.text('+900 RWF this month'), findsOneWidget);
    expect(find.text('We keep 50 RWF from every 1,000 RWF'), findsOneWidget);
    expect(find.text('Change'), findsOneWidget);
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Canteen GS'), findsOneWidget);
    expect(find.text('+50 RWF'), findsOneWidget);
    // Change opens the three plain choices.
    await tester.tap(find.text('Change'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('More'), findsOneWidget);
  });

  testWidgets('savings page draws with nothing saved yet', (tester) async {
    await render(tester, SavingsScreen(studentId: 'S1', studentName: 'Keza Uwase', data: sample(empty: true)), 'savings_empty');
    expect(find.textContaining("Nothing saved yet"), findsOneWidget);
  });

  testWidgets('students page savings card draws', (tester) async {
    await render(
      tester,
      Scaffold(
        backgroundColor: const Color(0xFF0022FF),
        body: Center(child: SavingsPreviewCard(studentId: 'S1', studentName: 'Keza Uwase', data: sample())),
      ),
      'savings_card',
      height: 420,
    );
    expect(find.text('Savings'), findsOneWidget);
  });

  testWidgets('savings inside the Messages tab draws on the blue background', (tester) async {
    await render(
      tester,
      Scaffold(
        backgroundColor: const Color(0xFF0022FF),
        body: SafeArea(child: SavingsScreen(studentId: 'S1', studentName: 'Keza Uwase', data: sample(), embedded: true)),
      ),
      'savings_embedded',
      height: 1100,
    );
    expect(find.text("Keza's savings"), findsOneWidget);
  });

  testWidgets('messages draw as clean black bubbles', (tester) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final msgs = [
      {'id': 1, 'student_id': 'S1', 'student_name': 'Keza Uwase', 'school_name': 'GS Remera', 'student_balance': 650,
       'kind': 'money_request', 'amount': 2000, 'text': 'For the school trip', 'status': 'new', 'created_at': now},
      {'id': 2, 'student_id': 'S1', 'student_name': 'Keza Uwase', 'school_name': 'GS Remera', 'student_balance': 2650,
       'kind': 'call_me', 'status': 'approved', 'billing': 'paid', 'fee': 20, 'created_at': now},
      {'id': 3, 'student_id': 'S2', 'student_name': 'Ganza Mugisha', 'school_name': 'GS Remera', 'kind': 'school_note',
       'sender': 'Teacher Alice', 'text': 'Parents meeting on Friday at 10:00.', 'status': 'read', 'created_at': now},
    ].map(StudentMessage.fromJson).whereType<StudentMessage>().toList();
    await render(tester, MessagesScreen(preview: msgs), 'messages_black', height: 900);
    expect(find.text('Keza Uwase'), findsWidgets);
  });

  testWidgets('history lists every transaction on the doodle background', (tester) async {
    final now = DateTime.now().toUtc();
    String at(int h) => now.subtract(Duration(hours: h)).toIso8601String();
    final txs = <Map<String, dynamic>>[
      {'transaction_id': 1, 'amount': -2000, 'direction': 'out', 'type': 'transfer', 'status': 'successful', 'description': 'Sent to Keza', 'student_id': 'S1', 'student_name': 'Keza Uwase', 'timestamp': at(1)},
      {'transaction_id': 2, 'amount': 10000, 'direction': 'in', 'type': 'deposit', 'status': 'successful', 'description': 'Top up with MoMo', 'timestamp': at(3)},
      {'transaction_id': 3, 'amount': -500, 'direction': 'out', 'type': 'transfer', 'status': 'failed', 'description': 'Sent to Ganza', 'student_id': 'S2', 'student_name': 'Ganza Mugisha', 'timestamp': at(26)},
      {'transaction_id': 4, 'amount': -1500, 'direction': 'out', 'type': 'transfer', 'status': 'successful', 'description': 'Sent to Ganza', 'student_id': 'S2', 'student_name': 'Ganza Mugisha', 'timestamp': at(28)},
    ];
    await render(tester, SomaChatBackground(child: SafeArea(child: TransactionsScreen(preview: txs))), 'history', height: 760);
    expect(find.text('4 transactions'), findsOneWidget);
  });

  testWidgets('the Messages tab switch has Messages, Savings and History', (tester) async {
    await render(tester, const MessagesScreen(preview: []), 'messages_switch', height: 300);
    expect(find.text('Messages'), findsOneWidget);
    expect(find.text('Savings'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
  });

  testWidgets('not saving yet: one simple question, big choices in francs, one button', (tester) async {
    await render(tester, SavingsScreen(studentId: 'S1', studentName: 'Keza Uwase', data: sample(empty: true, on: false, reason: 'not_started')), 'savings_simple', height: 1500);
    expect(find.text('Save money for Keza?'), findsOneWidget);
    expect(find.text('1,000 RWF'), findsOneWidget);
    expect(find.text('50 RWF'), findsOneWidget);
    expect(find.text('That is about 920 RWF every month.'), findsOneWidget);
    expect(find.text('A little'), findsOneWidget);
    expect(find.text('Normal'), findsOneWidget);
    expect(find.text('More'), findsOneWidget);
    expect(find.text('Yes, start saving'), findsOneWidget);
    // No percentages to work out.
    expect(find.textContaining('%'), findsNothing);
    await tester.tap(find.text('More'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('100 RWF'), findsWidgets);
    expect(find.text('That is about 1,840 RWF every month.'), findsOneWidget);
  });

  testWidgets('not saving yet inside the Messages tab: the invitation on the doodle background', (tester) async {
    await render(
      tester,
      SomaChatBackground(
        child: SafeArea(
          child: SavingsScreen(studentId: 'S1', studentName: 'Keza Uwase', data: sample(empty: true, on: false, reason: 'not_started'), embedded: true),
        ),
      ),
      'savings_invite_embedded',
      height: 2000,
    );
    expect(find.textContaining('Keza'), findsWidgets);
  });

  testWidgets('paused: offers to resume, with what is already saved', (tester) async {
    await render(tester, SavingsScreen(studentId: 'S1', studentName: 'Keza Uwase', data: sample(on: false, reason: 'paused')), 'savings_paused', height: 1500);
    expect(find.text('Start saving for Keza again?'), findsOneWidget);
    expect(find.text('1,850 RWF is already saved for Keza, and it is safe.'), findsOneWidget);
    expect(find.text('Yes, start again'), findsOneWidget);
  });

  testWidgets('students page card invites when not saving', (tester) async {
    await render(
      tester,
      Scaffold(
        backgroundColor: const Color(0xFF0022FF),
        body: Center(child: SavingsPreviewCard(studentId: 'S1', studentName: 'Keza Uwase', data: sample(empty: true, on: false, reason: 'not_started'))),
      ),
      'savings_card_invite',
      height: 420,
    );
    expect(find.text('Start saving for Keza'), findsOneWidget);
  });
}
