import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kaascan/components/agentic_ui.dart';
import 'package:kaascan/Api/config.dart' show floatingSomaRobot;
import 'package:kaascan/services/soma_audio.dart';
import 'package:lottie/lottie.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaascan/components/soma_chat_background.dart';
import 'package:kaascan/provider/values_provider.dart';

/// Gestures baked into assets/animations/soma_robot.json as markers.
enum SomaMood { idle, thinking, yes, no, alert, jump }

/// The original Soma AI orange (the first chat background).
const Color somaBrandOrange = Color(0xFFFF3C00);

/// Colour themes for the robot. The body gradient runs light to dark.
enum SomaRobotColor {
  orange('Orange', [Color(0xFFFF6A33), somaBrandOrange, Color(0xFFCC3000)],
      somaBrandOrange, Colors.white),
  green('Green', [Color(0xFF22C55E), Color(0xFF16A34A), Color(0xFF0F7A37)],
      Color(0xFF1DB954), Colors.white),
  purple('Purple', [Color(0xFF8B5CF6), Color(0xFF7C3AED), Color(0xFF5B21B6)],
      Color(0xFF7C3AED), Colors.white),
  // White eyes vanish on yellow, so its face is dark.
  yellow('Yellow', [Color(0xFFFDE047), Color(0xFFFACC15), Color(0xFFEAB308)],
      Color(0xFFFACC15), Color(0xFF11142D)),
  black('Black', [Color(0xFF3A3A40), Color(0xFF1F1F24), Color(0xFF0A0A0C)],
      Color(0xFF18181B), Colors.white);

  const SomaRobotColor(this.label, this.body, this.inner, this.face);

  final String label;
  final List<Color> body;
  final Color inner;
  final Color face;
}

/// Colours for Soma's chat bubble; all carry white text, so no yellow.
enum SomaBubbleColor {
  orange('Orange', somaBrandOrange),
  blue('Blue', Color(0xFF0019CD)),
  green('Green', Color(0xFF15803D)),
  purple('Purple', Color(0xFF6D28D9)),
  black('Black', Color(0xFF1F1F24));

  const SomaBubbleColor(this.label, this.color);

  final String label;
  final Color color;
}

/// Chat screen backgrounds; all dark enough for the white title and doodles.
enum SomaBackgroundColor {
  blue('Blue', Color(0xFF0022FF)),
  orange('Orange', somaBrandOrange),
  green('Green', Color(0xFF0B6B3A)),
  purple('Purple', Color(0xFF4C1D95)),
  black('Black', Color(0xFF111114)),
  /// Any colour the parent mixes with the sliders in Personalise Soma.
  custom('Mine', Color(0xFF0022FF));

  const SomaBackgroundColor(this.label, this.base);

  final String label;
  final Color base;

  Color get color =>
      this == custom ? SomaRobotTheme.customColor.value : base;
}

/// A [ValueNotifier] that can also tell listeners "the same value changed"
/// (the custom colour was adjusted while "Mine" stays selected).
class _PokeNotifier<T> extends ValueNotifier<T> {
  _PokeNotifier(super.value);
  void poke() => notifyListeners();
}

/// Turns a hue (0–360) and depth (0 light – 1 deep) into a background that
/// stays dark enough for white text and doodles.
Color somaMixColor(double hue, double depth) => HSLColor.fromAHSL(
        1, hue % 360, 0.62 + 0.3 * (1 - depth), 0.44 - 0.3 * depth)
    .toColor();

/// The chat box and the bottom menu share this colour. "Classic" keeps the
/// white chat box and a soft tint of the background on the menu.
enum SomaBarColor {
  classic('Classic', null),
  white('White', Color(0xFFFFFFFF)),
  sky('Sky', Color(0xFFDCE6FF)),
  peach('Peach', Color(0xFFFFE4D1)),
  mint('Mint', Color(0xFFD5F3E3)),
  night('Night', Color(0xFF1E1F27));

  const SomaBarColor(this.label, this.color);

  final String label;
  final Color? color;
}

/// How Soma's answer cards look (balances, children, transactions, top-ups…).
/// [dark] styles carry white text.
enum SomaCardStyle {
  classic('Classic', false),
  dotted('Dotted', false),
  doodles('Doodles', false),
  soft('Soft', false),
  glass('Glass', true),
  midnight('Midnight', true),
  aurora('Aurora', true);

  const SomaCardStyle(this.label, this.dark);

  final String label;
  final bool dark;
}

/// The colour of amounts, buttons and highlights inside the answer cards.
/// "App" follows the background picked above.
enum SomaCardAccent {
  app('App', null),
  orange('Orange', somaBrandOrange),
  green('Green', Color(0xFF0E9F6E)),
  purple('Purple', Color(0xFF7C3AED)),
  pink('Pink', Color(0xFFE11D74)),
  gold('Gold', Color(0xFFD99A00)),
  /// Any colour the parent mixes with the three sliders.
  custom('Mine', null);

  const SomaCardAccent(this.label, this.base);

  final String label;
  final Color? base;

  Color get color => this == custom
      ? SomaRobotTheme.customAccent.value
      : base ?? SomaRobotTheme.background.value.color;
}

/// WhatsApp-style doodle sets drawn faintly behind the chat.
enum SomaDoodle {
  none('None', []),
  school('School', [
    Icons.menu_book_rounded,
    Icons.edit_rounded,
    Icons.school_rounded,
    Icons.backpack_rounded,
    Icons.calculate_rounded,
    Icons.science_rounded,
    Icons.sports_soccer_rounded,
    Icons.lightbulb_outline_rounded,
  ]),
  money('Money', [
    Icons.savings_rounded,
    Icons.payments_rounded,
    Icons.account_balance_wallet_rounded,
    Icons.monetization_on_outlined,
    Icons.credit_card_rounded,
    Icons.trending_up_rounded,
    Icons.receipt_long_rounded,
    Icons.phone_android_rounded,
  ]),
  fun('Fun', [
    Icons.star_rounded,
    Icons.favorite_rounded,
    Icons.emoji_emotions_outlined,
    Icons.rocket_launch_rounded,
    Icons.music_note_rounded,
    Icons.cake_rounded,
    Icons.wb_sunny_outlined,
    Icons.pets_rounded,
  ]),
  mixed('Mixed', [
    Icons.menu_book_rounded,
    Icons.savings_rounded,
    Icons.star_rounded,
    Icons.edit_rounded,
    Icons.favorite_rounded,
    Icons.school_rounded,
    Icons.payments_rounded,
    Icons.emoji_emotions_outlined,
    Icons.backpack_rounded,
    Icons.rocket_launch_rounded,
  ]);

  const SomaDoodle(this.label, this.icons);

  final String label;
  final List<IconData> icons;
}

/// The app colour: the background the parent picked in "Personalise Soma".
/// Screens, the bottom bar and the Personal mode all follow it.
Color get somaAppColor => SomaRobotTheme.background.value.color;

/// A deeper shade of [somaAppColor] for gradients and pressed states.
Color get somaAppColorDeep {
  final h = HSLColor.fromColor(somaAppColor);
  return h.withLightness((h.lightness - 0.12).clamp(0.0, 1.0)).toColor();
}

/// A lighter shade of [somaAppColor] for gradients.
Color get somaAppColorLight {
  final h = HSLColor.fromColor(somaAppColor);
  return h.withLightness((h.lightness + 0.1).clamp(0.0, 1.0)).toColor();
}

/// The bottom menu's colour for [background] and [bar].
Color somaNavSurfaceFor(SomaBackgroundColor background, SomaBarColor bar) =>
    bar.color ?? Color.lerp(background.color, Colors.white, 0.75)!;

/// The chat box's colour for [bar].
Color somaInputSurfaceFor(SomaBarColor bar) => bar.color ?? Colors.white;

/// Text colour that reads on [surface].
Color somaInkOn(Color surface) => surface.computeLuminance() < 0.3
    ? Colors.white
    : const Color(0xFF11142D);

Color get somaNavSurface => somaNavSurfaceFor(
    SomaRobotTheme.background.value, SomaRobotTheme.bar.value);
Color get somaInputSurface => somaInputSurfaceFor(SomaRobotTheme.bar.value);

/// The send arrow from assets/send.png, painted in [color].
class SomaSendIcon extends StatelessWidget {
  const SomaSendIcon({super.key, this.color = Colors.white, this.size = 22});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/send_icon.png',
        width: size,
        height: size,
        color: color,
        colorBlendMode: BlendMode.srcIn,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
      );
}

/// The parent's chat look (robot, bubble, background, doodles), shared
/// app-wide and remembered between sessions.
class SomaRobotTheme {
  SomaRobotTheme._();

  static final ValueNotifier<SomaRobotColor> color =
      ValueNotifier(SomaRobotColor.orange);
  static final ValueNotifier<SomaBubbleColor> bubble =
      ValueNotifier(SomaBubbleColor.orange);
  static final _PokeNotifier<SomaBackgroundColor> background =
      _PokeNotifier(SomaBackgroundColor.blue);

  /// The "Mine" colour, as a hue and depth so the sliders can come back to it.
  static final ValueNotifier<Color> customColor =
      ValueNotifier(somaMixColor(200, 0.3));
  static double customHue = 200;
  static double customDepth = 0.3;
  static final ValueNotifier<SomaDoodle> doodle =
      ValueNotifier(SomaDoodle.school);
  static final ValueNotifier<SomaBarColor> bar =
      ValueNotifier(SomaBarColor.classic);
  static final ValueNotifier<SomaCardStyle> cardStyle =
      ValueNotifier(SomaCardStyle.classic);
  static final ValueNotifier<SomaCardAccent> cardAccent =
      ValueNotifier(SomaCardAccent.app);

  /// The "Mine" card accent: colour (hue), strength (saturation) and brightness.
  static double accentHue = 330, accentStrength = 0.8, accentBrightness = 0.5;
  static final ValueNotifier<Color> customAccent =
      ValueNotifier(accentColor(330, 0.8, 0.5));

  /// Brightness is kept between 0.22 and 0.62 so amounts read on white cards
  /// and button text stays legible.
  static Color accentColor(double hue, double strength, double brightness) =>
      HSLColor.fromAHSL(1, hue % 360, strength.clamp(0.0, 1.0), 0.22 + 0.40 * brightness.clamp(0.0, 1.0)).toColor();

  /// On other tabs, the robot floats above the bottom bar and opens Soma in a
  /// pop-up; off, it stays in its tab. Defaults to config.dart.
  static final ValueNotifier<bool> floating = ValueNotifier(floatingSomaRobot);

  static Listenable get all =>
      Listenable.merge([color, bubble, background, doodle, bar, cardStyle, cardAccent, customAccent]);

  static bool _loaded = false;

  static T _pick<T extends Enum>(List<T> values, String? saved, T fallback) =>
      values.firstWhere((v) => v.name == saved, orElse: () => fallback);

  static Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    final p = await SharedPreferences.getInstance();
    color.value = _pick(SomaRobotColor.values,
        p.getString('soma_robot_color'), SomaRobotColor.orange);
    bubble.value = _pick(SomaBubbleColor.values,
        p.getString('soma_bubble_color'), SomaBubbleColor.orange);
    background.value = _pick(SomaBackgroundColor.values,
        p.getString('soma_background_color'), SomaBackgroundColor.blue);
    doodle.value = _pick(
        SomaDoodle.values, p.getString('soma_doodle'), SomaDoodle.school);
    bar.value = _pick(
        SomaBarColor.values, p.getString('soma_bar_color'), SomaBarColor.classic);
    cardStyle.value = _pick(SomaCardStyle.values, p.getString('soma_card_style'), SomaCardStyle.classic);
    cardAccent.value = _pick(SomaCardAccent.values, p.getString('soma_card_accent'), SomaCardAccent.app);
    accentHue = p.getDouble('soma_accent_hue') ?? accentHue;
    accentStrength = p.getDouble('soma_accent_strength') ?? accentStrength;
    accentBrightness = p.getDouble('soma_accent_brightness') ?? accentBrightness;
    customAccent.value = accentColor(accentHue, accentStrength, accentBrightness);
    customHue = p.getDouble('soma_custom_hue') ?? customHue;
    customDepth = p.getDouble('soma_custom_depth') ?? customDepth;
    customColor.value = somaMixColor(customHue, customDepth);
    background.poke();
    floating.value = p.getBool('soma_floating') ?? floatingSomaRobot;
  }

  /// Mixes the "Mine" colour and selects it. Saved when the slider is let go
  /// ([save]) so dragging stays smooth.
  static Future<void> setCustom(double hue, double depth, {bool save = false}) async {
    customHue = hue;
    customDepth = depth;
    customColor.value = somaMixColor(hue, depth);
    if (background.value != SomaBackgroundColor.custom) {
      background.value = SomaBackgroundColor.custom;
    } else {
      background.poke();
    }
    if (save) {
      final p = await SharedPreferences.getInstance();
      await p.setDouble('soma_custom_hue', hue);
      await p.setDouble('soma_custom_depth', depth);
      await _save('soma_background_color', SomaBackgroundColor.custom);
    }
  }

  static Future<void> setFloating(bool on) async {
    floating.value = on;
    final p = await SharedPreferences.getInstance();
    await p.setBool('soma_floating', on);
  }

  static Future<void> _save(String key, Enum value) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(key, value.name);
  }

  static Future<void> set(SomaRobotColor c) {
    color.value = c;
    return _save('soma_robot_color', c);
  }

  static Future<void> setBubble(SomaBubbleColor c) {
    bubble.value = c;
    return _save('soma_bubble_color', c);
  }

  static Future<void> setBackground(SomaBackgroundColor c) {
    background.value = c;
    return _save('soma_background_color', c);
  }

  static Future<void> setDoodle(SomaDoodle d) {
    doodle.value = d;
    return _save('soma_doodle', d);
  }

  static Future<void> setBar(SomaBarColor c) {
    bar.value = c;
    return _save('soma_bar_color', c);
  }

  static Future<void> setCardStyle(SomaCardStyle c) {
    cardStyle.value = c;
    return _save('soma_card_style', c);
  }

  static Future<void> setCardAccent(SomaCardAccent c) {
    cardAccent.value = c;
    return _save('soma_card_accent', c);
  }

  /// Mixes the "Mine" accent and selects it. Saved when a slider is let go.
  static Future<void> setCustomAccent(double hue, double strength, double brightness, {bool save = false}) async {
    accentHue = hue;
    accentStrength = strength;
    accentBrightness = brightness;
    customAccent.value = accentColor(hue, strength, brightness);
    if (cardAccent.value != SomaCardAccent.custom) cardAccent.value = SomaCardAccent.custom;
    if (save) {
      final p = await SharedPreferences.getInstance();
      await p.setDouble('soma_accent_hue', hue);
      await p.setDouble('soma_accent_strength', strength);
      await p.setDouble('soma_accent_brightness', brightness);
      await _save('soma_card_accent', SomaCardAccent.custom);
    }
  }
}

const _sheetInk = Color(0xFF11142D);
const _sheetBlue = Color(0xFF0019CD);

/// Sheet where the parent picks the robot's and the chat bubble's colours.
Future<void> showSomaColorPicker(BuildContext context) {
  SomaRobotTheme.ensureLoaded();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: ListenableBuilder(
          listenable: Listenable.merge(
              [SomaRobotTheme.all, SomaRobotTheme.floating]),
          builder: (_, __) {
            final robot = SomaRobotTheme.color.value;
            final bubble = SomaRobotTheme.bubble.value;
            final background = SomaRobotTheme.background.value;
            final doodle = SomaRobotTheme.doodle.value;
            final bar = SomaRobotTheme.bar.value;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Center(
                  child: Text(
                    'Personalise Soma',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: _sheetInk,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                // Live preview: a mini chat with every choice applied.
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: SizedBox(
                    height: 248,
                    child: SomaChatBackground(
                      background: background,
                      doodle: doodle,
                      cell: 48,
                      child: Column(
                        children: [
                      Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(6, 0, 16, 0),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 88,
                              height: 88,
                              child: OverflowBox(
                                maxWidth: 160,
                                maxHeight: 160,
                                child: SomaRobot(
                                    size: 160, color: robot, floating: false),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: bubble.color,
                                  borderRadius: const BorderRadius.only(
                                    topLeft: Radius.circular(4),
                                    topRight: Radius.circular(20),
                                    bottomLeft: Radius.circular(20),
                                    bottomRight: Radius.circular(20),
                                  ),
                                ),
                                child: const Text(
                                  'Keza has 5,000 RWF left on her card.',
                                  style: TextStyle(
                                      color: Colors.white, fontSize: 14),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      ),
                      _PreviewBars(background: background, bar: bar),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                _SwatchSection(
                  title: 'Background',
                  items: [
                    for (final c in SomaBackgroundColor.values)
                      _Swatch(
                        label: c.label,
                        gradient: c == SomaBackgroundColor.custom
                            ? (c == background
                                ? [c.color, c.color]
                                : const [
                                    Color(0xFFE11D48),
                                    Color(0xFFF59E0B),
                                    Color(0xFF16A34A),
                                    Color(0xFF2563EB),
                                    Color(0xFF9333EA),
                                  ])
                            : [c.color, c.color],
                        icon: c == SomaBackgroundColor.custom
                            ? Icons.tune_rounded
                            : null,
                        checkColor: Colors.white,
                        selected: c == background,
                        onTap: () => c == SomaBackgroundColor.custom
                            ? SomaRobotTheme.setCustom(
                                SomaRobotTheme.customHue,
                                SomaRobotTheme.customDepth,
                                save: true)
                            : SomaRobotTheme.setBackground(c),
                      ),
                  ],
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  child: background == SomaBackgroundColor.custom
                      // Not const: it reads the live hue and depth on every rebuild.
                      ? _ColorMixer()
                      : const SizedBox(width: double.infinity),
                ),
                const SizedBox(height: 18),
                _SwatchSection(
                  title: 'Chat box & menu',
                  items: [
                    for (final c in SomaBarColor.values)
                      _Swatch(
                        label: c.label,
                        gradient: [
                          somaInputSurfaceFor(c),
                          somaNavSurfaceFor(background, c),
                        ],
                        checkColor: somaInkOn(somaNavSurfaceFor(background, c)),
                        outlined: true,
                        selected: c == bar,
                        onTap: () => SomaRobotTheme.setBar(c),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                _SwatchSection(
                  title: 'Doodles',
                  items: [
                    for (final d in SomaDoodle.values)
                      _Swatch(
                        label: d.label,
                        gradient: [background.color, background.color],
                        checkColor: Colors.white,
                        icon: d.icons.isEmpty
                            ? Icons.block_rounded
                            : d.icons.first,
                        selected: d == doodle,
                        onTap: () => SomaRobotTheme.setDoodle(d),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                _SwatchSection(
                  title: 'Robot',
                  items: [
                    for (final c in SomaRobotColor.values)
                      _Swatch(
                        label: c.label,
                        gradient: c.body,
                        checkColor: c.face,
                        selected: c == robot,
                        onTap: () => SomaRobotTheme.set(c),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                _SwatchSection(
                  title: 'Chat bubble',
                  items: [
                    for (final c in SomaBubbleColor.values)
                      _Swatch(
                        label: c.label,
                        gradient: [c.color, c.color],
                        checkColor: Colors.white,
                        selected: c == bubble,
                        onTap: () => SomaRobotTheme.setBubble(c),
                      ),
                  ],
                ),
                const SizedBox(height: 22),
                const _CardStyleChooser(),
                const SizedBox(height: 18),
                _SwatchSection(
                  title: 'Card accent',
                  items: [
                    for (final c in SomaCardAccent.values)
                      _Swatch(
                        label: c.label,
                        gradient: c == SomaCardAccent.custom && c != SomaRobotTheme.cardAccent.value
                            ? const [Color(0xFFE11D48), Color(0xFFF59E0B), Color(0xFF16A34A), Color(0xFF2563EB), Color(0xFF9333EA)]
                            : [c.color, c.color],
                        icon: c == SomaCardAccent.custom ? Icons.colorize_rounded : null,
                        checkColor: Colors.white,
                        selected: c == SomaRobotTheme.cardAccent.value,
                        onTap: () => c == SomaCardAccent.custom
                            ? SomaRobotTheme.setCustomAccent(SomaRobotTheme.accentHue, SomaRobotTheme.accentStrength,
                                SomaRobotTheme.accentBrightness, save: true)
                            : SomaRobotTheme.setCardAccent(c),
                      ),
                  ],
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  child: SomaRobotTheme.cardAccent.value == SomaCardAccent.custom
                      ? const _AccentMixer()
                      : const SizedBox(width: double.infinity),
                ),
                const SizedBox(height: 18),
                Container(
                  decoration: BoxDecoration(
                    color: _sheetBlue.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  // A see-through Material, so the row's tap ripple shows on the tinted box.
                  child: Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile.adaptive(
                    value: SomaRobotTheme.floating.value,
                    onChanged: SomaRobotTheme.setFloating,
                    activeTrackColor: _sheetBlue,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    title: const Text(
                      'Floating Soma',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, color: _sheetInk),
                    ),
                    subtitle: Text(
                      'On other screens, Soma floats above the menu and opens '
                      'a quick chat when tapped.',
                      style: TextStyle(
                          fontSize: 12,
                          color: _sheetInk.withValues(alpha: 0.6)),
                    ),
                  ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

/// Two sliders that mix the "Mine" background: which colour, and how deep.
/// Everything (the preview above, the whole app) follows while dragging.
class _ColorMixer extends StatelessWidget {
  const _ColorMixer();

  static final _rainbow = [
    for (var h = 0; h <= 360; h += 30) somaMixColor(h.toDouble(), 0.2),
  ];

  @override
  Widget build(BuildContext context) {
    final hue = SomaRobotTheme.customHue;
    final depth = SomaRobotTheme.customDepth;
    Widget track(String label, List<Color> colors, double value, double max,
            ValueChanged<double> onChanged, ValueChanged<double> onEnd) =>
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _sheetInk.withValues(alpha: 0.6))),
              const SizedBox(height: 6),
              SizedBox(
                height: 30,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      height: 14,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: colors),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    SliderTheme(
                      data: SliderThemeData(
                        trackHeight: 14,
                        activeTrackColor: Colors.transparent,
                        inactiveTrackColor: Colors.transparent,
                        overlayShape: SliderComponentShape.noOverlay,
                        thumbColor: Colors.white,
                        thumbShape:
                            const RoundSliderThumbShape(enabledThumbRadius: 12, elevation: 3),
                      ),
                      child: Slider(
                        value: value,
                        max: max,
                        onChanged: onChanged,
                        onChangeEnd: onEnd,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
      decoration: BoxDecoration(
        color: _sheetBlue.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          track('Colour', _rainbow, hue, 360,
              (v) => SomaRobotTheme.setCustom(v, depth),
              (v) => SomaRobotTheme.setCustom(v, depth, save: true)),
          track('Depth', [somaMixColor(hue, 0), somaMixColor(hue, 1)], depth, 1,
              (v) => SomaRobotTheme.setCustom(hue, v),
              (v) => SomaRobotTheme.setCustom(hue, v, save: true)),
        ],
      ),
    );
  }
}

/// The preview's chat box and bottom menu, in the chosen colours.
class _PreviewBars extends StatelessWidget {
  const _PreviewBars({required this.background, required this.bar});

  final SomaBackgroundColor background;
  final SomaBarColor bar;

  @override
  Widget build(BuildContext context) {
    final input = somaInputSurfaceFor(bar);
    final nav = somaNavSurfaceFor(background, bar);
    final accent = background.color;
    Widget dot(IconData icon, bool selected) => AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: selected ? accent : Colors.white,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 16, color: selected ? Colors.white : accent),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 44,
            padding: const EdgeInsets.fromLTRB(16, 0, 5, 0),
            decoration: BoxDecoration(
              color: input,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Ask me anything about your kids…',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: somaInkOn(input).withValues(alpha: 0.5),
                    ),
                  ),
                ),
                Container(
                  width: 34,
                  height: 34,
                  decoration:
                      BoxDecoration(color: accent, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: const SomaSendIcon(size: 16),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 44,
            margin: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
              color: nav,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                dot(Icons.smart_toy_outlined, true),
                dot(Icons.people_outline_rounded, false),
                dot(Icons.chat_bubble_outline_rounded, false),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Three sliders for the "Mine" card accent: any colour, how vivid, how bright.
/// The preview and every answer card follow while dragging.
class _AccentMixer extends StatelessWidget {
  const _AccentMixer();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: SomaRobotTheme.customAccent,
      builder: (_, __) {
        final h = SomaRobotTheme.accentHue, st = SomaRobotTheme.accentStrength, b = SomaRobotTheme.accentBrightness;
        final now = SomaRobotTheme.customAccent.value;
        void live(double hue, double strength, double brightness) => SomaRobotTheme.setCustomAccent(hue, strength, brightness);
        void keep(double hue, double strength, double brightness) => SomaRobotTheme.setCustomAccent(hue, strength, brightness, save: true);
        final hex = '#${now.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
        return Container(
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          decoration: BoxDecoration(color: _sheetBlue.withValues(alpha: 0.04), borderRadius: BorderRadius.circular(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(color: now, borderRadius: BorderRadius.circular(10),
                        boxShadow: [BoxShadow(color: now.withValues(alpha: 0.4), blurRadius: 10, offset: const Offset(0, 4))]),
                  ),
                  const SizedBox(width: 10),
                  Text('Your colour', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _sheetInk.withValues(alpha: 0.85))),
                  const Spacer(),
                  Text(hex, style: TextStyle(fontSize: 12.5, fontFamily: 'monospace', color: _sheetInk.withValues(alpha: 0.55))),
                ],
              ),
              _Track(
                label: 'Colour',
                colors: [for (var x = 0; x <= 360; x += 30) SomaRobotTheme.accentColor(x.toDouble(), st, b)],
                value: h, max: 360,
                onChanged: (v) => live(v, st, b), onEnd: (v) => keep(v, st, b),
              ),
              _Track(
                label: 'Strength',
                colors: [SomaRobotTheme.accentColor(h, 0, b), SomaRobotTheme.accentColor(h, 1, b)],
                value: st, max: 1,
                onChanged: (v) => live(h, v, b), onEnd: (v) => keep(h, v, b),
              ),
              _Track(
                label: 'Brightness',
                colors: [SomaRobotTheme.accentColor(h, st, 0), SomaRobotTheme.accentColor(h, st, 1)],
                value: b, max: 1,
                onChanged: (v) => live(h, st, v), onEnd: (v) => keep(h, st, v),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// One colour slider: a gradient track and a white knob.
class _Track extends StatelessWidget {
  const _Track({required this.label, required this.colors, required this.value, required this.max, required this.onChanged, required this.onEnd});
  final String label;
  final List<Color> colors;
  final double value;
  final double max;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onEnd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _sheetInk.withValues(alpha: 0.6))),
          const SizedBox(height: 6),
          SizedBox(
            height: 30,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(height: 14, decoration: BoxDecoration(gradient: LinearGradient(colors: colors), borderRadius: BorderRadius.circular(999))),
                SliderTheme(
                  data: SliderThemeData(
                    trackHeight: 14,
                    activeTrackColor: Colors.transparent,
                    inactiveTrackColor: Colors.transparent,
                    overlayShape: SliderComponentShape.noOverlay,
                    thumbColor: Colors.white,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 12, elevation: 3),
                  ),
                  child: Slider(value: value.clamp(0, max), max: max, onChanged: onChanged, onChangeEnd: onEnd),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Answer cards": a live card on the chat background, and one small card per style.
class _CardStyleChooser extends StatelessWidget {
  const _CardStyleChooser();

  @override
  Widget build(BuildContext context) {
    final current = SomaRobotTheme.cardStyle.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ANSWER CARDS',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.6, color: _sheetInk.withValues(alpha: 0.55)),
        ),
        const SizedBox(height: 4),
        Text(
          "How Soma's answers look: balances, children, top-ups.",
          style: TextStyle(fontSize: 12.5, color: _sheetInk.withValues(alpha: 0.6)),
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: 150,
            child: SomaChatBackground(
              cell: 44,
              child: const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 40),
                  child: SomaAnswerCardPreview(),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 112,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: SomaCardStyle.values.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final st = SomaCardStyle.values[i];
              final on = st == current;
              return Semantics(
                button: true,
                selected: on,
                label: '${st.label} cards',
                child: GestureDetector(
                  onTap: () => SomaRobotTheme.setCardStyle(st),
                  child: Column(
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 86,
                        height: 84,
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          // Each little card sits on the chat colour, so Glass shows as glass.
                          color: SomaRobotTheme.background.value.color,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: on ? _sheetBlue : Colors.transparent, width: 2.5),
                        ),
                        child: SomaAnswerCard(
                          style: st,
                          padding: const EdgeInsets.all(8),
                          child: _MiniCardLines(dark: st.dark),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        st.label,
                        style: TextStyle(fontSize: 12, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: on ? _sheetBlue : _sheetInk.withValues(alpha: 0.7)),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Three little bars that stand for a card's words, in the style's colours.
class _MiniCardLines extends StatelessWidget {
  const _MiniCardLines({required this.dark});
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final ink = dark ? Colors.white : _sheetInk;
    final accent = SomaRobotTheme.cardAccent.value.color;
    Widget bar(double w, Color c, double h) => Container(width: w, height: h, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        bar(30, ink.withValues(alpha: 0.35), 4),
        const SizedBox(height: 6),
        bar(46, dark ? Color.lerp(accent, Colors.white, 0.45)! : accent, 8),
        const SizedBox(height: 6),
        bar(38, ink.withValues(alpha: 0.18), 6),
      ],
    );
  }
}

class _SwatchSection extends StatelessWidget {
  const _SwatchSection({required this.title, required this.items});

  final String title;
  final List<Widget> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.6,
            color: _sheetInk.withValues(alpha: 0.55),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final i in items) Expanded(child: i)],
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.label,
    required this.gradient,
    required this.checkColor,
    required this.selected,
    required this.onTap,
    this.icon,
    this.outlined = false,
  });

  /// Light swatches get a hairline edge and a half-and-half split (chat box
  /// over menu) so they show on the white sheet.
  final bool outlined;
  final IconData? icon;
  final String label;
  final List<Color> gradient;
  final Color checkColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: gradient,
                  stops: outlined ? const [0.5, 0.5] : null,
                  begin: outlined ? Alignment.topCenter : Alignment.topLeft,
                  end: outlined
                      ? Alignment.bottomCenter
                      : Alignment.bottomRight,
                ),
                border: Border.all(
                  color: selected
                      ? _sheetBlue
                      : outlined
                          ? _sheetInk.withValues(alpha: 0.12)
                          : Colors.transparent,
                  width: selected ? 3 : 1,
                ),
              ),
              child: selected
                  ? Icon(Icons.check_rounded, color: checkColor, size: 22)
                  : icon == null
                      ? null
                      : Icon(icon,
                          color: Colors.white.withValues(alpha: 0.75),
                          size: 20),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: const TextStyle(fontSize: 11.5, color: _sheetInk),
            ),
          ],
        ),
      ),
    );
  }
}

/// The Soma AI robot. [mood] is the resting state (idle or thinking);
/// changing [reactionId] plays [reaction] once, then it returns to [mood].
class SomaRobot extends StatefulWidget {
  const SomaRobot({
    super.key,
    this.size = 120,
    this.mood = SomaMood.idle,
    this.reaction,
    this.reactionId = 0,
    this.greet = false,
    this.floating = true,
    this.color,
  });

  final double size;
  final SomaMood mood;
  final SomaMood? reaction;
  final int reactionId;
  final bool greet;
  final bool floating;
  /// Fixed colour (used by the picker preview); otherwise the parent's choice.
  final SomaRobotColor? color;

  @override
  State<SomaRobot> createState() => _SomaRobotState();
}

/// The robot sized as a chat avatar. The robot fills under half of its
/// animation canvas, so the canvas is drawn larger than the avatar slot.
class SomaAvatar extends StatelessWidget {
  const SomaAvatar({super.key, this.size = 40, this.mood = SomaMood.idle});

  final double size;
  final SomaMood mood;

  @override
  Widget build(BuildContext context) {
    final canvas = size * 2.3;
    return SizedBox(
      width: size,
      height: size,
      child: OverflowBox(
        maxWidth: canvas,
        maxHeight: canvas,
        child: SomaRobot(size: canvas, mood: mood, floating: false),
      ),
    );
  }
}

class _SomaRobotState extends State<SomaRobot> with TickerProviderStateMixin {
  static const _asset = 'assets/animations/soma_robot.json';
  // The idle marker fades in from white, so idle holds the first fully
  // brand-coloured frame instead of looping it.
  static const _restFrame = 30.0;

  late final AnimationController _lottie = AnimationController(vsync: this);
  late final AnimationController _float = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat(reverse: true);

  // 0 = resting, 1 = fully squeezed; dips below 0 as it jiggles back.
  late final AnimationController _squeeze = AnimationController(
    vsync: this,
    lowerBound: -1,
    upperBound: 1,
    value: 0,
  );
  bool _pressed = false;

  LottieComposition? _comp;
  bool _reacting = false;
  int _playToken = 0;

  @override
  void didUpdateWidget(SomaRobot old) {
    super.didUpdateWidget(old);
    if (widget.reactionId != old.reactionId && widget.reaction != null) {
      _react(widget.reaction!);
    } else if (widget.mood != old.mood && !_reacting) {
      _rest();
    }
  }

  @override
  void dispose() {
    _lottie.dispose();
    _float.dispose();
    _squeeze.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (!widget.floating) _float.stop();
    SomaRobotTheme.ensureLoaded();
  }

  LottieDelegates _delegates(SomaRobotColor c) => LottieDelegates(
        values: [
          ValueDelegate.gradientColor(const ['outer', '**'], value: c.body),
          ValueDelegate.color(const ['inner', '**'], value: c.inner),
          ValueDelegate.strokeColor(const ['**'], value: c.face),
        ],
      );

  void _onLoaded(LottieComposition c) {
    _comp = c;
    if (widget.greet) {
      _react(SomaMood.jump);
    } else {
      _rest();
    }
  }

  Duration _period(LottieComposition c, Marker m) => Duration(
      milliseconds: (m.durationFrames / c.frameRate * 1000).round());

  void _rest() {
    final c = _comp;
    if (c == null) return;
    _playToken++;
    _reacting = false;
    final thinking = c.getMarker('thinking');
    if (widget.mood == SomaMood.thinking && thinking != null) {
      _lottie.value = thinking.start;
      _lottie.repeat(
        min: thinking.start,
        max: thinking.end,
        period: _period(c, thinking),
      );
    } else {
      _lottie.stop();
      _lottie.value = (_restFrame - c.startFrame) / c.durationFrames;
    }
    if (mounted) setState(() {});
  }

  Future<void> _react(SomaMood mood) async {
    final c = _comp;
    final m = c?.getMarker(mood.name);
    if (c == null || m == null) return;
    final token = ++_playToken;
    setState(() => _reacting = true);
    _lottie.value = m.start;
    try {
      await _lottie.animateTo(m.end, duration: _period(c, m)).orCancel;
    } on TickerCanceled {
      return;
    }
    if (!mounted || token != _playToken) return;
    _rest();
  }

  void _squish() {
    if (_pressed) return;
    _pressed = true;
    SomaAudio.instance.onSquish();
    _squeeze.animateTo(1, duration: const Duration(milliseconds: 110), curve: Curves.easeOut);
  }

  void _release() {
    if (!_pressed) return;
    _pressed = false;
    SomaAudio.instance.onBoing();
    _squeeze.animateTo(0, duration: const Duration(milliseconds: 650), curve: Curves.elasticOut);
  }

  @override
  Widget build(BuildContext context) {
    final robot = ValueListenableBuilder<SomaRobotColor>(
      valueListenable: SomaRobotTheme.color,
      builder: (_, chosen, __) => Lottie.asset(
        _asset,
        controller: _lottie,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.contain,
        onLoaded: _onLoaded,
        delegates: _delegates(widget.color ?? chosen),
        errorBuilder: (_, __, ___) => Icon(
          Icons.smart_toy_rounded,
          color: Colors.white,
          size: widget.size * 0.4,
        ),
      ),
    );

    return Semantics(
      label: 'Soma AI',
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _squish(),
        onTapUp: (_) => _release(),
        onTapCancel: _release,
        onTap: () => _react(SomaMood.jump),
        onLongPress: widget.color == null
            ? () {
                _release();
                showSomaColorPicker(context);
              }
            : null,
        child: AnimatedBuilder(
          animation: Listenable.merge([_float, _squeeze]),
          builder: (_, child) {
            final bob = _reacting || !widget.floating
                ? 0.0
                : Curves.easeInOut.transform(_float.value) * widget.size * 0.025;
            // Squash wide and short, keeping its volume; the overshoot past
            // 0 stretches it tall for the jelly wobble.
            final s = _squeeze.value;
            return Transform.translate(
              offset: Offset(0, -bob),
              child: Transform(
                alignment: const Alignment(0, 0.35),
                transform: Matrix4.diagonal3Values(1 + 0.14 * s, 1 - 0.16 * s, 1),
                child: child,
              ),
            );
          },
          child: robot,
        ),
      ),
    );
  }
}

/// [SomaRobot] wired to the chat: thinks while Soma answers, nods on an
/// answer, shakes its head on an error and perks up when the user types.
class SomaRobotLive extends StatefulWidget {
  const SomaRobotLive({
    super.key,
    this.size = 120,
    this.input,
    this.greet = false,
  });

  final double size;
  final TextEditingController? input;
  final bool greet;

  @override
  State<SomaRobotLive> createState() => _SomaRobotLiveState();
}

class _SomaRobotLiveState extends State<SomaRobotLive> {
  int? _seenCount;
  bool _hadText = false;
  SomaMood? _reaction;
  int _reactionId = 0;

  @override
  void initState() {
    super.initState();
    _hadText = widget.input?.text.trim().isNotEmpty ?? false;
    widget.input?.addListener(_onInput);
  }

  @override
  void didUpdateWidget(SomaRobotLive old) {
    super.didUpdateWidget(old);
    if (old.input != widget.input) {
      old.input?.removeListener(_onInput);
      widget.input?.addListener(_onInput);
    }
  }

  @override
  void dispose() {
    widget.input?.removeListener(_onInput);
    super.dispose();
  }

  void _onInput() {
    final hasText = widget.input!.text.trim().isNotEmpty;
    final waiting = context.read<ValuesProvider>().waiting_ask;
    if (hasText && !_hadText && !waiting) {
      setState(() {
        _reaction = SomaMood.alert;
        _reactionId++;
      });
    }
    _hadText = hasText;
  }

  SomaMood _moodFromResponse(Map<dynamic, dynamic>? response) {
    if (response == null) return SomaMood.no;
    final mood = (response['mood'] ?? '').toString().toLowerCase();
    switch (mood) {
      case 'playful':
      case 'happy':
      case 'jump':
        return SomaMood.jump;
      case 'thinking':
        return SomaMood.thinking;
      case 'alert':
      case 'concerned':
        return SomaMood.alert;
      case 'no':
        return SomaMood.no;
      default:
        return SomaMood.yes;
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ValuesProvider>();
    final messages = provider.messages;
    final seen = _seenCount;
    if (seen == null || messages.length < seen) {
      _seenCount = messages.length;
    } else if (messages.length > seen) {
      _seenCount = messages.length;
      final last = messages.last;
      if (last.isAi) {
        _reaction = _moodFromResponse(last.askResponse);
        _reactionId++;
      }
    }

    return SomaRobot(
      size: widget.size,
      greet: widget.greet,
      mood: provider.waiting_ask ? SomaMood.thinking : SomaMood.idle,
      reaction: _reaction,
      reactionId: _reactionId,
    );
  }
}

/// The robot as a bottom-nav icon. While its tab is not selected it waves for
/// attention every few seconds (exclamation, then a jump); selected, it rests.
class SomaNavRobot extends StatefulWidget {
  const SomaNavRobot({super.key, required this.selected, this.size = 40});

  final bool selected;
  final double size;

  @override
  State<SomaNavRobot> createState() => _SomaNavRobotState();
}

class _SomaNavRobotState extends State<SomaNavRobot> {
  static const _every = Duration(seconds: 7);
  Timer? _timer;
  int _reactionId = 0;
  SomaMood _reaction = SomaMood.alert;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(SomaNavRobot old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _sync();
  }

  void _sync() {
    _timer?.cancel();
    _timer = null;
    if (widget.selected) return;
    _timer = Timer.periodic(_every, (_) {
      if (!mounted) return;
      setState(() {
        _reaction =
            _reaction == SomaMood.alert ? SomaMood.jump : SomaMood.alert;
        _reactionId++;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canvas = widget.size * 2.3;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: OverflowBox(
        maxWidth: canvas,
        maxHeight: canvas,
        child: IgnorePointer(
          child: SomaRobot(
            size: canvas,
            floating: false,
            reaction: _reaction,
            reactionId: _reactionId,
          ),
        ),
      ),
    );
  }
}
