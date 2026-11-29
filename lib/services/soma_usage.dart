import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaascan/Api/client.dart';
import 'package:kaascan/Api/config.dart';

/// Today's AI tokens for this parent against the daily allowance set in the
/// admin panel (GET /soma/usage). Nano Soma uses none.
class SomaUsage {
  const SomaUsage({required this.used, required this.limit, required this.percent, required this.over, required this.resetsAt});

  final int used;
  /// 0 = no daily limit.
  final int limit;
  final double percent;
  final bool over;
  final DateTime resetsAt;

  bool get limited => limit > 0;
  int get remaining => limited ? (limit - used).clamp(0, limit) : 0;

  factory SomaUsage.fromJson(Map m) => SomaUsage(
        used: (m['used'] as num?)?.toInt() ?? 0,
        limit: (m['limit'] as num?)?.toInt() ?? 0,
        percent: (m['percent'] as num?)?.toDouble() ?? 0,
        over: m['over'] == true,
        resetsAt: DateTime.tryParse('${m['resets_at']}')?.toLocal() ?? DateTime.now().add(const Duration(hours: 12)),
      );

  /// The latest numbers; the meter listens to this.
  static final ValueNotifier<SomaUsage?> current = ValueNotifier(null);

  /// True once the server answered (false: not signed in, offline, or the
  /// backend has no /soma/usage yet).
  static final ValueNotifier<bool> available = ValueNotifier(false);

  static Future<void> refresh() async {
    try {
      final token = (await SharedPreferences.getInstance()).getString('login_token');
      if (token == null || token.isEmpty) return;
      final res = await api_Call.get(
        '$Base_Url/soma/usage',
        options: Options(headers: {'Authorization': 'Bearer $token'}, receiveTimeout: const Duration(seconds: 8)),
      );
      if (res.statusCode == 200 && res.data is Map && (res.data as Map).containsKey('used')) {
        current.value = SomaUsage.fromJson(res.data as Map);
        available.value = true;
      }
    } catch (_) {
      // The meter just keeps its last numbers.
    }
  }
}

/// "12.3k", "850", "1.2M".
String compactTokens(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(n % 1000000 == 0 ? 0 : 1)}M';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(n % 1000 == 0 || n >= 100000 ? 0 : 1)}k';
  return '$n';
}
