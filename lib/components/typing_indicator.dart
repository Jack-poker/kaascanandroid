import 'package:kaascan/services/language_service.dart';
import 'package:kaascan/components/wa_bubble.dart';
import 'package:kaascan/components/soma_robot.dart';
import 'dart:async';
import 'package:flutter/material.dart';

/// Smart thinking indicator with rotating status phrases (app language) and
/// animated dots. Cycles through contextual status messages so the
/// user stays engaged while Soma AI prepares a response.
class TypingIndicator extends StatefulWidget {
  final String? avatarUrl;
  final String? senderName;

  /// Optional status lines. Defaults to modern lines in the app's language.
  final List<String>? phrases;

  /// The robot's face while it thinks — playful by default.
  final SomaMood mood;

  const TypingIndicator({
    super.key,
    this.avatarUrl,
    this.senderName,
    this.phrases,
    this.mood = SomaMood.thinking,
  });

  @override
  State<TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<TypingIndicator>
    with SingleTickerProviderStateMixin {
  // ── dot animation ──────────────────────────────────────────────────────────
  late AnimationController _dotController;
  late List<Animation<double>> _dotAnimations;

  // ── phrase rotation ────────────────────────────────────────────────────────
  // Short, modern status lines, in the app's language.
  static const _byLang = {
    'en': [
      'Thinking…',
      'Reasoning…',
      'Reading your children\'s cards…',
      'Connecting the dots…',
      'Crunching the numbers…',
      'Double-checking…',
      'Polishing the answer…',
    ],
    'rw': [
      'Ndatekereza…',
      'Ndasesengura…',
      'Ndareba amakarita y\'abana…',
      'Ndahuza amakuru…',
      'Ndabara imibare…',
      'Ndongera kugenzura…',
      'Ndanoza igisubizo…',
    ],
    'fr': [
      'Réflexion…',
      'Analyse en cours…',
      'Je lis les cartes des enfants…',
      'Je relie les points…',
      'Calculs en cours…',
      'Je vérifie…',
      'Je peaufine la réponse…',
    ],
  };

  static List<String> get _phrases => _byLang[languageService.currentLanguageCode] ?? _byLang['en']!;

  int _phraseIndex = 0;
  double _phraseOpacity = 1.0;
  Timer? _phraseTimer;

  @override
  void initState() {
    super.initState();

    // Dots bounce animation
    _dotController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _dotAnimations = List.generate(3, (i) {
      return Tween<double>(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(
          parent: _dotController,
          curve: Interval(
            i * 0.15,
            0.4 + i * 0.15,
            curve: Curves.easeInOutSine,
          ),
        ),
      );
    });

    // Phrase cycling — fade out → swap text → fade in every 2.4 s
    _phraseTimer = Timer.periodic(const Duration(milliseconds: 2400), (_) {
      if (!mounted) return;
      setState(() => _phraseOpacity = 0.0);
      Future.delayed(const Duration(milliseconds: 280), () {
        if (!mounted) return;
        final count = widget.phrases?.length ?? _phrases.length;
        if (count == 0) return;
        setState(() {
          _phraseIndex = (_phraseIndex + 1) % count;
          _phraseOpacity = 1.0;
        });
      });
    });
  }

  @override
  void dispose() {
    _dotController.dispose();
    _phraseTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final phrases = widget.phrases ?? _phrases;
    final index = phrases.isEmpty ? 0 : _phraseIndex % phrases.length;
    return Padding(
      padding: const EdgeInsets.only(left: 4, right: 48, top: 4, bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SomaAvatar(mood: widget.mood),

          const SizedBox(width: 12),

          // ── thinking bubble: WhatsApp style, in Soma's bubble colour ──────
          Flexible(
            child: ValueListenableBuilder<SomaBubbleColor>(
              valueListenable: SomaRobotTheme.bubble,
              builder: (context, bubble, child) => WaBubble(
                color: bubble.color,
                outgoing: false,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: child!,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Rotating phrase
                  AnimatedOpacity(
                    opacity: _phraseOpacity,
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeInOut,
                    child: Text(
                      phrases.isEmpty ? '' : phrases[index],
                      style: const TextStyle(
                        color: Colors.white,
                        fontFamily: 'minigap',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Bouncing dots
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(3, _buildDot),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDot(int index) {
    return AnimatedBuilder(
      animation: _dotAnimations[index],
      builder: (context, _) {
        final v = _dotAnimations[index].value;
        return Padding(
          padding: const EdgeInsets.only(right: 5),
          child: Transform.translate(
            offset: Offset(0, -5 * v),
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.45 + 0.55 * v),
              ),
            ),
          ),
        );
      },
    );
  }
}
