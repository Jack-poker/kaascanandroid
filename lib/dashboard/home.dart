import 'package:kaascan/components/soma_wave_loader.dart';
import 'package:kaascan/components/payment_logos.dart';
import 'package:kaascan/services/soma_charge_reminder.dart';
import 'package:kaascan/services/soma_home_widget.dart';
import 'package:kaascan/services/student_messages.dart';
import 'package:kaascan/screens/messages_screen.dart';
import 'package:kaascan/components/soma_nav_connector.dart';
import 'package:kaascan/components/soma_robot.dart';
import 'dart:convert';
import 'dart:async';
import 'dart:math' as math;
import 'package:google_fonts/google_fonts.dart';
import 'package:kaascan/Auth/login.dart';
import 'package:kaascan/dashboard/profile.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:kaascan/widgets/cached_network_image_wrapper.dart';


import 'package:awesome_snackbar_content/awesome_snackbar_content.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:kaascan/Api/client.dart';
import 'package:kaascan/components/addStudent.dart' hide lightBlue, myOpblue;
import 'package:kaascan/components/deposit.dart' hide lightBlue, myOpblue;
import 'package:kaascan/components/depositProcess.dart';
import 'package:kaascan/components/withdraw.dart' hide lightBlue, myOpblue;
import 'package:kaascan/components/card_deposit.dart';
import 'package:kaascan/components/favorite_students_widget.dart';
import 'package:kaascan/dashboard/send_money_ui.dart';
import 'package:kaascan/dashboard/students.dart';
import 'package:kaascan/main.dart' hide lightBlue, myOpblue;
import 'package:kaascan/onBoradingScreen.dart' hide myOpblue;
import 'package:kaascan/provider/values_provider.dart';
import 'package:kaascan/screens/kaascan_ai.dart';
import 'package:provider/provider.dart';
import 'package:kaascan/splash.dart' hide lightBlue;
import 'package:modal_bottom_sheet/modal_bottom_sheet.dart';
import 'package:phone_form_field/phone_form_field.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:lottie/lottie.dart';
import 'package:super_animated_navigation_bar/super_animated_navigation_bar.dart';
import 'package:http/http.dart' as http;

import 'package:intl/intl.dart';
import 'package:showcaseview/showcaseview.dart';
import '../services/language_service.dart';
import '../screens/language_selector_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';
import 'package:kaascan/components/soma_chat_background.dart';
import 'package:kaascan/components/parent_avatar.dart';
import 'package:kaascan/Auth/unified_auth.dart';
import 'package:kaascan/controllers/ads_controller.dart';
import 'package:kaascan/models/ad_item.dart';
import 'package:get/get.dart';

class HomeScreen extends StatefulWidget {
  final bool isPay;
  const HomeScreen({super.key, this.isPay = false});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  bool _appLoading = true;
  double accountBalance = 0.0;
  String accountCurrency = "RWF";
  List<Map<String, dynamic>> listStudent = [];
  final String _phoneNumber = "";
  final bool _balanceVisible = true;
  final bool _showNotificationCard = true;
  String _userId = ""; // New state for Real User ID
  String? _profilePicUrl;

  late AnimationController _balanceAnimationController;
  late Animation<double> _balanceAnimation;
  late AnimationController _cardAnimationController;
  late Animation<double> _cardSlideAnimation;
  late Animation<double> _cardFadeAnimation;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  late AnimationController _notificationAnimationController;
  late Animation<double> _notificationSlideAnimation;
  late Animation<double> _notificationFadeAnimation;

  final GlobalKey _addStudentKey = GlobalKey();
  final bool _tutorialShown = false;

  late PageController _adsPageController;
  Timer? _adsTimer;
  int _currentAdIndex = 0;
  final AdsController _adsController = Get.find<AdsController>();
  bool _showFeatured = true;
  bool _dismissedForSession = false;

  // Premium color palette: Coinbase Blue & OrangeRed
  static const Color brandBlue = Color(0xFF0052FF); // Coinbase Blue
  static const Color brandOrange = Color(0xFFFF4500); // OrangeRed
  static Color get myColor => somaAppColor;
  static const Color myWhite = Color(0xFFFFFFFF);
  static const Color myBlack = Color(0xFF0052FF);
  static const Color deepNavy = Color(0xFF11142D);
  static const Color softGray = Color(0xFF808191);
  static const Color lightGray = Color(0xFFF4F7FF);
  static const Color cloudWhite = Color(0xFFFFFFFF);
  static const Color successGreen = Color(
    0xFF065F46,
  ); // Beautiful Dark Emerald Green
  static const Color purpleAccent = Color(0xFF7B61FF);

  @override
  void initState() {
    super.initState();
    _initProfile();
    _fetchTransactions();

    // Balance animation
    _balanceAnimationController = AnimationController(
      duration: const Duration(milliseconds: 2000),
      vsync: this,
    );
    _balanceAnimation = CurvedAnimation(
      parent: _balanceAnimationController,
      curve: Curves.easeOutCubic,
    );

    // Card animation
    _cardAnimationController = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );
    _cardSlideAnimation = Tween<double>(begin: 80, end: 0).animate(
      CurvedAnimation(
        parent: _cardAnimationController,
        curve: Curves.easeOutBack,
      ),
    );
    _cardFadeAnimation = CurvedAnimation(
      parent: _cardAnimationController,
      curve: Curves.easeIn,
    );

    // Pulse animation for FAB
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInCubic),
    );

    if (widget.isPay) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkDepositAlert();
      });
    }

    _adsPageController = PageController(initialPage: 0);
    _loadFeaturedSetting();
    _startAdsTimer();
  }

  Future<void> _loadFeaturedSetting() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _showFeatured = prefs.getBool('show_featured_updates') ?? true;
      });
    }
  }

  void _startAdsTimer() {
    _adsTimer?.cancel();
    _adsTimer = Timer.periodic(const Duration(seconds: 5), (timer) {
      final readyAds = _adsController.readyAds;
      int totalItems = readyAds.length + 1; // +1 for default ad

      if (totalItems > 1) {
        _currentAdIndex = (_currentAdIndex + 1) % totalItems;
        if (_adsPageController.hasClients) {
          _adsPageController.animateToPage(
            _currentAdIndex,
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeInOutQuart,
          );
        }
      }
    });
  }

  List<dynamic> recentTransactions = [];
  Future<void> _fetchTransactions() async {
    try {
      final token = await _getAccountToken();
      if (token != null) {
        final client = backendClient();
        final response = await client.walletTransactions(token);
        if (response.statusCode == 200) {
          final data = response.data;
          // Harmonize: Check both likely keys for transactions
          final List rawTransactions =
              data['transactions'] ?? data['data'] ?? [];

          if (!mounted) return;
          setState(() {
            recentTransactions =
                List<Map<String, dynamic>>.from(rawTransactions).where((tx) {
                  // Read both amount_sent (new API) and amount (old API)
                  final raw = (tx['amount_sent'] ?? tx['amount'] ?? 0);
                  final amount = (raw is num)
                      ? raw.toDouble()
                      : double.tryParse(raw.toString()) ?? 0.0;
                  return amount != 0; // Filter out 0-amount transactions
                }).toList();
          });
        }
      }
    } catch (e) {
      print("Error fetching transactions: $e");
    }
  }

  @override
  void dispose() {
    _balanceAnimationController.dispose();
    _cardAnimationController.dispose();
    _pulseController.dispose();
    _adsPageController.dispose();
    _adsTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkDepositAlert() async {
    final tempStorage = await SharedPreferences.getInstance();
    final shouldShowAlert = tempStorage.getBool("deposit_alert") ?? false;
    if (shouldShowAlert && mounted) {
      await _showPaymentSuccessDialog(context);
    }
  }

  Future<String?> _getAccountToken() async {
    final tempStorage = await SharedPreferences.getInstance();
    return tempStorage.getString("login_token");
  }

  Future<void> _showPaymentSuccessDialog(BuildContext context) async {
    await showDialog(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext context) {
        return Dialog(
          backgroundColor: Colors.transparent,
          child: Container(
            padding: EdgeInsets.all(32.0),
            decoration: BoxDecoration(
              color: myWhite,
              borderRadius: BorderRadius.circular(28),
              // boxShadow: [
              //   BoxShadow(
              //     color: successGreen.withOpacity(0.3),
              //     blurRadius: 30,
              //     offset: Offset(0, 15),
              //   ),
              // ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [successGreen.withValues(alpha: 0.2), lightBlue],
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.check_circle_rounded,
                    size: 72,
                    color: successGreen,
                  ),
                ),
                SizedBox(height: 24),
                Text(
                  "Payment Successful!",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: deepNavy,
                    fontFamily: "gilroy",
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  "Your transaction was completed successfully",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: softGray,
                    fontFamily: "gilroy",
                  ),
                ),
                SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: successGreen,
                      foregroundColor: myWhite,
                      padding: EdgeInsets.symmetric(vertical: 18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 0,
                    ),
                    onPressed: () async {
                      final tempStorage = await SharedPreferences.getInstance();
                      await tempStorage.setBool("deposit_alert", false);
                      if (!mounted) return;
                      Navigator.pop(context);
                    },
                    child: Text(
                      "Awesome!",
                      style: TextStyle(
                        color: myWhite,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        fontFamily: "gilroy",
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  final String n8nUrl = "https://automation.kaascan.com/webhook/student-track";

  Future<void> _initProfile() async {
    final accountToken = await _getAccountToken();
    if (accountToken == null) {
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const loginScreen()),
        );
      }
      return;
    }

    try {
      final app = backendClient();
      final balance = await app.walletBalance(accountToken);
      final students = await app.studentsLinked(accountToken);

   
      final profile = await app.Profile(accountToken);

      final profileData = profile.data['data'] ?? profile.data['profile'] ?? {};

      // STRICT SENSOR: Ensure this is a Parent Account
      if (profileData['role'] == 'merchant') {
        print("CRITICAL: Merchant detected in Parent Dashboard. Logging out.");
        final tempStorage = await SharedPreferences.getInstance();
        await tempStorage.clear(); // Clear all data
        await SomaHomeWidget.clear();
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              languageService.t(
                'auth.merchant_account_error',
                fallback: "Please log in as a Parent to access this dashboard.",
              ),
            ),
            backgroundColor: Colors.lightGreen,
            duration: Duration(seconds: 5),
          ),
        );

        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (context) => const loginScreen()),
          (route) => false,
        );
        return;
      }

      if (!mounted) return;

      setState(() {
        _userId = profileData['username'] ?? profileData['phone'] ?? "";
        _profilePicUrl = profileData['profile_picture'] ?? profileData['avatar_url'];

        accountBalance = (balance.data["balance"] as num?)?.toDouble() ?? 0.0;
        accountCurrency = balance.data["currency"] ?? "RWF";
        listStudent = List<Map<String, dynamic>>.from(
          students.data["students"] ?? [],
        );
        _appLoading = false;
      });

      // Start animations
      _balanceAnimationController.forward();
      _cardAnimationController.forward();
    } catch (e) {
      print("Error loading profile: $e");
      if (mounted) {
        setState(() => _appLoading = false);
      }
    }
  }

  String _formatCurrency(double amount) {
    return NumberFormat('#,###').format(amount);
  }

  void _showNotifications() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => NotificationsScreen()),
    );
  }

  void _showSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => SettingsScreen()),
    ).then((_) => _loadFeaturedSetting());
  }

  double get _totalStudentBalance => listStudent.fold(
        0.0,
        (sum, s) => sum + ((s['account_balance'] as num?)?.toDouble() ?? 0.0),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            await _initProfile();
            await _fetchTransactions();
          },
          color: const Color(0xFFE53935),
          child: Skeletonizer(
            enabled: _appLoading,
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildGradientHeader(),
                  _buildVirtualCard(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 28),
                        _buildActionButtons(),
                        const SizedBox(height: 32),
                        _buildHistorySection(),
                        const SizedBox(height: 28),
                        _buildStudentsSection(),
                        const SizedBox(height: 120),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── gradient header (avatar | Balance | bell + balance amount + badge) ──────
  Widget _buildGradientHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 56),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFFD32F2F), Color(0xFFFF7043)],
          begin: Alignment.topLeft,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Column(
        children: [
          // top bar
          Row(
            children: [
              GestureDetector(
                onTap: _showSettings,
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 2),
                    color: Colors.white.withValues(alpha: 0.2),
                  ),
                  child: ClipOval(
                    child: _profilePicUrl != null && _profilePicUrl!.isNotEmpty
                        ? CachedNetworkImageWrapper(
                            imageUrl: _profilePicUrl!,
                            fit: BoxFit.cover,
                            errorWidget: _avatarFallback(),
                            placeholder: _avatarFallback(),
                          )
                        : _avatarFallback(),
                  ),
                ),
              ),
              const Spacer(),
              const Text(
                'Balance',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontFamily: 'gilroy',
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: _showNotifications,
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(CupertinoIcons.bell, color: Colors.white, size: 20),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          // balance amount
          AnimatedBuilder(
            animation: _balanceAnimation,
            builder: (_, __) {
              final display = accountBalance * _balanceAnimation.value;
              return RichText(
                text: TextSpan(
                  children: [
                    TextSpan(
                      text: _formatCurrency(display),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 46,
                        fontWeight: FontWeight.w900,
                        fontFamily: 'gilroy',
                        letterSpacing: -1,
                      ),
                    ),
                    const TextSpan(
                      text: ' RWF',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        fontFamily: 'gilroy',
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          // badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.arrow_outward_rounded, color: Colors.white, size: 14),
                const SizedBox(width: 4),
                Text(
                  listStudent.isEmpty
                      ? 'No students yet'
                      : '${listStudent.length} student${listStudent.length != 1 ? "s" : ""} linked',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontFamily: 'gilroy',
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _avatarFallback() {
    final initials = _userId.isNotEmpty ? _userId[0].toUpperCase() : 'S';
    return Container(
      color: Colors.white.withValues(alpha: 0.3),
      child: Center(
        child: Text(
          initials,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            fontFamily: 'gilroy',
          ),
        ),
      ),
    );
  }

  // ── stacked virtual card (overlaps bottom of gradient) ───────────────────────
  Widget _buildVirtualCard() {
    final cardNum = _userId.isNotEmpty && _userId.length >= 4
        ? _userId.substring(_userId.length - 4)
        : '0000';

    return Transform.translate(
      offset: const Offset(0, -48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Stack(
          children: [
            // back card (slightly visible)
            Positioned(
              left: 12,
              right: 12,
              top: 6,
              child: Container(
                height: 100,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFCDD2),
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
            // front card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFFB74D), Color(0xFFFF8A65)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFFF7043).withValues(alpha: 0.35),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '•••• •••• ••••  $cardNum',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontFamily: 'gilroy',
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${DateTime.now().month.toString().padLeft(2, '0')} / ${(DateTime.now().year + 5).toString().substring(2)}',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 14,
                          fontFamily: 'gilroy',
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Image.asset(
                        'assets/brand/somakadi-mono-white.png',
                        height: 24,
                        color: Colors.white,
                        errorBuilder: (_, __, ___) => const Text(
                          'SOMAKADI',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontFamily: 'gilroy',
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBalanceCard() {
    final total = _totalStudentBalance;
    final avgBalance =
        listStudent.isEmpty ? 0.0 : total / listStudent.length;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0022FF), Color(0xFF3D5AFE)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Your Wallet',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.75),
                  fontSize: 13,
                  fontFamily: 'gilroy',
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  accountCurrency,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontFamily: 'gilroy',
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          AnimatedBuilder(
            animation: _balanceAnimation,
            builder: (_, __) => Text(
              _formatCurrency(accountBalance * _balanceAnimation.value),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 38,
                fontWeight: FontWeight.w900,
                fontFamily: 'gilroy',
                letterSpacing: -0.5,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(30),
            child: InkWell(
              borderRadius: BorderRadius.circular(30),
              onTap: _appLoading ? null : _showModernWithdraw,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(CupertinoIcons.arrow_up_right_circle_fill,
                        size: 18, color: myColor),
                    const SizedBox(width: 8),
                    Text(
                      languageService.t('home.withdraw',
                          fallback: "Withdraw"),
                      style: TextStyle(
                        color: myColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'gilroy',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Container(
              height: 1,
              color: Colors.white.withOpacity(0.18)),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Students Total',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.7),
                        fontSize: 12,
                        fontFamily: 'gilroy',
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_formatCurrency(total)} RWF',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'gilroy',
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${listStudent.length} Student${listStudent.length != 1 ? "s" : ""}',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.7),
                      fontSize: 12,
                      fontFamily: 'gilroy',
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_formatCurrency(avgBalance)} avg',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.9),
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'gilroy',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showContactInfo() {
    showDialog(
      context: context,
      builder: (ctx) {
        return Dialog(
          backgroundColor: const Color.fromARGB(0, 255, 255, 255),
          child: Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [myColor, Color(0xFF6B8CFF)],
              ),
              borderRadius: BorderRadius.circular(28),
              // boxShadow: const [
              //   BoxShadow(
              //     color: myColor,
              //     blurRadius: 30,
              //     offset: Offset(0, 15),
              //   ),
              // ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: myWhite,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    CupertinoIcons.mail_solid,
                    color: Colors.lightGreen,
                    size: 48,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  languageService.t('home.contact_us', fallback: 'Contact Us'),
                  style: const TextStyle(
                    fontFamily: "gilroy",
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    color: myWhite,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Text(
                  languageService.t(
                    'home.need_help',
                    fallback: 'Need help? Get in touch with us!',
                  ),
                  style: TextStyle(
                    fontFamily: "gilroy-light",
                    fontSize: 16,
                    color: myWhite.withValues(alpha: 0.95),
                    height: 1.6,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: myWhite.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Icon(
                            CupertinoIcons.mail,
                            color: myWhite,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  languageService.t(
                                    'home.email',
                                    fallback: 'Email',
                                  ),
                                  style: TextStyle(
                                    fontFamily: "gilroy-light",
                                    fontSize: 12,
                                    color: myWhite.withValues(alpha: 0.7),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  "info@kaascan.com",
                                  style: TextStyle(
                                    fontFamily: "gilroy",
                                    fontSize: 16,
                                    color: myWhite,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Icon(
                            CupertinoIcons.phone,
                            color: myWhite,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  languageService.t(
                                    'home.phone',
                                    fallback: 'Support',
                                  ),
                                  style: TextStyle(
                                    fontFamily: "gilroy-light",
                                    fontSize: 12,
                                    color: myWhite.withValues(alpha: 0.7),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  "0790467621",
                                  style: TextStyle(
                                    fontFamily: "gilroy",
                                    fontSize: 16,
                                    color: myWhite,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Icon(
                            CupertinoIcons.globe,
                            color: myWhite,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  languageService.t(
                                    'home.website',
                                    fallback: 'Website',
                                  ),
                                  style: TextStyle(
                                    fontFamily: "gilroy-light",
                                    fontSize: 12,
                                    color: myWhite.withValues(alpha: 0.7),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  "www.kaascan.com",
                                  style: TextStyle(
                                    fontFamily: "gilroy",
                                    fontSize: 16,
                                    color: myWhite,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: myWhite,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 0,
                    ),
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: Text(
                      languageService.t('common.close', fallback: 'Close'),
                      style: TextStyle(
                        fontFamily: "gilroy-light",
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: myColor,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The Somakadi logo (never translated).
            Image.asset('assets/brand/somakadi-on-light.png', height: 30, semanticLabel: 'Somakadi'),
            const SizedBox(height: 4),
            if (_userId.isNotEmpty)
              Text(
                "ID: $_userId",
                style: TextStyle(
                  color: const Color.fromARGB(166, 0, 17, 255),
                  fontSize: 12,
                  fontFamily: "gilroy",
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
          ],
        ),
        Row(
          children: [
            IconButton(
              onPressed: _showContactInfo,
              icon: const Icon(
                CupertinoIcons.info_circle,
                color: myBlack,
                size: 24,
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _showSettings,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color.fromARGB(255, 0, 30, 255),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.settings_rounded,
                      color: myWhite,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      languageService.t(
                        'settings.settings',
                        fallback: 'Settings',
                      ),
                      style: const TextStyle(
                        color: myWhite,
                        fontFamily: "gilroy",
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAdsSection() {
    if (!_showFeatured || _dismissedForSession) return const SizedBox.shrink();

    return Obx(() {
      final readyAds = _adsController.readyAds;
      int itemCount = readyAds.length + 1;

      return SizedBox(
        height: 180,
        width: double.infinity,
        child: PageView.builder(
          controller: _adsPageController,
          itemCount: itemCount,
          onPageChanged: (index) {
            _currentAdIndex = index;
          },
          itemBuilder: (context, index) {
            if (index == 0) {
              return _buildDefaultAd();
            }
            final ad = readyAds[index - 1];
            return _buildDynamicAd(ad);
          },
        ),
      );
    });
  }

  Widget _buildDefaultAd() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [Color(0xFF0022FF), Color.fromARGB(255, 156, 188, 244)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        // boxShadow: [
        //   BoxShadow(
        //     color: const Color(0xFF0022FF).withOpacity(0.3),
        //     blurRadius: 20,
        //     offset: const Offset(0, 10),
        //   ),
        // ],
      ),
      child: Stack(
        children: [
          if (!_appLoading)
            Positioned(
              right: -20,
              top: -20,
              child: Icon(
                Icons.savings_rounded,
                size: 150,
                color: const Color.fromARGB(255, 255, 255, 255),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.lightGreen,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    languageService.t('home.featured', fallback: 'Featured'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      fontFamily: "gilroy-light",
                    ),
                  ),
                ),
                Spacer(),
                Text(
                  languageService.t(
                    'home.ads_title',
                    fallback: "Secure Future For\nYour Children",
                  ),
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: "gilroy",
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    height: 1.2,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  languageService.t(
                    'home.ads_subtitle',
                    fallback: "Safe & secure transfers",
                  ),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontFamily: "gilroy-light",
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: 12,
            right: 12,
            child: GestureDetector(
              onTap: () {
                setState(() {
                  _dismissedForSession = true;
                });
              },
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close, color: Colors.white, size: 16),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDynamicAd(AdItem ad) {
    return GestureDetector(
      onTap: () async {
        if (ad.actionUrl != null) {
          Uri uri = Uri.parse(ad.actionUrl!);
          if (await canLaunchUrl(uri)) {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
          }
        }
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: Colors.white,
          // boxShadow: [
          //   BoxShadow(
          //     color: Colors.black.withOpacity(0.1),
          //     blurRadius: 10,
          //     offset: const Offset(0, 5),
          //   ),
          // ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            children: [
              _buildAdContent(ad),
              if (ad.title != null || ad.subtitle != null)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.8),
                          Colors.transparent,
                        ],
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (ad.title != null)
                          Text(
                            ad.title!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              fontFamily: "gilroy",
                            ),
                          ),
                        if (ad.subtitle != null)
                          Text(
                            ad.subtitle!,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 12,
                              fontFamily: "gilroy-light",
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              Positioned(
                top: 12,
                left: 12,
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    languageService.t('home.featured', fallback: "Featured"),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _dismissedForSession = true;
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close,
                      color: Colors.white,
                      size: 16,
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

  Widget _buildAdContent(AdItem ad) {
    switch (ad.type) {
      case AdType.image:
      case AdType.gif:
        return CachedNetworkImageWrapper(
          imageUrl: ad.url!,
          width: double.infinity,
          height: double.infinity,
          fit: BoxFit.cover,
          placeholder: Center(
            child: SomaWaveLoader(color: brandBlue, size: 44),
          ),
          errorWidget: Center(child: Icon(Icons.error_outline, color: softGray)),
        );
      case AdType.lottie:
        return Lottie.network(
          ad.url!,
          width: double.infinity,
          height: double.infinity,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return Center(child: Icon(Icons.error_outline, color: softGray));
          },
        );
      default:
        return Container(color: brandBlue);
    }
  }

  Future<void> _showStudentDeposit(Map<String, dynamic> student) async {
    // Show payment method picker first
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _PaymentMethodPicker(
        student: student,
        onMoMo: () {
          Navigator.pop(ctx);
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) => SendMoneySheet(
              student: student,
              parentBalance: accountBalance,
              parentName: languageService.t('common.parent', fallback: "Parent"),
              onTransferSuccess: () {
                _initProfile();
                _fetchTransactions();
              },
            ),
          );
        },
        onCard: () {
          Navigator.pop(ctx);
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) => CardDepositSheet(
              student: student,
              onSuccess: () {
                _initProfile();
                _fetchTransactions();
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildActionButtons() {
    return Row(
      children: [
        Expanded(
          child: _buildActionButton(
            label: 'Deposit',
            icon: Icons.arrow_upward_rounded,
            onTap: _showModernDeposit,
            btn_color: const Color(0xFFE53935),
            text_color: Colors.white,
            icon_color: Colors.white,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildActionButton(
            label: 'Transfer',
            icon: Icons.swap_vert_rounded,
            onTap: () => openAddStudentDialog(context, deepNavy),
            btn_color: Colors.white,
            text_color: const Color(0xFF11142D),
            icon_color: const Color(0xFF11142D),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildActionButton(
            label: 'Withdraw',
            icon: Icons.arrow_downward_rounded,
            onTap: _showModernWithdraw,
            btn_color: Colors.white,
            text_color: const Color(0xFF11142D),
            icon_color: const Color(0xFF11142D),
          ),
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    required Color btn_color,
    required Color text_color,
    required Color icon_color,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 60,
        decoration: BoxDecoration(
          color: btn_color,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(width: 1, color: Color.fromARGB(41, 0, 0, 0)),
          // boxShadow: [
          //   BoxShadow(
          //     color: Colors.black.withOpacity(0.02),
          //     blurRadius: 10,
          //     offset: const Offset(0, 4),
          //   ),
          // ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: icon_color, size: 20),
            const SizedBox(width: 10),
            Text(
              label,
              style: GoogleFonts.spaceGrotesk(
                color: text_color,

                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPromoBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color.fromARGB(255, 0, 13, 255),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  languageService.t(
                    'home.promo_title',
                    fallback: "Sending money made easy",
                  ),
                  style: const TextStyle(
                    color: myWhite,
                    fontFamily: "gilroy-light",
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  languageService.t(
                    'home.promo_subtitle',
                    fallback:
                        "Send money to your students instantly and track their spending.",
                  ),
                  style: TextStyle(
                    color: myWhite,
                    fontFamily: "gilroy-light",
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 2),
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              color: const Color.fromARGB(34, 255, 255, 255),
              shape: BoxShape.circle,
            ),
            child: Visibility(
              visible: !_appLoading,
              child: Lottie.asset(
                'assets/animations/send_money.json',
                fit: BoxFit.cover,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSendAgainSection() {
    return Container(
      decoration: BoxDecoration(
        image: DecorationImage(
          fit: BoxFit.cover,
          image: AssetImage("assets/cardds.png"),
        ),
        color: Color.fromARGB(255, 0, 81, 255),

        borderRadius: BorderRadius.all(Radius.circular(20)),
      ),
      padding: EdgeInsets.all(40),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.lightGreen.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Color.fromARGB(255, 255, 255, 255)),
                ),
                child: Text(
                  languageService.t('home.send_again', fallback: "SEND AGAIN"),
                  style: const TextStyle(
                    color: Color.fromARGB(255, 255, 255, 255),
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    fontFamily: "gilroy-light",
                  ),
                ),
              ),
              GestureDetector(
                onTap: () => openAddStudentDialog(context, deepNavy),
                child: Row(
                  children: [
                    const Icon(
                      Icons.add,
                      color: Color.fromARGB(255, 255, 255, 255),
                      size: 16,
                    ),
                    SizedBox(width: 4),
                    Text(
                      languageService.t('common.add', fallback: "Add"),
                      style: const TextStyle(
                        color: Color.fromARGB(255, 255, 255, 255),
                        fontFamily: "gilroy",
                        fontSize: 14,
                        // fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 150,
            child: listStudent.isEmpty
                ? _buildEmptyAvatars()
                : ListView.builder(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: listStudent.length,
                    itemBuilder: (context, index) {
                      final student = listStudent[index];
                      return GestureDetector(
                        onTap: () => _showStudentDeposit(student),
                        child: Container(
                          width: 100,
                          margin: const EdgeInsets.only(right: 16),
                          child: Column(
                            children: [
                              // Ultra-Premium Layered Avatar
                              Container(
                                width: 120,
                                height: 100,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color.fromARGB(
                                    255,
                                    255,
                                    255,
                                    255,
                                  ),
                                  // borderRadius: BorderRadius.all(
                                  //   Radius.circular(4),
                                  // ),
                                  border: Border.all(
                                    color: const Color.fromARGB(
                                      255,
                                      0,
                                      0,
                                      0,
                                    ).withValues(alpha: 0.08),
                                    width: 1.5,
                                  ),
                                  // boxShadow: [
                                  //   BoxShadow(
                                  //     color: brandBlue.withOpacity(0.06),
                                  //     blurRadius: 15,
                                  //     offset: const Offset(0, 8),
                                  //   ),
                                  // ],
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(2.5),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      image: DecorationImage(
                                        image: student['profile_picture'] != null
                                            ? CachedNetworkImageProvider(
                                                student['profile_picture'],
                                              )
                                            : const AssetImage(
                                                    "assets/images/icons8-avatar-100.png",
                                                  )
                                                  as ImageProvider,
                                        fit: BoxFit.cover,
                                        onError: (exception, stackTrace) {
                                          // Handle silently
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 20),
                              Text(
                                student['student_name']?.split(' ')[0] ??
                                    "Student",
                                style: const TextStyle(
                                  color: Color.fromARGB(255, 255, 255, 255),
                                  fontFamily: "gilroy",
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyAvatars() {
    return Row(
      children: [
        GestureDetector(
          onTap: () => openAddStudentDialog(context, deepNavy),
          child: Container(
            width: 160,
            height: 160,
            decoration: BoxDecoration(
              color: myWhite,
              shape: BoxShape.circle,
              border: Border.all(
                color: softGray.withValues(alpha: 0.2),
                style: BorderStyle.solid,
              ),
            ),
            child: Image.asset(
              'assets/images/People search-cuate.png',
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(width: 16),
        Text(
          languageService.t('home.no_students', fallback: "No students yet"),
          style: const TextStyle(
            color: softGray,
            fontFamily: "gilroy",
            fontSize: 14,
          ),
        ),
      ],
    );
  }

  Widget _buildHistorySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              languageService.t(
                'home.history_transaction',
                fallback: "History transaction",
              ),
              style: const TextStyle(
                color: deepNavy,
                fontSize: 18,
                fontWeight: FontWeight.w900,
                fontFamily: "gilroy",
              ),
            ),
            TextButton(
              onPressed: _showNotifications,
              child: Text(
                languageService.t('common.view_all', fallback: "see more"),
                style: const TextStyle(
                  color: brandBlue,
                  fontFamily: "gilroy",
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        recentTransactions.isEmpty
            ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(height: 50),
                    Image.asset("assets/images/plc.png"),
                    const SizedBox(height: 16),
                    Text(
                      languageService.t(
                        'transactions.empty_title',
                        fallback: "No Transactions Yet",
                      ),
                      style: const TextStyle(
                        color: Colors.lightGreen,
                        fontFamily: "gilroy",
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),

                    SizedBox(
                      width: 400,
                      child: Text(
                        languageService.t(
                          'transactions.empty_subtitle',
                          fallback:
                              "Your recent transactions will appear here once you make a payment or transfer.",
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color.fromARGB(255, 0, 17, 255),
                          fontFamily: "gilroy-light",
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: math.min(5, recentTransactions.length),
                itemBuilder: (context, index) {
                  final t = recentTransactions[index];
                  // Read both amount_sent (new API) and amount (old API)
                  final raw = (t['amount_sent'] ?? t['amount'] ?? 0);
                  final amount = (raw is num)
                      ? raw.toDouble()
                      : double.tryParse(raw.toString()) ?? 0.0;
                  final isNegative = amount < 0;
                  final status =
                      (t['transaction_status'] ?? t['status'] ?? 'pending')
                          .toString()
                          .toLowerCase();

                  Color cardBg;
                  Color iconBg;
                  Color iconColor;
                  IconData statusIcon;

                  if (status == 'failed') {
                    cardBg = const Color(0xFFFFEBEE); // Super light red
                    iconBg = const Color.fromARGB(255, 0, 26, 255); // Vivid red
                    iconColor = Colors.white;
                    statusIcon = Icons.close_rounded;
                  } else if (status == 'pending') {
                    cardBg = const Color(0xFFFFF3E0); // Super light orange
                    iconBg = Color.fromARGB(255, 0, 26, 255);
                    iconColor = Colors.white;
                    statusIcon = Icons.sync_rounded;
                  } else {
                    // Success / Completed
                    if (isNegative) {
                      cardBg = cardBg = const Color(0xFFFFF3E0);
                      iconBg = Color.fromARGB(255, 255, 55, 0);
                      iconColor = Colors.white;
                      statusIcon = Icons.arrow_upward_rounded;
                    } else {
                      cardBg = const Color(
                        0xFFE8F5E9,
                      ); // Light green for funds received
                      iconBg = const Color(
                        0xFF2E7D32,
                      ); // Darker green icon unit
                      iconColor = const Color(0xFF69F0AE); // Bright mint icon
                      statusIcon = Icons.arrow_downward_rounded;
                    }
                  }

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(24),
                      // boxShadow: [
                      //   BoxShadow(
                      //     color: Colors.black.withOpacity(0.03),
                      //     blurRadius: 15,
                      //     offset: const Offset(0, 8),
                      //   ),
                      // ],
                      border: Border.all(
                        color: (isNegative ? brandOrange : brandBlue)
                            .withValues(alpha: 0.1),
                        width: 1.2,
                      ),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      leading: Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: iconBg,
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(14),
                            topRight: Radius.circular(18),
                            bottomLeft: Radius.circular(18),
                            bottomRight: Radius.circular(8),
                          ),
                        ),
                        child: Icon(statusIcon, color: iconColor, size: 20),
                      ),
                      title: Text(
                        t['description'] ??
                            (isNegative ? "Payment Sent" : "Funds Received"),
                        style: const TextStyle(
                          color: deepNavy,
                          fontFamily: "gilroy-light",
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4.0),
                        child: Text(
                          _formatDate(t['timestamp']),
                          style: TextStyle(
                            color: softGray,
                            fontFamily: "gilroy",
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            "${isNegative ? '-' : '+'} ${_formatCurrency(amount.abs())}",
                            style: TextStyle(
                              color: isNegative ? brandOrange : brandBlue,
                              fontFamily: "gilroy-light",
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 6),
                          _buildStatusBadge(status),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ],
    );
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null) return "Unknown date";
    try {
      final date = DateTime.parse(dateStr);
      return DateFormat('MMMM d - HH:mm').format(date);
    } catch (_) {
      return "Recent";
    }
  }

  Widget _buildStatusBadge(String status) {
    Color bgColor;
    Color textColor;
    String label = status.toUpperCase();

    switch (status.toLowerCase()) {
      case 'completed':
      case 'success':
      case 'successful':
        bgColor = const Color.fromARGB(255, 2, 132, 0).withValues(alpha: 0.1);
        textColor = const Color.fromARGB(255, 2, 132, 0);
        break;
      case 'pending':
      case 'in progress':
      case 'processing':
        bgColor = brandOrange.withValues(alpha: 0.1);
        textColor = brandOrange;
        break;
      case 'failed':
        bgColor = Colors.redAccent.withValues(alpha: 0.1);
        textColor = Colors.redAccent;
        break;
      default:
        bgColor = softGray.withValues(alpha: 0.1);
        textColor = softGray;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: textColor.withValues(alpha: 0.1), width: 0.5),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: "gilroy-light",
          fontSize: 9,
          fontWeight: FontWeight.w900,
          color: textColor,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  void _showModernDeposit() {
    showCupertinoModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.92,
        decoration: const BoxDecoration(
          color: myWhite,
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 50,
              height: 5,
              decoration: BoxDecoration(
                color: softGray.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(height: 8),
            const Expanded(child: Deposit()),
          ],
        ),
      ),
    );
  }

  Future<void> _showModernWithdraw() async {
    await showCupertinoModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.92,
        decoration: const BoxDecoration(
          color: myWhite,
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 50,
              height: 5,
              decoration: BoxDecoration(
                color: softGray.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(height: 8),
            const Expanded(child: WithdrawPage()),
          ],
        ),
      ),
    );
    if (mounted) {
      await _initProfile();
      await _fetchTransactions();
    }
  }

  Widget _buildStudentsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "My Students",
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: deepNavy,
                    fontFamily: "gilroy-light",
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  listStudent.isEmpty
                      ? "No students added yet"
                      : "${listStudent.length} ${listStudent.length == 1 ? 'student' : 'students'}",
                  style: TextStyle(
                    fontSize: 14,
                    color: softGray,
                    fontFamily: "gilroy",
                  ),
                ),
              ],
            ),
            if (listStudent.isNotEmpty)
              TextButton.icon(
                onPressed: () {
                  currentIndex.value = 1;
                },
                icon: Icon(
                  Icons.arrow_forward_rounded,
                  size: 18,
                  color: myColor,
                ),
                label: Text(
                  "View All",
                  style: TextStyle(
                    color: myColor,
                    fontFamily: "gilroy",
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
        SizedBox(height: 16),
        if (listStudent.isEmpty && !_appLoading)
          _buildEmptyStudentsState()
        else
          FavoriteStudentsWidget(
            students: _appLoading
                ? List.generate(
                    3,
                    (index) => {
                      "student_name": "Loading Name",
                      "school_name": "Loading School",
                      "account_balance": 0.0,
                    },
                  )
                : listStudent,
            onAddStudent: () =>
                openAddStudentDialog(context, Colors.lightGreen),
            onStudentTap: (index) {
              if (_appLoading) return;
              currentIndex.value = 1;
            },
          ),
      ],
    );
  }

  Widget _buildEmptyStudentsState() {
    return Container(
      padding: EdgeInsets.all(20),
      // decoration: BoxDecoration(
      //   gradient: LinearGradient(
      //     begin: Alignment.topLeft,
      //     end: Alignment.bottomRight,
      //     colors: [myWhite, myWhite],
      //   ),
      //   borderRadius: BorderRadius.circular(28),
      //   // border: Border.all(color: myColor.withOpacity(0.1), width: 2),
      // ),
      child: Column(
        children: [
          Container(
            padding: EdgeInsets.all(30),
            // decoration: BoxDecoration(
            //   gradient: LinearGradient(
            //     colors: [
            //       const Color.fromARGB(0, 0, 34, 255).withOpacity(0.1),
            //       const Color.fromARGB(0, 138, 92, 246).withOpacity(0.1),
            //     ],
            //   ),
            //   shape: BoxShape.circle,
            // ),
            child: Image.asset(
              'assets/images/People search-cuate.png',
              fit: BoxFit.cover,
            ),
          ),
          SizedBox(height: 10),
          Text(
            languageService.t('home.no_students', fallback: "No Students Yet"),
            style: TextStyle(
              color: const Color.fromARGB(255, 0, 26, 255),
              fontFamily: "gilroy-light",
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          // SizedBox(height: 12),
          // Lottie.asset(
          //   'assets/animations/student_writing.json',
          //   height: 180,
          //   repeat: true,
          // ),
          SizedBox(height: 12),
          Text(
            languageService.t(
              'students.add_first_student',
              fallback: "Add your first student to start\nsending money easily",
            ),
            style: TextStyle(
              color: softGray,
              fontFamily: "gilroy-light",
              fontSize: 14,
            ),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.lightGreen,
                foregroundColor: myWhite,
                padding: EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 0,
              ),
              icon: Icon(Icons.add_rounded, size: 22),
              label: Text(
                textAlign: TextAlign.center,
                languageService.t(
                  'home.add_student',
                  fallback: "Add Your First Student",
                ),
                style: TextStyle(
                  color: myWhite,
                  fontFamily: "gilroy-light",
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: () => openAddStudentDialog(context, myColor),
            ),
          ),
        ],
      ),
    );
  }
}

// Notifications Screen
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<dynamic> notifications = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchNotifications();
  }

  Future<void> _fetchNotifications() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('login_token');
      if (token != null) {
        final client = backendClient();
        final response = await client.walletTransactions(token);
        if (response.statusCode == 200) {
          // Harmonize: handle different response structures safely
          final List rawData =
              response.data['data'] ?? response.data['transactions'] ?? [];

          if (!mounted) return;
          setState(() {
            notifications = rawData.take(20).map((t) {
              final type = t['type']?.toString().toLowerCase() ?? '';
              IconData icon;
              Color color;
              String title;

              final status =
                  (t['transaction_status'] ?? t['status'] ?? 'pending')
                      .toString()
                      .toLowerCase();

              if (status == 'failed') {
                icon = Icons.error_outline_rounded;
                color = Colors.redAccent;
                title = "Transaction Failed"; // Transaction failed
              } else if (status == 'pending') {
                icon = Icons.access_time_rounded;
                color = const Color.fromARGB(255, 255, 55, 0);
                title = "Biracyatunganywa"; // Processing
              } else {
                if (type.contains('deposit')) {
                  icon = Icons.add_circle_outline_rounded;
                  color = const Color.fromARGB(255, 6, 133, 34);
                  title = "Byagenze neza"; // Completed / Success
                } else if (type.contains('transfer')) {
                  icon = Icons.send_rounded;
                  color = myColor;
                  title = "Amafaranga yoherejwe"; // Money sent
                } else {
                  icon = Icons.account_balance_wallet_rounded;
                  color = purpleAccent;
                  title = "Igikorwa cyakozwe"; // Action done
                }
              }

              return {
                "title": title,
                "message": t['description'] ?? "Igikorwa kuri konti yawe",
                "time": _formatTime(t['created_at']),
                "icon": icon,
                "color": color,
              };
            }).toList();
            isLoading = false;
          });
        }
      }
    } catch (e) {
      print("Error fetching notifications: $e");
      setState(() => isLoading = false);
    }
  }

  String _formatTime(String? dateStr) {
    if (dateStr == null) return "Now";
    try {
      final date = DateTime.parse(dateStr);
      final diff = DateTime.now().difference(date);
      if (diff.inMinutes < 60) return "${diff.inMinutes} min ago";
      if (diff.inHours < 24) return "${diff.inHours} hours ago";
      return DateFormat('MMM d, HH:mm').format(date);
    } catch (_) {
      return "Kera";
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 8, 0, 255),
      appBar: AppBar(
        backgroundColor: myWhite,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_rounded,
            color: Color.fromARGB(255, 0, 47, 255),
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          "Notifications",
          style: TextStyle(
            color: Color.fromARGB(255, 0, 47, 255),
            fontFamily: "gilroy",
            fontWeight: FontWeight.w800,
            fontSize: 20,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {},
            child: Icon(
              Icons.notifications,
              color: Colors.lightGreen,
            ),
          ),
        ],
      ),
      body: isLoading
          ? Center(
              child: SomaWaveLoader(color: myColor, size: 60),
            )
          : notifications.isEmpty
          ? _buildEmptyState()
          : ListView.builder(
              padding: const EdgeInsets.all(20),
              itemCount: notifications.length,
              itemBuilder: (context, index) {
                final notif = notifications[index];
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: myWhite,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: softGray.withValues(alpha: 0.1)),
                    // boxShadow: [
                    //   BoxShadow(
                    //     color: Colors.black.withOpacity(0.03),
                    //     blurRadius: 10,
                    //     offset: const Offset(0, 4),
                    //   ),
                    // ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              (notif["color"] as Color).withValues(alpha: 0.2),
                              (notif["color"] as Color).withValues(alpha: 0.1),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(
                          notif["icon"] as IconData,
                          color: notif["color"] as Color,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              notif["title"] as String,
                              style: const TextStyle(
                                color: Color.fromARGB(255, 0, 47, 255),
                                fontFamily: "gilroy",
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              notif["message"] as String,
                              style: const TextStyle(
                                color: Color.fromARGB(255, 0, 94, 255),
                                fontFamily: "gilroy",
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              notif["time"] as String,
                              style: TextStyle(
                                color: softGray.withValues(alpha: 0.7),
                                fontFamily: "gilroy",
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.notifications_none_rounded,
            size: 80,
            color: softGray.withValues(alpha: 0.2),
          ),
          const SizedBox(height: 16),
          Text(
            "Nta nshya ihari",
            style: TextStyle(
              color: softGray,
              fontFamily: "gilroy",
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Payment method picker ─────────────────────────────────────────────────────

class _PaymentMethodPicker extends StatelessWidget {
  final Map<String, dynamic> student;
  final VoidCallback onMoMo;
  final VoidCallback onCard;

  const _PaymentMethodPicker({
    required this.student,
    required this.onMoMo,
    required this.onCard,
  });

  @override
  Widget build(BuildContext context) {
    final name = student["student_name"] ?? "Student";
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            "Top up $name",
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              fontFamily: "gilroy",
              color: Color(0xFF11142D),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            "Choose how you'd like to pay",
            style: TextStyle(
              fontSize: 14,
              color: Color(0xFF9CA3AF),
              fontFamily: "gilroy-light",
            ),
          ),
          const SizedBox(height: 28),
          _methodTile(
            context,
            icon: CupertinoIcons.phone,
            title: "Mobile Money",
            subtitle: "From your wallet",
            brands: const [PaymentBrand.mtn, PaymentBrand.airtel],
            color: const Color(0xFFFFB800),
            onTap: onMoMo,
          ),
          const SizedBox(height: 14),
          _methodTile(
            context,
            icon: CupertinoIcons.creditcard,
            title: "Bank card",
            subtitle: "Pay directly with a bank card",
            brands: const [PaymentBrand.visa, PaymentBrand.mastercard],
            color: const Color(0xFF0022FF),
            onTap: onCard,
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _methodTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
    List<PaymentBrand> brands = const [],
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey[200]!),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      fontFamily: "gilroy",
                      color: Color(0xFF11142D),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF9CA3AF),
                      fontFamily: "gilroy-light",
                    ),
                  ),
                  if (brands.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    PaymentLogoRow(brands, height: 22),
                  ],
                ],
              ),
            ),
            Icon(CupertinoIcons.chevron_right, color: Colors.grey[400], size: 18),
          ],
        ),
      ),
    );
  }
}

// Settings Screen
// Settings Screen
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool notificationsEnabled = true;
  bool biometricsEnabled = true;
  bool _showFeatured = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      notificationsEnabled = prefs.getBool('notifications_enabled') ?? true;
      biometricsEnabled = prefs.getBool('biometrics_enabled') ?? true;
      _showFeatured = prefs.getBool('show_featured_updates') ?? true;
    });
  }

  void _showLanguagePicker(BuildContext context) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const LanguageSelectorScreen()),
    );
    if (result == true && mounted) {
      setState(() {});
    }
  }

  Future<void> _updateNotification(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('notifications_enabled', value);
    setState(() => notificationsEnabled = value);
  }

  Future<void> _updateBiometrics(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('biometrics_enabled', value);
    setState(() => biometricsEnabled = value);
  }

  void _showSecuritySettings() async {
    final prefs = await SharedPreferences.getInstance();
    final phone = prefs.getString('phonenumber');
    if (phone != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) =>
              UnifiedAuthScreen(phoneNumber: phone, isSettingPin: true),
        ),
      );
    }
  }

  void _launchContactSupport() async {
    const whatsappUrl = "https://wa.me/250790467621"; // Somakadi support
    final uri = Uri.parse(whatsappUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      // Fallback to email
      final emailUri = Uri(
        scheme: 'mailto',
        path: 'support@kaascan.com',
        query: 'subject=Somakadi Support Request',
      );
      if (await canLaunchUrl(emailUri)) {
        await launchUrl(emailUri);
      }
    }
  }

  void _showAboutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color.fromARGB(255, 180, 199, 255),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Column(
          children: [
            Image.asset("assets/brand/somakadi-on-light.png", height: 40),
            const SizedBox(height: 16),
            // const Text(
            //   "Kaascan",
            //   style: TextStyle(
            //     fontFamily: "gilroy",
            //     fontWeight: FontWeight.bold,
            //     color: myBlue,
            //   ),
            // ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              languageService.t(
                'settings.about_content',
                fallback:
                    "Somakadi is Rwanda's fintech solution for student pocket money management. Safe, secure, and transparent.",
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: "gravitype",
                height: 1.5,
                color: Color.fromARGB(255, 0, 85, 255),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              "Version 3.0.0",
              style: TextStyle(color: myBlue, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              "OK",
              style: TextStyle(color: myColor, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleLogout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear(); // Clear all user data
    await SomaHomeWidget.clear();
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (context) => const loginScreen()),
      (route) => false,
    );
  }

  // ── iOS-style settings on the parent's chat background ─────────────────────

  static const _ink = Color(0xFF111111);
  static const _grey = Color(0xFF8A8A8E); // iOS secondary label
  static const _sep = Color(0xFFE3E3E8); // iOS separator
  static const _iosGreen = Color(0xFF34C759);

  String _t(String key, String fallback) => languageService.t(key, fallback: fallback);

  Future<void> _confirmLogout() async {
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
    if (ok == true) await _handleLogout();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: myColor,
        body: SomaChatBackground(
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, top + 6, 16, 40),
            physics: const BouncingScrollPhysics(),
            children: [
              // Back button and the large title, like iOS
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
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 4, 18),
                child: Text(
                  _t('settings.settings', 'Settings'),
                  style: const TextStyle(fontFamily: 'gilroy', color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -0.6),
                ),
              ),

              // The account row, like the Apple ID row
              _group([
                _ProfileRow(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
                ),
              ]),

              _header(_t('settings.account_security', 'Account & Security')),
              _group([
                _row(
                  icon: CupertinoIcons.lock_fill,
                  color: const Color(0xFF0A84FF),
                  title: _t('settings.security', 'PIN & security'),
                  onTap: _showSecuritySettings,
                ),
                _row(
                  icon: Icons.fingerprint_rounded,
                  color: const Color(0xFF30B0C7),
                  title: _t('settings.biometrics', 'Biometric login'),
                  trailing: CupertinoSwitch(value: biometricsEnabled, activeTrackColor: _iosGreen, onChanged: _updateBiometrics),
                ),
              ]),
              _footer(_t('settings.biometrics_subtitle', 'Use your fingerprint or face to unlock the app.')),

              _header(_t('settings.preferences', 'Preferences')),
              _group([
                _row(
                  icon: CupertinoIcons.bell_fill,
                  color: const Color(0xFFFF3B30),
                  title: _t('settings.notifications', 'Notifications'),
                  trailing: CupertinoSwitch(value: notificationsEnabled, activeTrackColor: _iosGreen, onChanged: _updateNotification),
                ),
                _row(
                  icon: CupertinoIcons.globe,
                  color: const Color(0xFF5856D6),
                  title: _t('settings.select_language', 'Language'),
                  value: languageService.getCurrentLanguage()?.name ?? 'English',
                  onTap: () => _showLanguagePicker(context),
                ),
                _row(
                  icon: CupertinoIcons.sparkles,
                  color: const Color(0xFFFF9500),
                  title: _t('settings.show_featured', 'Featured updates'),
                  trailing: CupertinoSwitch(
                    value: _showFeatured,
                    activeTrackColor: _iosGreen,
                    onChanged: (value) async {
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setBool('show_featured_updates', value);
                      setState(() => _showFeatured = value);
                    },
                  ),
                ),
              ]),
              _footer(_t('settings.show_featured_subtitle', 'Show or hide the featured section on the home screen.')),

              _header(_t('settings.help', 'Help & Support')),
              _group([
                _row(
                  icon: CupertinoIcons.chat_bubble_2_fill,
                  color: _iosGreen,
                  title: _t('settings.contact_us', 'Contact us'),
                  onTap: _launchContactSupport,
                ),
                _row(
                  icon: CupertinoIcons.info,
                  color: const Color(0xFF8E8E93),
                  title: _t('settings.about', 'About'),
                  value: '3.0.0',
                  onTap: _showAboutDialog,
                ),
              ]),

              const SizedBox(height: 28),
              _group([
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  onPressed: _confirmLogout,
                  child: SizedBox(
                    width: double.infinity,
                    child: Text(
                      _t('settings.logout_short', 'Log out'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontFamily: 'gilroy', color: Color(0xFFFF3B30), fontSize: 17, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 18),
              Center(
                child: Text(
                  'Somakadi · ${_t('settings.version', 'Version')} 3.0.0',
                  style: TextStyle(fontFamily: 'gilroy', color: Colors.white.withValues(alpha: 0.6), fontSize: 12.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A small uppercase label above a group, as in iOS.
  Widget _header(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 26, 16, 8),
        child: Text(
          text.toUpperCase(),
          style: TextStyle(fontFamily: 'gilroy', color: Colors.white.withValues(alpha: 0.75), fontSize: 12.5, fontWeight: FontWeight.w600, letterSpacing: 0.6),
        ),
      );

  /// A short note under a group, as in iOS.
  Widget _footer(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Text(text, style: TextStyle(fontFamily: 'gilroy', color: Colors.white.withValues(alpha: 0.7), fontSize: 13, height: 1.35)),
      );

  /// White rounded group with hairlines between rows (inset after the icon).
  Widget _group(List<Widget> rows) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: ColoredBox(
        color: Colors.white,
        child: Column(
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              rows[i],
              if (i < rows.length - 1) const Padding(padding: EdgeInsets.only(left: 60), child: Divider(height: 0.6, thickness: 0.6, color: _sep)),
            ],
          ],
        ),
      ),
    );
  }

  /// One iOS row: coloured icon tile, title, optional value, chevron or switch.
  Widget _row({required IconData icon, required Color color, required String title, String? value, Widget? trailing, VoidCallback? onTap}) {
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
                Expanded(
                  child: Text(title, style: const TextStyle(fontFamily: 'gilroy', color: _ink, fontSize: 16.5)),
                ),
                if (value != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 8, right: 6),
                    child: Text(value, style: const TextStyle(fontFamily: 'gilroy', color: _grey, fontSize: 16)),
                  ),
                trailing ?? (onTap != null ? const Icon(CupertinoIcons.chevron_forward, color: Color(0xFFC4C4C7), size: 18) : const SizedBox.shrink()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The account row at the top: initials, name and phone number.
class _ProfileRow extends StatefulWidget {
  const _ProfileRow({required this.onTap});
  final VoidCallback onTap;

  @override
  State<_ProfileRow> createState() => _ProfileRowState();
}

class _ProfileRowState extends State<_ProfileRow> {
  String _name = '';
  String _phone = '';

  @override
  void initState() {
    super.initState();
    ParentAvatarChoice.load();
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final phone = prefs.getString('phonenumber') ?? '';
      if (mounted) setState(() => _phone = phone);
      final token = prefs.getString('login_token');
      if (token == null) return;
      final res = await backendClient().Profile(token);
      final data = (res.data['data'] ?? res.data['profile']) as Map?;
      final name = '${data?['name'] ?? ''}'.trim();
      if (mounted && name.isNotEmpty) setState(() => _name = name);
    } catch (e) {
      debugPrint('[settings] profile: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = _name.isEmpty ? languageService.t('settings.profile', fallback: 'Your profile') : _name;
    final initials = _name.isEmpty
        ? ''
        : _name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2).map((p) => p[0].toUpperCase()).join();
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.onTap,
        highlightColor: const Color(0xFFE5E5EA),
        splashColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          child: Row(
            children: [
              ValueListenableBuilder<int?>(
                valueListenable: ParentAvatarChoice.value,
                builder: (_, choice, __) => choice != null
                    ? SizedBox(width: 58, height: 58, child: ClipOval(child: ParentAvatar(index: choice)))
                    : Container(
                        width: 58,
                        height: 58,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3D5AFE), Color(0xFF0022FF)]),
                        ),
                        child: initials.isEmpty
                            ? const Icon(CupertinoIcons.person_fill, color: Colors.white, size: 28)
                            : Text(initials, style: const TextStyle(fontFamily: 'gilroy', color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontFamily: 'gilroy', color: Color(0xFF111111), fontSize: 20, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Text(
                      _phone.isEmpty ? languageService.t('settings.profile_subtitle', fallback: 'Edit your profile details') : _phone,
                      style: const TextStyle(fontFamily: 'gilroy', color: Color(0xFF8A8A8E), fontSize: 14.5),
                    ),
                  ],
                ),
              ),
              const Icon(CupertinoIcons.chevron_forward, color: Color(0xFFC4C4C7), size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

class DashboardNav extends StatefulWidget {
  final isDeleteStudent;
  const DashboardNav({super.key, this.isDeleteStudent});

  @override
  State<DashboardNav> createState() => _DashboardNavState();
}

// 0=AI, 1=Students, 2=Transactions (Home tab removed)
ValueNotifier<int> currentIndex = ValueNotifier<int>(0);

class _DashboardNavState extends State<DashboardNav>
    with WidgetsBindingObserver {
  /// One conversation shared by the AI tab and the pop-up chat, so it
  /// survives switching tabs.
  final ValuesProvider _soma = ValuesProvider();

  /// How far the floating robot rises above the bar on the other tabs.
  static const double _robotLift = 28;

  @override
  void initState() {
    super.initState();
    currentIndex.value = 0; // Default to AI screen
    currentIndex.addListener(_onIndexChanged);
    SomaRobotTheme.background.addListener(_onIndexChanged);
    SomaRobotTheme.bar.addListener(_onIndexChanged);
    SomaRobotTheme.floating.addListener(_onIndexChanged);
    SomaRobotTheme.ensureLoaded();
    WidgetsBinding.instance.addObserver(this);
    SomaHomeWidget.refreshBalance();
    SomaHomeWidget.listenForLaunch(
      openChat: () => _openTab(0),
      openTopUp: () => _openTab(1),
      openMessages: () => _openTab(2),
    );
    SomaHomeWidget.maybeRequestPin();
    SomaChargeReminder.start();
  }

  /// Opened from the widget or the low-balance reminder: close any sheet or
  /// dialog and show the tab.
  void _openTab(int index) {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route is! PopupRoute);
    currentIndex.value = index;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) SomaHomeWidget.refreshBalance();
  }

  @override
  void dispose() {
    currentIndex.removeListener(_onIndexChanged);
    SomaRobotTheme.background.removeListener(_onIndexChanged);
    SomaRobotTheme.bar.removeListener(_onIndexChanged);
    SomaRobotTheme.floating.removeListener(_onIndexChanged);
    _soma.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onIndexChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Every tab wears the parent's chosen colour.
      backgroundColor: somaAppColor,
      body: currentIndex.value == 0
          ? ChangeNotifierProvider<ValuesProvider>.value(
              value: _soma,
              child: const Kaascan(),
            )
          : currentIndex.value == 1
          ? Students()
          : const MessagesScreen(),
      bottomNavigationBar: _buildBottomBar(),
    );
  }

  Widget _buildBottomBar() {
    final bar = Container(
        height: 80,
        margin: const EdgeInsets.fromLTRB(
          SomaNavGeometry.sideMargin,
          0,
          SomaNavGeometry.sideMargin,
          24,
        ),
        decoration: BoxDecoration(
          color: somaNavSurface,
          borderRadius: BorderRadius.circular(30),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _buildRobotNavItem(),
            _buildNavItem(1, CupertinoIcons.person_2),
            _buildNavItem(2, CupertinoIcons.chat_bubble_2, badge: StudentMessages.unread),
          ],
        ),
      );
    if (currentIndex.value == 0 || !SomaRobotTheme.floating.value) return bar;
    // Other tabs: the robot rises out of its tab as a tappable assistant.
    final cx = SomaNavGeometry.robotCenterX(MediaQuery.sizeOf(context).width);
    return SizedBox(
      height: 104 + _robotLift,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(left: 0, right: 0, bottom: 0, child: bar),
          Positioned(
            left: cx - 34,
            top: 0,
            width: 68,
            height: _robotLift + 44,
            child: Semantics(
              button: true,
              label: 'Ask Soma',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _openSomaSheet,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const Center(
                      child: SomaNavRobot(selected: false, size: 54),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Soma's chat as a sheet over the current tab, sharing the AI tab's
  /// conversation.
  void _openSomaSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheet) => FractionallySizedBox(
        heightFactor: 0.92,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: ChangeNotifierProvider<ValuesProvider>.value(
            value: _soma,
            child: Kaascan(
              embedded: true,
              onExpand: () {
                Navigator.pop(sheet);
                currentIndex.value = 0;
              },
            ),
          ),
        ),
      ),
    );
  }

  /// The nav wears the colour the parent picked in "Personalise Soma", on
  /// every tab.
  Color get _navAccent => somaAppColor;

  Widget _buildRobotNavItem() {
    final isSelected = currentIndex.value == 0;
    if (!isSelected && SomaRobotTheme.floating.value) {
      // The floating robot above the bar takes this slot's place.
      return const SizedBox(width: SomaNavGeometry.itemSize, height: 48);
    }
    return Semantics(
      button: true,
      selected: isSelected,
      label: 'Soma AI',
      child: GestureDetector(
        onTap: () => currentIndex.value = 0,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: isSelected ? _navAccent : Colors.white,
            shape: BoxShape.circle,
          ),
          child: Center(child: SomaNavRobot(selected: isSelected, size: 44)),
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, {ValueNotifier<int>? badge}) {
    final isSelected = currentIndex.value == index;
    final item = AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isSelected ? _navAccent : Colors.white,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: isSelected ? myWhite : _navAccent, size: 24),
    );
    return GestureDetector(
      onTap: () {
        currentIndex.value = index;
      },
      child: badge == null
          ? item
          : ValueListenableBuilder<int>(
              valueListenable: badge,
              builder: (_, count, child) => Stack(
                clipBehavior: Clip.none,
                children: [
                  child!,
                  if (count > 0)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 20),
                        height: 20,
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF6A00),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: somaNavSurface, width: 2),
                        ),
                        child: Text(
                          count > 9 ? '9+' : '$count',
                          style: const TextStyle(
                            fontFamily: 'gilroy',
                            fontSize: 10,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              child: item,
            ),
    );
  }
}

// Global Color constants (Unifying with the new palette)
const Color navIconColor = Color(0xFFC6F400);
Color get myColor => somaAppColor;
const Color myWhite = Colors.white;
const Color myBlack = Color(0xFF121212); // Deep Black
const Color deepNavy = Color(0xFF1A1F36);
const Color softGray = Color(0xFF9CA3AF);
const Color lightGray = Color(0xFFF2F2F2);
const Color cloudWhite = Color(0xFFFAFBFC);
const Color successGreen = Color(0xFF10B981);
const Color purpleAccent = Color(0xFF8B5CF6);
