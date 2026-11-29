import 'package:kaascan/components/soma_ideas.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaascan/components/soma_chat_background.dart';
import 'package:kaascan/components/soma_chat_input.dart';
import 'package:kaascan/components/soma_robot.dart';
import 'package:kaascan/components/wa_bubble.dart';
import 'package:kaascan/services/soma_report.dart';
import 'package:kaascan/services/soma_report_talk.dart';
import 'package:kaascan/widgets/cached_network_image_wrapper.dart';
import 'package:kaascan/components/kid_avatar.dart';

// ── Design tokens ────────────────────────────────────────────────────────────

const _canvas = Color(0xFFF5F6FA); // inside white cards; the screen itself uses the chat background
/// Text drawn straight on the chat background (always a deep colour).
const _onBg = Colors.white;
const _surface = Colors.white;
const _ink = Color(0xFF151827);
const _ink2 = Color(0xFF4A4F63);
const _ink3 = Color(0xFF878CA0);
const _line = Color(0xFFE6E8EF);
const _track = Color(0xFFEEF0F5);

/// Subject bars: band colours, never red.
Color _band(double p) => p >= 70 ? const Color(0xFF16A34A) : (p >= 50 ? const Color(0xFFE59A1F) : const Color(0xFF5878AE));

String _pct(double v) => '${v.toStringAsFixed(v >= 99.95 || v % 1 == 0 ? 0 : 1)}%';

// ── The team: school staff, drawn as Soma robots ────────────────────────────
//
// Set up in the admin panel (Soma → Report team): names, colour, the line each
// shows while working, and what it does. The built-in team below is used until
// the backend answers, and when it can't be reached.

class _Agent {
  const _Agent(this.key, this.color, this.name, this.working);
  final String key;
  final SomaRobotColor color;
  final Map<String, String> name;
  final Map<String, String> working;

  Color get accent => color.inner;
  /// Text on the accent colour (dark on yellow).
  Color get onAccent => color.face;

  String nameIn(String lang) => name[lang] ?? name['en'] ?? key;
  String workingIn(String lang) => working[lang] ?? working['en'] ?? '';

  /// A robot from the backend; its texts are already in [lang].
  factory _Agent.from(TeamMember m, String lang) {
    final known = _defaultTeam.where((a) => a.key == m.agent).firstOrNull;
    final color = SomaRobotColor.values.where((c) => c.name == m.color).firstOrNull ?? known?.color ?? SomaRobotColor.orange;
    final working = m.working.isNotEmpty ? m.working : (known?.workingIn(lang) ?? '');
    return _Agent(m.agent, color, {lang: m.name}, {lang: working});
  }
}

const _defaultTeam = [
  _Agent('mwarimu', SomaRobotColor.orange,
      {'rw': 'Mwarimu', 'en': 'Teacher', 'fr': 'Enseignant'},
      {'rw': 'Ndi gusoma amanota…', 'en': 'Reading the marks…', 'fr': 'Je lis les notes…'}),
  _Agent('animateur', SomaRobotColor.green,
      {'rw': 'Animateur', 'en': 'Discipline master', 'fr': 'Surveillant'},
      {'rw': 'Ndi kureba imyitwarire…', 'en': 'Looking at conduct…', 'fr': 'Je regarde la conduite…'}),
  _Agent('umujyanama', SomaRobotColor.purple,
      {'rw': 'Umujyanama', 'en': 'School counsellor', 'fr': 'Conseiller'},
      {'rw': 'Ndi gutegura igisubizo…', 'en': 'Writing the answer…', 'fr': 'Je prépare la réponse…'}),
];

/// The team on screen. Only [_SomaReportScreenState] changes it (inside setState).
List<_Agent> _team = _defaultTeam;

class _Message {
  _Message.parent(this.text)
      : fromParent = true,
        team = const [],
        at = DateTime.now();
  _Message.team(this.text, this.team)
      : fromParent = false,
        at = DateTime.now();
  final bool fromParent;
  final String text;
  final List<TeamNote> team;
  final DateTime at;
}

/// The school report as a conversation with Soma's team.
///
/// The school team (Mwarimu, Animateur, Umujyanama by default, edited in the
/// admin panel) works on every question together and the parent watches them: each thinks in turn while the answer
/// is prepared, then shows its real note. The parent can keep asking, by
/// tapping a suggestion or typing a question. The report stays one tap away.
class SomaReportScreen extends StatefulWidget {
  const SomaReportScreen({super.key, required this.report, required this.language, this.onOpenPdf, this.talk, this.loadPhoto});

  final SomaReport report;
  final String language;
  final Future<void> Function()? onOpenPdf;

  /// Injected in tests; built from the report otherwise.
  final SomaReportTalk? talk;

  /// The student's photo URL (from the parent's linked students), if any.
  final Future<String?> Function()? loadPhoto;

  @override
  State<SomaReportScreen> createState() => _SomaReportScreenState();
}

class _SomaReportScreenState extends State<SomaReportScreen> {
  late final SomaReportTalk _talk = widget.talk ?? SomaReportTalk(widget.report, widget.language);
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_Message> _messages = [];
  /// The team's suggested questions, behind the "Ideas" pill.
  List<ReportPrompt> _prompts = const [];

  /// The model the parent picked in Soma's chat (shared with it).
  SomaEngine _engine = SomaEngine.big;
  static const _engineKey = 'soma_engine';

  /// Which robot is talking (index), and what it says.
  int _active = -1;
  String _bubble = '';
  bool _working = false;
  int _reaction = 0;
  Timer? _cycle;

  /// The surprise: once the team starts, the student joins them on stage
  /// (their photo in a robot-sized circle) and the report card tucks away.
  bool _onStage = false;
  String? _photo;
  int _turns = 0;
  Timer? _reveal;

  String get _firstName {
    final n = widget.report.studentName.trim();
    return n.isEmpty ? _t('umwana wawe', 'your child', 'votre enfant') : n.split(RegExp(r'\s+')).first;
  }

  /// What a robot says while it looks at the student.
  String _checkLine(int i) {
    final n = _firstName;
    return switch (i % 3) {
      0 => _t('Reka turebe $n…', 'Let\'s check on $n…', 'Voyons $n…'),
      1 => _t('Ndebye amanota ya $n…', 'Looking at $n\'s marks…', 'Je regarde les notes de $n…'),
      _ => _t('$n ari hano natwe…', '$n is here with us…', '$n est avec nous…'),
    };
  }

  /// Robots alternate their own working line with a word about the student.
  String _workLine(int i) {
    _turns++;
    return _onStage && _turns.isOdd ? _checkLine(i) : _team[i].workingIn(_lang);
  }

  String get _lang => const {'rw', 'en', 'fr'}.contains(widget.language) ? widget.language : 'en';
  String _t(String rw, String en, [String? fr]) => _lang == 'rw' ? rw : (_lang == 'fr' ? (fr ?? en) : en);

  @override
  void initState() {
    super.initState();
    _team = _defaultTeam;
    _loadTeam();
    widget.loadPhoto?.call().then((url) {
      if (mounted && url != null && url.isNotEmpty) setState(() => _photo = url);
    }).catchError((_) {});
    _loadEngine();
    _ask('opening');
  }

  Future<void> _loadEngine() async {
    final saved = (await SharedPreferences.getInstance()).getString(_engineKey);
    if (mounted && saved == SomaEngine.nano.name) setState(() => _engine = SomaEngine.nano);
  }

  Future<void> _setEngine(SomaEngine e) async {
    setState(() => _engine = e);
    await (await SharedPreferences.getInstance()).setString(_engineKey, e.name);
  }

  Future<void> _loadTeam() async {
    final members = await _talk.team();
    if (!mounted || members == null) return;
    _useTeam(members);
  }

  void _useTeam(List<TeamMember> members) {
    if (members.isEmpty) return;
    final next = [for (final m in members) _Agent.from(m, _lang)];
    setState(() {
      _team = next;
      if (_active >= _team.length) _active = _team.length - 1;
      // Still thinking: show the new robot's own working line.
      if (_working && _cycle?.isActive == true && _active >= 0) _bubble = _team[_active].workingIn(_lang);
    });
  }

  @override
  void dispose() {
    _cycle?.cancel();
    _reveal?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _ask(String key, {String label = '', String question = ''}) async {
    if (_working) return;
    final shown = question.isNotEmpty ? question : label;
    setState(() {
      if (shown.isNotEmpty) _messages.add(_Message.parent(shown));
      _working = true;
      _prompts = const [];
      _active = 0;
      _bubble = _team[0].workingIn(_lang);
    });
    _toBottom();
    // The first time the team gets going, the student walks on stage.
    if (!_onStage) {
      _reveal?.cancel();
      _reveal = Timer(const Duration(milliseconds: 1400), () {
        if (!mounted) return;
        HapticFeedback.mediumImpact();
        setState(() {
          _onStage = true;
          if (_working && _active >= 0) _bubble = _checkLine(0);
        });
      });
    }
    // While the answer is prepared, the robots take turns working on it.
    _cycle?.cancel();
    _cycle = Timer.periodic(const Duration(milliseconds: 1300), (_) {
      if (!mounted) return;
      setState(() {
        _active = (_active + 1) % _team.length;
        _bubble = _workLine(_active);
      });
    });

    final turn = await _talk.say(key, label: label, question: question, engine: _engine.name);
    _cycle?.cancel();
    if (!mounted) return;
    _useTeam(turn.members); // the panel may have changed the team since the screen opened

    // Then each robot shares its real note, one after another.
    for (var i = 0; i < _team.length; i++) {
      final note = turn.team.where((n) => n.agent == _team[i].key).map((n) => n.note).firstOrNull;
      if (note == null || note.isEmpty) continue;
      setState(() {
        _active = i;
        _bubble = note;
        _reaction++;
      });
      HapticFeedback.selectionClick();
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      if (!mounted) return;
    }

    setState(() {
      _working = false;
      _active = -1;
      _bubble = '';
      _messages.add(_Message.team(turn.reply, turn.team));
      _prompts = turn.closing ? const [] : turn.prompts;
    });
    _toBottom();
  }

  void _send() {
    final q = _input.text.trim();
    if (q.isEmpty || _working) return;
    _input.clear();
    FocusScope.of(context).unfocus();
    _ask('custom', question: q);
  }

  void _openReport() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.86,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (context, scroll) => _ReportCard(report: widget.report, t: _t, scroll: scroll, onOpenPdf: widget.onOpenPdf, photo: _photo),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: true,
        // The same colour and doodles as Soma's chat (the parent's choice).
        body: SomaChatBackground(
          child: Column(
          children: [
            SizedBox(height: top + 6),
            _TopBar(
              title: _t('Raporo y\'ishuri', 'School report', 'Bulletin scolaire'),
              onClose: () => Navigator.maybePop(context),
              onReport: _openReport,
            ),
            _TeamStage(
              active: _active,
              bubble: _bubble,
              working: _working,
              reaction: _reaction,
              lang: _lang,
              student: _onStage
                  ? _StudentInfo(photo: _photo, name: widget.report.studentName, label: _t('Umunyeshuri', 'Student', 'Élève'))
                  : null,
              onStudent: _openReport,
            ),
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                children: [
                  // Tucks away once the student is on stage (tap them for the report).
                  AnimatedSize(
                    duration: const Duration(milliseconds: 450),
                    curve: Curves.easeInOutCubic,
                    alignment: Alignment.topCenter,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 300),
                      opacity: _onStage ? 0 : 1,
                      child: _onStage
                          ? const SizedBox(width: double.infinity)
                          : Column(
                              children: [
                                _ReportSummary(report: widget.report, t: _t, onOpen: _openReport),
                                const SizedBox(height: 16),
                              ],
                            ),
                    ),
                  ),
                  for (final m in _messages)
                    WaPopIn(
                      key: ObjectKey(m),
                      fromRight: m.fromParent,
                      child: m.fromParent ? _ParentBubble(message: m) : _TeamAnswer(message: m, t: _t, lang: _lang),
                    ),
                  if (_working) const WaPopIn(key: ValueKey('typing'), fromRight: false, child: _TypingBubble()),
                ],
              ),
            ),
            _Composer(
              controller: _input,
              enabled: !_working,
              engine: _engine,
              onEngineChanged: _setEngine,
              onSend: _send,
              ideas: _working ? const [] : _prompts,
              onIdea: (p) => p.question.isNotEmpty ? _ask('custom', question: p.question) : _ask(p.key, label: p.label),
              hint: _t('Baza ikibazo ku raporo…', 'Ask about the report…', 'Posez une question sur le bulletin…'),
            ),
          ],
          ),
        ),
      ),
    );
  }
}

// ── Team stage ───────────────────────────────────────────────────────────────

class _StudentInfo {
  const _StudentInfo({required this.photo, required this.name, required this.label});
  final String? photo;
  final String name;
  final String label;
}

class _TeamStage extends StatelessWidget {
  const _TeamStage({
    required this.active,
    required this.bubble,
    required this.working,
    required this.reaction,
    required this.lang,
    this.student,
    this.onStudent,
  });
  final int active;
  final String bubble;
  final bool working;
  final int reaction;
  final String lang;
  /// When set, the student stands among the robots.
  final _StudentInfo? student;
  final VoidCallback? onStudent;

  static const _move = Duration(milliseconds: 650);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 214,
      child: LayoutBuilder(
        builder: (context, box) {
          final n = _team.length;
          final on = student != null;
          // The student's place: the middle of the row.
          final seat = n ~/ 2;
          final slot = box.maxWidth / (n + (on ? 1 : 0));
          // Sized for the row with the student, so robots don't jump when they slide.
          final scale = math.min(1.0, box.maxWidth / (n + 1) / 120);
          double leftOf(int i) => slot * (on && i >= seat ? i + 1 : i);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              for (var i = 0; i < n; i++)
                AnimatedPositioned(
                  key: ValueKey('robot-${_team[i].key}'),
                  duration: _move,
                  curve: Curves.easeInOutCubic,
                  left: leftOf(i),
                  width: slot,
                  bottom: 0,
                  height: 176,
                  child: _Robot(agent: _team[i], active: i == active, working: working, reaction: i == active ? reaction : 0, lang: lang, scale: scale),
                ),
              AnimatedPositioned(
                key: const ValueKey('student'),
                duration: _move,
                curve: Curves.easeInOutCubic,
                left: on ? slot * seat : slot * seat + slot / 2,
                width: on ? slot : 0,
                bottom: 0,
                height: 176,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 400),
                  opacity: on ? 1 : 0,
                  child: AnimatedScale(
                    duration: _move,
                    curve: Curves.easeOutBack,
                    scale: on ? 1 : 0.2,
                    child: on
                        ? _StudentOnStage(student: student!, scale: scale, watched: working, onTap: onStudent)
                        : const SizedBox.shrink(),
                  ),
                ),
              ),
              // The talking robot's speech bubble.
              if (active >= 0 && bubble.isNotEmpty)
                Positioned(
                  top: 2,
                  left: 16,
                  right: 16,
                  child: _SpeechBubble(text: bubble, accent: _team[active].accent, pointerX: (leftOf(active) + slot / 2 - 16) / (box.maxWidth - 32)),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// The student among the robots: their photo in a robot-sized circle, a soft
/// pulse while the team looks at them, and a "Student" label.
class _StudentOnStage extends StatefulWidget {
  const _StudentOnStage({required this.student, required this.scale, required this.watched, this.onTap});
  final _StudentInfo student;
  final double scale;
  final bool watched;
  final VoidCallback? onTap;

  @override
  State<_StudentOnStage> createState() => _StudentOnStageState();
}

class _StudentOnStageState extends State<_StudentOnStage> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_StudentOnStage old) {
    super.didUpdateWidget(old);
    if (old.watched != widget.watched) _sync();
  }

  void _sync() {
    if (widget.watched) {
      _pulse.repeat();
    } else {
      _pulse.animateTo(0, duration: const Duration(milliseconds: 300));
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = 92 * widget.scale;
    return Semantics(
      button: widget.onTap != null,
      label: '${widget.student.label}: ${widget.student.name}',
      child: GestureDetector(
        onTap: widget.onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            SizedBox(
              width: d + 22,
              height: d + 22,
              child: AnimatedBuilder(
                animation: _pulse,
                builder: (_, child) {
                  final t = _pulse.value;
                  return Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      // A ring that spreads out: the team is looking.
                      if (widget.watched)
                        Container(
                          width: d + 22 * t,
                          height: d + 22 * t,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white.withValues(alpha: 0.5 * (1 - t)), width: 3),
                          ),
                        ),
                      child!,
                    ],
                  );
                },
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: d,
                      height: d,
                      padding: const EdgeInsets.all(3.5),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 8))],
                      ),
                      child: _StudentAvatar(photo: widget.student.photo, name: widget.student.name, size: d - 7),
                    ),
                    // A magnifier while the team checks, a tick when they're done.
                    Positioned(
                      right: -2,
                      bottom: 2,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        child: Container(
                          key: ValueKey(widget.watched),
                          width: 26 * widget.scale + 4,
                          height: 26 * widget.scale + 4,
                          decoration: BoxDecoration(
                            color: widget.watched ? const Color(0xFFFACC15) : const Color(0xFF16A34A),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                          ),
                          child: Icon(
                            widget.watched ? CupertinoIcons.search : CupertinoIcons.checkmark_alt,
                            size: 14 * widget.scale + 2,
                            color: widget.watched ? _ink : Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
              child: Text(
                widget.student.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: 'gilroy', fontSize: 12.5, fontWeight: FontWeight.w800, color: somaAppColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The student's photo, or a drawn child avatar on the parent's colour.
class _StudentAvatar extends StatelessWidget {
  const _StudentAvatar({required this.photo, required this.name, required this.size});
  final String? photo;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    // No photo, or it can't load: a drawn child on the parent's colour.
    final fallback = KidAvatar(seed: name.trim().isEmpty ? '?' : name.trim().toLowerCase(), background: somaAppColor);
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: (photo ?? '').isEmpty
            ? fallback
            : CachedNetworkImageWrapper(imageUrl: photo!, width: size, height: size, fit: BoxFit.cover, placeholder: fallback, errorWidget: fallback),
      ),
    );
  }
}

class _Robot extends StatelessWidget {
  const _Robot({required this.agent, required this.active, required this.working, required this.reaction, required this.lang, this.scale = 1});
  final _Agent agent;
  final bool active;
  final bool working;
  final int reaction;
  final String lang;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 300),
      opacity: working && !active ? 0.55 : 1,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          AnimatedScale(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutBack,
            scale: active ? 1.08 : 0.94,
            child: SizedBox(
              width: 112 * scale,
              height: 120 * scale,
              child: OverflowBox(
                maxWidth: 210 * scale,
                maxHeight: 210 * scale,
                child: SomaRobot(
                  size: 210 * scale,
                  color: agent.color,
                  mood: active && working ? SomaMood.thinking : SomaMood.idle,
                  reaction: reaction > 0 ? SomaMood.yes : null,
                  reactionId: reaction,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: active ? agent.accent : _surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: active ? agent.accent : _line),
            ),
            child: Text(
              agent.nameIn(lang),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: 'gilroy', fontSize: 12.5, fontWeight: FontWeight.w700, color: active ? agent.onAccent : _ink2),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpeechBubble extends StatelessWidget {
  const _SpeechBubble({required this.text, required this.accent, required this.pointerX});
  final String text;
  final Color accent;
  final double pointerX;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      transitionBuilder: (w, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(a), child: w)),
      child: Column(
        key: ValueKey(text),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: accent.withValues(alpha: 0.35)),
              boxShadow: const [BoxShadow(color: Color(0x0F151827), blurRadius: 12, offset: Offset(0, 4))],
            ),
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(fontFamily: 'gilroy', fontSize: 13.5, fontWeight: FontWeight.w600, color: _ink, height: 1.3),
            ),
          ),
          Align(
            alignment: Alignment(pointerX.clamp(0.0, 1.0) * 2 - 1, 0),
            child: CustomPaint(size: const Size(16, 8), painter: _PointerPainter(accent.withValues(alpha: 0.35))),
          ),
        ],
      ),
    );
  }
}

class _PointerPainter extends CustomPainter {
  _PointerPainter(this.border);
  final Color border;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(path, Paint()..color = _surface);
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(size.width / 2, size.height)
        ..lineTo(size.width, 0),
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_PointerPainter o) => o.border != border;
}

// ── Conversation ─────────────────────────────────────────────────────────────

/// The report itself, as a small stack of paper: the grade ring fills,
/// every subject's bar grows, and one clear button opens the full card.
class _ReportSummary extends StatefulWidget {
  const _ReportSummary({required this.report, required this.t, required this.onOpen});
  final SomaReport report;
  final String Function(String rw, String en, [String? fr]) t;
  final VoidCallback onOpen;

  @override
  State<_ReportSummary> createState() => _ReportSummaryState();
}

class _ReportSummaryState extends State<_ReportSummary> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final t = widget.t;
    final p = report.overallPercent.clamp(0, 100).toDouble();
    final accent = somaAppColor;
    final subjects = report.subjects.take(8).toList();
    final decision = report.decision.trim();
    return Semantics(
      button: true,
      label: t('Fungura raporo yose', 'Open the full report', 'Ouvrir le bulletin complet'),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onOpen();
        },
        child: AnimatedScale(
          duration: const Duration(milliseconds: 140),
          scale: _down ? 0.985 : 1,
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Two sheets peeking out behind: it reads as a paper report.
                Positioned(left: 18, right: 18, top: -10, bottom: 10, child: _Sheet(opacity: 0.35, angle: -0.025)),
                Positioned(left: 9, right: 9, top: -5, bottom: 5, child: _Sheet(opacity: 0.6, angle: 0.018)),
                Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: const [
                      BoxShadow(color: Color(0x2E000000), blurRadius: 26, spreadRadius: -6, offset: Offset(0, 12)),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // A ribbon in the parent's colour, like a school letterhead.
                      Container(
                        height: 6,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [somaAppColorLight, accent, somaAppColorDeep]),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (report.schoolName.isEmpty ? t('Raporo y\'ishuri', 'School report', 'Bulletin scolaire') : report.schoolName).toUpperCase(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontFamily: 'gilroy', fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: _ink3),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    report.studentName.isEmpty ? t('Umunyeshuri', 'Student', 'Élève') : report.studentName,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontFamily: 'gilroy', fontSize: 21, fontWeight: FontWeight.w800, color: _ink, height: 1.1, letterSpacing: -0.3),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      _Tag('${report.subjects.length} ${t('amasomo', 'subjects', 'matières')}', _ink2),
                                      if (decision.isNotEmpty) _Tag(decision, _band(p)),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            _GradeRing(percent: p, grade: report.overallGrade),
                          ],
                        ),
                      ),
                      if (subjects.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                          child: SizedBox(
                            height: 74,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                for (var i = 0; i < subjects.length; i++)
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 3),
                                      child: _SubjectBar(
                                        percent: subjects[i].displayPercent,
                                        label: subjects[i].shortName,
                                        delay: i,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
                        child: Container(
                          height: 48,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              Icon(CupertinoIcons.doc_text_fill, size: 19, color: accent),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  t('Reba raporo yose', 'Open full report', 'Voir le bulletin complet'),
                                  style: TextStyle(fontFamily: 'gilroy', fontSize: 14.5, fontWeight: FontWeight.w700, color: accent),
                                ),
                              ),
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                                child: const Icon(CupertinoIcons.arrow_right, size: 15, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.opacity, required this.angle});
  final double opacity;
  final double angle;

  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: angle,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: opacity),
            borderRadius: BorderRadius.circular(24),
          ),
        ),
      );
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: TextStyle(fontFamily: 'gilroy', fontSize: 11.5, fontWeight: FontWeight.w700, color: color)),
      );
}

/// The overall mark: a ring that fills up when the card appears.
class _GradeRing extends StatelessWidget {
  const _GradeRing({required this.percent, required this.grade});
  final double percent;
  final String grade;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: percent),
      duration: const Duration(milliseconds: 1100),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => SizedBox(
        width: 78,
        height: 78,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: v / 100,
                strokeWidth: 7,
                backgroundColor: _track,
                color: _band(percent),
                strokeCap: StrokeCap.round,
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(grade, style: const TextStyle(fontFamily: 'gilroy', fontSize: 22, fontWeight: FontWeight.w800, color: _ink, height: 1)),
                const SizedBox(height: 2),
                Text(_pct(v), style: const TextStyle(fontFamily: 'gilroy', fontSize: 11.5, fontWeight: FontWeight.w600, color: _ink3)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One subject as a small bar that grows in, one after another.
class _SubjectBar extends StatelessWidget {
  const _SubjectBar({required this.percent, required this.label, required this.delay});
  final double percent;
  final String label;
  final int delay;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Expanded(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: percent / 100),
            duration: Duration(milliseconds: 700 + delay * 90),
            curve: Curves.easeOutBack,
            builder: (_, v, __) => Center(
              child: SizedBox(
                width: 16,
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    // The track shows where 100% would be.
                    Container(decoration: BoxDecoration(color: _track, borderRadius: BorderRadius.circular(8))),
                    FractionallySizedBox(
                      widthFactor: 1,
                      heightFactor: v.clamp(0.06, 1.0),
                      child: Container(
                        decoration: BoxDecoration(color: _band(percent), borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 5),
        Text(label.length > 6 ? '${label.substring(0, 5)}.' : label, maxLines: 1, overflow: TextOverflow.clip,
            style: const TextStyle(fontFamily: 'gilroy', fontSize: 10, fontWeight: FontWeight.w600, color: _ink3)),
      ],
    );
  }
}

// ── WhatsApp-style messages ─────────────────────────────────────────────────
//
// Like Soma's chat: the parent's messages are white, the team's wear the
// "Chat bubble" colour from Personalise Soma. Each has a tail on its first
// corner, the time, and pops in.

Color get _teamBubble => SomaRobotTheme.bubble.value.color;

class _ParentBubble extends StatelessWidget {
  const _ParentBubble({required this.message});
  final _Message message;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10, left: 56, right: 8),
        child: WaBubble(
          color: _surface,
          outgoing: true,
          child: Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 10,
            children: [
              Text(message.text, style: const TextStyle(fontFamily: 'gilroy', fontSize: 15, color: _ink, height: 1.35)),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: WaMeta(time: message.at, color: _ink3, ticks: true),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TeamAnswer extends StatefulWidget {
  const _TeamAnswer({required this.message, required this.t, required this.lang});
  final _Message message;
  final String Function(String rw, String en, [String? fr]) t;
  final String lang;

  @override
  State<_TeamAnswer> createState() => _TeamAnswerState();
}

class _TeamAnswerState extends State<_TeamAnswer> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final notes = widget.message.team;
    final bubble = _teamBubble;
    final soft = Colors.white.withValues(alpha: 0.78);
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10, right: 40, left: 8),
        child: WaBubble(
          color: bubble,
          outgoing: false,
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 13.0 * (_team.length - 1) + 22,
                    height: 18,
                    child: Stack(
                      children: [
                        for (var i = 0; i < _team.length; i++)
                          Positioned(
                            left: i * 13.0,
                            child: Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(color: _team[i].accent, shape: BoxShape.circle, border: Border.all(color: bubble, width: 2)),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text(widget.t('Itsinda rya Soma', 'Soma team', 'Équipe Soma'),
                      style: const TextStyle(fontFamily: 'gilroy', fontSize: 12.5, fontWeight: FontWeight.w800, color: Colors.white)),
                ],
              ),
              const SizedBox(height: 6),
              Text(widget.message.text, style: const TextStyle(fontFamily: 'gilroy', fontSize: 15.5, color: Colors.white, height: 1.4)),
              if (notes.isNotEmpty)
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  alignment: Alignment.topLeft,
                  child: !_open
                      ? const SizedBox(width: 0)
                      : Container(
                          margin: const EdgeInsets.only(top: 8),
                          padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final n in notes)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text.rich(
                                    TextSpan(children: [
                                      TextSpan(
                                        text: '${_team.firstWhere((a) => a.key == n.agent, orElse: () => _team.first).nameIn(widget.lang)}: ',
                                        style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white),
                                      ),
                                      TextSpan(text: n.note),
                                    ]),
                                    style: TextStyle(fontFamily: 'gilroy', fontSize: 13, color: soft, height: 1.35),
                                  ),
                                ),
                            ],
                          ),
                        ),
                ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (notes.isNotEmpty)
                    GestureDetector(
                      onTap: () => setState(() => _open = !_open),
                      child: Padding(
                        padding: const EdgeInsets.only(right: 14, top: 2, bottom: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.t('Uko itsinda ryabikoze', 'How the team worked it out', 'Comment l’équipe a travaillé'),
                              style: const TextStyle(fontFamily: 'gilroy', fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white),
                            ),
                            const SizedBox(width: 2),
                            Icon(_open ? CupertinoIcons.chevron_up : CupertinoIcons.chevron_down, size: 12, color: Colors.white),
                          ],
                        ),
                      ),
                    ),
                  WaMeta(time: widget.message.at, color: soft),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "typing…": three dots bouncing in the team's bubble, like WhatsApp.
class _TypingBubble extends StatefulWidget {
  const _TypingBubble();

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10, left: 8),
        child: Semantics(
          label: 'Soma team is typing',
          child: WaBubble(
            color: _teamBubble,
            outgoing: false,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, __) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 5),
                    Builder(builder: (_) {
                      final phase = (_c.value - i * 0.18) % 1.0;
                      final up = phase < 0.4 ? math.sin(phase / 0.4 * math.pi) : 0.0;
                      return Transform.translate(
                        offset: Offset(0, -4 * up),
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.55 + 0.45 * up), shape: BoxShape.circle),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The chat box from Soma's chat, with the model picker (no "+" here).
class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.enabled,
    required this.engine,
    required this.onEngineChanged,
    required this.onSend,
    required this.hint,
    this.ideas = const [],
    this.onIdea,
  });
  final TextEditingController controller;
  final String hint;
  final List<ReportPrompt> ideas;
  final ValueChanged<ReportPrompt>? onIdea;
  final bool enabled;
  final SomaEngine engine;
  final ValueChanged<SomaEngine> onEngineChanged;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final bottom = math.max(MediaQuery.paddingOf(context).bottom, 12.0);
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 6, 12, bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (ideas.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: SomaIdeas(
                key: ValueKey(ideas.map((p) => p.label).join('|')),
                ideas: [for (final p in ideas) p.label],
                onPick: (i) => onIdea?.call(ideas[i]),
              ),
            ),
          SomaChatInput(
        controller: controller,
        attachments: const [],
        onAttach: (_) {},
        onRemoveAttachment: (_) {},
        engine: engine,
        onEngineChanged: onEngineChanged,
        waiting: !enabled,
        onSend: onSend,
        onScan: () {},
        showAdd: false,
        hintText: hint,
      ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.onClose, required this.onReport});
  final String title;
  final VoidCallback onClose;
  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          _RoundIcon(icon: CupertinoIcons.xmark, label: 'Close', onTap: onClose),
          Expanded(
            child: Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontFamily: 'gilroy', fontSize: 16, fontWeight: FontWeight.w700, color: _onBg)),
          ),
          _RoundIcon(icon: CupertinoIcons.doc_text, label: 'Report', onTap: onReport),
        ],
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(color: _surface, shape: BoxShape.circle, border: Border.all(color: _line)),
          child: Icon(icon, size: 19, color: _ink),
        ),
      ),
    );
  }
}

// ── The full report card ─────────────────────────────────────────────────────

class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.report, required this.t, required this.scroll, this.onOpenPdf, this.photo});
  final SomaReport report;
  final String Function(String rw, String en, [String? fr]) t;
  final ScrollController scroll;
  final Future<void> Function()? onOpenPdf;
  final String? photo;

  @override
  Widget build(BuildContext context) {
    final subjects = [...report.subjects]..sort((a, b) => b.displayPercent.compareTo(a.displayPercent));
    final conductMax = report.conductMax == 0 ? 40 : report.conductMax;
    final p = report.overallPercent.clamp(0, 100).toDouble();
    final accent = somaAppColor;
    final name = report.studentName.isEmpty ? t('Umunyeshuri', 'Student', 'Élève') : report.studentName;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      // The header wears the parent's colour and doodles, like Soma's chat.
      child: ColoredBox(
        color: accent,
        child: ListView(
          controller: scroll,
          padding: EdgeInsets.zero,
          children: [
            SizedBox(
              height: 180,
              child: SomaChatBackground(
                cell: 56,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                  child: Column(
                    children: [
                      Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(3))),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                            child: _StudentAvatar(photo: photo, name: report.studentName, size: 60),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontFamily: 'gilroy', fontSize: 21, fontWeight: FontWeight.w800, color: Colors.white, height: 1.1, letterSpacing: -0.3)),
                                const SizedBox(height: 4),
                                Text([report.schoolName, report.district].where((e) => e.isNotEmpty).join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontFamily: 'gilroy', fontSize: 13, color: Colors.white.withValues(alpha: 0.8))),
                                if (report.decision.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(999)),
                                    child: Text(_decision(report.decision),
                                        style: const TextStyle(fontFamily: 'gilroy', fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Container(
              decoration: const BoxDecoration(color: _surface, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
              padding: EdgeInsets.fromLTRB(18, 18, 18, MediaQuery.paddingOf(context).bottom + 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Three tiles: the overall mark (with its ring), grade, conduct.
                  Row(
                    children: [
                      Expanded(
                        child: _Tile(
                          child: Row(
                            children: [
                              SizedBox(
                                width: 40,
                                height: 40,
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween(begin: 0, end: p / 100),
                                  duration: const Duration(milliseconds: 900),
                                  curve: Curves.easeOutCubic,
                                  builder: (_, v, __) => CircularProgressIndicator(value: v, strokeWidth: 5, backgroundColor: _track, color: _band(p), strokeCap: StrokeCap.round),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(child: _TileText(value: _pct(p), label: t('Muri rusange', 'Overall', 'Moyenne'))),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      _Tile(width: 82, child: _TileText(value: report.overallGrade, label: t('Urwego', 'Grade', 'Note'))),
                      const SizedBox(width: 10),
                      _Tile(width: 92, child: _TileText(value: '${report.conductAverage.toStringAsFixed(0)}/$conductMax', label: t('Imyitwarire', 'Conduct', 'Conduite'))),
                    ],
                  ),
                  if (subjects.length >= 2) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: _Highlight(icon: CupertinoIcons.star_fill, color: const Color(0xFF16A34A), label: t('Akomeye', 'Strongest', 'Point fort'), value: subjects.first.shortName)),
                        const SizedBox(width: 10),
                        Expanded(child: _Highlight(icon: CupertinoIcons.heart_fill, color: const Color(0xFF5878AE), label: t('Akeneye ubufasha', 'Needs support', 'À soutenir'), value: subjects.last.shortName)),
                      ],
                    ),
                  ],
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Text(t('Amasomo', 'Subjects', 'Matières'),
                          style: const TextStyle(fontFamily: 'gilroy', fontSize: 16, fontWeight: FontWeight.w800, color: _ink)),
                      const Spacer(),
                      Text(t('Igihembwe 1 → 3', 'Term 1 → 3', 'Trimestre 1 → 3'),
                          style: const TextStyle(fontFamily: 'gilroy', fontSize: 12.5, color: _ink3)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  for (final s in subjects) _SubjectRow(subject: s),
                  const SizedBox(height: 18),
                  if (onOpenPdf != null)
                    SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        onPressed: () => onOpenPdf!(),
                        icon: const Icon(CupertinoIcons.doc_text_fill, size: 18),
                        label: Text(t('Fungura raporo ya PDF', 'Open the PDF report', 'Ouvrir le PDF'),
                            style: const TextStyle(fontFamily: 'gilroy', fontSize: 15, fontWeight: FontWeight.w700)),
                        style: FilledButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _decision(String d) {
    final low = d.toLowerCase();
    if (low.contains('promot')) return t('Yimutse', 'Promoted', 'Admis');
    if (low.contains('repeat')) return t('Azasubiramo', 'To repeat', 'Redouble');
    return d[0].toUpperCase() + d.substring(1).toLowerCase();
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.child, this.width});
  final Widget child;
  final double? width;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(color: _canvas, borderRadius: BorderRadius.circular(18)),
        child: child,
      );
}

class _TileText extends StatelessWidget {
  const _TileText({required this.value, required this.label});
  final String value, label;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: const TextStyle(fontFamily: 'gilroy', fontSize: 19, fontWeight: FontWeight.w800, color: _ink, letterSpacing: -0.3)),
          ),
          const SizedBox(height: 2),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'gilroy', fontSize: 11.5, color: _ink3)),
        ],
      );
}

/// Strongest subject / the one that needs support.
class _Highlight extends StatelessWidget {
  const _Highlight({required this.icon, required this.color, required this.label, required this.value});
  final IconData icon;
  final Color color;
  final String label, value;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: Icon(icon, size: 14, color: Colors.white),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'gilroy', fontSize: 11, fontWeight: FontWeight.w700, color: color)),
                  Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'gilroy', fontSize: 14, fontWeight: FontWeight.w700, color: _ink)),
                ],
              ),
            ),
          ],
        ),
      );
}

class _SubjectRow extends StatelessWidget {
  const _SubjectRow({required this.subject});
  final SomaSubject subject;

  @override
  Widget build(BuildContext context) {
    final p = subject.displayPercent;
    final terms = subject.termPercents.where((t) => t > 0).map((t) => t.clamp(0, 100).toDouble()).toList();
    final trend = terms.length >= 2 ? terms.last - terms.first : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(subject.shortName,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: 'gilroy', fontSize: 15, fontWeight: FontWeight.w600, color: _ink)),
              ),
              SizedBox(
                width: 52,
                child: Text(_pct(p),
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontFamily: 'gilroy', fontSize: 15, fontWeight: FontWeight.w700, color: _ink,
                        fontFeatures: [FontFeature.tabularFigures()])),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 6,
              child: Stack(
                children: [
                  Container(color: _track),
                  FractionallySizedBox(widthFactor: (p / 100).clamp(0.02, 1.0), child: Container(color: _band(p))),
                ],
              ),
            ),
          ),
          if (terms.length >= 2) ...[
            const SizedBox(height: 6),
            Text(
              [for (var i = 0; i < terms.length; i++) 'T${i + 1} ${terms[i].toStringAsFixed(0)}'].join('   ') +
                  (trend.abs() >= 1 ? '   ${trend > 0 ? '↑' : '↓'} ${trend.abs().toStringAsFixed(0)}' : ''),
              style: const TextStyle(fontFamily: 'gilroy', fontSize: 12, color: _ink3, fontFeatures: [FontFeature.tabularFigures()]),
            ),
          ],
        ],
      ),
    );
  }
}
