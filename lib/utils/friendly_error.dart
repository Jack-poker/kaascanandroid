import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';

import 'package:kaascan/services/language_service.dart';
import 'package:kaascan/services/personal_api.dart';

/// What the parent sees when something fails: a short, kind sentence.
///
/// Never shows Dio, exception class names, URLs or stack traces. A reason the
/// server wrote for people (e.g. "Not enough money on the card") is kept.
String friendlyError(Object? e, {String? fallback}) {
  final general = fallback ?? languageService.t('errors.general', fallback: 'Something went wrong. Please try again.');
  final offline = languageService.t('errors.offline', fallback: 'No internet connection. Check your network and try again.');
  final slow = languageService.t('errors.timeout', fallback: 'The connection is slow. Please try again.');
  final busy = languageService.t('errors.server_busy', fallback: 'Our service is busy right now. Please try again in a moment.');

  if (e is PersonalProblem) return _clean(e.message) ?? general;
  if (e is DioException) {
    final data = e.response?.data;
    if (data is Map) {
      for (final k in const ['detail', 'message', 'error']) {
        final v = data[k];
        if (v is String) {
          final ok = _clean(v);
          if (ok != null) return ok;
        }
      }
    }
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return slow;
      case DioExceptionType.connectionError:
        return offline;
      case DioExceptionType.badResponse:
        return (e.response?.statusCode ?? 500) >= 500 ? busy : general;
      default:
        return e.error is SocketException ? offline : general;
    }
  }
  if (e is SocketException) return offline;
  if (e is TimeoutException) return slow;
  if (e is String) return _clean(e) ?? general;
  if (e is Exception) return _clean('$e'.replaceFirst('Exception: ', '')) ?? general;
  return general;
}

final _technical = RegExp(
  r'dio|exception|error:|socket|http|https|traceback|stack|null check|type .* is not a subtype|<html|\{|\}|#\d|errno|handshake|certificate',
  caseSensitive: false,
);

/// A message written for people, or null when it looks technical.
String? _clean(String s) {
  final t = s.trim();
  if (t.isEmpty || t.length > 200 || _technical.hasMatch(t)) return null;
  return t;
}
