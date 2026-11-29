import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// A friendly drawn child, for when there's no photo. The same [seed] (the
/// child's id or name) always draws the same child.
class KidAvatar extends StatelessWidget {
  const KidAvatar({super.key, required this.seed, required this.background});

  final String seed;
  final Color background;

  static const _skins = ['#8B5A3C', '#6E4127', '#A86B45'];
  static const _hair = '#1C120D';

  static String _hex(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  static int _hash(String s) {
    var h = 7;
    for (final c in s.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return h;
  }

  String _svg() {
    final h = _hash(seed);
    final skin = _skins[h % _skins.length];
    final style = _hash('$seed/hair') % 3;
    final bg = _hex(background);
    const cap = '<path d="M28 42 C28 24 38 18 50 18 C62 18 72 24 72 42 C68 32 60 29 50 29 C40 29 32 32 28 42 Z" fill="$_hair"/>';
    final hair = switch (style) {
      // short curls
      0 => '$cap<circle cx="32" cy="31" r="6" fill="$_hair"/><circle cx="40" cy="23" r="7" fill="$_hair"/>'
          '<circle cx="50" cy="20" r="7" fill="$_hair"/><circle cx="60" cy="23" r="7" fill="$_hair"/><circle cx="68" cy="31" r="6" fill="$_hair"/>',
      // two puffs
      1 => '$cap<circle cx="25" cy="27" r="10" fill="$_hair"/><circle cx="75" cy="27" r="10" fill="$_hair"/>'
          '<path d="M33 24 Q50 15 67 24" stroke="#FFC94D" stroke-width="3" fill="none" stroke-linecap="round"/>',
      // top bun with a band
      _ => '$cap<circle cx="50" cy="14" r="9" fill="$_hair"/>'
          '<path d="M31 33 Q50 22 69 33" stroke="#FF3C00" stroke-width="3.2" fill="none" stroke-linecap="round"/>',
    };
    return '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="12 8 76 76">
  <rect width="100" height="100" fill="$bg"/>
  <circle cx="50" cy="50" r="46" fill="#FFFFFF" opacity="0.12"/>
  <path d="M14 100 C14 78 30 68 50 68 C70 68 86 78 86 100 Z" fill="#F4F6FF"/>
  <path d="M41 69 L50 82 L59 69 Z" fill="#0022FF"/>
  <rect x="43" y="56" width="14" height="15" rx="5" fill="$skin"/>
  <circle cx="28" cy="46" r="4.5" fill="$skin"/><circle cx="72" cy="46" r="4.5" fill="$skin"/>
  <circle cx="50" cy="44" r="22" fill="$skin"/>
  $hair
  <path d="M40 46 Q43 42 46 46" stroke="$_hair" stroke-width="2.4" fill="none" stroke-linecap="round"/>
  <path d="M54 46 Q57 42 60 46" stroke="$_hair" stroke-width="2.4" fill="none" stroke-linecap="round"/>
  <circle cx="38" cy="52" r="3.2" fill="#FF7A59" opacity="0.45"/><circle cx="62" cy="52" r="3.2" fill="#FF7A59" opacity="0.45"/>
  <path d="M44 53 Q50 60 56 53 Q50 56 44 53 Z" fill="#5A1E12"/>
</svg>''';
  }

  @override
  Widget build(BuildContext context) =>
      SvgPicture.string(_svg(), fit: BoxFit.cover, excludeFromSemantics: true);
}
