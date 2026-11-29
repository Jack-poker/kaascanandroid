import 'package:flutter/material.dart';

/// WhatsApp-style chat pieces shared by Soma's chat, the report team and
/// the children's messages: a bubble with a tail on its first corner, the
/// time with read ticks, a pop-in for new messages, and a centred day pill.

/// WhatsApp's "read" blue.
const kWaTick = Color(0xFF53BDEB);

String waTime(DateTime d) {
  final l = d.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

/// A bubble with its tail: on the right for what the parent sent
/// ([outgoing]), on the left for what they received. [tail] is false for
/// the second and later bubbles in a row from the same side.
class WaBubble extends StatelessWidget {
  const WaBubble({
    super.key,
    required this.color,
    required this.outgoing,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(12, 8, 10, 6),
    this.tail = true,
  });

  final Color color;
  final bool outgoing;
  final Widget child;
  final EdgeInsets padding;
  final bool tail;

  @override
  Widget build(BuildContext context) {
    const r = Radius.circular(14);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          padding: padding,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.only(
              topLeft: outgoing || !tail ? r : Radius.zero,
              topRight: outgoing && tail ? Radius.zero : r,
              bottomLeft: r,
              bottomRight: r,
            ),
            boxShadow: const [
              BoxShadow(color: Color(0x22000000), blurRadius: 2, offset: Offset(0, 1)),
            ],
          ),
          child: child,
        ),
        if (tail)
          Positioned(
            top: 0,
            left: outgoing ? null : -8,
            right: outgoing ? -8 : null,
            child: CustomPaint(
              size: const Size(8, 11),
              painter: _TailPainter(color, right: outgoing),
            ),
          ),
      ],
    );
  }
}

class _TailPainter extends CustomPainter {
  _TailPainter(this.color, {required this.right});
  final Color color;
  final bool right;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = right
        ? (Path()
          ..moveTo(0, 0)
          ..lineTo(w - 2, 0)
          ..quadraticBezierTo(w, 0, w - 1.5, 2)
          ..lineTo(0, h)
          ..close())
        : (Path()
          ..moveTo(w, 0)
          ..lineTo(2, 0)
          ..quadraticBezierTo(0, 0, 1.5, 2)
          ..lineTo(w, h)
          ..close());
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TailPainter o) => o.color != color || o.right != right;
}

/// "08:24 ✓✓" in the bubble's corner. Ticks only on what the parent sent.
class WaMeta extends StatelessWidget {
  const WaMeta({super.key, required this.time, required this.color, this.ticks = false});

  final DateTime time;
  final Color color;
  final bool ticks;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(waTime(time), style: TextStyle(fontFamily: 'gilroy', fontSize: 11, color: color)),
        if (ticks) ...[
          const SizedBox(width: 3),
          const Icon(Icons.done_all_rounded, size: 15, color: kWaTick),
        ],
      ],
    );
  }
}

/// A message arriving: a quick scale from its own side, like WhatsApp.
/// [animate] false shows it straight away (old messages, reopened chats).
class WaPopIn extends StatelessWidget {
  const WaPopIn({super.key, required this.child, required this.fromRight, this.animate = true});

  final Widget child;
  final bool fromRight;
  final bool animate;

  /// True for a message made in the last few seconds (worth animating).
  static bool isFresh(DateTime at) => DateTime.now().difference(at).inSeconds.abs() < 4;

  @override
  Widget build(BuildContext context) {
    if (!animate) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutBack,
      child: child,
      builder: (_, v, child) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.scale(
          scale: 0.82 + 0.18 * v,
          alignment: fromRight ? Alignment.topRight : Alignment.topLeft,
          child: child,
        ),
      ),
    );
  }
}

/// The centred day/section pill ("Today", "Waiting for you").
class WaDayPill extends StatelessWidget {
  const WaDayPill(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 2, offset: Offset(0, 1))],
        ),
        child: Text(
          text,
          style: const TextStyle(fontFamily: 'gilroy', fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF54656F)),
        ),
      ),
    );
  }
}
