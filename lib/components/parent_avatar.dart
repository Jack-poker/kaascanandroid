import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The parent's avatar: one of [ParentAvatar.count] drawn grown-ups, picked
/// on the Profile screen and kept on this phone.
class ParentAvatarChoice {
  static const _key = 'parent_avatar';
  static final ValueNotifier<int?> value = ValueNotifier<int?>(null);
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      value.value = prefs.getInt(_key);
    } catch (_) {}
  }

  static Future<void> set(int? index) async {
    value.value = index;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (index == null) {
        await prefs.remove(_key);
      } else {
        await prefs.setInt(_key, index);
      }
    } catch (_) {}
  }
}

class ParentAvatar extends StatelessWidget {
  const ParentAvatar({super.key, required this.index, this.background = const Color(0xFF0022FF)});

  final int index;
  final Color background;

  static const int count = 8;

  static String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  // skin, hair, top, accent
  static const _looks = [
    ['#7A4A2E', '#1A110C', '#FF3C00', '#FFC94D'], // 0 head wrap
    ['#5E3720', '#140D09', '#0B1A6B', '#FFFFFF'], // 1 short hair, collar
    ['#8B5A3C', '#1A110C', '#16A34A', '#FFFFFF'], // 2 beard
    ['#6E4127', '#1A110C', '#7C3AED', '#FFC94D'], // 3 braids
    ['#A86B45', '#2A1A12', '#0EA5E9', '#FFFFFF'], // 4 glasses
    ['#5E3720', '#1A110C', '#F59E0B', '#0022FF'], // 5 kitenge wrap
    ['#8B5A3C', '#D9D9D9', '#334155', '#FFFFFF'], // 6 grey hair (grandparent)
    ['#7A4A2E', '#140D09', '#E11D48', '#FFFFFF'], // 7 curls
  ];

  String _svg() {
    final i = index % count;
    final l = _looks[i];
    final skin = l[0], hair = l[1], top = l[2], accent = l[3];
    final bg = _hex(background);

    final hairBack = switch (i) {
      3 => '<path d="M27 44 C25 64 30 76 33 80 L40 80 C36 70 34 58 35 46 Z" fill="$hair"/><path d="M73 44 C75 64 70 76 67 80 L60 80 C64 70 66 58 65 46 Z" fill="$hair"/>',
      7 => '<circle cx="30" cy="48" r="9" fill="$hair"/><circle cx="70" cy="48" r="9" fill="$hair"/>',
      _ => '',
    };
    final hairFront = switch (i) {
      0 => '<path d="M26 40 C26 20 38 13 50 13 C62 13 74 20 74 40 C68 31 60 28 50 28 C40 28 32 31 26 40 Z" fill="$top"/>'
          '<path d="M30 30 Q50 18 70 30" stroke="$accent" stroke-width="3" fill="none" stroke-linecap="round"/>'
          '<circle cx="66" cy="16" r="7" fill="$top"/>',
      1 => '<path d="M29 40 C29 24 38 19 50 19 C62 19 71 24 71 40 C67 32 60 30 50 30 C40 30 33 32 29 40 Z" fill="$hair"/>',
      2 => '<path d="M29 39 C29 24 38 20 50 20 C62 20 71 24 71 39 C67 32 60 30 50 30 C40 30 33 32 29 39 Z" fill="$hair"/>'
          '<path d="M31 47 C31 62 40 69 50 69 C60 69 69 62 69 47 C66 56 60 60 50 60 C40 60 34 56 31 47 Z" fill="$hair"/>',
      3 => '<path d="M28 42 C28 22 38 17 50 17 C62 17 72 22 72 42 C67 31 60 28 50 28 C40 28 33 31 28 42 Z" fill="$hair"/>'
          '<path d="M38 22 L40 30 M46 19 L47 28 M54 19 L53 28 M62 22 L60 30" stroke="$accent" stroke-width="1.6" stroke-linecap="round"/>',
      4 => '<path d="M29 40 C29 23 38 18 50 18 C62 18 71 23 71 40 C68 31 60 29 50 29 C40 29 32 31 29 40 Z" fill="$hair"/>',
      5 => '<path d="M25 41 C24 18 38 11 50 11 C62 11 76 18 75 41 C69 30 60 27 50 27 C40 27 31 30 25 41 Z" fill="$top"/>'
          '<path d="M27 33 Q50 20 73 33 M30 25 Q50 14 70 25" stroke="$accent" stroke-width="2.4" fill="none" stroke-linecap="round"/>',
      6 => '<path d="M29 41 C29 23 38 18 50 18 C62 18 71 23 71 41 C68 31 60 29 50 29 C40 29 32 31 29 41 Z" fill="$hair"/>'
          '<circle cx="31" cy="34" r="5" fill="$hair"/><circle cx="69" cy="34" r="5" fill="$hair"/>',
      _ => '<circle cx="34" cy="30" r="8" fill="$hair"/><circle cx="43" cy="22" r="9" fill="$hair"/><circle cx="57" cy="22" r="9" fill="$hair"/>'
          '<circle cx="66" cy="30" r="8" fill="$hair"/><circle cx="50" cy="19" r="8" fill="$hair"/>',
    };
    final glasses = i == 4 || i == 6
        ? '<circle cx="42" cy="46" r="6" fill="none" stroke="#11142D" stroke-width="2"/><circle cx="58" cy="46" r="6" fill="none" stroke="#11142D" stroke-width="2"/>'
            '<path d="M48 46 L52 46" stroke="#11142D" stroke-width="2"/>'
        : '';
    final collar = i == 1 || i == 4
        ? '<path d="M42 72 L50 80 L58 72 L55 70 L50 75 L45 70 Z" fill="$accent"/>'
        : '<path d="M40 71 Q50 80 60 71" stroke="$accent" stroke-width="2.4" fill="none" stroke-linecap="round" opacity="0.8"/>';

    return '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="12 8 76 76">
  <rect width="100" height="100" fill="$bg"/>
  <circle cx="50" cy="50" r="46" fill="#FFFFFF" opacity="0.10"/>
  $hairBack
  <path d="M15 100 C15 79 31 69 50 69 C69 69 85 79 85 100 Z" fill="$top"/>
  $collar
  <rect x="43" y="57" width="14" height="14" rx="5" fill="$skin"/>
  <circle cx="28.5" cy="47" r="4.5" fill="$skin"/><circle cx="71.5" cy="47" r="4.5" fill="$skin"/>
  <ellipse cx="50" cy="45" rx="21" ry="23" fill="$skin"/>
  $hairFront
  <circle cx="42" cy="46" r="2.4" fill="#11142D"/><circle cx="58" cy="46" r="2.4" fill="#11142D"/>
  <circle cx="42.8" cy="45.2" r="0.8" fill="#FFFFFF"/><circle cx="58.8" cy="45.2" r="0.8" fill="#FFFFFF"/>
  $glasses
  <path d="M38 40 Q42 38 46 40 M54 40 Q58 38 62 40" stroke="#11142D" stroke-width="1.6" fill="none" stroke-linecap="round" opacity="0.7"/>
  <circle cx="37" cy="53" r="3" fill="#FF7A59" opacity="0.30"/><circle cx="63" cy="53" r="3" fill="#FF7A59" opacity="0.30"/>
  <path d="M43 55 Q50 61 57 55" stroke="#5A1E12" stroke-width="2.4" fill="none" stroke-linecap="round"/>
</svg>''';
  }

  @override
  Widget build(BuildContext context) => SvgPicture.string(_svg(), fit: BoxFit.cover, excludeFromSemantics: true);
}
