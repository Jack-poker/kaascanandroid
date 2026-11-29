import 'package:kaascan/components/soma_wave_loader.dart';

import 'package:flutter/material.dart';
import 'package:kaascan/Api/client.dart';
import 'package:kaascan/widgets/cached_network_image_wrapper.dart';
import 'package:kaascan/Auth/unified_auth.dart';
import 'package:kaascan/main.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import '../services/language_service.dart';
import 'package:kaascan/components/kid_avatar.dart';

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key, @visibleForTesting this.preview});

  /// Shown instead of loading from the server (previews and tests).
  final List<Map<String, dynamic>>? preview;

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  bool _appLoading = true;
  List<Map<String, dynamic>> _recentTransactions = [];
  Map<String, String> _studentPhotoUrls = {};

  // Grouped data for chat-like display
  Map<String, String> _studentNames = {};

  // Semantic colors — for transaction type/status indicators
  static const Color greenCredit = Color(0xFF00A86B);
  static const Color redDebit = Color(0xFFFF5A5A);
  static const Color pendingOrange = Color(0xFFFF8C00);

  // Colors for student avatars
  static const List<Color> _avatarColors = [
    Color(0xFF6C63FF),
    Color(0xFF00BFA5),
    Color(0xFFFF6B6B),
    Color(0xFFFFA726),
    Color(0xFF42A5F5),
    Color(0xFFAB47BC),
    Color(0xFF26C6DA),
    Color(0xFF8D6E63),
    Color(0xFFE91E63),
    Color(0xFF00BCD4),
  ];

  /// Extract amount from a transaction, handling both `amount_sent` and `amount` keys.
  double _txAmount(Map<String, dynamic> tx) {
    final val = (tx['amount_sent'] ?? tx['amount'] ?? 0);
    if (val is num) return val.toDouble();
    if (val is String) return double.tryParse(val) ?? 0.0;
    return 0.0;
  }

  /// Extract status from a transaction.
  String _txStatus(Map<String, dynamic> tx) {
    final s = (tx['transaction_status'] ?? tx['status'] ?? 'pending');
    return s.toString().toLowerCase();
  }

  /// Extract a display label for student from a transaction.
  String _getStudentId(Map<String, dynamic> tx) {
    return tx['student_id']?.toString() ?? 'unknown';
  }

  String _getStudentName(Map<String, dynamic> tx) {
    return tx['student_name']?.toString() ?? 'Student';
  }

  String _getDescription(Map<String, dynamic> tx) {
    return tx['description']?.toString() ?? 'Transaction';
  }

  /// Generate a consistent color from a student ID.
  Color _getColorForStudent(String studentId) {
    return _avatarColors[studentId.hashCode.abs() % _avatarColors.length];
  }

  Future<String?> _accountToken() async {
    final tempStorage = await SharedPreferences.getInstance();
    return tempStorage.getString("login_token");
  }

  Future<void> _initProfile() async {
    if (widget.preview != null) {
      setState(() {
        _recentTransactions = widget.preview!;
        _appLoading = false;
      });
      return;
    }
    final accountToken = await _accountToken();
    if (accountToken == null) {
      if (mounted) setState(() => _appLoading = false);
      return;
    }

    List<Map<String, dynamic>> tempTransactions = [];
    List<Map<String, dynamic>> tempStudents = [];

    final app = backendClient();

    try {
      try {
        final students = await app.studentsLinked(accountToken);
        if (students.data != null) {
          tempStudents = List<Map<String, dynamic>>.from(students.data["students"] ?? []);
        }
      } catch (e) {
        debugPrint("Students Fetch Error: $e");
      }

      // Every transaction, page by page (200 per page, at most 5,000 rows).
      try {
        var offset = 0;
        while (offset < 5000) {
          final page = await app.walletTransactions(accountToken, offset: offset, limit: 200);
          final data = page.data;
          if (data is! Map || data['transactions'] is! List) break;
          final rows = (data['transactions'] as List).map((item) => Map<String, dynamic>.from(item)).toList();
          tempTransactions.addAll(rows);
          offset += rows.length;
          if (rows.isEmpty || data['has_more'] != true) break;
        }
      } catch (e) {
        debugPrint("Transactions Fetch/Parse Error: $e");
      }

      if (!mounted) return;

      // Names and photos for each student
      final names = <String, String>{};
      final photoUrls = <String, String>{};

      for (final tx in tempTransactions) {
        final studentId = _getStudentId(tx);

        // Try to get student name & photo from transaction or linked students
        String name = _getStudentName(tx);
        String photoUrl = tx['student_photo_url']?.toString() ?? tx['photo_url']?.toString() ?? '';
        if ((name == 'Student' || photoUrl.isEmpty) && tempStudents.isNotEmpty) {
          final match = tempStudents.cast<Map<String, dynamic>>().where((s) => s['student_id']?.toString() == studentId);
          if (match.isNotEmpty) {
            if (name == 'Student') {
              name = match.first['student_name']?.toString() ?? 'Student';
            }
            if (photoUrl.isEmpty) {
              photoUrl = match.first['profile_picture']?.toString() ?? match.first['photo_url']?.toString() ?? '';
            }
          }
        }
        names[studentId] = name;
        if (photoUrl.isNotEmpty) {
          photoUrls[studentId] = photoUrl;
        }
      }

      setState(() {
        _recentTransactions = tempTransactions;
        _studentPhotoUrls = photoUrls;
        _studentNames = names;
        _appLoading = false;
      });
    } catch (e) {
      debugPrint("Critical Error in _initProfile: $e");
      if (mounted) setState(() => _appLoading = false);
    }
  }

  String _formatCurrency(double amount) {
    return NumberFormat('#,###').format(amount.abs());
  }

  @override
  void initState() {
    super.initState();
    _initProfile();
  }

  @override
  Widget build(BuildContext context) {
    // See-through: the Messages tab's doodle background shows behind.
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: _appLoading
          ? _buildLoadingState()
          : _recentTransactions.isEmpty
          ? _buildEmptyState()
          : _buildChatTransactionList(),
    );
  }

  Widget _buildLoadingState() {
    return Center(child: SomaWaveLoader(color: myWhite, size: 44));
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), shape: BoxShape.circle),
            child: Icon(Icons.chat_bubble_outline_rounded, size: 40, color: Colors.white.withValues(alpha: 0.5)),
          ),
          const SizedBox(height: 20),
          Text(
            languageService.t('transactions.no_transactions', fallback: 'No transactions yet'),
            style: const TextStyle(fontFamily: 'minigap', fontSize: 18, fontWeight: FontWeight.w600, color: Colors.white),
          ),
          const SizedBox(height: 8),
          Text(
            languageService.t('transactions.no_history_message', fallback: 'Your transactions will appear here'),
            style: TextStyle(fontFamily: 'minigap-light', fontSize: 14, color: Colors.white.withValues(alpha: 0.6)),
          ),
        ],
      ),
    );
  }

  bool _isIn(Map<String, dynamic> tx) {
    final dir = '${tx['direction'] ?? ''}';
    return dir == 'in' || (dir.isEmpty && _txAmount(tx) > 0);
  }

  bool _isFailed(Map<String, dynamic> tx) {
    final s = _txStatus(tx);
    return s == 'failed' || s == 'failure';
  }

  /// Every transaction, newest first: a small summary, then one card per day.
  Widget _buildChatTransactionList() {
    final sorted = [..._recentTransactions]..sort((x, y) => _txTime(y).compareTo(_txTime(x)));
    final days = <String, List<Map<String, dynamic>>>{};
    for (final tx in sorted) {
      days.putIfAbsent(_dayLabel(_txTime(tx)), () => []).add(tx);
    }
    double moneyIn = 0, moneyOut = 0;
    for (final tx in sorted) {
      if (_isFailed(tx)) continue;
      if (_isIn(tx)) {
        moneyIn += _txAmount(tx).abs();
      } else {
        moneyOut += _txAmount(tx).abs();
      }
    }
    return RefreshIndicator(
      onRefresh: _initProfile,
      color: myBlue,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 150),
        children: [
          _buildSummary(sorted.length, moneyIn, moneyOut),
          for (final day in days.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
              child: Row(
                children: [
                  Text(
                    day.key,
                    style: const TextStyle(fontFamily: 'gilroy', fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                  const Spacer(),
                  Text(
                    '${day.value.length}',
                    style: TextStyle(fontFamily: 'gilroy', fontSize: 12.5, color: Colors.white.withValues(alpha: 0.6)),
                  ),
                ],
              ),
            ),
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                boxShadow: [BoxShadow(color: const Color(0xFF000A4D).withValues(alpha: 0.12), blurRadius: 18, offset: const Offset(0, 8))],
              ),
              child: Column(
                children: [
                  for (var i = 0; i < day.value.length; i++) ...[
                    if (i > 0) const Divider(height: 1, thickness: 1, indent: 70, color: Color(0xFFF0F1F5)),
                    _buildAllTxRow(day.value[i]),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 22),
          Center(
            child: Text(
              languageService.t('transactions.all_shown', fallback: "That's everything"),
              style: TextStyle(fontFamily: 'gilroy', fontSize: 12, color: Colors.white.withValues(alpha: 0.5)),
            ),
          ),
        ],
      ),
    );
  }

  /// Glass card at the top: how many transactions, money in and money out.
  Widget _buildSummary(int count, double moneyIn, double moneyOut) {
    Widget figure(String label, double v, IconData icon) => Expanded(
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), shape: BoxShape.circle),
            child: Icon(icon, size: 16, color: Colors.white),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontFamily: 'gilroy', fontSize: 11.5, color: Colors.white.withValues(alpha: 0.7)),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${_formatCurrency(v)} RWF',
                    style: const TextStyle(fontFamily: 'gilroy', fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$count ${languageService.t('transactions.count', fallback: 'transactions')}',
            style: const TextStyle(fontFamily: 'gilroy', fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              figure(languageService.t('transactions.money_in', fallback: 'Money in'), moneyIn, Icons.south_west_rounded),
              const SizedBox(width: 12),
              figure(languageService.t('transactions.money_out', fallback: 'Money out'), moneyOut, Icons.north_east_rounded),
            ],
          ),
        ],
      ),
    );
  }

  DateTime _txTime(Map<String, dynamic> tx) =>
      DateTime.tryParse('${tx['timestamp'] ?? tx['created_at'] ?? ''}')?.toLocal() ?? DateTime.fromMillisecondsSinceEpoch(0);

  String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final that = DateTime(d.year, d.month, d.day);
    final diff = today.difference(that).inDays;
    if (diff == 0) return languageService.t('transactions.today', fallback: 'Today');
    if (diff == 1) return languageService.t('transactions.yesterday', fallback: 'Yesterday');
    return DateFormat(d.year == now.year ? 'EEEE d MMM' : 'd MMM yyyy').format(d);
  }

  /// One transaction: who it was for, what it was, when, and the amount.
  Widget _buildAllTxRow(Map<String, dynamic> tx) {
    final amount = _txAmount(tx);
    final incoming = '${tx['direction'] ?? ''}' == 'in' || ('${tx['direction'] ?? ''}'.isEmpty && amount > 0);
    final status = _txStatus(tx);
    final failed = status == 'failed' || status == 'failure';
    final pending = status == 'pending' || status == 'processing';
    final studentId = _getStudentId(tx);
    final name = _studentNames[studentId] ?? tx['student_name']?.toString() ?? '';
    final photo = _studentPhotoUrls[studentId] ?? '';
    final merchant = tx['merchant_name']?.toString() ?? '';
    final type = '${tx['type'] ?? tx['transaction_type'] ?? ''}'.replaceAll('_', ' ');
    final desc = _getDescription(tx);
    final title = desc != 'Transaction' && desc.isNotEmpty
        ? desc
        : (merchant.isNotEmpty ? merchant : (type.isEmpty ? 'Transaction' : '${type[0].toUpperCase()}${type.substring(1)}'));
    final sub = [
      if (name.isNotEmpty && name != 'Student') name,
      DateFormat('HH:mm').format(_txTime(tx)),
      if (failed) languageService.t('transactions.failed', fallback: 'Failed'),
      if (pending) languageService.t('transactions.pending', fallback: 'Pending'),
    ].join(' · ');
    final accent = _getColorForStudent(studentId);
    final kid = KidAvatar(seed: name.trim().isEmpty ? studentId : name.trim().toLowerCase(), background: accent);

    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: () => _showTransactionDetail(tx),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
          child: Row(
            children: [
              SizedBox(
                width: 42,
                height: 42,
                child: ClipOval(
                  child: studentId == 'unknown' || studentId.isEmpty
                      ? Container(
                          color: myBlue.withValues(alpha: 0.12),
                          alignment: Alignment.center,
                          child: Icon(incoming ? Icons.south_west_rounded : Icons.north_east_rounded, color: myBlue, size: 20),
                        )
                      : photo.startsWith('http')
                      ? CachedNetworkImageWrapper(imageUrl: photo, width: 42, height: 42, fit: BoxFit.cover, placeholder: kid, errorWidget: kid)
                      : kid,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontFamily: 'gilroy', fontSize: 14.5, fontWeight: FontWeight.w700, color: Color(0xFF11142D)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: 'gilroy', fontSize: 12, color: failed ? redDebit : const Color(0xFF6B7280)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${incoming ? '+' : '−'}${_formatCurrency(amount)} RWF',
                style: TextStyle(
                  fontFamily: 'gilroy',
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: failed ? const Color(0xFF9CA3AF) : (incoming ? greenCredit : const Color(0xFF11142D)),
                  decoration: failed ? TextDecoration.lineThrough : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showTransactionDetail(Map<String, dynamic> tx) {
    final amount = _txAmount(tx).abs();
    final isIncoming = _txAmount(tx) > 0;
    final status = _txStatus(tx);
    final description = tx['description']?.toString() ?? 'Transaction';
    final timestamp = tx['timestamp']?.toString() ?? tx['created_at']?.toString() ?? '';
    final fee = (tx['fee'] as num?)?.toDouble() ?? 0.0;
    final transactionId = tx['transaction_id']?.toString() ?? '-';
    final merchantName = tx['merchant_name']?.toString() ?? tx['description']?.toString() ?? '-';
    final studentId = tx['student_id']?.toString() ?? '';
    final studentName = _studentNames[studentId] ?? '-';

    final statusColor = status == 'success' || status == 'completed' || status == 'successful'
        ? greenCredit
        : status == 'failed'
        ? redDebit
        : pendingOrange;
    final statusLabel = status == 'successful'
        ? 'Successful'
        : status == 'success'
        ? 'Successful'
        : status == 'completed'
        ? 'Completed'
        : status == 'pending'
        ? 'Pending'
        : status == 'failed'
        ? 'Failed'
        : status.toUpperCase();

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.65),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 16),
            // Amount circle
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(shape: BoxShape.circle, color: isIncoming ? greenCredit.withValues(alpha: 0.1) : redDebit.withValues(alpha: 0.1)),
              child: Center(
                child: Text(
                  '${isIncoming ? '+' : '-'}${_formatCurrency(amount)}',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, fontFamily: 'gilroy', color: isIncoming ? greenCredit : redDebit),
                ),
              ),
            ),
            const SizedBox(height: 8),
            // Description
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                description,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, fontFamily: 'gilroy', fontWeight: FontWeight.w700, color: Color(0xFF1C1C1E)),
              ),
            ),
            const SizedBox(height: 4),
            // Status pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
              decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    statusLabel,
                    style: TextStyle(fontSize: 13, fontFamily: 'gilroy', fontWeight: FontWeight.w600, color: statusColor),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            // Detail rows
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    _detailRow('Student', studentName, Icons.person_rounded),
                    if (description != 'Transaction') _detailRow('Merchant', merchantName, Icons.store_rounded),
                    _detailRow('Type', isIncoming ? 'Deposit' : 'Payment', Icons.category_rounded),
                    _detailRow('Date', _formatReadableDate(timestamp), Icons.calendar_month_rounded),
                    _detailRow('Status', statusLabel, Icons.info_rounded),
                    if (fee > 0) _detailRow('Fee', '${_formatCurrency(fee)} RWF', Icons.money_rounded),
                    _detailRow('Transaction ID', transactionId, Icons.receipt_rounded),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: myColor.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 16, color: myColor.withValues(alpha: 0.7)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, fontFamily: 'gilroy', fontWeight: FontWeight.w500, color: Color(0xFF6B7280)),
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontFamily: 'gilroy', fontWeight: FontWeight.w600, color: Color(0xFF1C1C1E)),
            ),
          ),
        ],
      ),
    );
  }

  String _formatReadableDate(String timestamp) {
    try {
      final dt = DateTime.parse(timestamp);
      return DateFormat('MMM d, yyyy  HH:mm').format(dt);
    } catch (_) {
      return timestamp;
    }
  }
}
