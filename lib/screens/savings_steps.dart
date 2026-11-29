import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';

import 'package:kaascan/components/soma_robot.dart';
import 'package:kaascan/screens/savings_screen.dart';
import 'package:kaascan/utils/friendly_error.dart';
import '../services/language_service.dart';

// Saving, explained step by step by Soma for parents who don't read English.
// Every text is written here in Kinyarwanda, English and French, so the guide
// works in the parent's language even before the server's translations load.
// On each step the robot jumps and changes colour, and its speech bubble
// types the explanation out.

const _blue = Color(0xFF0022FF);
const _ink = Color(0xFF11142D);
const _soft = Color(0xFF646C9C);
const _green = Color(0xFF16A34A);
const _line = Color(0xFFE9EBF2);
const _well = Color(0xFFF3F4F8);
const _tabular = [FontFeature.tabularFigures()];

String get _lang => switch (languageService.currentLanguageCode) { 'rw' => 'rw', 'fr' => 'fr', _ => 'en' };

/// The text in the parent's language.
String _say(String rw, String en, String fr) => switch (_lang) { 'rw' => rw, 'fr' => fr, _ => en };

String _rwf(num v) => '${NumberFormat('#,###').format(v.round())} RWF';
String _pct(double r) => '${r.toStringAsFixed(r % 1 == 0 ? 0 : 1)}%';

String _rateName(double r) => r <= 2
    ? _say('Bike', 'Gentle', 'Doux')
    : r <= 5
    ? _say('Biringaniye', 'Steady', 'Régulier')
    : _say('Byinshi', 'Ambitious', 'Ambitieux');

// ── The robot with its speech bubble ─────────────────────────────────────────

/// Soma in [color], jumping each time [beat] changes, saying [text].
class SomaSpeaker extends StatelessWidget {
  const SomaSpeaker({super.key, required this.color, required this.beat, required this.text, this.title, this.robotSize = 150});
  final SomaRobotColor color;
  final int beat;
  final String text;
  final String? title;
  final double robotSize;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        _Bounce(
          beat: beat,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // A soft halo in the robot's colour.
              AnimatedContainer(
                duration: const Duration(milliseconds: 450),
                width: robotSize * 0.62,
                height: robotSize * 0.62,
                decoration: BoxDecoration(shape: BoxShape.circle, color: color.inner.withValues(alpha: 0.22)),
              ),
              SizedBox(
                width: robotSize * 0.7,
                height: robotSize * 0.75,
                child: OverflowBox(
                  maxWidth: robotSize * 1.3,
                  maxHeight: robotSize * 1.3,
                  child: SomaRobot(
                    size: robotSize * 1.3,
                    color: color,
                    floating: false,
                    reaction: SomaMood.jump,
                    reactionId: beat,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 450),
              padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(22),
                  topRight: Radius.circular(22),
                  bottomRight: Radius.circular(22),
                  bottomLeft: Radius.circular(6),
                ),
                border: Border.all(color: color.inner.withValues(alpha: 0.55), width: 2),
                boxShadow: [BoxShadow(color: color.inner.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 8))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (title != null) ...[
                    Text(
                      title!,
                      style: TextStyle(
                        fontFamily: 'gilroy',
                        // Yellow text is unreadable on white: use its dark face colour.
                        color: color == SomaRobotColor.yellow ? _ink : color.inner,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  _Typewriter(text: text),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A springy hop each time [beat] changes.
class _Bounce extends StatefulWidget {
  const _Bounce({required this.beat, required this.child});
  final int beat;
  final Widget child;

  @override
  State<_Bounce> createState() => _BounceState();
}

class _BounceState extends State<_Bounce> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..forward();

  @override
  void didUpdateWidget(_Bounce old) {
    super.didUpdateWidget(old);
    if (old.beat != widget.beat) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        final t = _c.value;
        // Up and back down, with a little squash on landing.
        final hop = math.sin(t * math.pi) * (1 - t) * 26;
        final squash = t > 0.75 ? 1 - math.sin((t - 0.75) / 0.25 * math.pi) * 0.06 : 1.0;
        return Transform.translate(
          offset: Offset(0, -hop),
          child: Transform.scale(scaleX: 2 - squash, scaleY: squash, alignment: Alignment.bottomCenter, child: child),
        );
      },
      child: widget.child,
    );
  }
}

/// Types [text] out, a few letters at a time; restarts when the text changes.
class _Typewriter extends StatelessWidget {
  const _Typewriter({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      key: ValueKey(text),
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: math.min(1800, 18 * text.length)),
      builder: (_, v, __) {
        final n = (text.length * v).round();
        return Stack(
          children: [
            // The full text, invisible, keeps the bubble's size steady while typing.
            Opacity(opacity: 0, child: _body(text)),
            _body(text.substring(0, n)),
          ],
        );
      },
    );
  }

  Widget _body(String s) => Text(s, style: const TextStyle(fontFamily: 'gilroy', color: _ink, fontSize: 15, height: 1.42));
}

// ── Not saving yet: the steps ────────────────────────────────────────────────

class _Step {
  const _Step(this.color, this.title, this.speech);
  final SomaRobotColor color;
  final String title;
  final String speech;
}

/// Soma walks the parent through saving in five steps, then switches it on.
class SavingsSteps extends StatefulWidget {
  const SavingsSteps({super.key, required this.data, required this.first, required this.studentId, required this.onActivated, this.onDark = false});
  final SavingsData data;
  final String first;
  final String studentId;
  final void Function(SavingsData) onActivated;

  /// Drawn on the blue Messages background.
  final bool onDark;

  @override
  State<SavingsSteps> createState() => _SavingsStepsState();
}

class _SavingsStepsState extends State<SavingsSteps> {
  int _step = 0;
  late double _rate = widget.data.rateOptions.contains(widget.data.rate) ? widget.data.rate : (widget.data.rateOptions.contains(5) ? 5 : widget.data.rateOptions.first);
  bool _busy = false;
  // Changes on every step and every rate pick, so the robot reacts each time.
  int _beat = 1;

  SavingsData get d => widget.data;
  String get first => widget.first;

  double get _example => math.max(1000.0, d.minPurchase);
  double _perPurchase(double r) => math.min(_example * r / 100, d.maxPerPurchase);
  bool get _hasHistory => d.purchases30d > 0 && d.projection(_rate)['month']! > 0;

  List<_Step> get _steps {
    final p = d.projection(_rate);
    return [
      d.paused
          ? _Step(
              SomaRobotColor.orange,
              _say('Murakaza neza!', 'Welcome back!', 'Bon retour !'),
              d.saved > 0
                  ? _say('Ubwizigame bwa $first bwarahagaze, ariko ${_rwf(d.saved)} biracyabitswe neza. Reka tubusubizeho.',
                      "$first's saving is on pause, but ${_rwf(d.saved)} is still safely kept. Let's switch it back on.",
                      "L'épargne de $first est en pause, mais ${_rwf(d.saved)} reste bien gardé. Relançons-la.")
                  : _say('Ubwizigame bwa $first bwarahagaze. Reka nkwereke uko tubusubizaho.',
                      "$first's saving is on pause. Let me show you how to switch it back on.",
                      "L'épargne de $first est en pause. Je vous montre comment la relancer."),
            )
          : _Step(
              SomaRobotColor.orange,
              _say('Muraho! Ndi Soma', "Hello! I'm Soma", 'Bonjour ! Je suis Soma'),
              _say('Reka nkwereke, intambwe ku yindi, uko wafasha $first kuzigama.',
                  'Let me show you, step by step, how you can help $first save.',
                  'Je vous montre, étape par étape, comment aider $first à épargner.'),
            ),
      _Step(
        SomaRobotColor.green,
        _say('Uko bikora', 'How it works', 'Comment ça marche'),
        _say('$first agura ku ishuri akoresheje ikarita. Kuri buri kugura, igice gito gishyirwa ku ruhande mu bwizigame, wenyine.',
            '$first buys at school with the card. On every purchase, a small part is put aside into savings, by itself.',
            "$first achète à l'école avec la carte. À chaque achat, une petite part est mise de côté, toute seule."),
      ),
      _Step(
        SomaRobotColor.purple,
        _say('Hitamo ingano', 'Choose how much', 'Choisissez combien'),
        _hasHistory
            ? _say('Ukwezi gushize $first yaguze inshuro ${d.purchases30d}. Kuri ${_pct(_rate)}, yazigama hafi ${_rwf(p['term']!)} mu gihembwe.',
                'Last month $first bought ${d.purchases30d} times. At ${_pct(_rate)}, that is about ${_rwf(p['term']!)} saved in a term.',
                'Le mois dernier, $first a acheté ${d.purchases30d} fois. À ${_pct(_rate)}, cela fait environ ${_rwf(p['term']!)} par trimestre.')
            : _say('Kanda ku ijanisha ushaka. Kuri ${_pct(_rate)}, kugura kwa ${_rwf(_example)} bizigama ${_rwf(_perPurchase(_rate))}.',
                'Tap the share you want. At ${_pct(_rate)}, a ${_rwf(_example)} purchase saves ${_rwf(_perPurchase(_rate))}.',
                'Touchez la part voulue. À ${_pct(_rate)}, un achat de ${_rwf(_example)} épargne ${_rwf(_perPurchase(_rate))}.'),
      ),
      _Step(
        SomaRobotColor.yellow,
        _say('Uri wowe ugenzura', 'You stay in control', 'Vous gardez le contrôle'),
        _say('Amafaranga azigamwe ararinzwe. Ushobora guhindura cyangwa guhagarika igihe cyose, kandi nta kiguzi.',
            'What is saved stays safe. You can change or pause it any time, and there are no fees.',
            "Ce qui est épargné reste en sécurité. Vous pouvez changer ou mettre en pause à tout moment, sans frais."),
      ),
      _Step(
        SomaRobotColor.orange,
        _say('Witeguye?', 'Ready?', 'Prêt ?'),
        _say('Kanda buto iri hasi, nanjye ntangire kuzigamira $first. Uzajya ukurikirana buri faranga hano.',
            "Tap the button below and I'll start saving for $first. You can follow every franc right here.",
            "Touchez le bouton ci-dessous et je commence à épargner pour $first. Vous suivrez chaque franc ici."),
      ),
    ];
  }

  void _go(int to) {
    if (to < 0 || to >= _steps.length || to == _step) return;
    setState(() {
      _step = to;
      _beat++;
    });
  }

  void _pick(double r) {
    if (r == _rate) return;
    setState(() {
      _rate = r;
      _beat++;
    });
  }

  Future<void> _start() async {
    setState(() => _busy = true);
    try {
      widget.onActivated(await activateSavings(widget.studentId, _rate));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final steps = _steps;
    final s = steps[_step];
    final last = _step == steps.length - 1;
    final fgSoft = widget.onDark ? Colors.white.withValues(alpha: 0.75) : _soft;

    return GestureDetector(
      // Swipe left and right between steps too.
      onHorizontalDragEnd: (e) {
        final v = e.primaryVelocity ?? 0;
        if (v < -250) _go(_step + 1);
        if (v > 250) _go(_step - 1);
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Dots(count: steps.length, at: _step, colors: [for (final x in steps) x.color.inner], onDark: widget.onDark, onTap: _go),
            const SizedBox(height: 4),
            Text(
              _say('Intambwe ${_step + 1} kuri ${steps.length}', 'Step ${_step + 1} of ${steps.length}', 'Étape ${_step + 1} sur ${steps.length}'),
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'gilroy', color: fgSoft, fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            SomaSpeaker(color: s.color, beat: _beat, title: s.title, text: s.speech),
            const SizedBox(height: 12),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 320),
              switchInCurve: Curves.easeOutCubic,
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(position: Tween(begin: const Offset(0.08, 0), end: Offset.zero).animate(a), child: child),
              ),
              child: KeyedSubtree(key: ValueKey(_step), child: _visual(s)),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                if (_step > 0) ...[
                  _RoundButton(icon: CupertinoIcons.back, onDark: widget.onDark, onTap: () => _go(_step - 1),
                      label: _say('Subira inyuma', 'Back', 'Retour')),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: SizedBox(
                    height: 58,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: last ? s.color.inner : (widget.onDark ? Colors.white : _ink),
                        foregroundColor: last ? s.color.face : (widget.onDark ? _blue : Colors.white),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                        elevation: 0,
                      ),
                      onPressed: _busy ? null : (last ? _start : () => _go(_step + 1)),
                      child: _busy
                          ? const CupertinoActivityIndicator(color: Colors.white)
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(
                                  child: Text(
                                    last
                                        ? (d.paused
                                            ? _say('Subizaho ubwizigame', 'Resume saving', "Relancer l'épargne")
                                            : _say('Tangira kuzigama', 'Start saving', 'Commencer à épargner'))
                                        : _say('Komeza', 'Next', 'Suivant'),
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontFamily: 'gilroy', fontSize: 17, fontWeight: FontWeight.w800),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(last ? CupertinoIcons.checkmark_alt : CupertinoIcons.arrow_right, size: 20),
                              ],
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// The picture under the bubble, one per step.
  Widget _visual(_Step s) {
    switch (_step) {
      case 0:
        return _Panel(
          child: Column(
            children: [
              SvgPicture.asset('assets/illustrations/family_saving.svg', height: 150, excludeFromSemantics: true),
              const SizedBox(height: 10),
              _IconLine(CupertinoIcons.creditcard_fill, _say('Agura n\'ikarita', 'Buys with the card', 'Achète avec la carte'), SomaRobotColor.green.inner),
              _IconLine(CupertinoIcons.tray_arrow_down_fill, _say('Igice gito kirazigamwa', 'A small part is saved', 'Une petite part est épargnée'), SomaRobotColor.purple.inner),
              _IconLine(CupertinoIcons.chart_bar_alt_fill, _say('Ukurikirana hano', 'You follow it here', 'Vous suivez ici'), _blue, last: true),
            ],
          ),
        );
      case 1:
        return _Panel(child: _Flow(example: _example, saved: _perPurchase(_rate), rate: _rate, color: s.color.inner));
      case 2:
        return _Panel(
          child: Column(
            children: [
              for (final r in d.rateOptions) ...[
                _RateCard(
                  rate: r,
                  selected: r == _rate,
                  color: s.color.inner,
                  line1: '${_rwf(_perPurchase(r))} ${_say('kuri ${_rwf(_example)}', 'from ${_rwf(_example)}', 'sur ${_rwf(_example)}')}',
                  line2: _hasHistory || d.projection(r)['term']! > 0
                      ? '≈ ${_rwf(d.projection(r)['term']!)} ${_say('mu gihembwe', 'a term', 'par trimestre')}'
                      : null,
                  onTap: () => _pick(r),
                ),
                if (r != d.rateOptions.last) const SizedBox(height: 10),
              ],
            ],
          ),
        );
      case 3:
        return _Panel(
          child: Column(
            children: [
              _IconLine(CupertinoIcons.lock_shield_fill, _say('Amafaranga azigamwe ararinzwe', 'Savings are kept safe', 'L\'épargne est en sécurité'), _green),
              _IconLine(CupertinoIcons.pause_circle_fill, _say('Hagarika igihe cyose', 'Pause any time', 'Pause à tout moment'), SomaRobotColor.orange.inner),
              _IconLine(CupertinoIcons.slider_horizontal_3, _say('Hindura ingano igihe cyose', 'Change the amount any time', 'Changez le montant à tout moment'), SomaRobotColor.purple.inner),
              _IconLine(CupertinoIcons.money_dollar_circle_fill, _say('Nta kiguzi', 'No fees', 'Sans frais'), _blue,
                  last: d.childrenSaving < 3),
              if (d.childrenSaving >= 3)
                _IconLine(CupertinoIcons.person_3_fill,
                    _say('Abana ${d.childrenSaving} basanzwe bazigama na Soma', '${d.childrenSaving} children already save with Soma', '${d.childrenSaving} enfants épargnent déjà avec Soma'),
                    _ink, last: true),
            ],
          ),
        );
      default:
        final p = d.projection(_rate);
        return _Panel(
          child: Column(
            children: [
              _Summary(label: _say('Uwo uzigamira', 'Saving for', 'Épargne pour'), value: first),
              _Summary(label: _say('Kuri buri kugura', 'On every purchase', 'Sur chaque achat'), value: '${_pct(_rate)} · ${_rateName(_rate)}'),
              if (p['term']! > 0)
                _Summary(label: _say('Mu gihembwe (hafi)', 'In a term (about)', 'Par trimestre (environ)'), value: _rwf(p['term']!), accent: s.color.inner)
              else
                _Summary(label: _say('Kugura kwa ${_rwf(_example)}', 'A ${_rwf(_example)} purchase', 'Un achat de ${_rwf(_example)}'),
                    value: '+${_rwf(_perPurchase(_rate))}', accent: s.color.inner),
              _Summary(label: _say('Ikiguzi', 'Fees', 'Frais'), value: _say('Nta na kimwe', 'None', 'Aucun'), last: true),
            ],
          ),
        );
    }
  }
}

// ── Saving on: Soma tells the parent how it is going ─────────────────────────

/// On the savings page: Soma explains, one tap at a time, how the child's
/// savings are doing. Each tap shows the next point in a new colour.
class SavingsGuide extends StatefulWidget {
  const SavingsGuide({super.key, required this.data, required this.first});
  final SavingsData data;
  final String first;

  @override
  State<SavingsGuide> createState() => _SavingsGuideState();
}

class _SavingsGuideState extends State<SavingsGuide> {
  int _i = 0;

  List<(SomaRobotColor, String)> get _points {
    final d = widget.data;
    final f = widget.first;
    return [
      if (d.saved > 0)
        (SomaRobotColor.green, _say('$f amaze kuzigama ${_rwf(d.saved)}. Ni byiza cyane!', '$f has saved ${_rwf(d.saved)}. Well done!', '$f a épargné ${_rwf(d.saved)}. Bravo !'))
      else
        (SomaRobotColor.orange, _say('Ubwizigame burakora. Ubutaha $f naguza ikarita, nzashyira igice ku ruhande.',
            'Saving is on. The next time $f buys with the card, I will put a part aside.',
            "L'épargne est active. Au prochain achat de $f avec la carte, je mettrai une part de côté.")),
      if (d.thisWeek > 0)
        (SomaRobotColor.purple, _say('Iki cyumweru hiyongereyeho ${_rwf(d.thisWeek)}.', 'This week ${_rwf(d.thisWeek)} was added.', 'Cette semaine, ${_rwf(d.thisWeek)} ont été ajoutés.')),
      (SomaRobotColor.orange, _say('Kuri buri kugura, ${_pct(d.rate)} ijya mu bwizigame, wenyine.',
          'On every purchase, ${_pct(d.rate)} goes into savings by itself.',
          "À chaque achat, ${_pct(d.rate)} va dans l'épargne, tout seul.")),
      if (d.nextGoal != null)
        (SomaRobotColor.yellow, _say('Hasigaye ${_rwf(math.max(0, d.nextGoal! - d.saved))} ngo $f agere ku ntego ya ${_rwf(d.nextGoal!)}.',
            '${_rwf(math.max(0, d.nextGoal! - d.saved))} to go until $f reaches the ${_rwf(d.nextGoal!)} goal.',
            'Encore ${_rwf(math.max(0, d.nextGoal! - d.saved))} pour que $f atteigne ${_rwf(d.nextGoal!)}.'))
      else
        (SomaRobotColor.yellow, _say('$f yageze ku ntego zose!', '$f has reached every goal!', '$f a atteint tous ses objectifs !')),
      (SomaRobotColor.green, _say('Ushobora guhindura ingano cyangwa guhagarika igihe cyose, hasi aha.',
          'You can change the amount or pause any time, just below.',
          'Vous pouvez changer le montant ou mettre en pause à tout moment, juste en dessous.')),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final points = _points;
    final i = _i % points.length;
    final (color, text) = points[i];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _i++),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            SomaSpeaker(color: color, beat: _i + 1, text: text, robotSize: 130),
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var k = 0; k < points.length; k++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.only(left: 4),
                      width: k == i ? 16 : 6,
                      height: 6,
                      decoration: BoxDecoration(color: k == i ? color.inner : _soft.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(9)),
                    ),
                  const SizedBox(width: 8),
                  Text(
                    _say('Kanda kuri Soma', 'Tap Soma for more', 'Touchez Soma'),
                    style: const TextStyle(fontFamily: 'gilroy', color: _soft, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Small pieces ─────────────────────────────────────────────────────────────

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: _line)),
    child: child,
  );
}

/// Progress dots, each in its step's colour; done steps can be tapped.
class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.at, required this.colors, required this.onDark, required this.onTap});
  final int count;
  final int at;
  final List<Color> colors;
  final bool onDark;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          GestureDetector(
            onTap: i < at ? () => onTap(i) : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutBack,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: i == at ? 30 : 10,
              height: 10,
              decoration: BoxDecoration(
                color: i <= at ? colors[i] : (onDark ? Colors.white.withValues(alpha: 0.3) : _line),
                borderRadius: BorderRadius.circular(9),
              ),
            ),
          ),
      ],
    );
  }
}

class _IconLine extends StatelessWidget {
  const _IconLine(this.icon, this.text, this.color, {this.last = false});
  final IconData icon;
  final String text;
  final Color color;
  final bool last;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 11),
    decoration: BoxDecoration(border: last ? null : const Border(bottom: BorderSide(color: _line))),
    child: Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(13)),
          child: Icon(icon, color: color, size: 21),
        ),
        const SizedBox(width: 14),
        Expanded(child: Text(text, style: const TextStyle(fontFamily: 'gilroy', color: _ink, fontSize: 15.5, fontWeight: FontWeight.w700))),
      ],
    ),
  );
}

/// A purchase splitting into what is spent and what is saved, animated.
class _Flow extends StatelessWidget {
  const _Flow({required this.example, required this.saved, required this.rate, required this.color});
  final double example;
  final double saved;
  final double rate;
  final Color color;

  @override
  Widget build(BuildContext context) {
    Widget box(IconData icon, String top, String amount, Color c) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(18)),
        child: Column(
          children: [
            Icon(icon, color: c, size: 28),
            const SizedBox(height: 6),
            Text(top, textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'gilroy', color: _soft, fontSize: 12.5)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(amount, style: TextStyle(fontFamily: 'gilroy', color: c, fontSize: 17, fontWeight: FontWeight.w800, fontFeatures: _tabular)),
            ),
          ],
        ),
      ),
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1400),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => Column(
        children: [
          Row(
            children: [
              box(CupertinoIcons.cart_fill, _say('Agura', 'Buys', 'Achète'), _rwf(example), _ink),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Transform.translate(offset: Offset(8 * math.sin(v * math.pi * 3), 0), child: Icon(CupertinoIcons.arrow_right, color: color, size: 22)),
              ),
              box(CupertinoIcons.tray_arrow_down_fill, _say('Bizigamwa', 'Saved', 'Épargné'), '+${_rwf(saved * v)}', color),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 12,
              child: Row(
                children: [
                  Expanded(flex: (1000 - rate * 10 * v).round().clamp(1, 1000), child: Container(color: _well)),
                  Expanded(flex: math.max(1, (rate * 10 * v).round()), child: Container(color: color)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _say('${_pct(rate)} ya buri kugura ijya mu bwizigame', '${_pct(rate)} of each purchase goes into savings', "${_pct(rate)} de chaque achat va dans l'épargne"),
            textAlign: TextAlign.center,
            style: const TextStyle(fontFamily: 'gilroy', color: _soft, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _RateCard extends StatelessWidget {
  const _RateCard({required this.rate, required this.selected, required this.color, required this.line1, required this.onTap, this.line2});
  final double rate;
  final bool selected;
  final Color color;
  final String line1;
  final String? line2;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.10) : _well,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? color : Colors.transparent, width: 2),
        ),
        child: Row(
          children: [
            AnimatedScale(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutBack,
              scale: selected ? 1.12 : 1,
              child: Text(_pct(rate), style: TextStyle(fontFamily: 'gilroy', fontSize: 26, fontWeight: FontWeight.w800, color: selected ? color : _ink, fontFeatures: _tabular)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_rateName(rate), style: const TextStyle(fontFamily: 'gilroy', color: _ink, fontSize: 15, fontWeight: FontWeight.w800)),
                  Text(line1, style: const TextStyle(fontFamily: 'gilroy', color: _soft, fontSize: 12.5)),
                  if (line2 != null) Text(line2!, style: const TextStyle(fontFamily: 'gilroy', color: _soft, fontSize: 12.5)),
                ],
              ),
            ),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: selected ? 1 : 0,
              child: Icon(CupertinoIcons.checkmark_circle_fill, color: color, size: 26),
            ),
          ],
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.label, required this.value, this.accent, this.last = false});
  final String label;
  final String value;
  final Color? accent;
  final bool last;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 12),
    decoration: BoxDecoration(border: last ? null : const Border(bottom: BorderSide(color: _line))),
    child: Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontFamily: 'gilroy', color: _soft, fontSize: 14))),
        Text(value, style: TextStyle(fontFamily: 'gilroy', color: accent ?? _ink, fontSize: 15.5, fontWeight: FontWeight.w800, fontFeatures: _tabular)),
      ],
    ),
  );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.onTap, required this.onDark, required this.label});
  final IconData icon;
  final VoidCallback onTap;
  final bool onDark;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 58,
        height: 58,
        decoration: BoxDecoration(
          color: onDark ? Colors.white.withValues(alpha: 0.16) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: onDark ? Colors.white.withValues(alpha: 0.25) : _line),
        ),
        child: Icon(icon, color: onDark ? Colors.white : _ink, size: 22),
      ),
    ),
  );
}
