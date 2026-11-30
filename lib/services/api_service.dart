import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../models/account_profile.dart';
import '../models/auth_challenge.dart';
import '../models/auth_session.dart';
import '../models/billing_data.dart';
import '../models/consumption_record.dart';
import '../models/forecast_result.dart';
import '../models/household.dart';
import '../models/usage_summary.dart';

/// Backend error with a message safe to display.
class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.statusCode,
    this.code,
    this.retryAfter,
  });

  final String message;
  final int? statusCode;
  final String? code;
  final Duration? retryAfter;

  bool get isSessionExpired =>
      statusCode == 401 && code != 'INVALID_CREDENTIALS';

  @override
  String toString() => message;
}

class ApiService {
  static const baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );

  static const _ocrTimeout = Duration(seconds: 120);
  static const _ocrWarmupTimeout = Duration(seconds: 120);
  static const _defaultOcrRetry = Duration(seconds: 5);

  static AuthSession? _session;
  static Timer? _expiryTimer;
  static final _expired = StreamController<void>.broadcast();

  static AuthSession? get session => _session;
  static int? get currentUserId => _session?.userId;
  static Stream<void> get sessionExpired => _expired.stream;

  static const _sessionExpired = ApiException(
    'Your session has expired. Please log in again.',
    statusCode: 401,
    code: 'AUTHENTICATION_REQUIRED',
  );
  static const _unexpected = ApiException(
    'The server sent an unexpected response. Please try again.',
  );

  static const _ocrBackendUnavailable = ApiException(
    'The server is still starting or unreachable. Try scanning again.',
    code: 'OCR_BACKEND_NOT_READY',
  );

  static bool _isRenderHosted(Uri uri) =>
      uri.scheme == 'https' && uri.host.endsWith('.onrender.com');

  static Future<void> _warmOcrBackend(
    void Function(bool)? onWarmingChanged,
  ) async {
    final health = Uri.parse('$baseUrl/api/health').replace(
      queryParameters: {'wake': '${DateTime.now().millisecondsSinceEpoch}'},
    );
    final wait = Stopwatch()..start();
    onWarmingChanged?.call(true);
    try {
      while (wait.elapsed < _ocrWarmupTimeout) {
        final response = await http
            .get(health)
            .timeout(_ocrWarmupTimeout - wait.elapsed);
        if (response.statusCode == 200) {
          final data = _decode(response.body);
          if (data is Map && data['status'] == 'ok') return;
        }
        if (!const {502, 503, 504}.contains(response.statusCode)) break;

        const retryDelay = Duration(seconds: 2);
        if (wait.elapsed + retryDelay >= _ocrWarmupTimeout) break;
        await Future<void>.delayed(retryDelay);
      }
    } on TimeoutException {
      throw _ocrBackendUnavailable;
    } on http.ClientException {
      throw _ocrBackendUnavailable;
    } finally {
      onWarmingChanged?.call(false);
    }
    throw _ocrBackendUnavailable;
  }

  static Future<bool> testConnection() async {
    try {
      return (await _request('/api/health', authenticated: false))['status'] ==
          'ok';
    } on ApiException {
      return false;
    }
  }

  static bool canTrustDevice(AuthChallenge challenge) =>
      kIsWeb && challenge.household && challenge.deviceCookieAvailable;

  static Future<AuthSession> login({
    required String usernameOrEmail,
    required String password,
  }) async => _requireSession(
    await beginLogin(usernameOrEmail: usernameOrEmail, password: password),
  );

  static Future<AuthSession> register({
    required String username,
    required String email,
    required String password,
  }) async => _requireSession(
    await beginRegistration(
      username: username,
      email: email,
      password: password,
    ),
  );

  static AuthSession _requireSession(AuthStart result) =>
      result.session ??
      (throw const ApiException(
        'Complete email verification to continue.',
        code: 'OTP_REQUIRED',
      ));

  static Future<AuthStart> beginLogin({
    required String usernameOrEmail,
    required String password,
  }) => _beginAuth('/api/auth/login', {
    'username_or_email': usernameOrEmail.trim(),
    'password': password,
  });

  static Future<AuthStart> beginRegistration({
    required String username,
    required String email,
    required String password,
  }) => _beginAuth('/api/auth/register', {
    'username': username.trim(),
    'email': email.trim().toLowerCase(),
    'password': password,
  });

  static Future<AuthStart> _beginAuth(
    String path,
    Map<String, dynamic> body,
  ) async {
    final result = await _request(path, body: body, authenticated: false);
    if (result['status'] == 'otp_required') {
      return (
        session: null,
        challenge: _parse(() => AuthChallenge.fromJson(result)),
      );
    }
    return (session: _acceptSession(result), challenge: null);
  }

  static AuthSession _acceptSession(Map<String, dynamic> result) {
    final session = _parse(() => AuthSession.fromJson(result));
    _expiryTimer?.cancel();
    _session = session;
    _expiryTimer = Timer(
      session.expiresAt.difference(DateTime.now()),
      () => _expire(session),
    );
    return session;
  }

  static Future<AuthSession> verifyAuthentication({
    required String challengeId,
    required String otp,
    required bool registration,
    required bool trustDevice,
  }) async {
    final result = await _request(
      registration ? '/api/auth/register/verify' : '/api/auth/login/verify',
      body: {
        'challenge_id': challengeId,
        'otp': otp,
        if (!registration) 'trust_device': trustDevice,
        if (!registration && kIsWeb) 'use_device_cookie': true,
      },
      authenticated: false,
    );
    return _acceptSession(result);
  }

  static Future<AuthChallenge> requestPasswordReset(
    String email, {
    String? previousChallengeId,
  }) async {
    final result = await _request(
      '/api/auth/forgot-password',
      body: {
        'email': email.trim().toLowerCase(),
        'previous_challenge_id': ?previousChallengeId,
      },
      authenticated: false,
    );
    return _parse(() => AuthChallenge.fromJson(result));
  }

  static Future<PasswordResetGrant> verifyPasswordReset({
    required String challengeId,
    required String otp,
  }) async {
    final result = await _request(
      '/api/auth/forgot-password/verify',
      body: {'challenge_id': challengeId, 'otp': otp},
      authenticated: false,
    );
    return _parse(() => PasswordResetGrant.fromJson(result));
  }

  static Future<bool> resetPassword({
    required String resetToken,
    required String password,
  }) async {
    await _request(
      '/api/auth/reset-password',
      body: {'reset_token': resetToken, 'password': password},
      authenticated: false,
    );
    return _clearPasswordSession();
  }

  static Future<bool> changePassword({
    required String currentPassword,
    required String password,
  }) async {
    await _request(
      '/api/auth/change-password',
      body: {'current_password': currentPassword, 'password': password},
    );
    return _clearPasswordSession();
  }

  static Future<bool> _clearPasswordSession() async {
    logout();
    return true;
  }

  static void logout() {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    _session = null;
  }

  static void _expire(AuthSession session) {
    if (!identical(_session, session)) return;
    logout();
    _expired.add(null);
  }

  static Future<List<Map<String, dynamic>>> getHouseholds() =>
      _getList('/api/households', 'households');

  static Future<void> deleteHousehold(int householdId) async {
    await _request('/api/households/$householdId', method: 'DELETE');
  }

  static Future<Household> createHousehold({
    required String householdName,
    required String address,
    required String meterNumber,
    required int numberOfAppliances,
    required String electricityProvider,
    required int billingCycleDay,
  }) async {
    final result = await _request(
      '/api/households',
      body: {
        'household_name': householdName,
        'address': address,
        'meter_number': meterNumber,
        'number_of_appliances': numberOfAppliances,
        'electricity_provider': electricityProvider,
        'billing_cycle_day': billingCycleDay,
      },
    );
    final household = _parse(() => Household.fromJson(result));
    if (household.id == null) {
      throw const ApiException(
        'The server did not confirm the household. Check My Households before retrying.',
      );
    }
    return household;
  }

  static Future<Household> updateHouseholdDetails({
    required int householdId,
    required String meterNumber,
    required String electricityProvider,
    int? numberOfAppliances,
  }) async {
    final result = await _request(
      '/api/households/$householdId/details',
      method: 'PUT',
      body: {
        'meter_number': meterNumber,
        'electricity_provider': electricityProvider,
        'number_of_appliances': ?numberOfAppliances,
      },
    );
    final household = _parse(() => Household.fromJson(result));
    if (household.id != householdId) throw _unexpected;
    return household;
  }

  static Future<MeterReading?> getLatestMeterReading(int householdId) async {
    final result = await _request(
      '/api/consumption/latest-meter',
      query: {'household_id': '$householdId'},
    );
    if (result['has_previous_record'] == false) return null;
    return _parse(
      () => (
        value: (result['last_meter_reading'] as num).toDouble(),
        date: DateTime.parse(result['last_consumption_date'] as String),
      ),
    );
  }

  /// Returns saved readings newest first. Unusable legacy records are skipped.
  static Future<List<ConsumptionRecord>> getConsumptionHistory(
    int householdId, {
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final rows = await _getList(
      '/api/consumption/history',
      'records',
      query: {
        'household_id': '$householdId',
        if (startDate != null) 'start_date': _formatDate(startDate),
        if (endDate != null) 'end_date': _formatDate(endDate),
      },
    );
    return rows.map(ConsumptionRecord.tryParse).nonNulls.toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  static Future<UsageSummary> getUsageSummary({
    required int householdId,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final result = await _request(
      '/api/usage/summary',
      query: {
        'household_id': '$householdId',
        'start_date': _formatDate(startDate),
        'end_date': _formatDate(endDate),
      },
    );
    return _parse(() => UsageSummary.fromJson(result));
  }

  static Future<Map<String, dynamic>> recordConsumption({
    required int householdId,
    required DateTime consumptionDate,
    required DateTime previousReadingDate,
    required double meterPrevious,
    required double meterCurrent,
  }) => _request(
    '/api/consumption',
    body: {
      'household_id': householdId,
      'consumption_date': _formatDate(consumptionDate),
      'previous_reading_date': _formatDate(previousReadingDate),
      'meter_previous': meterPrevious,
      'meter_current': meterCurrent,
    },
  );

  static Future<BillOcrDraft> previewBill({
    required int householdId,
    required Uint8List image,
    required String contentType,
    bool includeHistory = false,
    void Function(bool)? onWarmingChanged,
  }) async {
    final result = await _request(
      '/api/households/$householdId/bill-ocr',
      query: includeHistory ? {'include_history': 'true'} : null,
      imageBytes: image,
      contentType: contentType,
      timeout: _ocrTimeout,
      onWarmingChanged: onWarmingChanged,
    );
    return _parse(() => BillOcrDraft.fromJson(result));
  }

  static Future<MonthlyConsumption> recordMonthlyConsumption({
    required int householdId,
    required DateTime billingMonth,
    required double consumptionKwh,
  }) async {
    final result = await _request(
      '/api/monthly-consumption',
      body: {
        'household_id': householdId,
        'billing_month': _formatDate(
          DateTime(billingMonth.year, billingMonth.month),
        ),
        'consumption_kwh': consumptionKwh,
      },
    );
    return _parse(() => MonthlyConsumption.fromJson(result));
  }

  static Future<int> recordMonthlyConsumptionBatch({
    required int householdId,
    required List<MonthlyConsumption> records,
  }) async {
    final result = await _request(
      '/api/monthly-consumption/batch',
      body: {
        'household_id': householdId,
        'records': records
            .map(
              (record) => {
                'billing_month': _formatDate(
                  DateTime(record.month.year, record.month.month),
                ),
                'consumption_kwh': record.kwh,
              },
            )
            .toList(),
      },
      timeout: const Duration(seconds: 30),
    );
    if (result['total_records'] != records.length) throw _unexpected;
    return records.length;
  }

  static Future<List<MonthlyConsumption>> getMonthlyConsumptionHistory(
    int householdId, {
    DateTime? startMonth,
    DateTime? endMonth,
  }) async {
    final rows = await _getList(
      '/api/monthly-consumption/history',
      'records',
      query: {
        'household_id': '$householdId',
        if (startMonth != null)
          'start_month': _formatDate(
            DateTime(startMonth.year, startMonth.month),
          ),
        if (endMonth != null)
          'end_month': _formatDate(DateTime(endMonth.year, endMonth.month)),
      },
    );
    return _parse(() => rows.map(MonthlyConsumption.fromJson).toList());
  }

  static Future<ProviderRate> getCurrentElectricityRate(
    int householdId, {
    DateTime? asOf,
  }) async {
    final result = await _request(
      '/api/electricity-rates/current',
      query: {
        'household_id': '$householdId',
        'verified_only': 'true',
        if (asOf != null) 'as_of': _formatDate(asOf),
      },
    );
    return _parse(() => ProviderRate.fromJson(result));
  }

  static Future<Map<String, ProviderRate>> getResidentialRates() async {
    final rows = await _getList('/api/electricity-rates/residential', 'rates');
    return _parse(
      () => {
        for (final row in rows)
          if (row['status'] == 'current_period' ||
              row['status'] == 'older_published')
            row['provider'] as String: ProviderRate.fromJson(row),
      },
    );
  }

  static Future<ForecastResult> generateForecast({
    required int householdId,
  }) async {
    final result = await _request(
      '/api/forecasts',
      body: {'household_id': householdId},
      timeout: const Duration(seconds: 30),
    );
    return _parse(() => ForecastResult.fromJson(result));
  }

  static Future<List<ForecastResult>> getForecastHistory(
    int householdId,
  ) async {
    final rows = await _getList(
      '/api/forecasts',
      'forecasts',
      query: {'household_id': '$householdId'},
    );
    return _parse(() => rows.map(ForecastResult.fromJson).toList());
  }

  static Future<AccountProfile> getMyProfile() async {
    final result = await _request('/api/users/me');
    return _parse(() => AccountProfile.fromJson(result));
  }

  static Future<AccountProfile> updateMyProfile({
    required String username,
    required String email,
  }) async {
    final result = await _request(
      '/api/users/me',
      method: 'PUT',
      body: {'username': username.trim(), 'email': email.trim().toLowerCase()},
    );
    return _parse(() => AccountProfile.fromJson(result));
  }

  static Future<List<Map<String, dynamic>>> getAdminUsers() =>
      _getList('/api/admin/users', 'users');

  static Future<void> deleteAdminHouseholdUser(int userId) async {
    await _request('/api/admin/users/$userId', method: 'DELETE');
  }

  static Future<List<Map<String, dynamic>>> getAdminHouseholds() =>
      _getList('/api/admin/households', 'households');

  static Future<void> updateAdminBillingCycle({
    required int householdId,
    required int billingCycleDay,
  }) async {
    final result = await _request(
      '/api/admin/households/$householdId/billing-cycle',
      method: 'PUT',
      body: {'billing_cycle_day': billingCycleDay},
    );
    if (result['household_id'] != householdId ||
        result['billing_cycle_day'] != billingCycleDay) {
      throw _unexpected;
    }
  }

  static Future<List<Map<String, dynamic>>> getAdminForecasts() =>
      _getList('/api/admin/forecasts', 'forecasts');

  static Future<List<Map<String, dynamic>>> getAdminConsumption() =>
      _getList('/api/admin/consumption', 'records');

  static Future<List<ProviderRate>> getAdminRates({
    int? limit,
    int? offset,
  }) async {
    final rows = await _getList(
      '/api/admin/rates',
      'rates',
      query: {
        if (limit != null) 'limit': '$limit',
        if (offset != null) 'offset': '$offset',
      },
    );
    return _parse(() => rows.map(ProviderRate.fromJson).toList());
  }

  static Future<ProviderRate> addAdminRate({
    required String provider,
    required double ratePerKwh,
    required DateTime effectiveDate,
    DateTime? billingPeriodEnd,
    String? sourceUrl,
    String? remarks,
  }) async {
    final result = await _request(
      '/api/admin/rates',
      method: 'PUT',
      body: {
        'provider': provider.trim(),
        'rate_per_kwh': ratePerKwh,
        'effective_date': _formatDate(effectiveDate),
        if (billingPeriodEnd != null)
          'billing_period_end': _formatDate(billingPeriodEnd),
        'source_url': sourceUrl?.trim(),
        'remarks': remarks?.trim(),
      },
    );
    return _parse(() => ProviderRate.fromJson(result));
  }

  static Future<List<Map<String, dynamic>>> _getList(
    String path,
    String key, {
    Map<String, String>? query,
  }) async {
    final result = await _request(path, query: query);
    return _parse(
      () => (result[key] as List).whereType<Map<String, dynamic>>().toList(),
    );
  }

  static Future<Map<String, dynamic>> _request(
    String path, {
    String? method,
    Map<String, String>? query,
    Map<String, dynamic>? body,
    Uint8List? imageBytes,
    String? contentType,
    bool authenticated = true,
    Duration timeout = const Duration(seconds: 15),
    void Function(bool)? onWarmingChanged,
  }) async {
    final active = authenticated ? _session : null;
    if (authenticated && active == null) throw _sessionExpired;
    if (active != null && !active.expiresAt.isAfter(DateTime.now())) {
      _expire(active);
      throw _sessionExpired;
    }
    final uri =
        (baseUrl.isEmpty && kIsWeb
                ? Uri.base.resolve(path)
                : Uri.parse('$baseUrl$path'))
            .replace(queryParameters: query);

    if (imageBytes != null && _isRenderHosted(uri)) {
      await _warmOcrBackend(onWarmingChanged);
      if (_session != active) throw _sessionExpired;
      if (active != null && !active.expiresAt.isAfter(DateTime.now())) {
        _expire(active);
        throw _sessionExpired;
      }
    }
    final payload = body == null ? null : jsonEncode(body);
    final headers = {
      if (active != null) 'Authorization': 'Bearer ${active.token}',
      if (payload != null || imageBytes != null)
        'Content-Type': contentType ?? 'application/json',
    };
    final http.Response response;
    try {
      response = imageBytes != null
          ? await _sendBillImage(uri, headers, imageBytes, timeout)
          : await (switch (method) {
              'PUT' => http.put(uri, headers: headers, body: payload),
              'DELETE' => http.delete(uri, headers: headers),
              _ when payload != null => http.post(
                uri,
                headers: headers,
                body: payload,
              ),
              _ => http.get(uri, headers: headers),
            }).timeout(timeout);
    } on TimeoutException {
      if (imageBytes != null) {
        throw const ApiException(
          'Bill scanning timed out.',
          code: 'OCR_TIMEOUT',
        );
      }
      throw const ApiException(
        'The server took too long to respond. Please try again.',
      );
    } on http.ClientException {
      throw const ApiException(
        'Could not reach the server. Check that the backend is running.',
      );
    }
    final decoded = _decode(response.body);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (decoded is Map<String, dynamic>) return decoded;
      throw _unexpected;
    }
    final error = decoded is Map ? decoded['error'] : null;
    final code = error is Map && error['code'] is String
        ? error['code'] as String
        : null;
    final validationMessage = code == 'VALIDATION_ERROR' && error is Map
        ? _validationMessage(error['details'])
        : null;
    final message = error is Map && error['message'] is String
        ? error['message'] as String
        : null;
    if (response.statusCode == 401 && active != null) {
      _expire(active);
      throw ApiException(
        _sessionExpired.message,
        statusCode: 401,
        code: code ?? _sessionExpired.code,
      );
    }
    throw ApiException(
      response.statusCode >= 500 &&
              !(imageBytes != null &&
                  const {
                    'OCR_BUSY',
                    'OCR_TIMEOUT',
                    'OCR_UNAVAILABLE',
                  }.contains(code)) &&
              code != 'OTP_DELIVERY_UNAVAILABLE'
          ? 'The server had a problem. Please try again later.'
          : validationMessage ??
                message ??
                'The request failed (HTTP ${response.statusCode}).',
      statusCode: response.statusCode,
      code: code,
      retryAfter:
          (imageBytes != null && code == 'OCR_BUSY') ||
              (path.startsWith('/api/auth/') &&
                  response.headers.containsKey('retry-after'))
          ? _retryAfter(response.headers['retry-after'])
          : null,
    );
  }

  static Duration _retryAfter(String? header) {
    final value = header?.trim();
    if (value == null || value.isEmpty) return _defaultOcrRetry;
    final seconds = int.tryParse(value);
    if (seconds != null && seconds >= 0) return Duration(seconds: seconds);
    try {
      final remaining = parseHttpDate(value).difference(DateTime.now().toUtc());
      return remaining.isNegative ? Duration.zero : remaining;
    } on FormatException {
      return _defaultOcrRetry;
    }
  }

  static Future<http.Response> _sendBillImage(
    Uri uri,
    Map<String, String> headers,
    Uint8List bytes,
    Duration timeout,
  ) async {
    final client = http.Client();
    final abort = Completer<void>();
    final request =
        http.AbortableRequest('POST', uri, abortTrigger: abort.future)
          ..headers.addAll(headers)
          ..bodyBytes = bytes;
    try {
      return await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(
            timeout,
            onTimeout: () {
              abort.complete();
              throw TimeoutException('Bill OCR timed out.', timeout);
            },
          );
    } finally {
      client.close();
    }
  }

  static String? _validationMessage(Object? details) {
    if (details is! List) return null;
    final messages = <String>[];
    for (final detail in details.whereType<Map>()) {
      final location = detail['location'];
      final message = detail['message'];
      if (location is! List || message is! String) continue;
      final field = switch (location) {
        [_, 'records', int index, String key] =>
          'Row ${index + 1}, ${key.replaceAll('_', ' ')}',
        [_, String key] => key.replaceAll('_', ' '),
        _ => '',
      };
      final text = message.replaceFirst('Value error, ', '');
      messages.add(field.isEmpty ? text : '$field: $text');
    }
    return messages.isEmpty ? null : messages.join('\n');
  }

  static Object? _decode(String body) {
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }

  static T _parse<T>(T Function() parse) {
    try {
      return parse();
    } on FormatException {
      throw _unexpected;
    } on TypeError {
      throw _unexpected;
    } on ArgumentError {
      throw _unexpected;
    }
  }

  static String _formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
