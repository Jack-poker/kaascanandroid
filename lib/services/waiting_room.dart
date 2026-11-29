import 'dart:async';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaascan/Api/config.dart';

/// The app's place on the server: a room while there's space, a place in line
/// when it's full. Every API request carries the room ticket and the app's
/// name (see Api/client.dart). If the waiting room can't be reached, the app
/// simply carries on: it must never lock parents out.
class WaitingRoom {
  WaitingRoom._();

  static const appVersion = '3.0.0';
  static const appHeader = 'X-Somakadi-App';

  static final ValueNotifier<QueueState> state = ValueNotifier(const QueueState.admitted());
  static String? ticket;

  static final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 6),
    receiveTimeout: const Duration(seconds: 6),
    headers: {appHeader: appVersion},
  ));
  static Timer? _timer;
  static String? _device;
  static bool _busy = false;

  /// Ask for a room (app start, back from the background, or the API said "wait").
  static Future<void> join() async {
    if (_busy) return;
    _busy = true;
    try {
      final res = await _dio.post(
        '$Base_Url/app/queue/join',
        data: {'device': await _deviceId()},
        options: Options(headers: await _networkHeaders()),
      );
      _apply(res.data);
    } on DioException catch (e) {
      if (e.response?.statusCode == 403) {
        _apply({'status': 'blocked'});
      } else {
        _carryOn(); // offline or an older server without a waiting room
      }
    } catch (_) {
      _carryOn();
    } finally {
      _busy = false;
    }
  }

  /// The phone's time zone and whether a VPN is on: the panel shows VPN users
  /// in purple. Only these two facts are sent, nothing else about the network.
  static Future<Map<String, String>> _networkHeaders() async {
    final headers = <String, String>{
      'X-Somakadi-TZ': DateTime.now().timeZoneOffset.inMinutes.toString(),
    };
    final device = await _deviceLabel();
    if (device != null) headers['X-Somakadi-Device'] = device;
    try {
      final kinds = await Connectivity().checkConnectivity().timeout(const Duration(seconds: 2));
      if (kinds.contains(ConnectivityResult.vpn)) headers['X-Somakadi-Net'] = 'vpn';
    } catch (_) {}
    return headers;
  }

  static String? _deviceText;

  /// "brand|model|os|version", e.g. "samsung|SM-A515F|Android|13", so the
  /// panel can tell which phone a session is on. Read once per launch.
  static Future<String?> _deviceLabel() async {
    if (_deviceText != null) return _deviceText;
    String clean(String v) => v.replaceAll('|', ' ').trim();
    try {
      final info = DeviceInfoPlugin();
      if (defaultTargetPlatform == TargetPlatform.android) {
        final a = await info.androidInfo;
        _deviceText = '${clean(a.brand)}|${clean(a.model)}|Android|${clean(a.version.release)}';
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        final i = await info.iosInfo;
        _deviceText = 'Apple|${clean(i.utsname.machine)}|iOS|${clean(i.systemVersion)}';
      }
    } catch (_) {}
    return _deviceText;
  }

  /// The app went to the background: stop the heartbeat (the room is freed after a while).
  static void pause() {
    _timer?.cancel();
    _timer = null;
  }

  /// Best effort when the app closes.
  static Future<void> leave() async {
    pause();
    final t = ticket;
    if (t == null) return;
    try {
      await _dio.post('$Base_Url/app/queue/leave', data: {'ticket': t});
    } catch (_) {}
  }

  static Future<void> _beat() async {
    final t = ticket;
    if (t == null) return join();
    try {
      final res = await _dio.post('$Base_Url/app/queue/heartbeat', data: {'ticket': t});
      final data = res.data;
      if (data is Map && data['status'] == 'expired') return join();
      _apply(data);
    } catch (_) {
      _schedule(30); // keep trying quietly
    }
  }

  static void _apply(dynamic data) {
    if (data is! Map) return _carryOn();
    final status = '${data['status'] ?? ''}';
    if (data['ticket'] != null) ticket = '${data['ticket']}';
    switch (status) {
      case 'waiting':
        state.value = QueueState.waiting(
          position: (data['position'] as num?)?.toInt() ?? 1,
          etaSeconds: (data['eta_seconds'] as num?)?.toInt() ?? 30,
          totalWaiting: (data['total_waiting'] as num?)?.toInt() ?? 1,
        );
        _schedule((data['heartbeat'] as num?)?.toInt() ?? 3);
      case 'blocked':
        state.value = const QueueState.blocked();
        _schedule(120);
      default:
        state.value = QueueState.admitted(room: (data['room'] as num?)?.toInt());
        _schedule((data['heartbeat'] as num?)?.toInt() ?? 25);
    }
  }

  static void _carryOn() {
    if (!state.value.waiting) state.value = const QueueState.admitted();
    _schedule(60);
  }

  static void _schedule(int seconds) {
    _timer?.cancel();
    _timer = Timer(Duration(seconds: seconds.clamp(2, 300)), _beat);
  }

  static Future<String> _deviceId() async {
    if (_device != null) return _device!;
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString('device_id') ?? prefs.getString('queue_device');
    if (id == null || id.length < 8) {
      final r = Random.secure();
      id = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      await prefs.setString('queue_device', id);
    }
    return _device = id;
  }
}

@immutable
class QueueState {
  const QueueState.admitted({this.room})
      : waiting = false,
        blocked = false,
        position = 0,
        etaSeconds = 0,
        totalWaiting = 0;
  const QueueState.waiting({required this.position, required this.etaSeconds, required this.totalWaiting})
      : waiting = true,
        blocked = false,
        room = null;
  const QueueState.blocked()
      : waiting = false,
        blocked = true,
        room = null,
        position = 0,
        etaSeconds = 0,
        totalWaiting = 0;

  final bool waiting;
  final bool blocked;
  final int? room;
  final int position;
  final int etaSeconds;
  final int totalWaiting;
}
