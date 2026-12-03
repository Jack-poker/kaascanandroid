import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaascan/Api/client.dart';
import 'package:kaascan/Api/config.dart';
import 'package:kaascan/components/soma_robot.dart';
import 'package:kaascan/components/soma_chat_background.dart';
import 'package:kaascan/screens/savings_simple.dart';
import '../services/language_service.dart';
import 'package:kaascan/utils/friendly_error.dart';

// ── Colours (the app's blue and Soma's orange) ───────────────────────────────

const _blue = Color(0xFF0022FF);
const _blueDeep = Color(0xFF0019CD);
const _orange = Color(0xFFFF3C00);
const _ink = Color(0xFF11142D);
const _soft = Color(0xFF646C9C);

String _rwf(num v) => '${NumberFormat('#,###').format(v.round())} RWF';
String _t(String key, String fallback) =>
    languageService.t(key, fallback: fallback);

// ── Data ─────────────────────────────────────────────────────────────────────

class SavingsData {
  SavingsData(this.raw);
  final Map<String, dynamic> raw;

  double _d(dynamic v) => (v as num?)?.toDouble() ?? 0;
  double get saved => _d(raw['saved']);
  double get thisWeek => _d(raw['this_week']);
  double get thisMonth => _d(raw['this_month']);
  double get totalPutAside => _d(raw['total_put_aside']);
  int get timesSaved => (raw['times_saved'] as num?)?.toInt() ?? 0;
  Map get autoSave => (raw['auto_save'] as Map?) ?? const {};
  bool get on => autoSave['on'] == true;
  String get offReason => '${autoSave['reason'] ?? ''}';
  double get rate => _d(autoSave['rate']);
  double get minPurchase => _d(autoSave['min_purchase']);
  double get maxPerPurchase => _d(autoSave['max_per_purchase']);
  Map get milestone => (raw['milestone'] as Map?) ?? const {};
  double? get nextGoal => (milestone['next'] as num?)?.toDouble();
  double get progress => _d(milestone['progress']).clamp(0, 1).toDouble();
  List<Map> get weeks => List<Map>.from(raw['weeks'] ?? const []);
  List<Map> get events => List<Map>.from(raw['events'] ?? const []);

  /// not_started (never switched on), paused, or blocked (by the school).
  bool get blocked => offReason == 'blocked';
  bool get paused => offReason == 'paused';
  List<double> get rateOptions =>
      ((autoSave['rate_options'] as List?) ?? const [2, 5, 10])
          .map((e) => (e as num).toDouble())
          .toList();
  Map get insight => (raw['insight'] as Map?) ?? const {};
  double get spent30d => _d(insight['spent_30d']);
  int get purchases30d => (insight['purchases_30d'] as num?)?.toInt() ?? 0;
  int get childrenSaving => (insight['children_saving'] as num?)?.toInt() ?? 0;

  /// What this child would save per month / term / year at [rate], from last month's real purchases.
  Map<String, double> projection(double rate) {
    for (final p in List<Map>.from(insight['projections'] ?? const [])) {
      if ((p['rate'] as num?)?.toDouble() == rate) {
        return {
          'month': _d(p['month']),
          'term': _d(p['term']),
          'year': _d(p['year']),
        };
      }
    }
    return const {'month': 0, 'term': 0, 'year': 0};
  }
}

Future<String?> _token() async =>
    (await SharedPreferences.getInstance()).getString('login_token');

/// Why a savings change failed, in words for people. The server's own reason
/// ("Saving isn't available for this card's school") is shown as it is.
class SavingsProblem implements Exception {
  SavingsProblem(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Whether what the server says now is what the parent asked for. Used after a
/// request whose answer we did not get: a change that really happened must
/// never be shown as a failure.
bool _matchesChange(SavingsData d, {bool? on, double? rate}) =>
    (on == null || d.on == on) && (rate == null || d.rate == rate);

/// Switching on, changing or pausing. The request is idempotent, so it is
/// retried once on a dropped or slow connection. If the answer still doesn't
/// arrive, the real state is fetched: when the change did happen, that report
/// is returned instead of a false failure.
Future<SavingsData> _changeSavings(
  String studentId,
  String path, {
  Map<String, dynamic>? body,
  bool? expectOn,
  double? expectRate,
}) async {
  final token = await _token();
  if (token == null || token.isEmpty) {
    throw SavingsProblem(
      _t('savings.error.signed_out', 'Please sign in again to change saving.'),
    );
  }
  Response? res;
  Object? lastError;
  for (var attempt = 0; attempt < 2; attempt++) {
    try {
      res = await api_Call.post(
        '$Base_Url$path',
        data: body ?? const {},
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          sendTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 25),
          validateStatus: (s) =>
              s != null &&
              s < 600, // every answer comes back here, nothing is thrown for 4xx/5xx
        ),
      );
      // A server error may be a transient answer after the change landed:
      // give it one more try before deciding.
      if ((res.statusCode ?? 0) >= 500 && attempt == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 700));
        continue;
      }
      break;
    } on DioException catch (e) {
      lastError = e;
      final retryable =
          e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.receiveTimeout;
      if (retryable && attempt == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 800));
        continue;
      }
      break;
    }
  }

  final code = res?.statusCode ?? 0;
  if (code >= 200 && code < 300 && res?.data is Map) {
    return SavingsData(Map<String, dynamic>.from(res!.data as Map));
  }

  // No clear answer: ask the server what is actually true now.
  if (lastError != null || code == 0 || code >= 500) {
    final fresh = await fetchSavings(studentId);
    if (fresh != null && _matchesChange(fresh, on: expectOn, rate: expectRate))
      return fresh;
  }
  if (lastError != null && res == null)
    throw SavingsProblem(friendlyError(lastError));

  final data = res?.data;
  String? reason;
  if (data is Map) {
    final d = data['detail'];
    final m = data['message'];
    // FastAPI checks come back as a list; a reason written for people as a string.
    if (d is String && d.length < 200 && !d.contains('{')) reason = d;
    if (reason == null && m is String && m.length < 200 && !m.contains('{'))
      reason = m;
  }
  throw SavingsProblem(switch (code) {
    401 => _t(
      'savings.error.signed_out',
      'Please sign in again to change saving.',
    ),
    404 => _t(
      'savings.error.not_found',
      "We couldn't find this child on your account.",
    ),
    409 =>
      reason ??
          _t(
            'savings.error.blocked',
            "Saving isn't available for this card's school.",
          ),
    429 => _t(
      'errors.server_busy',
      'Our service is busy right now. Please try again in a moment.',
    ),
    >= 500 =>
      reason ??
          _t(
            'errors.server_busy',
            'Our service is busy right now. Please try again in a moment.',
          ),
    _ =>
      reason ?? _t('errors.general', 'Something went wrong. Please try again.'),
  });
}

/// A guardian switches saving on (or changes the rate). Returns the fresh report.
Future<SavingsData> activateSavings(String studentId, double rate) =>
    _changeSavings(
      studentId,
      '/students/${Uri.encodeComponent(studentId)}/savings/activate',
      body: {'rate': rate},
      expectOn: true,
      expectRate: rate,
    );

/// Stops saving on new purchases; what is saved stays.
Future<SavingsData> pauseSavings(String studentId) => _changeSavings(
  studentId,
  '/students/${Uri.encodeComponent(studentId)}/savings/pause',
  expectOn: false,
);

String _pct(double r) => '${r.toStringAsFixed(r % 1 == 0 ? 0 : 1)}%';

/// GET /students/{id}/savings for the logged-in parent.
Future<SavingsData?> fetchSavings(String studentId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('login_token');
    if (token == null || studentId.isEmpty) return null;
    final res = await api_Call.get(
      '$Base_Url/students/${Uri.encodeComponent(studentId)}/savings',
      options: Options(
        headers: {'Authorization': 'Bearer $token'},
        receiveTimeout: const Duration(seconds: 25),
      ),
    );
    if (res.statusCode == 200 && res.data is Map) {
      return SavingsData(Map<String, dynamic>.from(res.data));
    }
  } catch (e) {
    debugPrint('[savings] $e');
  }
  return null;
}

// ── Students page: the savings card (replaces the history list) ──────────────

class SavingsPreviewCard extends StatefulWidget {
  const SavingsPreviewCard({
    super.key,
    required this.studentId,
    required this.studentName,
    this.data,
  });
  final String studentId;
  final String studentName;

  /// Preloaded data (previews and tests); fetched from the server otherwise.
  final SavingsData? data;

  @override
  State<SavingsPreviewCard> createState() => _SavingsPreviewCardState();
}

class _SavingsPreviewCardState extends State<SavingsPreviewCard> {
  late Future<SavingsData?> _future = widget.data != null
      ? Future.value(widget.data)
      : fetchSavings(widget.studentId);

  @override
  void didUpdateWidget(SavingsPreviewCard old) {
    super.didUpdateWidget(old);
    if (old.studentId != widget.studentId)
      _future = fetchSavings(widget.studentId);
  }

  void _open() {
    Navigator.push(
      context,
      CupertinoPageRoute(
        builder: (_) => SavingsScreen(
          studentId: widget.studentId,
          studentName: widget.studentName,
        ),
      ),
    ).then((_) => setState(() => _future = fetchSavings(widget.studentId)));
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.studentName.trim().split(' ').first;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _t('savings.title', 'Savings'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w900,
              fontFamily: 'gilroy-light',
            ),
          ),
          const SizedBox(height: 10),
          FutureBuilder<SavingsData?>(
            future: _future,
            builder: (context, snap) {
              final d = snap.data;
              final loading = snap.connectionState != ConnectionState.done;
              return GestureDetector(
                onTap: _open,
                child: _SavingsCardShell(
                  child: loading
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 54),
                          child: Center(
                            child: CupertinoActivityIndicator(
                              color: Colors.white,
                            ),
                          ),
                        )
                      : d == null
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 40),
                          child: Text(
                            _t(
                              'savings.unavailable',
                              "Couldn't load savings. Tap to try again.",
                            ),
                            style: TextStyle(
                              fontFamily: 'gilroy',
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 14,
                            ),
                          ),
                        )
                      : !d.on
                      ? _PreviewInvite(d: d, first: first)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$first ${_t('savings.has_saved', 'has saved')}',
                              style: TextStyle(
                                fontFamily: 'gilroy',
                                color: Colors.white.withValues(alpha: 0.72),
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                _rwf(d.saved),
                                style: const TextStyle(
                                  fontFamily: 'gilroy',
                                  color: Colors.white,
                                  fontSize: 30,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            _ProgressBar(value: d.progress, onDark: true),
                            const SizedBox(height: 7),
                            Text(
                              d.nextGoal == null
                                  ? _t(
                                      'savings.all_goals',
                                      'Every goal reached!',
                                    )
                                  : '${(d.progress * 100).round()}% · ${_t('savings.next_goal', 'Next goal')} ${_rwf(d.nextGoal!)}',
                              style: TextStyle(
                                fontFamily: 'gilroy',
                                color: Colors.white.withValues(alpha: 0.72),
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 12),
                            _GlassChip(
                              d.thisWeek > 0
                                  ? '+${_rwf(d.thisWeek)} ${_t('savings.this_week_short', 'this week')}'
                                  : '${_pct(d.rate)} ${_t('savings.auto', 'auto-save')}',
                              icon: d.thisWeek > 0
                                  ? CupertinoIcons.arrow_up_right
                                  : CupertinoIcons.repeat,
                            ),
                          ],
                        ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// The savings card on the students page, wearing the SOMA SAVE artwork: the
/// piggy bank and hands on the right, the live numbers on the left.
class _SavingsCardShell extends StatelessWidget {
  const _SavingsCardShell({required this.child});
  final Widget child;

  // The artwork's own green, so the wash over it blends seamlessly.
  static const _green = Color(0xFF00AA00);

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        color: _green,
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF00700A).withValues(alpha: 0.38),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              'assets/brand/soma_save.png',
              fit: BoxFit.cover,
              alignment: Alignment.centerRight,
              excludeFromSemantics: true,
            ),
          ),
          // The artwork carries its own wordmark and pill on the left; this
          // wash of the same green clears that side for the real numbers.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [_green, _green, _green.withValues(alpha: 0)],
                  stops: const [0, 0.44, 0.72],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 150, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  const TextSpan(
                    children: [
                      TextSpan(text: 'SOMA '),
                      TextSpan(
                        text: 'SAVE',
                        style: TextStyle(color: Color(0xFF003C00)),
                      ),
                    ],
                  ),
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.6,
                  ),
                ),
                const SizedBox(height: 14),
                child,
              ],
            ),
          ),
          Positioned(
            right: 12,
            top: 12,
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: Icon(
                CupertinoIcons.chevron_right,
                color: Colors.white.withValues(alpha: 0.9),
                size: 18,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassChip extends StatelessWidget {
  const _GlassChip(this.text, {required this.icon});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: Colors.white, size: 13),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'gilroy',
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

// ── The savings page ─────────────────────────────────────────────────────────

class SavingsScreen extends StatefulWidget {
  const SavingsScreen({
    super.key,
    required this.studentId,
    required this.studentName,
    this.data,
    this.embedded = false,
  });
  final String studentId;
  final String studentName;

  /// Inside a tab (the Messages tab): no back button, see-through background.
  final bool embedded;

  /// Preloaded data (previews and tests); fetched from the server otherwise.
  final SavingsData? data;

  @override
  State<SavingsScreen> createState() => _SavingsScreenState();
}

class _SavingsScreenState extends State<SavingsScreen> {
  late Future<SavingsData?> _future = widget.data != null
      ? Future.value(widget.data)
      : fetchSavings(widget.studentId);

  Future<void> _reload() async {
    final f = fetchSavings(widget.studentId);
    setState(() => _future = f);
    await f;
  }

  /// A fresh report after switching on, pausing or changing the rate.
  void _show(SavingsData d, {bool celebrate = false}) {
    setState(() => _future = Future.value(d));
    if (celebrate)
      _Celebration.show(
        context,
        widget.studentName.trim().split(' ').first,
        d.rate,
      );
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.studentName.trim().split(' ').first;
    // The page wears the parent's chat look (colour and doodles from Personalise
    // Soma); inside the Messages tab that background is already there.
    final page = FutureBuilder<SavingsData?>(
      future: _future,
      builder: (context, snap) {
        final d = snap.data;
        return RefreshIndicator(
          color: _orange,
          onRefresh: _reload,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              if (d == null)
                SliverToBoxAdapter(
                  child: _Hero(
                    first: first,
                    data: d,
                    loading: snap.connectionState != ConnectionState.done,
                    embedded: widget.embedded,
                  ),
                )
              else if (!widget.embedded)
                // One top bar for every state of the page.
                SliverToBoxAdapter(
                  child: _TopBar(title: _t('savings.title', 'Savings')),
                ),
              if (snap.connectionState == ConnectionState.done && d == null)
                SliverToBoxAdapter(child: _Problem(onRetry: _reload))
              else if (d != null && !d.on) ...[
                // Not saving yet: one simple question with big choices, in the
                // parent's language. Blocked by the school: a plain notice.
                SliverToBoxAdapter(
                  child: d.blocked
                      ? _Invite(
                          key: ValueKey('invite-${widget.studentId}'),
                          data: d,
                          first: first,
                          studentId: widget.studentId,
                          onActivated: (n) => _show(n, celebrate: true),
                          onDark: true,
                        )
                      : SavingsSimple(
                          key: ValueKey('simple-${widget.studentId}'),
                          data: d,
                          first: first,
                          studentId: widget.studentId,
                          onActivated: (n) => _show(n, celebrate: true),
                          onDark: true,
                        ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(height: widget.embedded ? 150 : 40),
                ),
              ] else if (d != null) ...[
                // Saving is on: three simple black cards (saved, what is kept, latest).
                SliverToBoxAdapter(
                  child: SavingsOn(
                    key: ValueKey('on-${widget.studentId}'),
                    data: d,
                    first: first,
                    studentId: widget.studentId,
                    onChanged: _show,
                    onDark: true,
                  ),
                ),
                // Room for the floating nav bar when shown inside a tab.
                SliverToBoxAdapter(
                  child: SizedBox(height: widget.embedded ? 150 : 40),
                ),
              ],
            ],
          ),
        );
      },
    );
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: widget.embedded ? page : SomaChatBackground(child: page),
    );
  }
}

/// The hero: a family saving together, the amount counting up, and the goal.
class _Hero extends StatelessWidget {
  const _Hero({
    required this.first,
    required this.data,
    required this.loading,
    this.embedded = false,
  });
  final String first;
  final SavingsData? data;
  final bool loading;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final d = data;
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      margin: embedded
          ? const EdgeInsets.fromLTRB(20, 8, 20, 0)
          : EdgeInsets.zero,
      padding: EdgeInsets.fromLTRB(20, embedded ? 4 : top + 8, 20, 28),
      decoration: embedded
          // Glass card over the tab's blue doodles.
          ? BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
            )
          : const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_blue, _blueDeep, Color(0xFF0B1A6B)],
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
            ),
      child: Column(
        children: [
          if (!embedded)
            Row(
              children: [
                _CircleButton(
                  icon: CupertinoIcons.back,
                  onTap: () => Navigator.pop(context),
                ),
                const Spacer(),
                Text(
                  _t('savings.title', 'Savings'),
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                const SizedBox(width: 44),
              ],
            ),
          const SizedBox(height: 10),
          SvgPicture.asset(
            'assets/illustrations/family_saving.svg',
            height: 176,
            excludeFromSemantics: true,
          ),
          const SizedBox(height: 14),
          Text(
            '$first ${_t('savings.has_saved', 'has saved')}',
            style: TextStyle(
              fontFamily: 'gilroy',
              color: Colors.white.withValues(alpha: 0.75),
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 4),
          loading
              ? const Padding(
                  padding: EdgeInsets.all(10),
                  child: CupertinoActivityIndicator(color: Colors.white),
                )
              : TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: d?.saved ?? 0),
                  duration: const Duration(milliseconds: 1200),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, __) => Text(
                    _rwf(v),
                    style: const TextStyle(
                      fontFamily: 'gilroy',
                      color: Colors.white,
                      fontSize: 38,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                      letterSpacing: -0.8,
                    ),
                  ),
                ),
          if (d != null) ...[
            const SizedBox(height: 18),
            _ProgressBar(value: d.progress, onDark: true),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  d.nextGoal == null
                      ? _t('savings.all_goals', 'Every goal reached!')
                      : '${(d.progress * 100).round()}% ${_t('savings.of_way_to', 'of the way to')}',
                  style: TextStyle(
                    fontFamily: 'gilroy',
                    color: Colors.white.withValues(alpha: 0.75),
                    fontSize: 12.5,
                  ),
                ),
                const Spacer(),
                if (d.nextGoal != null)
                  Text(
                    _rwf(d.nextGoal!),
                    style: const TextStyle(
                      fontFamily: 'gilroy',
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem({required this.onRetry});
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          SizedBox(
            width: 120,
            height: 120,
            child: OverflowBox(
              maxWidth: 180,
              maxHeight: 180,
              child: SomaRobot(size: 180, mood: SomaMood.no),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _t(
              'savings.unavailable_long',
              "Soma couldn't load the savings right now.",
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'gilroy',
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _blue,
              shape: const StadiumBorder(),
            ),
            onPressed: onRetry,
            child: Text(
              _t('common.retry', 'Try again'),
              style: const TextStyle(fontFamily: 'gilroy'),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Small pieces ─────────────────────────────────────────────────────────────

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.trailing});
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    color: _ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.value, this.onDark = false});
  final double value;

  /// On the blue card or hero: a see-through track.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: onDark ? 7 : 9,
        child: Stack(
          children: [
            Container(
              color: onDark
                  ? Colors.white.withValues(alpha: 0.16)
                  : const Color(0xFFEEF1FF),
            ),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: value),
              duration: const Duration(milliseconds: 1100),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => FractionallySizedBox(
                widthFactor: math.max(0.03, v),
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [_orange, Color(0xFFFF7A45)],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.16),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    );
  }
}

// ── The Messages tab's Savings view: pick a child, see their savings ─────────

class SavingsTab extends StatefulWidget {
  const SavingsTab({super.key});

  @override
  State<SavingsTab> createState() => _SavingsTabState();
}

class _SavingsTabState extends State<SavingsTab> {
  List<Map<String, dynamic>>? _children;
  int _selected = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<Map<String, dynamic>> list = const [];
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('login_token');
      if (token != null) {
        final res = await backendClient().studentsLinked(token);
        list = List<Map<String, dynamic>>.from(
          res.data['students'] ?? const [],
        );
      }
    } catch (e) {
      debugPrint('[savings] children: $e');
    }
    if (mounted) setState(() => _children = list);
  }

  @override
  Widget build(BuildContext context) {
    final kids = _children;
    if (kids == null)
      return const Center(
        child: CupertinoActivityIndicator(color: Colors.white),
      );
    if (kids.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 120,
                height: 120,
                child: OverflowBox(
                  maxWidth: 180,
                  maxHeight: 180,
                  child: SomaRobot(size: 180),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _t(
                  'savings.no_children',
                  'Add a child to start seeing their savings.',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'gilroy',
                  color: Colors.white,
                  fontSize: 16,
                ),
              ),
            ],
          ),
        ),
      );
    }
    final i = _selected.clamp(0, kids.length - 1);
    final child = kids[i];
    final id = '${child['student_id'] ?? ''}';
    return Column(
      children: [
        if (kids.length > 1)
          SizedBox(
            height: 46,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              itemCount: kids.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, k) {
                final on = k == i;
                final name = '${kids[k]['student_name'] ?? ''}'
                    .trim()
                    .split(' ')
                    .first;
                return GestureDetector(
                  onTap: () => setState(() => _selected = k),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: on
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      name,
                      style: TextStyle(
                        fontFamily: 'gilroy',
                        fontSize: 14,
                        color: on ? _blue : Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        Expanded(
          child: SavingsScreen(
            key: ValueKey('savings-tab-$id'),
            studentId: id,
            studentName: '${child['student_name'] ?? ''}',
            embedded: true,
          ),
        ),
      ],
    );
  }
}

// ── Not saving yet: the invitation ───────────────────────────────────────────

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.paddingOf(context).top + 8,
        20,
        0,
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: const Icon(CupertinoIcons.back, color: _ink, size: 22),
            ),
          ),
          const Spacer(),
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'gilroy',
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          const SizedBox(width: 44),
        ],
      ),
    );
  }
}

/// Makes the case for saving with the child's own numbers, lets the parent
/// pick a rate, and switches saving on. Honest: real spending, real counts,
/// and "pause any time". Calm by design: one accent, plain numbers, no props.
class _Invite extends StatefulWidget {
  const _Invite({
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

  /// Drawn straight on the blue Messages background (white text, white button).
  final bool onDark;

  @override
  State<_Invite> createState() => _InviteState();
}

const _line = Color(0xFFE9EBF2); // hairlines inside cards
const _well = Color(0xFFF3F4F8); // tracks and icon wells
const _tabular = [FontFeature.tabularFigures()];

class _InviteState extends State<_Invite> {
  late double _rate = widget.data.rateOptions.contains(widget.data.rate)
      ? widget.data.rate
      : 5;
  bool _busy = false;

  Future<void> _start() async {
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
    if (!mounted) return;
    try {
      widget.onActivated(fresh);
    } catch (e) {
      debugPrint('[savings] celebration: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final first = widget.first;
    final p = d.projection(_rate);
    final hasHistory = d.purchases30d > 0 && p['month']! > 0;
    // Without purchases yet: a plain example, never invented numbers about the child.
    final example = math.max(1000.0, d.minPurchase);
    final exampleSave = math.min(example * _rate / 100, d.maxPerPurchase);
    final fg = widget.onDark ? Colors.white : _ink;
    final fgSoft = widget.onDark ? Colors.white.withValues(alpha: 0.72) : _soft;

    if (d.blocked) {
      return _Section(
        title: _t('savings.unavailable_title', 'Saving is not available yet'),
        child: Text(
          '${_t('savings.blocked_a', "Saving isn't open for")} $first${_t('savings.blocked_b', "'s school yet. We'll let you know when it is.")}',
          style: const TextStyle(
            fontFamily: 'gilroy',
            color: _soft,
            fontSize: 14,
            height: 1.45,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Headline, straight on the background
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                d.paused
                    ? _t('savings.eyebrow_paused', 'AUTO-SAVE · PAUSED')
                    : _t('savings.eyebrow', 'AUTO-SAVE'),
                style: TextStyle(
                  fontFamily: 'gilroy',
                  color: fgSoft,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.6,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                d.paused
                    ? '$first${_t('savings.paused_title', "'s savings are on pause")}'
                    : '${_t('savings.invite_title_a', 'Help')} $first ${_t('savings.invite_title_b', 'grow a saving habit')}',
                style: TextStyle(
                  fontFamily: 'gilroy',
                  color: fg,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                d.paused && d.saved > 0
                    ? '${_rwf(d.saved)} ${_t('savings.paused_sub', 'is already saved and safe. Switch it back on and keep it growing.')}'
                    : _t(
                        'savings.invite_sub',
                        'A small share of every purchase is set aside automatically, so savings grow without anyone noticing.',
                      ),
                style: TextStyle(
                  fontFamily: 'gilroy',
                  color: fgSoft,
                  fontSize: 15,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),

        // ── The projection and the rate, in one card
        _Card(
          margin: const EdgeInsets.fromLTRB(20, 22, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                hasHistory
                    ? '${_t('savings.could_save_year', 'Could save in a year')} · ${_pct(_rate)}'
                    : '${_t('savings.per_purchase', 'Saved per purchase')} · ${_pct(_rate)}',
                style: const TextStyle(
                  fontFamily: 'gilroy',
                  color: _soft,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 6),
              TweenAnimationBuilder<double>(
                tween: Tween(
                  begin: 0,
                  end: hasHistory ? p['year']! : exampleSave,
                ),
                duration: const Duration(milliseconds: 650),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) => FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        if (hasHistory)
                          const TextSpan(
                            text: '≈ ',
                            style: TextStyle(
                              color: _soft,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        TextSpan(text: NumberFormat('#,###').format(v.round())),
                        const TextSpan(
                          text: '  RWF',
                          style: TextStyle(
                            color: _soft,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ),
                    style: const TextStyle(
                      fontFamily: 'gilroy',
                      color: _ink,
                      fontSize: 40,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.2,
                      fontFeatures: _tabular,
                    ),
                  ),
                ),
              ),
              if (!hasHistory) ...[
                const SizedBox(height: 2),
                Text(
                  '${_t('savings.from_a', 'from a')} ${_rwf(example)} ${_t('savings.purchase', 'purchase')}',
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    color: _soft,
                    fontSize: 13.5,
                  ),
                ),
              ],
              if (hasHistory) ...[
                const SizedBox(height: 18),
                _MonthBars(key: ValueKey(_rate)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      _t('savings.month_1', 'Month 1'),
                      style: const TextStyle(
                        fontFamily: 'gilroy',
                        color: _soft,
                        fontSize: 11,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      _t('savings.month_12', 'Month 12'),
                      style: const TextStyle(
                        fontFamily: 'gilroy',
                        color: _soft,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(height: 1, thickness: 1, color: _line),
                IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(
                        child: _Stat(
                          label: _t('savings.by_term', 'This term'),
                          value: p['term']!,
                        ),
                      ),
                      const VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: _line,
                      ),
                      Expanded(
                        child: _Stat(
                          label: _t('savings.per_month', 'Per month'),
                          value: p['month']!,
                          padLeft: true,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, thickness: 1, color: _line),
              ],
              const SizedBox(height: 18),
              Text(
                _t('savings.choose', 'Choose how much to save'),
                style: const TextStyle(
                  fontFamily: 'gilroy',
                  color: _ink,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              _RatePicker(
                options: d.rateOptions,
                value: _rate,
                onChanged: (r) => setState(() => _rate = r),
              ),
              if (hasHistory) ...[
                const SizedBox(height: 12),
                Text(
                  _t(
                    'savings.estimate',
                    "An estimate from last month's purchases. The real amount follows what is bought.",
                  ),
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    color: _soft,
                    fontSize: 11.5,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),

        // ── The child's own numbers, as a plain table
        if (hasHistory)
          _Card(
            margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_t('savings.last_30', 'Last 30 days')} · $first',
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    color: _ink,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                _Row(
                  label: _t('savings.purchases', 'Purchases'),
                  value: '${d.purchases30d}',
                ),
                _Row(
                  label: _t('savings.spent', 'Spent'),
                  value: _rwf(d.spent30d),
                ),
                _Row(
                  label:
                      '${_t('savings.would_save', 'Would have saved at')} ${_pct(_rate)}',
                  value: _rwf(p['month']!),
                  accent: true,
                  last: true,
                ),
              ],
            ),
          ),

        // ── Why it is worth it
        _Card(
          margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _t('savings.why', 'Why parents switch it on'),
                style: const TextStyle(
                  fontFamily: 'gilroy',
                  color: _ink,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              _Reason(
                icon: CupertinoIcons.leaf_arrow_circlepath,
                title: _t('savings.why1_t', 'A habit for life'),
                text:
                    '$first ${_t('savings.why1_d', 'learns that money can grow, a lesson that lasts far beyond school.')}',
              ),
              _Reason(
                icon: CupertinoIcons.arrow_down_right_circle,
                title: _t('savings.why2_t', 'You hardly feel it'),
                text: _t(
                  'savings.why2_d',
                  'Only a small part of each purchase, and never more than the limit per purchase.',
                ),
              ),
              _Reason(
                icon: CupertinoIcons.lock_shield,
                title: _t('savings.why3_t', 'You stay in control'),
                text: _t(
                  'savings.why3_d',
                  'Change the amount or pause any time. What is saved stays safe.',
                ),
                last: true,
              ),
            ],
          ),
        ),

        // ── The decision
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
          child: SizedBox(
            height: 56,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: widget.onDark ? Colors.white : _ink,
                foregroundColor: widget.onDark ? _blue : Colors.white,
                disabledBackgroundColor: widget.onDark
                    ? Colors.white.withValues(alpha: 0.7)
                    : _ink.withValues(alpha: 0.7),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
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
                          ? '${_t('savings.resume', 'Resume saving')} · ${_pct(_rate)}'
                          : '${_t('savings.start_for', 'Start saving for')} $first · ${_pct(_rate)}',
                      style: const TextStyle(
                        fontFamily: 'gilroy',
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                      ),
                    ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Text(
            d.childrenSaving >= 3
                ? '${_t('savings.no_fees', 'No fees. Pause or change it any time.')}\n${d.childrenSaving} ${_t('savings.children_already', 'children are already saving with Soma')}'
                : _t(
                    'savings.no_fees',
                    'No fees. Pause or change it any time.',
                  ),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'gilroy',
              color: fgSoft,
              fontSize: 12.5,
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }
}

/// A white card: flat, a hairline edge, generous padding.
class _Card extends StatelessWidget {
  const _Card({
    required this.child,
    required this.margin,
    this.padding = const EdgeInsets.all(20),
  });
  final Widget child;
  final EdgeInsets margin;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _line),
      ),
      child: child,
    );
  }
}

/// Twelve thin bars on a track: the savings adding up month by month.
class _MonthBars extends StatelessWidget {
  const _MonthBars({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var m = 1; m <= 12; m++) ...[
            Expanded(
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: _well,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: m / 12),
                    duration: Duration(milliseconds: 380 + m * 40),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, __) => FractionallySizedBox(
                      heightFactor: v.clamp(0.06, 1.0).toDouble(),
                      child: Container(
                        decoration: BoxDecoration(
                          color: m == 12 ? _ink : _blue,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (m < 12) const SizedBox(width: 5),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.padLeft = false});
  final String label;
  final double value;
  final bool padLeft;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(padLeft ? 16 : 0, 14, 0, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'gilroy',
              color: _soft,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '≈ ${_rwf(value)}',
              style: const TextStyle(
                fontFamily: 'gilroy',
                color: _ink,
                fontSize: 17,
                fontWeight: FontWeight.w800,
                fontFeatures: _tabular,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A segmented control: the picked rate sits on a raised white segment.
class _RatePicker extends StatelessWidget {
  const _RatePicker({
    required this.options,
    required this.value,
    required this.onChanged,
  });
  final List<double> options;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _well,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final r in options)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(r),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  height: 54,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: r == value ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: r == value
                        ? [
                            BoxShadow(
                              color: _ink.withValues(alpha: 0.08),
                              blurRadius: 6,
                              offset: const Offset(0, 1),
                            ),
                          ]
                        : const [],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _pct(r),
                        style: TextStyle(
                          fontFamily: 'gilroy',
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: r == value ? _ink : _soft,
                          fontFeatures: _tabular,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        r <= 2
                            ? _t('savings.gentle', 'Gentle')
                            : r <= 5
                            ? _t('savings.steady', 'Steady')
                            : _t('savings.ambitious', 'Ambitious'),
                        style: TextStyle(
                          fontFamily: 'gilroy',
                          fontSize: 11,
                          color: r == value
                              ? _soft
                              : _soft.withValues(alpha: 0.75),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One line of the "last 30 days" table: label left, value right.
class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.value,
    this.accent = false,
    this.last = false,
  });
  final String label;
  final String value;
  final bool accent;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: _line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: 'gilroy',
                color: _soft,
                fontSize: 14,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'gilroy',
              color: accent ? _blue : _ink,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              fontFeatures: _tabular,
            ),
          ),
        ],
      ),
    );
  }
}

class _Reason extends StatelessWidget {
  const _Reason({
    required this.icon,
    required this.title,
    required this.text,
    this.last = false,
  });
  final IconData icon;
  final String title;
  final String text;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: _line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: _well,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: _ink, size: 18),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    color: _ink,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  text,
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    color: _soft,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Saving: the parent's choice ──────────────────────────────────────────────

/// A short celebration after switching saving on.
class _Celebration {
  static void show(BuildContext context, String first, double rate) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'celebration',
      barrierColor: Colors.black.withValues(alpha: 0.45),
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (ctx, _, __) => Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: 320,
            padding: const EdgeInsets.fromLTRB(24, 10, 24, 22),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(32),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 150,
                  child: OverflowBox(
                    maxWidth: 230,
                    maxHeight: 230,
                    child: SomaRobot(size: 230, mood: SomaMood.jump),
                  ),
                ),
                Text(
                  '$first ${_t('savings.is_saving', 'is saving now!')}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    color: _ink,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${_t('savings.celebrate_a', 'From the next purchase,')} ${_pct(rate)} ${_t('savings.celebrate_b', 'goes into savings. You can follow it here.')}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    color: _soft,
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _blue,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(
                      _t('savings.great', 'Great'),
                      style: const TextStyle(
                        fontFamily: 'gilroy',
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      transitionBuilder: (_, a, __, child) => ScaleTransition(
        scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
        child: FadeTransition(opacity: a, child: child),
      ),
    );
  }
}

/// The Students page card when the child isn't saving yet.
class _PreviewInvite extends StatelessWidget {
  const _PreviewInvite({required this.d, required this.first});
  final SavingsData d;
  final String first;

  @override
  Widget build(BuildContext context) {
    final term = d.projection(5)['term'] ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          d.paused
              ? '$first${_t('savings.paused_title', "'s savings are on pause")}'
              : '${_t('savings.start_for', 'Start saving for')} $first',
          style: const TextStyle(
            fontFamily: 'gilroy',
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.w800,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          d.paused && d.saved > 0
              ? '${_rwf(d.saved)} ${_t('savings.saved_safe', 'saved and safe')}'
              : term > 0
              ? '${_t('savings.could_save', 'Could put aside')} ≈ ${_rwf(term)} ${_t('savings.this_term', 'this term')}'
              : _t(
                  'savings.teaser',
                  'A few francs from each purchase, saved automatically.',
                ),
          style: TextStyle(
            fontFamily: 'gilroy',
            color: Colors.white.withValues(alpha: 0.75),
            fontSize: 13,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 12),
        d.blocked
            ? _GlassChip(
                _t('savings.not_available', 'Not available yet'),
                icon: CupertinoIcons.clock,
              )
            : Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _orange,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  d.paused
                      ? _t('savings.resume', 'Resume')
                      : _t('savings.tap_to_start', 'Tap to start'),
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
      ],
    );
  }
}
