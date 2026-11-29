import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaascan/screens/soma_report_screen.dart';
import 'package:kaascan/services/soma_report.dart';
import 'package:kaascan/services/soma_report_talk.dart';

/// Renders the report screen with a sample report and scripted replies.
/// Set SOMA_REPORT_SHOTS to a folder to save PNG screenshots.

SomaReport sampleReport() => SomaReport.forPreview(
      studentName: 'Ineza Deborah',
      schoolName: 'College Maranatha',
      district: 'Kicukiro',
      overallPercent: 64.2,
      subjects: const [
        SomaSubject(name: 'Mathematics', annualTotal: 0, annualMax: 0, termPercents: [44, 47, 54.5]),
        SomaSubject(name: 'English', annualTotal: 0, annualMax: 0, termPercents: [79, 81, 83]),
        SomaSubject(name: 'Science and Elementary Technology', annualTotal: 0, annualMax: 0, termPercents: [58, 66, 74]),
        SomaSubject(name: 'Kinyarwanda', annualTotal: 0, annualMax: 0, termPercents: [70, 72, 71]),
        SomaSubject(name: 'Social and Religious Studies', annualTotal: 0, annualMax: 0, termPercents: [61, 59, 63]),
      ],
    );

class _ScriptedTalk extends SomaReportTalk {
  _ScriptedTalk(SomaReport r) : super(r, 'en');
  int _n = 0;
  final List<String> calls = [];
  final List<String> engines = [];

  @override
  int get exchanges => _n;

  static const _notes = [
    TeamNote('mwarimu', 'English is strongest; Mathematics is lowest but rising.'),
    TeamNote('animateur', 'Say "might need practice", no labels.'),
    TeamNote('umujyanama', 'Lead with English, then one small idea.'),
  ];

  /// The team as the admin panel set it up: the teacher renamed, a head teacher added.
  @override
  Future<List<TeamMember>?> team() async => const [
        TeamMember(agent: 'mwarimu', name: 'Class teacher', working: 'Reading the marks…', color: 'yellow'),
        TeamMember(agent: 'animateur', name: 'Discipline master', working: 'Looking at conduct…', color: 'green'),
        TeamMember(agent: 'umujyanama', name: 'School counsellor', working: '', color: 'purple'),
        TeamMember(agent: 'umuyobozi', name: 'Head teacher', working: 'Wrapping up…', color: 'black'),
      ];

  @override
  Future<ReportTurn> say(String key, {String label = '', String question = '', String engine = 'big'}) async {
    calls.add(question.isNotEmpty ? 'custom:$question' : key);
    engines.add(engine);
    if (key != 'opening') _n++;
    // Follow-ups written for this report (tapping one asks it as a question).
    const prompts = [
      ReportPrompt('custom', 'What helped Ineza improve in Science?', question: 'What helped Ineza improve in Science?'),
      ReportPrompt('custom', 'How can I help Ineza with Mathematics?', question: 'How can I help Ineza with Mathematics?'),
      ReportPrompt('custom', 'What should I ask her teacher?', question: 'What should I ask her teacher?'),
    ];
    return switch (key) {
      'opening' => const ReportTurn(
          reply: "You took time to look at Ineza's report today, and that matters. Science climbed in every term this year.",
          tone: ReportTone.steady, prompts: prompts, asked: [], exchanges: 0, closing: false, team: _notes),
      'custom' when question.contains('sports') => ReportTurn(
          reply: 'The report does not talk about sports. Her teacher is the best person to ask.',
          tone: ReportTone.steady, prompts: prompts.sublist(1), asked: const ['support'], exchanges: _n, closing: false, team: _notes),
      _ => ReportTurn(
          reply: 'Mathematics might be worth a little extra practice at home. It rose from 44 to 55 this year.',
          tone: ReportTone.steady, prompts: prompts.sublist(2), asked: const ['support'], exchanges: _n, closing: false, team: _notes),
    };
  }
}

Future<void> _fonts() async {
  for (final (family, file) in [('gilroy', 'fonts/gilroy-semibold.ttf'), ('gilroy-light', 'fonts/Gilroy-Light.otf')]) {
    await (FontLoader(family)..addFont(rootBundle.load(file))).load();
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> shot(WidgetTester tester, GlobalKey key, String name) async {
    final dir = Platform.environment['SOMA_REPORT_SHOTS'];
    if (dir == null) return;
    await tester.runAsync(() async {
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('the school team from the panel works on the report and the parent keeps asking', (tester) async {
    await tester.runAsync(_fonts);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    final talk = _ScriptedTalk(sampleReport());
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: RepaintBoundary(key: key, child: SomaReportScreen(report: sampleReport(), language: 'en', talk: talk, onOpenPdf: () async {})),
    ));
    await tester.pump(const Duration(milliseconds: 200));
    // The panel's team replaces the built-in one (Teacher, Discipline master, School counsellor).
    expect(find.text('Class teacher'), findsOneWidget);
    expect(find.text('Discipline master'), findsOneWidget);
    expect(find.text('School counsellor'), findsOneWidget);
    expect(find.text('Head teacher'), findsOneWidget); // four robots fit
    expect(find.text('Teacher'), findsNothing);
    // The team shares its notes, one robot after another.
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('English is strongest'), findsOneWidget);
    await shot(tester, key, 'team_1_working');
    await settle(tester);
    expect(find.textContaining('You took time'), findsOneWidget);
    // No suggestion chips: the parent types, like in Soma's chat.
    expect(find.text('What helped Ineza improve in Science?'), findsNothing);
    await shot(tester, key, 'team_2_answer');

    Future<void> ask(String q) async {
      await tester.enterText(find.byType(TextField), q);
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Send'));
      await settle(tester);
    }

    // Suggestions wait behind the small "Ideas" pill.
    expect(find.text('Ideas'), findsOneWidget);
    await tester.tap(find.text('Ideas'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await shot(tester, key, 'team_2b_ideas');
    await tester.tap(find.text('How can I help Ineza with Mathematics?'));
    await settle(tester);
    expect(find.textContaining('Mathematics might be worth'), findsOneWidget);

    // The model picker from Soma's chat: Nano answers without the AI.
    // (The robots never stop moving, so pump frames rather than settle.)
    await tester.tap(find.text('Big Soma'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Nano Soma').last);
    await tester.pump(const Duration(milliseconds: 400));
    await ask('Is she good at sports?');
    expect(find.textContaining('does not talk about sports'), findsOneWidget);
    expect(talk.calls, ['opening', 'custom:How can I help Ineza with Mathematics?', 'custom:Is she good at sports?']);
    expect(talk.engines, ['big', 'big', 'nano']);
    await tester.tap(find.text('How the team worked it out').last);
    await settle(tester);
    await shot(tester, key, 'team_3_conversation');

    await tester.tap(find.byIcon(CupertinoIcons.doc_text)); // the report button in the top bar
    await settle(tester);
    expect(find.text('Subjects'), findsOneWidget);
    await shot(tester, key, 'team_4_report');
  });
}
