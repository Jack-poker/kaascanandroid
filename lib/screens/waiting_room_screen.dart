import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:kaascan/components/soma_chat_background.dart';
import 'package:kaascan/components/soma_robot.dart';
import 'package:kaascan/services/language_service.dart';
import 'package:kaascan/services/waiting_room.dart';

String _t(String key, String fallback, [Map<String, String>? params]) => languageService.t(key, fallback: fallback, params: params);

/// Shown over the app while the parent waits for a room: their place in line,
/// about how long, and Soma keeping them company. It lets them in by itself.
class WaitingRoomScreen extends StatelessWidget {
  const WaitingRoomScreen({super.key, required this.state});
  final QueueState state;

  String _eta(int s) {
    if (s < 60) return _t('queue.eta_seconds', 'about {n} seconds', {'n': '${(s / 5).ceil() * 5}'});
    final m = (s / 60).ceil();
    return m == 1 ? _t('queue.eta_minute', 'about a minute') : _t('queue.eta_minutes', 'about {n} minutes', {'n': '$m'});
  }

  @override
  Widget build(BuildContext context) {
    final blocked = state.blocked;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(
        color: const Color(0xFF0022FF),
        child: SomaChatBackground(
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                children: [
                  const Spacer(flex: 2),
                  SizedBox(
                    height: 170,
                    child: OverflowBox(maxHeight: 230, maxWidth: 230, child: SomaRobot(size: 230, mood: blocked ? SomaMood.idle : SomaMood.jump)),
                  ),
                  const SizedBox(height: 18),
                  if (blocked) ...[
                    Text(_t('queue.blocked_title', "We can't let this network in"),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontFamily: 'gilroy', color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800, height: 1.2)),
                    const SizedBox(height: 10),
                    Text(_t('queue.blocked_sub', 'Try again on mobile data or another Wi-Fi. If it keeps happening, call us on +250 787 619 387.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontFamily: 'gilroy', color: Colors.white.withValues(alpha: 0.85), fontSize: 16, height: 1.45)),
                  ] else ...[
                    Text(_t('queue.title', "You're in line"),
                        style: TextStyle(fontFamily: 'gilroy', color: Colors.white.withValues(alpha: 0.85), fontSize: 18, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: state.position.toDouble()),
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, __) => Text('#${v.round()}',
                          style: const TextStyle(fontFamily: 'gilroy', color: Colors.white, fontSize: 84, fontWeight: FontWeight.w800, height: 1, letterSpacing: -2,
                              fontFeatures: [FontFeature.tabularFigures()])),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      state.position <= 1
                          ? _t('queue.next', "You're next")
                          : _t('queue.ahead', '{n} people ahead of you', {'n': '${state.position - 1}'}),
                      style: const TextStyle(fontFamily: 'gilroy', color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 22),
                    _Progress(position: state.position, total: state.totalWaiting),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(CupertinoIcons.clock, color: Colors.white70, size: 17),
                        const SizedBox(width: 6),
                        Text(_eta(state.etaSeconds),
                            style: TextStyle(fontFamily: 'gilroy', color: Colors.white.withValues(alpha: 0.9), fontSize: 15.5)),
                      ],
                    ),
                  ],
                  const Spacer(flex: 3),
                  if (!blocked)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(18)),
                      child: Row(
                        children: [
                          const Icon(CupertinoIcons.lock_shield_fill, color: Colors.white, size: 22),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _t('queue.note', "Many parents are using Somakadi right now. Keep the app open: we'll let you in automatically, and your money is safe."),
                              style: const TextStyle(fontFamily: 'gilroy', color: Colors.white, fontSize: 14, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 22),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How far along the line: fills as the parent moves to the front.
class _Progress extends StatelessWidget {
  const _Progress({required this.position, required this.total});
  final int position;
  final int total;

  @override
  Widget build(BuildContext context) {
    final done = total <= 1 ? 0.92 : (1 - (position - 1) / total).clamp(0.06, 0.96);
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: 10,
        child: Stack(
          children: [
            Container(color: Colors.white.withValues(alpha: 0.18)),
            TweenAnimationBuilder<double>(
              tween: Tween(end: done.toDouble()),
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => FractionallySizedBox(widthFactor: v, child: Container(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}
