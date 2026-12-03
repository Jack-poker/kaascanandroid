import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'package:kaascan/screens/savings_screen.dart';
import 'package:kaascan/utils/friendly_error.dart';
import '../services/language_service.dart';

// Starting to save, made so simple that anyone can do it: one question, three
// big choices in francs (never percentages), one big button. Large text, high
// contrast, plain words, in Kinyarwanda, English or French.

const _blue = Color.fromARGB(255, 1, 75, 6);
const _ink = Color(0xFF11142D);
const _soft = Color(0xFF5B6280);
const _tabular = [FontFeature.tabularFigures()];

// The app's look: the deep navy-to-blue "Soma savings" card (as on the Students
// page) for what matters most, white cards with dark text for the rest.
const _card = Color.fromARGB(
  255,
  255,
  255,
  255,
); // the navy card's middle colour (plain fills)
const _cardLine = Color(0x1FFFFFFF);
const _onCardSoft = Color(0xB3FFFFFF);
const _mint = Color.fromARGB(255, 254, 253, 253); // green on the navy card
const _green = Color.fromARGB(255, 253, 253, 253); // green on white
const _white = Color.fromARGB(255, 255, 255, 255);
const _line = Color(0xFFE9ECF5);
const _navy = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [
    Color.fromARGB(255, 145, 255, 0),
    Color.fromARGB(255, 14, 74, 3),
    Color.fromARGB(255, 18, 60, 0),
  ],
  stops: [0, 0.55, 1],
);

/// The navy "Soma savings" card, with the quiet rings of a bank card.
class _NavyCard extends StatelessWidget {
  const _NavyCard({
    required this.child,
    this.margin = const EdgeInsets.fromLTRB(20, 0, 20, 12),
  });
  final Widget child;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    Widget ring(double size) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.06),
          width: 1.2,
        ),
      ),
    );
    return Container(
      margin: margin,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: _navy,
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF000A4D).withValues(alpha: 0.30),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(right: -70, top: -90, child: ring(240)),
          Positioned(right: -30, top: -50, child: ring(160)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
            child: child,
          ),
        ],
      ),
    );
  }
}

/// A white card with dark text, softly lifted from the page.
class _WhiteCard extends StatelessWidget {
  const _WhiteCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0B1A6B).withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }
}

String get _lang => switch (languageService.currentLanguageCode) {
  'rw' => 'rw',
  'fr' => 'fr',
  _ => 'en',
};

/// The text for [key]: the version edited in the admin panel when there is
/// one, otherwise the built-in text in the parent's language. {name} blanks
/// are filled from [params].
String _say(
  String key,
  String rw,
  String en,
  String fr, [
  Map<String, String> params = const {},
]) {
  final edited = languageService.currentLanguage?.translate(key);
  var text = (edited != null && edited != key)
      ? edited
      : switch (_lang) {
          'rw' => rw,
          'fr' => fr,
          _ => en,
        };
  if (edited == key)
    languageService.noteMissing(key, switch (_lang) {
      'rw' => rw,
      'fr' => fr,
      _ => en,
    });
  params.forEach((k, v) => text = text.replaceAll('{$k}', v));
  return text;
}

String _rwf(num v) => '${NumberFormat('#,###').format(v.round())} RWF';

class SavingsSimple extends StatefulWidget {
  const SavingsSimple({
    super.key,
    required this.data,
    required this.first,
    required this.studentId,
    required this.onActivated,
    this.onDark = false,
  });
  final SavingsData data;
  final String first;
  final String studentId;
  final void Function(SavingsData) onActivated;

  /// Drawn straight on the blue Messages background.
  final bool onDark;

  @override
  State<SavingsSimple> createState() => _SavingsSimpleState();
}

class _SavingsSimpleState extends State<SavingsSimple> {
  late final List<double> _options = widget.data.rateOptions.isEmpty
      ? const [2, 5, 10]
      : widget.data.rateOptions;
  late double _rate = _options.contains(widget.data.rate)
      ? widget.data.rate
      : _options[_options.length ~/ 2];
  bool _busy = false;

  Future<void> _start() async {
    HapticFeedback.mediumImpact();
    setState(() => _busy = true);
    final SavingsData fresh;
    try {
      fresh = await activateSavings(widget.studentId, _rate);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
      if (mounted) setState(() => _busy = false);
      return;
    }
    // Saving is on: show the celebration, but a UI problem must not read as a failed save.
    if (!mounted) return;
    try {
      widget.onActivated(fresh);
    } catch (e) {
      debugPrint('[savings] celebration: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Francs kept from a purchase of [spend] at [rate], within the per-purchase limit.
  double _kept(double spend, double rate) =>
      math.min(spend * rate / 100, widget.data.maxPerPurchase);

  String _name(int i) {
    if (i == 0)
      return _say('savings.simple.little', 'Bike', 'A little', 'Un peu');
    if (i == _options.length - 1)
      return _say('savings.simple.more', 'Byinshi', 'More', 'Plus');
    return _say('savings.simple.normal', 'Bisanzwe', 'Normal', 'Normal');
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final first = widget.first;
    final fg = widget.onDark ? Colors.white : _ink;
    final fgSoft = widget.onDark ? Colors.white.withValues(alpha: 0.85) : _soft;
    final spend = math.max(1000.0, d.minPurchase);
    final kept = _kept(spend, _rate);
    final month = d.projection(_rate)['month'] ?? 0;
    final middle = _options.length ~/ 2;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── The question
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                d.paused
                    ? _say(
                        'savings.simple.title_paused',
                        'Ongera uzigamire {first}?',
                        'Start saving for {first} again?',
                        'Reprendre l\'épargne pour {first} ?',
                        {'first': first},
                      )
                    : _say(
                        'savings.simple.title',
                        'Uzigamire {first} amafaranga?',
                        'Save money for {first}?',
                        'Épargner pour {first} ?',
                        {'first': first},
                      ),
                style: TextStyle(
                  fontFamily: 'gilroy',
                  color: fg,
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                d.paused && d.saved > 0
                    ? _say(
                        'savings.simple.paused_sub',
                        '{first} amaze kuzigama {amount}. Biracyari amahoro.',
                        '{amount} is already saved for {first}, and it is safe.',
                        '{amount} sont déjà épargnés pour {first}, en sécurité.',
                        {'first': first, 'amount': _rwf(d.saved)},
                      )
                    : _say(
                        'savings.simple.sub',
                        'Igihe cyose {first} aguze ikintu ku ishuri, tumubikira make.',
                        'Each time {first} buys something at school, we keep a little for {first}.',
                        'Chaque fois que {first} achète à l\'école, on garde un peu pour {first}.',
                        {'first': first},
                      ),
                style: TextStyle(
                  fontFamily: 'gilroy',
                  color: fgSoft,
                  fontSize: 18,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),

        // ── What it means, with real francs
        _NavyCard(
          margin: const EdgeInsets.fromLTRB(20, 22, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Line(
                icon: CupertinoIcons.cart,
                iconColor: Colors.white,
                well: const Color(0x1AFFFFFF),
                label: _say(
                  'savings.simple.when_spends',
                  '{first} akoresheje',
                  'When {first} spends',
                  'Quand {first} dépense',
                  {'first': first},
                ),
                value: _rwf(spend),
                valueColor: Colors.white,
              ),
              const Padding(
                padding: EdgeInsets.only(left: 15, top: 4, bottom: 4),
                child: Icon(
                  CupertinoIcons.arrow_down,
                  color: _onCardSoft,
                  size: 22,
                ),
              ),
              _Line(
                icon: CupertinoIcons.lock_fill,
                iconColor: _mint,
                well: const Color(0x2616A34A),
                label: _say(
                  'savings.simple.we_keep',
                  'Tumubikira',
                  'We keep for {first}',
                  'On garde pour {first}',
                  {'first': first},
                ),
                value: _rwf(kept),
                valueColor: _mint,
              ),
              if (d.purchases30d > 0 && month > 0) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Divider(height: 1, thickness: 1, color: _cardLine),
                ),
                Text(
                  _say(
                    'savings.simple.per_month',
                    'Ni hafi {amount} buri kwezi.',
                    'That is about {amount} every month.',
                    'Environ {amount} chaque mois.',
                    {'amount': _rwf(month)},
                  ),
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                    fontFeatures: _tabular,
                  ),
                ),
              ],
            ],
          ),
        ),

        // ── The only choice: how much
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 10),
          child: Text(
            _say(
              'savings.simple.how_much',
              'Tubike angahe?',
              'How much should we keep?',
              'Combien garder ?',
            ),
            style: TextStyle(
              fontFamily: 'gilroy',
              color: fg,
              fontSize: 21,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        for (var i = 0; i < _options.length; i++)
          _Choice(
            name: _name(i),
            detail: _say(
              'savings.simple.per_1000',
              '{amount} kuri buri 1,000 RWF',
              '{amount} from every 1,000 RWF',
              '{amount} sur chaque 1 000 RWF',
              {'amount': _rwf(_kept(1000, _options[i]))},
            ),
            badge: i == middle && _options.length > 2
                ? _say(
                    'savings.simple.best',
                    'Byiza gutangiriraho',
                    'Best to start',
                    'Conseillé',
                  )
                : null,
            selected: _options[i] == _rate,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _rate = _options[i]);
            },
          ),

        // ── Yes
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: SizedBox(
            height: 66,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: widget.onDark ? Colors.white : _blue,
                foregroundColor: widget.onDark ? _blue : Colors.white,
                disabledBackgroundColor: (widget.onDark ? Colors.white : _blue)
                    .withValues(alpha: 0.7),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                elevation: 0,
              ),
              onPressed: _busy ? null : _start,
              child: _busy
                  ? CupertinoActivityIndicator(
                      color: widget.onDark ? _blue : Colors.white,
                    )
                  : Text(
                      d.paused
                          ? _say(
                              'savings.simple.yes_again',
                              'Yego, ongera utangire',
                              'Yes, start again',
                              'Oui, reprendre',
                            )
                          : _say(
                              'savings.simple.yes',
                              'Yego, tangira kuzigama',
                              'Yes, start saving',
                              'Oui, commencer',
                            ),
                      style: const TextStyle(
                        fontFamily: 'gilroy',
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
            ),
          ),
        ),

        // ── Reassurance, three short lines
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 18, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Check(
                _say(
                  'savings.simple.no_fees',
                  'Nta mafaranga y\'inyongera',
                  'No fees',
                  'Sans frais',
                ),
                color: fg,
              ),
              _Check(
                _say(
                  'savings.simple.stop_any_time',
                  'Ushobora guhagarika igihe cyose',
                  'You can stop any time',
                  'Vous pouvez arrêter à tout moment',
                ),
                color: fg,
              ),
              _Check(
                _say(
                  'savings.simple.safe',
                  'Amafaranga abikwa neza kuri {first}',
                  'The money stays safe for {first}',
                  'L\'argent reste en sécurité pour {first}',
                  {'first': first},
                ),
                color: fg,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.iconColor,
    required this.well,
    required this.label,
    required this.value,
    required this.valueColor,
  });
  final IconData icon;
  final Color iconColor;
  final Color well;
  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(color: well, shape: BoxShape.circle),
          child: Icon(icon, color: iconColor, size: 24),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontFamily: 'gilroy',
                  color: _onCardSoft,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontFamily: 'gilroy',
                  color: valueColor,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  fontFeatures: _tabular,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One big choice: a radio circle, a plain name and what it means in francs.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.name,
    required this.detail,
    required this.selected,
    required this.onTap,
    this.badge,
    this.margin = const EdgeInsets.fromLTRB(20, 0, 20, 10),
  });
  final EdgeInsets margin;
  final String name;
  final String detail;
  final String? badge;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '$name. $detail',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          margin: margin,
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          decoration: BoxDecoration(
            // Chosen: the navy savings card. Not chosen: a plain white card.
            gradient: selected ? _navy : null,
            color: selected ? null : _white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? Colors.white.withValues(alpha: 0.18) : _line,
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(
                  0xFF0B1A6B,
                ).withValues(alpha: selected ? 0.28 : 0.06),
                blurRadius: selected ? 18 : 10,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? _mint : Colors.transparent,
                  border: Border.all(
                    color: selected ? _mint : const Color(0xFFC6CCE0),
                    width: 2.5,
                  ),
                ),
                child: selected
                    ? const Icon(Icons.check_rounded, color: _card, size: 20)
                    : null,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          name,
                          style: TextStyle(
                            fontFamily: 'gilroy',
                            color: selected ? Colors.white : _ink,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (badge != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? const Color(0x334ADE80)
                                  : const Color(0xFFE7F7F0),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              badge!,
                              style: TextStyle(
                                fontFamily: 'gilroy',
                                color: selected ? _mint : _green,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      detail,
                      style: TextStyle(
                        fontFamily: 'gilroy',
                        color: selected ? _onCardSoft : _soft,
                        fontSize: 16,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Check extends StatelessWidget {
  const _Check(this.text, {required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(
            CupertinoIcons.checkmark_alt_circle_fill,
            color: color == Colors.white ? _mint : _green,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'gilroy',
                color: color,
                fontSize: 17,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Saving is on: three black cards ──────────────────────────────────────────

/// What a parent needs once saving is on: how much is saved, what is kept
/// from each purchase (with Change and Pause), and the latest savings.
class SavingsOn extends StatefulWidget {
  const SavingsOn({
    super.key,
    required this.data,
    required this.first,
    required this.studentId,
    required this.onChanged,
    this.onDark = false,
  });
  final SavingsData data;
  final String first;
  final String studentId;
  final void Function(SavingsData) onChanged;
  final bool onDark;

  @override
  State<SavingsOn> createState() => _SavingsOnState();
}

class _SavingsOnState extends State<SavingsOn> {
  bool _busy = false;

  double _kept(double spend, double rate) =>
      math.min(spend * rate / 100, widget.data.maxPerPurchase);

  Future<void> _run(
    Future<SavingsData> Function() action, {
    String? success,
  }) async {
    setState(() => _busy = true);
    SavingsData? fresh;
    try {
      fresh = await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    // The request succeeded: from here on, never let a UI problem read as a
    // failed save.
    if (fresh == null || !mounted) return;
    try {
      widget.onChanged(fresh);
      if (success != null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(success)));
      }
    } catch (e) {
      debugPrint('[savings] update: $e');
    }
  }

  Future<void> _pause() async {
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(
          _say(
            'savings.on.pause_q',
            'Uhagarike kuzigama?',
            'Stop saving?',
            'Arrêter l\'épargne ?',
          ),
        ),
        content: Text(
          _say(
            'savings.on.pause_d',
            'Ibyamaze kuzigamwa biguma ari amahoro.',
            'What is already saved stays safe.',
            'Ce qui est déjà épargné reste en sécurité.',
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              _say('savings.on.keep', 'Komeza', 'Keep saving', 'Continuer'),
            ),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_say('savings.on.stop', 'Hagarika', 'Stop', 'Arrêter')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _run(
        () => pauseSavings(widget.studentId),
        success: _say(
          'savings.on.paused_ok',
          'Kuzigama kwahagaritswe. Ibyabikwe birinda.',
          'Saving paused. What is saved stays safe.',
          'Épargne en pause. Ce qui est épargné reste en sécurité.',
        ),
      );
    }
  }

  void _change() {
    final d = widget.data;
    final options = d.rateOptions.isEmpty
        ? const [2.0, 5.0, 10.0]
        : d.rateOptions;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          MediaQuery.paddingOf(ctx).bottom + 20,
        ),
        decoration: const BoxDecoration(
          color: Color(0xFFF4F6FC),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 5,
              decoration: BoxDecoration(
                color: const Color(0x2611142D),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              _say(
                'savings.simple.how_much',
                'Tubike angahe?',
                'How much should we keep?',
                'Combien garder ?',
              ),
              style: const TextStyle(
                fontFamily: 'gilroy',
                color: _ink,
                fontSize: 21,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < options.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _Choice(
                  name: i == 0
                      ? _say(
                          'savings.simple.little',
                          'Macye',
                          'A little',
                          'Un peu',
                        )
                      : i == options.length - 1
                      ? _say('savings.simple.more', 'Byinshi', 'More', 'Plus')
                      : _say(
                          'savings.simple.normal',
                          'Bisanzwe',
                          'Normal',
                          'Normal',
                        ),
                  detail: _say(
                    'savings.simple.per_1000',
                    '{amount} kuri buri 1,000 RWF',
                    '{amount} from every 1,000 RWF',
                    '{amount} sur chaque 1 000 RWF',
                    {'amount': _rwf(_kept(1000, options[i]))},
                  ),
                  selected: options[i] == d.rate,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Navigator.pop(ctx);
                    if (options[i] != d.rate) {
                      _run(
                        () => activateSavings(widget.studentId, options[i]),
                        success: _say(
                          'savings.on.changed_ok',
                          'Tubika {amount} kuri buri 1,000 RWF.',
                          'Saving changed to {amount} per 1,000 RWF.',
                          'Épargne modifiée : {amount} par 1 000 RWF.',
                          {'amount': _rwf(_kept(1000, options[i]))},
                        ),
                      );
                    }
                  },
                  margin: EdgeInsets.zero,
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final first = widget.first;
    final fg = widget.onDark ? Colors.white : _ink;
    final events = d.events.take(5).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 14),
          child: Text(
            _say(
              'savings.on.title',
              'Ubwizigame bwa {first}',
              "{first}'s savings",
              'L\'épargne de {first}',
              {'first': first},
            ),
            style: TextStyle(
              fontFamily: 'gilroy',
              color: fg,
              fontSize: 28,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
        ),

        // ── 1. How much is saved
        _NavyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    _say(
                      'savings.on.saved',
                      'Amaze kuzigamwa',
                      'Saved so far',
                      'Épargné jusqu\'ici',
                    ),
                    style: const TextStyle(
                      fontFamily: 'gilroy',
                      color: _onCardSoft,
                      fontSize: 16,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x3316A34A),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: _mint,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _say('savings.on.on', 'Birakora', 'On', 'Activé'),
                          style: const TextStyle(
                            fontFamily: 'gilroy',
                            color: _mint,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: d.saved),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) => FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _rwf(v),
                    style: const TextStyle(
                      fontFamily: 'gilroy',
                      color: Colors.white,
                      fontSize: 44,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1,
                      fontFeatures: _tabular,
                    ),
                  ),
                ),
              ),
              if (d.thisMonth > 0) ...[
                const SizedBox(height: 4),
                Text(
                  _say(
                    'savings.on.this_month',
                    '+{amount} uku kwezi',
                    '+{amount} this month',
                    '+{amount} ce mois-ci',
                    {'amount': _rwf(d.thisMonth)},
                  ),
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    color: _mint,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    fontFeatures: _tabular,
                  ),
                ),
              ],
              if (d.nextGoal != null) ...[
                const SizedBox(height: 18),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: SizedBox(
                    height: 8,
                    child: Stack(
                      children: [
                        Container(color: const Color(0x1FFFFFFF)),
                        FractionallySizedBox(
                          widthFactor: math.max(0.03, d.progress),
                          child: Container(color: _mint),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _say(
                    'savings.on.goal',
                    'Intego ikurikira: {amount}',
                    'Next goal: {amount}',
                    'Prochain objectif : {amount}',
                    {'amount': _rwf(d.nextGoal!)},
                  ),
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    color: _onCardSoft,
                    fontSize: 14.5,
                    fontFeatures: _tabular,
                  ),
                ),
              ],
            ],
          ),
        ),

        // ── 2. What is kept, Change and Pause
        _WhiteCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _say(
                  'savings.on.keeping',
                  'Tubika {amount} kuri buri 1,000 RWF',
                  'We keep {amount} from every 1,000 RWF',
                  'On garde {amount} sur chaque 1 000 RWF',
                  {'amount': _rwf(_kept(1000, d.rate))},
                ),
                style: const TextStyle(
                  fontFamily: 'gilroy',
                  color: _ink,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  height: 1.3,
                  fontFeatures: _tabular,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _say(
                  'savings.on.when',
                  'Igihe cyose {first} aguze ikintu ku ishuri.',
                  'Each time {first} buys something at school.',
                  'Chaque fois que {first} achète à l\'école.',
                  {'first': first},
                ),
                style: const TextStyle(
                  fontFamily: 'gilroy',
                  color: _soft,
                  fontSize: 15.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 54,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: _blue,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: _busy ? null : _change,
                        child: Text(
                          _say(
                            'savings.on.change',
                            'Hindura',
                            'Change',
                            'Modifier',
                          ),
                          style: const TextStyle(
                            fontFamily: 'gilroy',
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 54,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _ink,
                          side: const BorderSide(
                            color: Color(0xFFD5DAE8),
                            width: 1.5,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: _busy ? null : _pause,
                        child: _busy
                            ? const CupertinoActivityIndicator(color: _ink)
                            : Text(
                                _say(
                                  'savings.on.pause',
                                  'Hagarika',
                                  'Pause',
                                  'Pause',
                                ),
                                style: const TextStyle(
                                  fontFamily: 'gilroy',
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // ── 3. The latest savings
        _WhiteCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _say('savings.on.latest', 'Ibiheruka', 'Latest', 'Derniers'),
                style: const TextStyle(
                  fontFamily: 'gilroy',
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              if (events.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    _say(
                      'savings.on.empty',
                      'Nta biraziganywa. Bizatangira {first} naguraho ikintu.',
                      'Nothing saved yet. It starts with {first}\'s next purchase.',
                      'Rien encore. Cela commence au prochain achat de {first}.',
                      {'first': first},
                    ),
                    style: const TextStyle(
                      fontFamily: 'gilroy',
                      color: _soft,
                      fontSize: 15.5,
                      height: 1.4,
                    ),
                  ),
                )
              else
                for (var i = 0; i < events.length; i++)
                  _EventRow(e: events[i], last: i == events.length - 1),
            ],
          ),
        ),
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.e, required this.last});
  final Map e;
  final bool last;

  String _when(String iso) {
    final t = DateTime.tryParse(iso)?.toLocal();
    if (t == null) return '';
    final now = DateTime.now();
    final days = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(t.year, t.month, t.day)).inDays;
    if (days == 0)
      return _say('savings.on.today', 'Uyu munsi', 'Today', 'Aujourd\'hui');
    if (days == 1)
      return _say('savings.on.yesterday', 'Ejo', 'Yesterday', 'Hier');
    return DateFormat('d MMM').format(t);
  }

  @override
  Widget build(BuildContext context) {
    final released = e['kind'] == 'released';
    final amount = (e['amount'] as num?)?.toDouble() ?? 0;
    final where = '${e['merchant'] ?? ''}'.trim();
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: _line)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: released
                  ? const Color(0xFFF0F2F8)
                  : const Color(0xFFE7F7F0),
              shape: BoxShape.circle,
            ),
            child: Icon(
              released
                  ? CupertinoIcons.arrow_turn_up_left
                  : CupertinoIcons.plus,
              color: released ? _soft : _green,
              size: 19,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  released
                      ? _say(
                          'savings.on.released',
                          'Byasubijwe ku ikarita',
                          'Given back to the card',
                          'Rendu à la carte',
                        )
                      : (where.isEmpty
                            ? _say(
                                'savings.on.purchase',
                                'Ku kugura',
                                'From a purchase',
                                'Sur un achat',
                              )
                            : where),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    color: _ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _when('${e['at'] ?? ''}'),
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    color: _soft,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '${released ? '−' : '+'}${_rwf(amount)}',
            style: TextStyle(
              fontFamily: 'gilroy',
              color: released ? _soft : _green,
              fontSize: 16,
              fontWeight: FontWeight.w800,
              fontFeatures: _tabular,
            ),
          ),
        ],
      ),
    );
  }
}
