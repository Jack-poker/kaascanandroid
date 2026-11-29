import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaascan/Api/client.dart';
import 'package:kaascan/Auth/login.dart';
import 'package:kaascan/components/kid_avatar.dart';
import 'package:kaascan/components/parent_avatar.dart';
import 'package:kaascan/components/soma_chat_background.dart';
import 'package:kaascan/screens/language_selector_screen.dart';
import 'package:kaascan/screens/mode_chooser.dart';
import 'package:kaascan/services/language_service.dart';
import 'package:kaascan/services/soma_home_widget.dart';
import 'home.dart' show SettingsScreen;

/// The parent's profile: their avatar, name and numbers, their children, and
/// the few things they change often. On the same background as the chat.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.preview, this.previewChildren});

  /// Preloaded data for previews and tests; fetched from the server otherwise.
  @visibleForTesting
  final Map<String, dynamic>? preview;
  @visibleForTesting
  final List<Map<String, dynamic>>? previewChildren;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

const _ink = Color(0xFF111111);
const _grey = Color(0xFF8A8A8E);
const _sep = Color(0xFFE3E3E8);
const _red = Color(0xFFFF3B30);

String _t(String key, String fallback) => languageService.t(key, fallback: fallback);

class _ProfileScreenState extends State<ProfileScreen> {
  Map<String, dynamic>? _profile;
  List<Map<String, dynamic>> _children = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    ParentAvatarChoice.load();
    if (widget.preview != null) {
      _profile = widget.preview;
      _children = widget.previewChildren ?? const [];
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('login_token');
      if (token != null) {
        final client = backendClient();
        final res = await client.Profile(token);
        if (res.statusCode == 200 && res.data is Map) {
          _profile = Map<String, dynamic>.from((res.data['profile'] ?? res.data['data'] ?? {}) as Map);
        }
        try {
          final kids = await client.studentsLinked(token);
          _children = List<Map<String, dynamic>>.from(kids.data['students'] ?? const []);
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('[profile] $e');
    }
    if (mounted) setState(() => _loading = false);
  }

  String get _name => '${_profile?['name'] ?? ''}'.trim();
  String get _phone => '${_profile?['phone'] ?? _profile?['phone_number'] ?? ''}'.trim();

  String get _initials => _name.isEmpty
      ? ''
      : _name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2).map((p) => p[0].toUpperCase()).join();

  Future<void> _logout() async {
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(_t('settings.logout_q', 'Log out?')),
        content: Text(_t('settings.logout_d', 'You will need your phone number and PIN to log in again.')),
        actions: [
          CupertinoDialogAction(onPressed: () => Navigator.pop(ctx, false), child: Text(_t('common.cancel', 'Cancel'))),
          CupertinoDialogAction(isDestructiveAction: true, onPressed: () => Navigator.pop(ctx, true), child: Text(_t('settings.logout_short', 'Log out'))),
        ],
      ),
    );
    if (ok != true) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await SomaHomeWidget.clear();
    if (mounted) {
      Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const loginScreen()), (_) => false);
    }
  }

  void _pickAvatar() {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _AvatarSheet(initials: _initials),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF0022FF),
        body: SomaChatBackground(
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, top + 6, 16, 40),
            physics: const BouncingScrollPhysics(),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: CupertinoButton(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(44, 44),
                  onPressed: () => Navigator.pop(context),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), shape: BoxShape.circle),
                    child: const Icon(CupertinoIcons.chevron_back, color: Colors.white, size: 22),
                  ),
                ),
              ),

              // ── Avatar, name, phone
              const SizedBox(height: 4),
              Center(
                child: GestureDetector(
                  onTap: _pickAvatar,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 116,
                        height: 116,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 24, offset: const Offset(0, 10))],
                        ),
                        child: ClipOval(
                          child: ValueListenableBuilder<int?>(
                            valueListenable: ParentAvatarChoice.value,
                            builder: (_, choice, __) => choice != null
                                ? ParentAvatar(index: choice)
                                : _Initials(initials: _initials, size: 108),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 2,
                        bottom: 2,
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF3C00),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                          ),
                          child: const Icon(CupertinoIcons.camera_fill, color: Colors.white, size: 15),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _loading ? ' ' : (_name.isEmpty ? _t('profile.parent', 'Somakadi parent') : _name),
                textAlign: TextAlign.center,
                style: const TextStyle(fontFamily: 'gilroy', color: Colors.white, fontSize: 27, fontWeight: FontWeight.w800, letterSpacing: -0.5),
              ),
              const SizedBox(height: 4),
              Text(
                _phone,
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'gilroy', color: Colors.white.withValues(alpha: 0.8), fontSize: 15.5),
              ),
              const SizedBox(height: 12),
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(CupertinoIcons.checkmark_seal_fill, color: Color(0xFF7CFFB2), size: 16),
                      const SizedBox(width: 6),
                      Text(_t('profile.verified', 'Verified parent'),
                          style: const TextStyle(fontFamily: 'gilroy', color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),

              // ── Numbers
              const SizedBox(height: 22),
              Row(
                children: [
                  _Stat(value: '${_profile?['students_linked'] ?? _children.length}', label: _t('profile.children', 'Children')),
                  const SizedBox(width: 10),
                  _Stat(value: '${_profile?['total_transactions'] ?? 0}', label: _t('profile.payments', 'Payments')),
                  const SizedBox(width: 10),
                  _Stat(value: '${_profile?['days_active'] ?? 0}', label: _t('profile.days', 'Days with us')),
                ],
              ),

              // ── Children
              if (_children.isNotEmpty) ...[
                _header(_t('profile.your_children', 'Your children')),
                _group([
                  SizedBox(
                    height: 120,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      itemCount: _children.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 18),
                      itemBuilder: (_, i) => _Child(data: _children[i]),
                    ),
                  ),
                ]),
              ],

              // ── Account
              _header(_t('profile.account', 'Account')),
              _group([
                _row(CupertinoIcons.person_fill, const Color(0xFF0A84FF), _t('profile.full_name', 'Full name'), value: _name.isEmpty ? '—' : _name),
                _row(CupertinoIcons.phone_fill, const Color(0xFF34C759), _t('profile.phone', 'Phone'), value: _phone.isEmpty ? '—' : _phone),
                if ('${_profile?['email'] ?? ''}'.trim().isNotEmpty)
                  _row(CupertinoIcons.mail_solid, const Color(0xFF5AC8FA), _t('profile.email', 'Email'), value: '${_profile?['email']}'),
                if ('${_profile?['joined_date'] ?? ''}'.isNotEmpty)
                  _row(CupertinoIcons.calendar, const Color(0xFFFF9500), _t('profile.joined', 'Joined'), value: '${_profile?['joined_date']}'),
              ]),

              // ── Often used
              _header(_t('profile.preferences', 'Preferences')),
              _group([
                _row(CupertinoIcons.smiley_fill, const Color(0xFFFF3C00), _t('profile.avatar', 'Avatar'), onTap: _pickAvatar),
                _row(
                  CupertinoIcons.globe,
                  const Color(0xFF5856D6),
                  _t('settings.select_language', 'Language'),
                  value: languageService.getCurrentLanguage()?.nativeName ?? 'English',
                  onTap: () async {
                    final changed = await Navigator.push(context, MaterialPageRoute(builder: (_) => const LanguageSelectorScreen()));
                    if (changed == true && mounted) setState(() {});
                  },
                ),
                _row(CupertinoIcons.arrow_right_arrow_left, const Color(0xFF30B0C7), _t('mode.switch', 'Switch to paying for myself'),
                    onTap: () => openModeChooser(context)),
                _row(CupertinoIcons.gear_solid, const Color(0xFF8E8E93), _t('settings.settings', 'Settings'),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()))),
              ]),

              const SizedBox(height: 28),
              _group([
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  onPressed: _logout,
                  child: SizedBox(
                    width: double.infinity,
                    child: Text(_t('settings.logout_short', 'Log out'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontFamily: 'gilroy', color: _red, fontSize: 17, fontWeight: FontWeight.w600)),
                  ),
                ),
              ]),
              const SizedBox(height: 22),
              Center(child: Opacity(opacity: 0.7, child: Image.asset('assets/brand/somakadi-mono-white.png', height: 18, semanticLabel: 'Somakadi'))),
              const SizedBox(height: 6),
              Center(
                child: Text('${_t('settings.version', 'Version')} 3.0.0',
                    style: TextStyle(fontFamily: 'gilroy', color: Colors.white.withValues(alpha: 0.55), fontSize: 12)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 26, 16, 8),
        child: Text(text.toUpperCase(),
            style: TextStyle(fontFamily: 'gilroy', color: Colors.white.withValues(alpha: 0.75), fontSize: 12.5, fontWeight: FontWeight.w600, letterSpacing: 0.6)),
      );

  Widget _group(List<Widget> rows) => ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: ColoredBox(
          color: Colors.white,
          child: Column(children: [
            for (var i = 0; i < rows.length; i++) ...[
              rows[i],
              if (i < rows.length - 1) const Padding(padding: EdgeInsets.only(left: 60), child: Divider(height: 0.6, thickness: 0.6, color: _sep)),
            ],
          ]),
        ),
      );

  Widget _row(IconData icon, Color color, String title, {String? value, VoidCallback? onTap}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        highlightColor: const Color(0xFFE5E5EA),
        splashColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 14, 8),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(7)),
                  child: Icon(icon, color: Colors.white, size: 18),
                ),
                const SizedBox(width: 14),
                Text(title, style: const TextStyle(fontFamily: 'gilroy', color: _ink, fontSize: 16.5)),
                const SizedBox(width: 12),
                Expanded(
                  child: value == null
                      ? const SizedBox.shrink()
                      : Text(value, textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontFamily: 'gilroy', color: _grey, fontSize: 16)),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 6),
                  const Icon(CupertinoIcons.chevron_forward, color: Color(0xFFC4C4C7), size: 18),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Initials extends StatelessWidget {
  const _Initials({required this.initials, required this.size});
  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3D5AFE), Color(0xFF0022FF)]),
      ),
      child: initials.isEmpty
          ? Icon(CupertinoIcons.person_fill, color: Colors.white, size: size * 0.45)
          : Text(initials, style: TextStyle(fontFamily: 'gilroy', color: Colors.white, fontSize: size * 0.36, fontWeight: FontWeight.w800)),
    );
  }
}

/// One number on a frosted card.
class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        ),
        child: Column(
          children: [
            FittedBox(
              child: Text(value,
                  style: const TextStyle(fontFamily: 'gilroy', color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
            ),
            const SizedBox(height: 2),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: 'gilroy', color: Colors.white.withValues(alpha: 0.78), fontSize: 12.5)),
          ],
        ),
      ),
    );
  }
}

/// A child: photo (or a drawn child when there's none) and first name.
class _Child extends StatelessWidget {
  const _Child({required this.data});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final name = '${data['student_name'] ?? ''}'.trim();
    final first = name.split(' ').first;
    final url = '${data['student_photo_url'] ?? data['photo_url'] ?? ''}'.trim();
    final fallback = KidAvatar(seed: name.isEmpty ? '?' : name.toLowerCase(), background: const Color(0xFF0022FF));
    return SizedBox(
      width: 64,
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            padding: const EdgeInsets.all(2.5),
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFE8EDFF)),
            child: ClipOval(
              child: url.startsWith('http')
                  ? CachedNetworkImage(imageUrl: url, fit: BoxFit.cover, placeholder: (_, __) => fallback, errorWidget: (_, __, ___) => fallback)
                  : fallback,
            ),
          ),
          const SizedBox(height: 6),
          Text(first, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontFamily: 'gilroy', color: _ink, fontSize: 13, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Pick an avatar: eight drawn grown-ups, or initials.
class _AvatarSheet extends StatelessWidget {
  const _AvatarSheet({required this.initials});
  final String initials;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(20, 10, 20, MediaQuery.paddingOf(context).bottom + 20),
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      child: ValueListenableBuilder<int?>(
        valueListenable: ParentAvatarChoice.value,
        builder: (context, choice, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 40, height: 5, decoration: BoxDecoration(color: const Color(0xFFD9DCE5), borderRadius: BorderRadius.circular(3))),
            const SizedBox(height: 16),
            Text(_t('profile.choose_avatar', 'Choose your avatar'),
                style: const TextStyle(fontFamily: 'gilroy', color: _ink, fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(_t('profile.avatar_note', 'Only you see it, on this phone.'),
                style: const TextStyle(fontFamily: 'gilroy', color: _grey, fontSize: 14)),
            const SizedBox(height: 18),
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              children: [
                for (var i = 0; i < ParentAvatar.count; i++)
                  _AvatarOption(selected: choice == i, onTap: () => ParentAvatarChoice.set(i), child: ParentAvatar(index: i)),
              ],
            ),
            const SizedBox(height: 14),
            _AvatarOption(
              selected: choice == null,
              wide: true,
              onTap: () => ParentAvatarChoice.set(null),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(width: 34, height: 34, child: ClipOval(child: _Initials(initials: initials, size: 34))),
                  const SizedBox(width: 10),
                  Text(_t('profile.use_initials', 'Use my initials'),
                      style: const TextStyle(fontFamily: 'gilroy', color: _ink, fontSize: 15.5, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0022FF), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                onPressed: () => Navigator.pop(context),
                child: Text(_t('common.done', 'Done'), style: const TextStyle(fontFamily: 'gilroy', fontSize: 17, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AvatarOption extends StatelessWidget {
  const _AvatarOption({required this.selected, required this.onTap, required this.child, this.wide = false});
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: wide ? 56 : null,
        padding: EdgeInsets.all(wide ? 8 : 3),
        decoration: BoxDecoration(
          shape: wide ? BoxShape.rectangle : BoxShape.circle,
          borderRadius: wide ? BorderRadius.circular(16) : null,
          color: wide ? const Color(0xFFF2F4F8) : null,
          border: Border.all(color: selected ? const Color(0xFF0022FF) : Colors.transparent, width: 3),
        ),
        child: wide ? child : ClipOval(child: child),
      ),
    );
  }
}
