import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:local_auth/local_auth.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'package:kaascan/components/payment_logos.dart';
import 'package:kaascan/components/soma_chat_background.dart';
import 'package:kaascan/components/soma_robot.dart';
import 'package:kaascan/screens/mode_chooser.dart';
import 'package:kaascan/services/language_service.dart';
import 'package:kaascan/services/personal_api.dart';
import 'package:kaascan/utils/friendly_error.dart';

// Personal mode's look: deep purple, Soma in yellow.
// Personal mode wears the colour the parent picked in "Personalise Soma".
Color get _purple => somaAppColor;
Color get _purpleDeep => somaAppColorDeep;
const _yellow = Color(0xFFFACC15);
const _ink = Color(0xFF11142D);
const _ink3 = Color(0xFF878CA0);
const _line = Color(0xFFE6E8EF);
const _canvas = Color(0xFFF4F5FB);

String _t(String rw, String en, String fr) =>
    switch (languageService.currentLanguageCode) {
      'rw' => rw,
      'fr' => fr,
      _ => en,
    };

String _rwf(num v) => '${NumberFormat('#,###').format(v.round())} RWF';

/// Somakadi Personal: the parent's own wallet, and scan-to-pay at markets and expos.
class PersonalHome extends StatefulWidget {
  const PersonalHome({super.key, this.preview});

  /// A wallet to show instead of loading it (previews and tests).
  final Map<String, dynamic>? preview;

  @override
  State<PersonalHome> createState() => _PersonalHomeState();
}

class _PersonalHomeState extends State<PersonalHome> {
  Map<String, dynamic>? _wallet;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.preview != null) {
      _wallet = widget.preview;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final w = await PersonalApi.wallet();
      if (mounted)
        setState(() {
          _wallet = w;
          _error = null;
        });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  double get _balance => (_wallet?['balance'] as num?)?.toDouble() ?? 0;
  double get _main => (_wallet?['main_balance'] as num?)?.toDouble() ?? 0;

  Future<void> _move(String direction) async {
    final amount = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AmountSheet(
        title: direction == 'in'
            ? _t('Ongeramo amafaranga', 'Add money', 'Ajouter de l’argent')
            : _t(
                'Subiza muri Somakadi',
                'Move back to Somakadi',
                'Renvoyer vers Somakadi',
              ),
        hint: direction == 'in'
            ? '${_t('Biva muri Somakadi wallet yawe', 'From your Somakadi wallet', 'Depuis votre portefeuille Somakadi')}: ${_rwf(_main)}'
            : '${_t('Biri muri wallet yawe bwite', 'In your personal wallet', 'Dans votre portefeuille personnel')}: ${_rwf(_balance)}',
        max: direction == 'in' ? _main : _balance,
        action: direction == 'in'
            ? _t('Ongeramo', 'Add', 'Ajouter')
            : _t('Subiza', 'Move back', 'Renvoyer'),
      ),
    );
    if (amount == null || amount <= 0) return;
    try {
      final w = await PersonalApi.move(amount, direction);
      if (!mounted) return;
      setState(() => _wallet = w);
      HapticFeedback.mediumImpact();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  /// Add money: by MoMo from any number (remembered), or from the Somakadi wallet.
  Future<void> _addMoney() async {
    final done = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddMoneySheet(mainBalance: _main),
    );
    if (done != null) {
      setState(() => _wallet = {...?_wallet, ...done});
      _load();
    }
  }

  Future<void> _scan() async {
    final paid = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const _ScanAndPay()));
    if (paid == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final payments = List<Map>.from(_wallet?['payments'] ?? const []);
    // Same background as the chat: the parent's colour with doodles, and white
    // status bar icons on top of it.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SomaChatBackground(
          child: RefreshIndicator(
            color: _purple,
            onRefresh: _load,
            child: ListView(
              padding: EdgeInsets.fromLTRB(20, top + 12, 20, 32),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _t('Kuri njye', 'For me', 'Pour moi'),
                            style: TextStyle(
                              fontFamily: 'gilroy',
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withValues(alpha: 0.75),
                            ),
                          ),
                          Text(
                            _t(
                              'Kwishyura ku isoko',
                              'Pay at markets',
                              'Payer au marché',
                            ),
                            style: const TextStyle(
                              fontFamily: 'gilroy',
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _SwitchButton(onTap: () => openModeChooser(context)),
                  ],
                ),
                const SizedBox(height: 18),
                _WalletCard(
                  balance: _balance,
                  loading: _wallet == null && _error == null,
                  frozen: _wallet?['frozen'] == true,
                  onAdd: _addMoney,
                  onBack: _balance > 0 ? () => _move('out') : null,
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 64,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _yellow,
                      foregroundColor: _ink,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(22),
                      ),
                    ),
                    onPressed: _wallet?['enabled'] == false ? null : _scan,
                    icon: const Icon(
                      CupertinoIcons.qrcode_viewfinder,
                      size: 26,
                    ),
                    label: Text(
                      _t('Sikana wishyure', 'Scan & pay', 'Scanner et payer'),
                      style: const TextStyle(
                        fontFamily: 'gilroy',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    _error!,
                    style: TextStyle(
                      fontFamily: 'gilroy',
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ),
                ],
                const SizedBox(height: 26),
                Text(
                  _t(
                    'Ibyo uheruka kwishyura',
                    'Recent payments',
                    'Paiements récents',
                  ),
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 10),
                if (_wallet != null && payments.isEmpty)
                  Container(
                    padding: const EdgeInsets.fromLTRB(8, 8, 18, 8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 96,
                          height: 96,
                          child: OverflowBox(
                            maxWidth: 150,
                            maxHeight: 150,
                            child: SomaRobot(
                              size: 150,
                              color: SomaRobotColor.yellow,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            _t(
                              'Ku isoko cyangwa mu imurikagurisha, sikana kode y\'umucuruzi wishyure ako kanya.',
                              'At a market or expo, scan the seller\'s QR code and pay in seconds.',
                              'Au marché ou au salon, scannez le QR du vendeur et payez en quelques secondes.',
                            ),
                            style: const TextStyle(
                              fontFamily: 'gilroy',
                              fontSize: 14,
                              color: Color(0xFF4A4F63),
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                for (final p in payments) _PaymentRow(p: p),
                const SizedBox(height: 18),
                Center(
                  child: Text(
                    '${_t('Ubufasha', 'Support', 'Assistance')}: 0790467621',
                    style: TextStyle(
                      fontFamily: 'gilroy',
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: 0.75),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SwitchButton extends StatelessWidget {
  const _SwitchButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Switch',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: _line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                CupertinoIcons.arrow_right_arrow_left,
                size: 16,
                color: _ink,
              ),
              const SizedBox(width: 6),
              Text(
                _t('Hindura', 'Switch', 'Changer'),
                style: const TextStyle(
                  fontFamily: 'gilroy',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WalletCard extends StatelessWidget {
  const _WalletCard({
    required this.balance,
    required this.loading,
    required this.frozen,
    required this.onAdd,
    required this.onBack,
  });
  final double balance;
  final bool loading, frozen;
  final VoidCallback onAdd;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [somaAppColorLight, _purple, _purpleDeep],
        ),
        boxShadow: [
          BoxShadow(
            color: _purpleDeep.withValues(alpha: 0.18),
            blurRadius: 26,
            spreadRadius: -6,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                _t('Wallet yanjye', 'My wallet', 'Mon portefeuille'),
                style: TextStyle(
                  fontFamily: 'gilroy',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
              const Spacer(),
              if (frozen)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _t('Yahagaritswe', 'Paused', 'En pause'),
                    style: const TextStyle(
                      fontFamily: 'gilroy',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          loading
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: CupertinoActivityIndicator(color: Colors.white),
                )
              : TweenAnimationBuilder<double>(
                  tween: Tween(end: balance),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, __) => Text(
                    _rwf(v),
                    style: const TextStyle(
                      fontFamily: 'gilroy',
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _CardButton(
                  icon: CupertinoIcons.add,
                  label: _t('Ongeramo', 'Add money', 'Ajouter'),
                  onTap: onAdd,
                  filled: true,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _CardButton(
                  icon: CupertinoIcons.arrow_turn_up_left,
                  label: _t('Subiza', 'Move back', 'Renvoyer'),
                  onTap: onBack,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CardButton extends StatelessWidget {
  const _CardButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: Material(
        color: filled ? Colors.white : Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: SizedBox(
            height: 46,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: filled ? _purple : Colors.white),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'gilroy',
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: filled ? _purple : Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({required this.p});
  final Map p;

  @override
  Widget build(BuildContext context) {
    final at = DateTime.tryParse('${p['at'] ?? ''}')?.toLocal();
    final name = '${p['seller_name'] ?? ''}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: _purple.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.storefront_rounded, color: _purple, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? _t('Umucuruzi', 'Seller', 'Vendeur') : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                Text(
                  [
                    if ('${p['seller_place'] ?? ''}'.isNotEmpty)
                      '${p['seller_place']}',
                    if (at != null) DateFormat('d MMM, HH:mm').format(at),
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'gilroy',
                    fontSize: 12.5,
                    color: _ink3,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '−${_rwf((p['total'] as num?) ?? 0)}',
            style: const TextStyle(
              fontFamily: 'gilroy',
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
        ],
      ),
    );
  }
}

/// Amount entry for adding money / moving it back.
class _AmountSheet extends StatefulWidget {
  const _AmountSheet({
    required this.title,
    required this.hint,
    required this.max,
    required this.action,
  });
  final String title, hint, action;
  final double max;

  @override
  State<_AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends State<_AmountSheet> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = int.tryParse(_c.text) ?? 0;
    final ok = v > 0 && v <= widget.max;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(
                    color: _line,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                widget.title,
                style: const TextStyle(
                  fontFamily: 'gilroy',
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.hint,
                style: const TextStyle(
                  fontFamily: 'gilroy',
                  fontSize: 13.5,
                  color: _ink3,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _c,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
                style: const TextStyle(
                  fontFamily: 'gilroy',
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
                decoration: InputDecoration(
                  suffixText: 'RWF',
                  hintText: '0',
                  filled: true,
                  fillColor: _canvas,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _purple,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  onPressed: ok ? () => Navigator.pop(context, v) : null,
                  child: Text(
                    widget.action,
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
    );
  }
}

// ── Scan & pay ───────────────────────────────────────────────────────────────

class _ScanAndPay extends StatefulWidget {
  const _ScanAndPay();

  @override
  State<_ScanAndPay> createState() => _ScanAndPayState();
}

class _ScanAndPayState extends State<_ScanAndPay> {
  final _scanner = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _busy = false;

  @override
  void dispose() {
    _scanner.dispose();
    super.dispose();
  }

  Future<void> _detected(BarcodeCapture capture) async {
    final raw = capture.barcodes
        .map((b) => b.rawValue)
        .whereType<String>()
        .firstOrNull;
    if (raw == null || _busy) return;
    setState(() => _busy = true);
    HapticFeedback.selectionClick();
    await _scanner.stop();
    try {
      final seller = await PersonalApi.seller(raw);
      if (!mounted) return;
      final paid = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _PaySheet(seller: seller),
      );
      if (!mounted) return;
      if (paid == true) {
        Navigator.pop(context, true);
        return;
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _scanner.start();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: MobileScanner(controller: _scanner, onDetect: _detected),
          ),
          Positioned.fill(
            child: IgnorePointer(child: CustomPaint(painter: _FramePainter())),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.18),
                        ),
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(
                          CupertinoIcons.xmark,
                          color: Colors.white,
                        ),
                      ),
                      const Spacer(),
                      // Torch, for dark market stalls and expo halls.
                      ValueListenableBuilder<MobileScannerState>(
                        valueListenable: _scanner,
                        builder: (_, state, __) {
                          final on = state.torchState == TorchState.on;
                          final usable =
                              state.torchState != TorchState.unavailable;
                          return Semantics(
                            button: true,
                            label: on ? 'Torch off' : 'Torch on',
                            child: GestureDetector(
                              onTap: usable
                                  ? () {
                                      HapticFeedback.selectionClick();
                                      _scanner.toggleTorch();
                                    }
                                  : null,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: on
                                      ? _yellow
                                      : Colors.white.withValues(
                                          alpha: usable ? 0.18 : 0.08,
                                        ),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      on
                                          ? Icons.flashlight_on_rounded
                                          : Icons.flashlight_off_rounded,
                                      size: 20,
                                      color: on
                                          ? _ink
                                          : Colors.white.withValues(
                                              alpha: usable ? 1 : 0.4,
                                            ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      _t('Itara', 'Torch', 'Lampe'),
                                      style: TextStyle(
                                        fontFamily: 'gilroy',
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: on
                                            ? _ink
                                            : Colors.white.withValues(
                                                alpha: usable ? 1 : 0.4,
                                              ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    _busy
                        ? _t(
                            'Ndi gushaka umucuruzi…',
                            'Finding the seller…',
                            'Recherche du vendeur…',
                          )
                        : _t(
                            'Erekeza kamera kuri kode y\'umucuruzi',
                            'Point the camera at the seller\'s QR code',
                            'Visez le QR du vendeur',
                          ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'gilroy',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide * 0.68;
    final r = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: side,
      height: side,
    );
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        Path()..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(28))),
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.55),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(28)),
      Paint()
        ..color = _yellow
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
  }

  @override
  bool shouldRepaint(_FramePainter old) => false;
}

/// Who you're paying, the amount, then fingerprint/PIN, then the receipt.
class _PaySheet extends StatefulWidget {
  const _PaySheet({required this.seller});
  final PersonalSellerInfo seller;

  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  final _amount = TextEditingController();
  final _requestId =
      PersonalApi.newRequestId(); // one per payment, so a retry never pays twice
  bool _busy = false;
  Map<String, dynamic>? _receipt;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<bool> _confirmOnPhone() async {
    final auth = LocalAuthentication();
    try {
      if (!await auth.isDeviceSupported())
        return true; // no screen lock on this phone
      return await auth.authenticate(
        localizedReason: _t(
          'Emeza kwishyura',
          'Confirm the payment',
          'Confirmer le paiement',
        ),
        biometricOnly: false,
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> _pay() async {
    final v = int.tryParse(_amount.text) ?? 0;
    if (v <= 0) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    if (!await _confirmOnPhone()) {
      if (mounted) setState(() => _busy = false);
      return;
    }
    try {
      final r = await PersonalApi.pay(widget.seller.scanned, v, _requestId);
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() => _receipt = Map<String, dynamic>.from(r['payment'] as Map));
    } catch (e) {
      // Shown in the sheet itself, where the parent can read it, not behind it.
      if (mounted) setState(() => _error = friendlyError(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.seller;
    final v = int.tryParse(_amount.text) ?? 0;
    final fee = (v * s.feePct / 100).round();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: AnimatedSize(
            duration: const Duration(milliseconds: 250),
            child: _receipt != null
                ? _receiptView(s)
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 5,
                          decoration: BoxDecoration(
                            color: _line,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: _purple.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Icon(
                              Icons.storefront_rounded,
                              color: _purple,
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _t(
                                    'Wishyura',
                                    'You are paying',
                                    'Vous payez',
                                  ),
                                  style: const TextStyle(
                                    fontFamily: 'gilroy',
                                    fontSize: 13,
                                    color: _ink3,
                                  ),
                                ),
                                Text(
                                  s.name,
                                  style: const TextStyle(
                                    fontFamily: 'gilroy',
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    color: _ink,
                                  ),
                                ),
                                if (s.place.isNotEmpty)
                                  Text(
                                    s.place,
                                    style: const TextStyle(
                                      fontFamily: 'gilroy',
                                      fontSize: 13,
                                      color: _ink3,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const Icon(
                            CupertinoIcons.checkmark_seal_fill,
                            color: Color(0xFF16A34A),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: _amount,
                        autofocus: true,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        onChanged: (_) => setState(() => _error = null),
                        style: const TextStyle(
                          fontFamily: 'gilroy',
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                        decoration: InputDecoration(
                          suffixText: 'RWF',
                          hintText: '0',
                          filled: true,
                          fillColor: _canvas,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      if (fee > 0) ...[
                        const SizedBox(height: 8),
                        Text(
                          '${_t('Ikiguzi', 'Fee', 'Frais')} ${_rwf(fee)} · ${_t('Byose', 'Total', 'Total')} ${_rwf(v + fee)}',
                          style: const TextStyle(
                            fontFamily: 'gilroy',
                            fontSize: 13.5,
                            color: _ink3,
                          ),
                        ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF1F0),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFFECDC9)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                color: Color(0xFFD92D20),
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: const TextStyle(
                                    fontFamily: 'gilroy',
                                    fontSize: 14,
                                    height: 1.35,
                                    color: Color(0xFF7A271A),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: _purple,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          onPressed: v > 0 && !_busy ? _pay : null,
                          icon: _busy
                              ? const SizedBox.shrink()
                              : const Icon(Icons.fingerprint_rounded),
                          label: _busy
                              ? const CupertinoActivityIndicator(
                                  color: Colors.white,
                                )
                              : Text(
                                  v > 0
                                      ? '${_t('Ishyura', 'Pay', 'Payer')} ${_rwf(v + fee)}'
                                      : _t(
                                          'Andika amafaranga',
                                          'Enter the amount',
                                          'Saisissez le montant',
                                        ),
                                  style: const TextStyle(
                                    fontFamily: 'gilroy',
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _receiptView(PersonalSellerInfo s) {
    final r = _receipt!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 130,
          child: OverflowBox(
            maxWidth: 210,
            maxHeight: 210,
            child: SomaRobot(
              size: 210,
              color: SomaRobotColor.yellow,
              mood: SomaMood.jump,
            ),
          ),
        ),
        Text(
          _t('Byishyuwe!', 'Paid!', 'Payé !'),
          style: const TextStyle(
            fontFamily: 'gilroy',
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${_rwf((r['total'] as num?) ?? 0)} → ${s.name}',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'gilroy',
            fontSize: 16,
            color: Color(0xFF4A4F63),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${_t('Inomero', 'Reference', 'Référence')}: ${r['reference'] ?? ''}',
          style: const TextStyle(
            fontFamily: 'gilroy',
            fontSize: 13,
            color: _ink3,
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 54,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _ink,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              _t('Byarangiye', 'Done', 'Terminé'),
              style: const TextStyle(
                fontFamily: 'gilroy',
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Add money ────────────────────────────────────────────────────────────────

/// MoMo (any MTN/Airtel number, remembered) or the Somakadi wallet.
class _AddMoneySheet extends StatefulWidget {
  const _AddMoneySheet({required this.mainBalance});
  final double mainBalance;

  @override
  State<_AddMoneySheet> createState() => _AddMoneySheetState();
}

class _AddMoneySheetState extends State<_AddMoneySheet> {
  bool _momo = true;
  final _phone = TextEditingController();
  final _amount = TextEditingController();
  List<String> _saved = const [];
  bool _busy = false;
  String? _waitingTx;
  String _waitingNote = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    SavedMomoNumbers.load().then((list) {
      if (!mounted) return;
      setState(() {
        _saved = list;
        if (list.isNotEmpty && _phone.text.isEmpty)
          _phone.text = _pretty(list.first);
      });
    });
  }

  @override
  void dispose() {
    _phone.dispose();
    _amount.dispose();
    super.dispose();
  }

  static String _pretty(String n) {
    final d = localPhone(n);
    return d.length == 10
        ? '${d.substring(0, 4)} ${d.substring(4, 7)} ${d.substring(7)}'
        : d;
  }

  int get _value => int.tryParse(_amount.text) ?? 0;
  bool get _ok => _momo
      ? (validMomo(_phone.text) && _value >= 100)
      : (_value > 0 && _value <= widget.mainBalance);

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_momo) {
        final r = await PersonalApi.topup(_value, localPhone(_phone.text));
        await SavedMomoNumbers.remember(_phone.text);
        if (!mounted) return;
        setState(() {
          _waitingTx = '${r['transaction_id']}';
          _waitingNote = '${r['message'] ?? ''}';
        });
        await _follow();
      } else {
        final w = await PersonalApi.move(_value, 'in');
        if (mounted) Navigator.pop(context, w);
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Waits (up to 2 minutes) while the parent approves on their phone.
  Future<void> _follow() async {
    for (var i = 0; i < 40 && mounted; i++) {
      await Future<void>.delayed(const Duration(seconds: 3));
      if (!mounted) return;
      try {
        final s = await PersonalApi.topupStatus(_waitingTx!);
        if (s['status'] == 'success') {
          HapticFeedback.heavyImpact();
          if (mounted) Navigator.pop(context, {'balance': s['balance']});
          return;
        }
        if (s['status'] == 'failed') {
          if (mounted)
            setState(() {
              _waitingTx = null;
              _error = _t(
                'Ntibyakunze cyangwa wabihagaritse.',
                'The payment was not approved.',
                'Le paiement n’a pas été approuvé.',
              );
            });
          return;
        }
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _waitingTx = null;
        _error = _t(
          'Biracyategereje. Turabikumenyesha nibirangira.',
          'Still waiting. Your balance updates as soon as MoMo confirms.',
          'En attente. Le solde se met à jour dès que MoMo confirme.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            child: _waitingTx != null ? _waiting() : _form(),
          ),
        ),
      ),
    );
  }

  Widget _waiting() {
    final net = momoNetwork(_phone.text);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: Container(
            width: 40,
            height: 5,
            decoration: BoxDecoration(
              color: _line,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
        const SizedBox(height: 18),
        if (net != null)
          PaymentLogo(
            net == MomoNetwork.mtn ? PaymentBrand.mtn : PaymentBrand.airtel,
            height: 40,
          ),
        const SizedBox(height: 16),
        Text(
          _t(
            'Emeza kuri telefoni yawe',
            'Approve on your phone',
            'Approuvez sur votre téléphone',
          ),
          style: const TextStyle(
            fontFamily: 'gilroy',
            fontSize: 21,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${_rwf(_value)} · ${_pretty(_phone.text)}',
          style: const TextStyle(
            fontFamily: 'gilroy',
            fontSize: 15,
            color: Color(0xFF4A4F63),
          ),
        ),
        if (_waitingNote.contains('*182*'))
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              _t(
                'Cyangwa kanda *182*7*1#',
                'Or dial *182*7*1#',
                'Ou composez *182*7*1#',
              ),
              style: const TextStyle(
                fontFamily: 'gilroy',
                fontSize: 13.5,
                color: _ink3,
              ),
            ),
          ),
        const SizedBox(height: 22),
        const CupertinoActivityIndicator(radius: 13),
        const SizedBox(height: 10),
      ],
    );
  }

  Widget _form() {
    final net = momoNetwork(_phone.text);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Container(
            width: 40,
            height: 5,
            decoration: BoxDecoration(
              color: _line,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          _t('Ongeramo amafaranga', 'Add money', 'Ajouter de l’argent'),
          style: const TextStyle(
            fontFamily: 'gilroy',
            fontSize: 21,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
        const SizedBox(height: 14),
        // Where the money comes from
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: _canvas,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              for (final (momo, label) in [
                (true, 'MoMo'),
                (
                  false,
                  _t(
                    'Wallet ya Somakadi',
                    'Somakadi wallet',
                    'Portefeuille Somakadi',
                  ),
                ),
              ])
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() {
                      _momo = momo;
                      _error = null;
                    }),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _momo == momo
                            ? Colors.white
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontFamily: 'gilroy',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _momo == momo ? _ink : _ink3,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_momo) ...[
          Text(
            _t('Nimero ya MoMo', 'MoMo number', 'Numéro MoMo'),
            style: const TextStyle(
              fontFamily: 'gilroy',
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF4A4F63),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')),
              LengthLimitingTextInputFormatter(16),
            ],
            onChanged: (_) => setState(() {}),
            style: const TextStyle(
              fontFamily: 'gilroy',
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: _ink,
              letterSpacing: 0.5,
            ),
            decoration: InputDecoration(
              hintText: '078 123 4567',
              filled: true,
              fillColor: _canvas,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide.none,
              ),
              // The network's logo appears as soon as the number shows which one it is.
              suffixIcon: Semantics(
                label: net == null
                    ? null
                    : (net == MomoNetwork.mtn
                          ? 'MTN Mobile Money'
                          : 'Airtel Money'),
                child: ExcludeSemantics(
                  child: SizedBox(
                    width: 84,
                    height: 30,
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: net == null
                            ? const SizedBox(key: ValueKey('none'))
                            : PaymentLogo(
                                net == MomoNetwork.mtn
                                    ? PaymentBrand.mtn
                                    : PaymentBrand.airtel,
                                key: ValueKey(net),
                                height: 30,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
              suffixIconConstraints: const BoxConstraints(
                minHeight: 30,
                minWidth: 84,
              ),
            ),
          ),
          if (_saved.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final n in _saved)
                  GestureDetector(
                    onTap: () => setState(() => _phone.text = _pretty(n)),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(6, 5, 12, 5),
                      decoration: BoxDecoration(
                        color: localPhone(_phone.text) == n
                            ? _purple.withValues(alpha: 0.08)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: localPhone(_phone.text) == n
                              ? _purple.withValues(alpha: 0.4)
                              : _line,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (momoNetwork(n) != null)
                            PaymentLogo(
                              momoNetwork(n) == MomoNetwork.mtn
                                  ? PaymentBrand.mtn
                                  : PaymentBrand.airtel,
                              height: 20,
                            ),
                          const SizedBox(width: 6),
                          Text(
                            _pretty(n),
                            style: const TextStyle(
                              fontFamily: 'gilroy',
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (_phone.text.trim().length >= 3 && net == null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _t(
                  'Koresha MTN (078/079) cyangwa Airtel (072/073)',
                  'Use an MTN (078/079) or Airtel (072/073) number',
                  'Utilisez un numéro MTN (078/079) ou Airtel (072/073)',
                ),
                style: const TextStyle(
                  fontFamily: 'gilroy',
                  fontSize: 12.5,
                  color: Color(0xFFB45309),
                ),
              ),
            ),
          const SizedBox(height: 16),
        ] else ...[
          Text(
            '${_t('Biri muri wallet ya Somakadi', 'In your Somakadi wallet', 'Dans votre portefeuille Somakadi')}: ${_rwf(widget.mainBalance)}',
            style: const TextStyle(
              fontFamily: 'gilroy',
              fontSize: 13.5,
              color: _ink3,
            ),
          ),
          const SizedBox(height: 10),
        ],
        Text(
          _t('Amafaranga', 'Amount', 'Montant'),
          style: const TextStyle(
            fontFamily: 'gilroy',
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFF4A4F63),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _amount,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (_) => setState(() {}),
          style: const TextStyle(
            fontFamily: 'gilroy',
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
          decoration: InputDecoration(
            suffixText: 'RWF',
            hintText: '0',
            filled: true,
            fillColor: _canvas,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              _error!,
              style: const TextStyle(
                fontFamily: 'gilroy',
                fontSize: 13.5,
                color: Color(0xFFB45309),
              ),
            ),
          ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 56,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _purple,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            onPressed: _ok && !_busy ? _submit : null,
            child: _busy
                ? const CupertinoActivityIndicator(color: Colors.white)
                : Text(
                    _value > 0
                        ? '${_t('Ongeramo', 'Add', 'Ajouter')} ${_rwf(_value)}'
                        : _t('Ongeramo', 'Add money', 'Ajouter'),
                    style: const TextStyle(
                      fontFamily: 'gilroy',
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}
