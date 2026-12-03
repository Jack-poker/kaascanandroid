import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:kaascan/Api/config.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audioplayers/audioplayers.dart';
import '../models/language_config.dart';
export '../models/language_config.dart';

/// The app's words. They come from our backend (edited in the admin panel at
/// Settings → App texts); the old n8n service is only a backup. Texts the app
/// shows that the server doesn't know yet are reported once, so they appear in
/// the panel to be edited.
class LanguageService {
  static final LanguageService _instance = LanguageService._internal();
  factory LanguageService() => _instance;
  LanguageService._internal();

  // Our backend: /app/texts/languages and /app/texts/{code}
  static String get _textsUrl => "$Base_Url/app/texts";

  // n8n endpoints (backup while the backend is out of reach)
  static const String n8nBaseUrl = "https://automation.kaascan.com";
  static const String languagesListEndpoint = "/webhook/languages/list";
  static const String languageDataEndpoint = "/webhook/languages/get";

  // Cache keys
  static const String _cacheKeyPrefix = "lang_config_";
  static const String _cacheKeyAvailableLangs = "available_languages";
  static const String _cacheKeyCurrentLang = "current_language";
  static const String _cacheKeyLastUpdate = "lang_last_update_";

  LanguageConfig? _currentLanguage;
  AvailableLanguages? _availableLanguages;
  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 8),
    sendTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 8),
  ));
  final AudioPlayer _audioPlayer = AudioPlayer();

  /// Play localized sound by key
  Future<void> playLocalizedSound(String key, {String? fallback}) async {
    try {
      final soundPath = translate(key, fallback: fallback);
      if (soundPath.isNotEmpty && soundPath.contains('.mp3')) {
        // Assets in pubspec are assets/sound/..., so we need to remove 'assets/' for AssetSource
        final cleanPath = soundPath.replaceFirst('assets/', '');
        await _audioPlayer.play(AssetSource(cleanPath));
      }
    } catch (e) {
      print("[x]Error playing localized sound: $e");
    }
  }

  /// Get current language configuration
  LanguageConfig? get currentLanguage => _currentLanguage;

  /// Get list of available languages
  AvailableLanguages? get availableLanguages => _availableLanguages;

  /// Alias for the UI
  AvailableLanguages? getAvailableLanguages() => _availableLanguages;

  /// Get current language code
  String get currentLanguageCode => _currentLanguage?.code ?? 'en';

  /// Alias for the UI
  LanguageConfig? getCurrentLanguage() => _currentLanguage;

  /// Alias for the UI
  Future<bool> setLanguage(String code) => changeLanguage(code);

  /// Initialize language service - Call this at app startup
  Future<void> initialize() async {
    print("[*] Initializing Language Service...");

    try {
      // Load cached language first for immediate UI rendering
      await _loadCachedLanguage();

      // Fetch updated languages from server in background
      await fetchAvailableLanguages();

      // Update current language if needed
      final langCode = await _getSavedLanguageCode();
      await loadLanguage(langCode);

      print("[*] Language Service initialized successfully");
    } catch (e) {
      print("[x]Language Service initialization error: $e");
      // Fallback to embedded default if everything fails
      await _loadFallbackLanguage();
    }
  }

  /// Fetch list of available languages from n8n
  Future<void> fetchAvailableLanguages() async {
    try {
      Response response;
      try {
        response = await _dio.get("$_textsUrl/languages");
      } catch (_) {
        response = await _dio.get("$n8nBaseUrl$languagesListEndpoint");
      }

      if (response.statusCode == 200) {
        final dynamic payload = response.data;
        Map<String, dynamic> data;

        if (payload is Map) {
          final payloadMap = Map<String, dynamic>.from(payload);
          final languagesValue = payloadMap['languages'];

          if (languagesValue is List) {
            data = {
              'defaultLanguage': payloadMap['defaultLanguage'] ?? 'rw',
              'languages': languagesValue,
            };
          } else if (languagesValue is Map) {
            data = Map<String, dynamic>.from(languagesValue);
            if (!data.containsKey('defaultLanguage') &&
                payloadMap['defaultLanguage'] != null) {
              data['defaultLanguage'] = payloadMap['defaultLanguage'];
            }
          } else if (payloadMap.containsKey('defaultLanguage') ||
              payloadMap.containsKey('languages')) {
            data = payloadMap;
          } else {
            throw FormatException('Unsupported languages payload');
          }
        } else if (payload is List) {
          data = {'defaultLanguage': 'rw', 'languages': payload};
        } else {
          throw FormatException('Unsupported languages payload');
        }

        _availableLanguages = AvailableLanguages.fromJson(data);
        await _cacheAvailableLanguages(_availableLanguages!);
        print(
          "[*] Fetched ${_availableLanguages!.languages.length} available languages",
        );
      }
    } catch (e) {
      print("[x]Failed to fetch available languages: $e");
      // Load from cache
      await _loadCachedAvailableLanguages();
      // If no cache, use fallback
      if (_availableLanguages == null) {
        _availableLanguages = _getFallbackAvailableLanguages();
        print("[*] Using fallback available languages");
      }
    }
  }

  /// Load a specific language configuration
  Future<bool> loadLanguage(String languageCode) async {
    try {
      // Try cache first
      final cached = await _loadCachedLanguageData(languageCode);
      if (cached != null) {
        _currentLanguage = cached;
        print("[*] Loaded language '$languageCode' from cache");
      }

      // Fetch from server: our backend first, n8n as a backup
      Response response;
      try {
        response = await _dio.get("$_textsUrl/$languageCode");
      } catch (_) {
        response = await _dio.get(
          "$n8nBaseUrl$languageDataEndpoint",
          queryParameters: {'code': languageCode},
        );
      }

      if (response.statusCode == 200) {
        final data = Map<String, dynamic>.from(response.data);

        // If flagEmoji is missing from server response, try to find it from available languages
        if (data['flagEmoji'] == null && _availableLanguages != null) {
          final langInfo = _availableLanguages!.languages.firstWhere(
            (l) => l.code == languageCode,
            orElse: () =>
                LanguageInfo(code: languageCode, name: '', nativeName: ''),
          );
          data['flagEmoji'] = langInfo.flagEmoji;
        }

        _currentLanguage = LanguageConfig.fromJson(data);
        await _cacheLanguageData(languageCode, _currentLanguage!);
        await _saveCurrentLanguageCode(languageCode);
        print("[*] Loaded language '$languageCode' from server");
        return true;
      }
    } catch (e) {
      print("[x]Failed to load language '$languageCode': $e");
      if (_currentLanguage != null) {
        return true; // Using cached version
      }
    }
    return false;
  }

  /// Change app language
  Future<bool> changeLanguage(String languageCode) async {
    print("🔄 Changing language to: $languageCode");
    final success = await loadLanguage(languageCode);
    if (success) {
      await _saveCurrentLanguageCode(languageCode);
      print("[*] Language changed to: $languageCode");
    }
    return success;
  }

  /// Get translation by key
  String translate(
    String key, {
    String? fallback,
    Map<String, String>? params,
  }) {
    if (_currentLanguage == null) {
      // No language loaded yet: still fill the {blanks} in the built-in text.
      var text = fallback ?? key;
      params?.forEach((k, v) => text = text.replaceAll('{$k}', v));
      return text;
    }

    if (fallback != null && _currentLanguage!.translate(key) == key) {
      noteMissing(key, fallback);
    }

    if (params != null && params.isNotEmpty) {
      return _currentLanguage!.translateWithParams(
        key,
        params,
        fallback: fallback,
      );
    }

    return _currentLanguage!.translate(key, fallback: fallback);
  }

  /// Short alias for translate
  String t(String key, {String? fallback, Map<String, String>? params}) {
    return translate(key, fallback: fallback, params: params);
  }

  // ── texts the server doesn't know yet ──────────────────────────────────────

  static const String _cacheKeyReported = "lang_reported_keys";
  static final RegExp _keyPattern = RegExp(r'^[a-zA-Z0-9_]+(\.[a-zA-Z0-9_]+)+$');
  final Map<String, String> _pending = {};
  Set<String>? _reported;
  Timer? _flushTimer;

  /// The app is showing [text] for [key] but the server has no wording for it:
  /// tell the server (once per install), so the text appears in the panel.
  void noteMissing(String key, String text) {
    // Before a language has loaded we can't tell what the server is missing.
    if (_currentLanguage == null || !_keyPattern.hasMatch(key) || _pending.containsKey(key)) return;
    if (_reported != null && _reported!.contains('$currentLanguageCode:$key')) return;
    _pending[key] = text.length > 2000 ? text.substring(0, 2000) : text;
    _flushTimer ??= Timer(const Duration(seconds: 5), _flushMissing);
  }

  Future<void> _flushMissing() async {
    _flushTimer = null;
    final lang = currentLanguageCode;
    try {
      final prefs = await SharedPreferences.getInstance();
      _reported ??= (prefs.getStringList(_cacheKeyReported) ?? const []).toSet();
      final items = _pending.entries
          .where((e) => !_reported!.contains('$lang:${e.key}'))
          .take(100)
          .map((e) => {'key': e.key, 'text': e.value})
          .toList();
      _pending.clear();
      if (items.isEmpty) return;
      await _dio.post("$_textsUrl/seen", data: {'lang': lang, 'items': items});
      _reported!.addAll(items.map((i) => '$lang:${i['key']}'));
      await prefs.setStringList(_cacheKeyReported, _reported!.take(3000).toList());
    } catch (_) {
      // Offline or older backend: try again next time the text is shown.
    }
  }

  /// Check if translation exists
  bool hasTranslation(String key) {
    if (_currentLanguage == null) return false;
    return _currentLanguage!.translate(key) != key;
  }

  /// Force refresh from server
  Future<void> forceRefresh() async {
    await fetchAvailableLanguages();
    if (_currentLanguage != null) {
      await loadLanguage(_currentLanguage!.code);
    }
  }

  /// Clear all cached language data
  Future<void> clearCache() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys();
    for (final key in keys) {
      if (key.startsWith(_cacheKeyPrefix) || key == _cacheKeyAvailableLangs) {
        await prefs.remove(key);
      }
    }
    print("🗑️ Language cache cleared");
  }

  // === Private Methods ===

  Future<void> _loadCachedLanguage() async {
    final langCode = await _getSavedLanguageCode();
    final cached = await _loadCachedLanguageData(langCode);
    if (cached != null) {
      _currentLanguage = cached;
    }
  }

  Future<String> _getSavedLanguageCode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_cacheKeyCurrentLang) ?? 'rw';
  }

  Future<void> _saveCurrentLanguageCode(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cacheKeyCurrentLang, code);
  }

  Future<LanguageConfig?> _loadCachedLanguageData(String languageCode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cacheKey = "$_cacheKeyPrefix$languageCode";
      final jsonString = prefs.getString(cacheKey);

      if (jsonString != null) {
        final json = jsonDecode(jsonString);
        return LanguageConfig.fromJson(json);
      }
    } catch (e) {
      print("[x]Failed to load cached language data: $e");
    }
    return null;
  }

  Future<void> _cacheLanguageData(
    String languageCode,
    LanguageConfig config,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cacheKey = "$_cacheKeyPrefix$languageCode";
      await prefs.setString(cacheKey, jsonEncode(config.toJson()));
      await prefs.setString(
        _cacheKeyLastUpdate + languageCode,
        DateTime.now().toIso8601String(),
      );
    } catch (e) {
      print("[x]Failed to cache language data: $e");
    }
  }

  Future<void> _loadCachedAvailableLanguages() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString(_cacheKeyAvailableLangs);

      if (jsonString != null) {
        final json = jsonDecode(jsonString);
        _availableLanguages = AvailableLanguages.fromJson(json);
      }
    } catch (e) {
      print("[x]Failed to load cached available languages: $e");
    }
  }

  Future<void> _cacheAvailableLanguages(AvailableLanguages languages) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cacheKeyAvailableLangs,
        jsonEncode(languages.toJson()),
      );
    } catch (e) {
      print("[x]Failed to cache available languages: $e");
    }
  }

  Future<void> _loadFallbackLanguage() async {
    // Embedded fallback English translations
    _currentLanguage = LanguageConfig(
      code: 'en',
      name: 'English',
      nativeName: 'English',
      flagEmoji: '🇬🇧',
      translations: _getFallbackTranslations(),
    );
    print("[*] Loaded fallback language");
  }

  AvailableLanguages _getFallbackAvailableLanguages() {
    return AvailableLanguages(
      defaultLanguage: 'rw',
      languages: [
        LanguageInfo(
          code: 'en',
          name: 'English',
          nativeName: 'English',
          flagEmoji: '🇬🇧',
          isActive: true,
        ),
        LanguageInfo(
          code: 'rw',
          name: 'Kinyarwanda',
          nativeName: 'Ikinyarwanda',
          flagEmoji: '🇷🇼',
          isActive: true,
        ),
        LanguageInfo(
          code: 'fr',
          name: 'French',
          nativeName: 'Français',
          flagEmoji: '🇫🇷',
          isActive: true,
        ),
      ],
    );
  }

  Map<String, dynamic> _getFallbackTranslations() {
    return {
      "common": {
        "send": "Send",
        "receive": "Receive",
        "confirm": "Confirm",
        "cancel": "Cancel",
        "save": "Save",
        "delete": "Delete",
        "edit": "Edit",
        "loading": "Loading...",
        "error": "Error",
        "success": "Success",
      },
      "home": {
        "title": "Somakadi",
        "send_again": "Send again",
        "history_transaction": "History transaction",
        "no_students": "No students yet",
        "add_student": "Add Student",
      },
      "deposit": {
        "title": "Deposit using Mobile Money",
        "description":
            "Easily deposit money on {studentName}'s account using Mobile Money. Simply enter the amount to deposit below.",
        "ps_message": "PS! Make sure you have sufficient funds to deposit.",
        "amount": "Amount",
        "telco_fees_apply": "Telco fees apply",
        "min_max": "Min: 100, Max: 5,000,000",
        "deposit_amount": "Deposit Amount:",
        "telco_fee": "Telco Fee (Est 5%):",
        "total": "Total:",
        "what_happens_next": "What happens next?",
        "confirm_on_phone": "Confirm the deposit request on your phone.",
        "confirm_deposit": "Confirm Deposit",
      },
      "transactions": {
        "deposit": "Deposit",
        "withdrawal": "Withdrawal",
        "transfer": "Transfer",
        "pending": "Pending",
        "success": "Success",
        "failed": "Failed",
      },
      "merchant": {
        "dashboard": {
          "hello": "Hello!",
          "merchant": "Merchant",
          "balance_card": "Your Balance",
          "merchant_id": "Merchant ID",
          "payout": "Payout",
          "accept_qr": "Accept QR",
          "latest_activity": "Latest Activity",
          "see_all": "See All >",
          "no_transactions": "No transactions yet.",
          "transaction_history": "Transaction History",
        },
        "payout": {
          "title": "Merchant Payouts",
          "request_tab": "Request Payout",
          "history_tab": "History",
          "auto_payouts_card": "Auto Payouts",
          "auto_payouts_desc":
              "Payouts are automatically processed to your registered mobile money account.",
          "schedule_label": "Schedule",
          "schedule_val": "Mon, Wed, Fri",
          "time_label": "Time",
          "time_val": "After 5:00 PM",
          "next_payout_label": "Next Payout",
          "no_requests": "No payout requests yet",
          "completed": "Completed",
          "processing": "Processing",
          "rejected": "Rejected",
          "pending": "Pending",
          "requested": "Requested",
          "fee": "Fee (5%)",
          "phone": "Phone",
          "date": "Date",
          "reference": "Reference",
        },
        "receive": {
          "waiting": "Waiting for Payment...",
          "instruction":
              "Please ask the student to tap their card\nor scan their QR code to pay.",
        },
        "profile": {
          "transacts": "Transacts",
          "days": "Days",
          "rating": "Rating",
          "business_settings": "Business Settings",
          "kyc_info": "KYC & Store Info",
          "security": "Security",
          "pin_biometrics": "PIN & Biometrics",
          "notifications": "Notifications",
          "alert_prefs": "Alert preferences",
          "help_center": "Help Center",
          "faq_support": "FAQ & Support",
        },
      },
    };
  }
}

/// Global language service instance
final languageService = LanguageService();
