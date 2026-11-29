import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaascan/components/soma_robot.dart';
import 'package:kaascan/dashboard/home.dart' show DashboardNav;
import 'package:kaascan/provider/values_provider.dart';
import 'package:kaascan/screens/personal_home.dart';
import 'package:kaascan/services/language_service.dart';

/// Which side of Somakadi the parent uses: their children's school cards, or
/// their own wallet at markets and expos. Shown when the app starts.
enum SomakadiMode { students, personal }

const _modeKey = 'somakadi_mode';

String _t(String rw, String en, String fr) => switch (languageService.currentLanguageCode) {
      'rw' => rw,
      'fr' => fr,
      _ => en,
    };

/// Opens [mode], replacing everything behind it.
void openMode(BuildContext context, SomakadiMode mode) {
  SharedPreferences.getInstance().then((p) => p.setString(_modeKey, mode.name));
  Navigator.of(context).pushAndRemoveUntil(
    PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 380),
      pageBuilder: (_, __, ___) => mode == SomakadiMode.students
          ? ChangeNotifierProvider<ValuesProvider>(create: (_) => ValuesProvider(), child: DashboardNav())
          : const PersonalHome(),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: Curves.easeOut), child: child),
    ),
    (_) => false,
  );
}

/// Goes back to the choice (the "switch" buttons in each mode).
void openModeChooser(BuildContext context) {
  Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const ModeChooserScreen()), (_) => false);
}

class ModeChooserScreen extends StatefulWidget {
  const ModeChooserScreen({super.key});

  @override
  State<ModeChooserScreen> createState() => _ModeChooserScreenState();
}

class _ModeChooserScreenState extends State<ModeChooserScreen> {
  SomakadiMode? _last;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final v = p.getString(_modeKey);
      if (mounted && v != null) setState(() => _last = SomakadiMode.values.where((m) => m.name == v).firstOrNull);
    });
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F5FB),
        body: Padding(
          padding: EdgeInsets.fromLTRB(20, top + 18, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _t('Muraho!', 'Hello!', 'Bonjour !'),
                style: const TextStyle(fontFamily: 'gilroy', fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF6B7090)),
              ),
              const SizedBox(height: 4),
              Text(
                _t('Ukoresha Somakadi gute uyu munsi?', 'How will you use Somakadi today?', 'Comment utiliser Somakadi aujourd’hui ?'),
                style: const TextStyle(fontFamily: 'gilroy', fontSize: 26, fontWeight: FontWeight.w800, color: Color(0xFF11142D), height: 1.15, letterSpacing: -0.4),
              ),
              const SizedBox(height: 22),
              Expanded(
                child: _ModeCard(
                  key: const ValueKey('mode-students'),
                  colors: const [Color(0xFF2B4BFF), Color(0xFF0022FF), Color(0xFF0019CD)],
                  robot: SomaRobotColor.orange,
                  doodles: const [
                    Icons.menu_book_rounded, Icons.edit_rounded, Icons.school_rounded, Icons.backpack_rounded,
                    Icons.calculate_rounded, Icons.science_rounded, Icons.lightbulb_outline_rounded, Icons.sports_soccer_rounded,
                  ],
                  eyebrow: _t('Ku bana banjye', 'For my children', 'Pour mes enfants'),
                  title: _t('Ikarita y\'ishuri', 'School card', 'Carte scolaire'),
                  points: [
                    _t('Ohereza amafaranga', 'Send money', 'Envoyer de l’argent'),
                    _t('Ubwizigame', 'Savings', 'Épargne'),
                    _t('Ubutumwa', 'Messages', 'Messages'),
                  ],
                  lastUsed: _last == SomakadiMode.students,
                  lastLabel: _t('Wakoresheje ubushize', 'Last used', 'Utilisé la dernière fois'),
                  onTap: () => openMode(context, SomakadiMode.students),
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: _ModeCard(
                  key: const ValueKey('mode-personal'),
                  colors: const [Color(0xFF8B5CF6), Color(0xFF6D28D9), Color(0xFF4C1D95)],
                  robot: SomaRobotColor.yellow,
                  doodles: const [
                    Icons.shopping_bag_rounded, Icons.storefront_rounded, Icons.qr_code_2_rounded, Icons.local_cafe_rounded,
                    Icons.receipt_long_rounded, Icons.festival_rounded, Icons.local_florist_rounded, Icons.payments_rounded,
                  ],
                  eyebrow: _t('Kuri njye', 'For me', 'Pour moi'),
                  title: _t('Kwishyura ku isoko', 'Pay at markets', 'Payer au marché'),
                  points: [
                    _t('Sikana kode', 'Scan the QR', 'Scanner le QR'),
                    _t('Amasoko', 'Markets', 'Marchés'),
                    _t('Imurikagurisha', 'Expos', 'Salons'),
                  ],
                  lastUsed: _last == SomakadiMode.personal,
                  lastLabel: _t('Wakoresheje ubushize', 'Last used', 'Utilisé la dernière fois'),
                  onTap: () => openMode(context, SomakadiMode.personal),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeCard extends StatefulWidget {
  const _ModeCard({
    super.key,
    required this.colors,
    required this.robot,
    required this.doodles,
    required this.eyebrow,
    required this.title,
    required this.points,
    required this.lastUsed,
    required this.lastLabel,
    required this.onTap,
  });

  final List<Color> colors;
  final SomaRobotColor robot;
  final List<IconData> doodles;
  final String eyebrow, title, lastLabel;
  final List<String> points;
  final bool lastUsed;
  final VoidCallback onTap;

  @override
  State<_ModeCard> createState() => _ModeCardState();
}

class _ModeCardState extends State<_ModeCard> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${widget.eyebrow}: ${widget.title}',
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: AnimatedScale(
          duration: const Duration(milliseconds: 140),
          scale: _down ? 0.98 : 1,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(32),
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: widget.colors),
              boxShadow: [BoxShadow(color: widget.colors[2].withValues(alpha: 0.18), blurRadius: 28, spreadRadius: -6, offset: const Offset(0, 10))],
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                final robot = (box.maxHeight * 1.05).clamp(150.0, 300.0);
                return Stack(
                  children: [
                    Positioned.fill(child: CustomPaint(painter: _DoodlePainter(widget.doodles))),
                    // Soma, peeking in from the right in this mode's colour.
                    Positioned(
                      right: -robot * 0.18,
                      bottom: -robot * 0.16,
                      width: robot,
                      height: robot,
                      child: SomaRobot(size: robot, color: widget.robot, mood: SomaMood.idle),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                widget.eyebrow.toUpperCase(),
                                style: TextStyle(fontFamily: 'gilroy', fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.2,
                                    color: Colors.white.withValues(alpha: 0.8)),
                              ),
                              if (widget.lastUsed) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(999)),
                                  child: Text(widget.lastLabel,
                                      style: const TextStyle(fontFamily: 'gilroy', fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          SizedBox(
                            width: box.maxWidth * 0.62,
                            child: Text(widget.title,
                                style: const TextStyle(fontFamily: 'gilroy', fontSize: 27, fontWeight: FontWeight.w800, color: Colors.white, height: 1.08, letterSpacing: -0.4)),
                          ),
                          const Spacer(),
                          // Chips stay left of Soma.
                          SizedBox(
                            width: box.maxWidth * 0.58,
                            child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final p in widget.points)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
                                  child: Text(p, style: const TextStyle(fontFamily: 'gilroy', fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.white)),
                                ),
                            ],
                          ),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            width: 46,
                            height: 46,
                            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                            child: Icon(CupertinoIcons.arrow_right, color: widget.colors[1], size: 22),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// A faint grid of tilted icons, like the app's chat doodles.
class _DoodlePainter extends CustomPainter {
  _DoodlePainter(this.icons);
  final List<IconData> icons;

  @override
  void paint(Canvas canvas, Size size) {
    const step = 58.0;
    var i = 0;
    for (var y = 12.0; y < size.height; y += step) {
      for (var x = (y ~/ step).isOdd ? 34.0 : 8.0; x < size.width; x += step) {
        final icon = icons[i++ % icons.length];
        final tp = TextPainter(
          text: TextSpan(
            text: String.fromCharCode(icon.codePoint),
            style: TextStyle(fontSize: 22, fontFamily: icon.fontFamily, package: icon.fontPackage, color: Colors.white.withValues(alpha: 0.09)),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        canvas.save();
        canvas.translate(x + 11, y + 11);
        canvas.rotate(((i % 5) - 2) * 0.16);
        tp.paint(canvas, const Offset(-11, -11));
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_DoodlePainter old) => old.icons != icons;
}
