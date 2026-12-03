import 'dart:math';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaascan/Api/client.dart';
import 'package:kaascan/Api/config.dart';

/// A problem the server explained (low balance, unknown QR…), safe to show.
class PersonalProblem implements Exception {
  PersonalProblem(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => message;
}

class PersonalSellerInfo {
  PersonalSellerInfo(
    this.scanned,
    this.name,
    this.place,
    this.kind,
    this.feePct,
    this.minPayment,
    this.maxPayment,
  );
  final String scanned, name, place, kind;
  final double feePct, minPayment, maxPayment;
}

/// Somakadi Personal: the parent's own wallet and scan-to-pay.
class PersonalApi {
  static Future<String?> _token() async =>
      (await SharedPreferences.getInstance()).getString('login_token');

  static Future<Options> _opts({String? csrf}) async => Options(
    headers: {
      'Authorization': 'Bearer ${await _token()}',
      if (csrf != null) 'X-CSRF-Token': csrf,
    },
    // 4xx answers carry a reason for the parent; only 5xx throw.
    validateStatus: (s) => s != null && s < 500,
  );

  static Future<String> _csrf() async {
    final res = await backendClient().csrfToken();
    return '${res.data?['csrf_token'] ?? ''}';
  }

  static Map<String, dynamic> _ok(Response res) {
    final data = res.data is Map
        ? Map<String, dynamic>.from(res.data as Map)
        : <String, dynamic>{};
    if ((res.statusCode ?? 500) >= 400 || data['ok'] == false) {
      throw PersonalProblem('${data['code'] ?? 'ERROR'}', _reason(data));
    }
    return data;
  }

  /// A sentence a parent can act on, from whatever shape the server sent:
  /// our own `{code, detail}`, FastAPI's `{detail: "..."}` or the global
  /// `{message, details}` for an invalid field. Never shows a raw list.
  static String _reason(Map<String, dynamic> data) {
    final detail = data['detail'];
    if (detail is String && detail.trim().isNotEmpty) return detail.trim();
    // FastAPI's field checks: the first sentence written for people.
    final details = data['details'] ?? detail;
    if (details is List) {
      for (final item in details) {
        if (item is Map && item['msg'] is String) {
          final loc = item['loc'];
          final field = loc is List
              ? loc.where((x) => x != 'body' && x != 'query').join('.')
              : '';
          final msg = '${item['msg']}'
              .replaceFirst('Value error, ', '')
              .replaceFirst('String should ', 'Should be ');
          return field.isEmpty ? msg : '$field: $msg';
        }
      }
    }
    for (final k in const ['message', 'error']) {
      final v = data[k];
      if (v is String &&
          v.trim().isNotEmpty &&
          v.trim().toLowerCase() != 'invalid input')
        return v.trim();
    }
    return _defaultReason('${data['code'] ?? ''}');
  }

  static String _defaultReason(String code) => switch (code) {
    'LOW_BALANCE' =>
      'Your personal wallet does not have enough. Add money first.',
    'LOW_MAIN_BALANCE' =>
      'Your Somakadi wallet does not have that much. Top it up first.',
    'TOO_SMALL' => 'That amount is below the smallest payment.',
    'TOO_BIG' => 'That amount is above the largest payment.',
    'DAILY_LIMIT' => 'This would pass your daily limit.',
    'SELLER_UNKNOWN' => 'This QR code is not an active Somakadi seller.',
    'FROZEN' => 'This personal wallet is paused. Contact Somakadi support.',
    'PAUSED' => 'Personal payments are paused right now.',
    'BAD_AMOUNT' => 'Enter a whole amount above 0.',
    'BAD_PHONE' => 'Use an MTN (078/079) or Airtel (072/073) number.',
    _ => 'Something went wrong. Please try again.',
  };

  static Future<Map<String, dynamic>> wallet() async => _ok(
    await api_Call.get('$Base_Url/personal/wallet', options: await _opts()),
  );

  /// direction: "in" (from the Somakadi wallet) or "out" (back to it).
  static Future<Map<String, dynamic>> move(int amount, String direction) async {
    final csrf = await _csrf();
    return _ok(
      await api_Call.post(
        '$Base_Url/personal/wallet/move',
        data: {'amount': amount, 'direction': direction, 'csrf_token': csrf},
        options: await _opts(csrf: csrf),
      ),
    );
  }

  /// MoMo top-up from [phone] straight into the personal wallet. Returns the
  /// transaction id to follow while the parent approves on their phone.
  static Future<Map<String, dynamic>> topup(int amount, String phone) async {
    final csrf = await _csrf();
    return _ok(
      await api_Call.post(
        '$Base_Url/personal/wallet/topup',
        data: {'amount': amount, 'phone': phone, 'csrf_token': csrf},
        options: await _opts(csrf: csrf),
      ),
    );
  }

  /// pending | success | failed
  static Future<Map<String, dynamic>> topupStatus(String transactionId) async =>
      _ok(
        await api_Call.get(
          '$Base_Url/personal/wallet/topup/$transactionId',
          options: await _opts(),
        ),
      );

  static Future<PersonalSellerInfo> seller(String scanned) async {
    final d = _ok(
      await api_Call.get(
        '$Base_Url/personal/sellers/${Uri.encodeComponent(scanned)}',
        options: await _opts(),
      ),
    );
    double n(dynamic v) => (v as num?)?.toDouble() ?? 0;
    return PersonalSellerInfo(
      scanned,
      '${d['name']}',
      '${d['place'] ?? ''}',
      '${d['kind'] ?? ''}',
      n(d['fee_pct']),
      n(d['min_payment']),
      n(d['max_payment']),
    );
  }

  static String newRequestId() {
    final r = Random.secure();
    return 'pp-${DateTime.now().millisecondsSinceEpoch}-${List.generate(8, (_) => r.nextInt(16).toRadixString(16)).join()}';
  }

  /// Pays a seller. The same [requestId] on a retry returns the same payment,
  /// so a dropped or slow answer is retried once instead of being shown as a
  /// failure when the money may already have moved.
  static Future<Map<String, dynamic>> pay(
    String scanned,
    int amount,
    String requestId, {
    String note = '',
  }) async {
    final csrf = await _csrf();
    Response? res;
    Object? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        res = await api_Call.post(
          '$Base_Url/personal/pay',
          data: {
            'seller': scanned,
            'amount': amount,
            'request_id': requestId,
            'note': note,
            'csrf_token': csrf,
          },
          options: await _opts(csrf: csrf),
        );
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
            e.type == DioExceptionType.receiveTimeout ||
            (e.type == DioExceptionType.badResponse &&
                (e.response?.statusCode ?? 0) >= 500);
        if (retryable && attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 800));
          continue;
        }
        rethrow;
      }
    }
    if (res == null) throw lastError ?? Exception('Payment failed');
    return _ok(res);
  }
}

/// Mobile money networks in Rwanda, from the number's prefix.
enum MomoNetwork { mtn, airtel }

MomoNetwork? momoNetwork(String phone) {
  var d = phone.replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('250')) d = '0${d.substring(3)}';
  if (d.length < 3 || !d.startsWith('07')) return null;
  final p = d.substring(0, 3);
  if (p == '078' || p == '079') return MomoNetwork.mtn;
  if (p == '072' || p == '073') return MomoNetwork.airtel;
  return null;
}

/// "0788123456" from any way of writing a Rwandan number.
String localPhone(String phone) {
  var d = phone.replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('250')) d = '0${d.substring(3)}';
  return d;
}

bool validMomo(String phone) =>
    localPhone(phone).length == 10 && momoNetwork(phone) != null;

/// The MoMo numbers this parent used, newest first (kept on the phone only).
class SavedMomoNumbers {
  static const _key = 'personal_momo_numbers';

  static Future<List<String>> load() async =>
      (await SharedPreferences.getInstance()).getStringList(_key) ?? const [];

  static Future<void> remember(String phone) async {
    final p = await SharedPreferences.getInstance();
    final n = localPhone(phone);
    final list = [
      n,
      ...(p.getStringList(_key) ?? const []).where((x) => x != n),
    ].take(3).toList();
    await p.setStringList(_key, list);
  }
}
