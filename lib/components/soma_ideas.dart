import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:kaascan/services/language_service.dart';

/// Suggested questions, kept out of the way: a small glowing "Ideas" pill
/// with a count. Tapping it unfolds the questions; picking one asks it.
class SomaIdeas extends StatefulWidget {
  const SomaIdeas({super.key, required this.ideas, required this.onPick, this.highlight = const {}});

  /// The questions as shown to the parent.
  final List<String> ideas;
  final ValueChanged<int> onPick;

  /// Indexes drawn solid white (the "primary" suggestion).
  final Set<int> highlight;

  @override
  State<SomaIdeas> createState() => _SomaIdeasState();
}

class _SomaIdeasState extends State<SomaIdeas> {
  bool _open = false;

  String get _label => switch (languageService.currentLanguageCode) {
        'rw' => 'Ibitekerezo',
        'fr' => 'Idées',
        _ => 'Ideas',
      };

  void _toggle() {
    HapticFeedback.selectionClick();
    setState(() => _open = !_open);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.ideas.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomLeft,
          child: !_open
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < widget.ideas.length; i++)
                        TweenAnimationBuilder<double>(
                          key: ValueKey('idea-$i-${widget.ideas[i]}'),
                          tween: Tween(begin: 0, end: 1),
                          duration: Duration(milliseconds: 260 + 70 * i),
                          curve: Curves.easeOutBack,
                          builder: (_, v, child) => Opacity(
                            opacity: v.clamp(0.0, 1.0),
                            child: Transform.scale(scale: 0.85 + 0.15 * v, alignment: Alignment.bottomLeft, child: child),
                          ),
                          child: _IdeaChip(
                            label: widget.ideas[i],
                            primary: widget.highlight.contains(i),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _open = false);
                              widget.onPick(i);
                            },
                          ),
                        ),
                    ],
                  ),
                ),
        ),
        _Trigger(label: _label, count: widget.ideas.length, open: _open, onTap: _toggle),
      ],
    );
  }
}

/// The pill: a bulb that glows softly, "Ideas", and how many.
class _Trigger extends StatefulWidget {
  const _Trigger({required this.label, required this.count, required this.open, required this.onTap});
  final String label;
  final int count;
  final bool open;
  final VoidCallback onTap;

  @override
  State<_Trigger> createState() => _TriggerState();
}

class _TriggerState extends State<_Trigger> with SingleTickerProviderStateMixin {
  // Glows a few times when it appears, then rests (no endless animation).
  late final AnimationController _glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
    ..repeat(reverse: true);

  Timer? _rest;

  @override
  void initState() {
    super.initState();
    _rest = Timer(const Duration(milliseconds: 4200), () {
      if (mounted) _glow.animateTo(0, duration: const Duration(milliseconds: 400));
    });
  }

  @override
  void dispose() {
    _rest?.cancel();
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${widget.label}: ${widget.count}',
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _glow,
          builder: (_, child) => Container(
            padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: widget.open ? 0.95 : 0.16),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
              boxShadow: [
                BoxShadow(color: const Color(0xFFFACC15).withValues(alpha: 0.45 * _glow.value), blurRadius: 14, spreadRadius: 1),
              ],
            ),
            child: child,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.open ? Icons.close_rounded : Icons.lightbulb_rounded,
                  size: 16, color: widget.open ? const Color(0xFF14172B) : const Color(0xFFFACC15)),
              const SizedBox(width: 5),
              Text(widget.label,
                  style: TextStyle(
                      fontFamily: 'gilroy',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: widget.open ? const Color(0xFF14172B) : Colors.white)),
              if (!widget.open) ...[
                const SizedBox(width: 6),
                Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  height: 18,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(color: const Color(0xFFFACC15), borderRadius: BorderRadius.circular(9)),
                  child: Text('${widget.count}',
                      style: const TextStyle(fontFamily: 'gilroy', fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF14172B))),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _IdeaChip extends StatelessWidget {
  const _IdeaChip({required this.label, required this.primary, required this.onTap});
  final String label;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: primary ? Colors.white : Colors.white.withValues(alpha: 0.16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(100),
        side: BorderSide(color: Colors.white.withValues(alpha: primary ? 1 : 0.55), width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Text(
            label,
            style: TextStyle(
              color: primary ? const Color(0xFF14172B) : Colors.white,
              fontFamily: 'gilroy',
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
          ),
        ),
      ),
    );
  }
}
