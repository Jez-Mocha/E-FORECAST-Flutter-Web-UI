import 'auth_session.dart';

typedef AuthStart = ({AuthSession? session, AuthChallenge? challenge});

class AuthChallenge {
  AuthChallenge.fromJson(Map<String, dynamic> json)
    : id = _requiredText(json, 'challenge_id'),
      expiresIn = _duration(json, 'expires_in'),
      resendAfter = _duration(json, 'resend_after'),
      household = json['role'] == 'HOUSEHOLD_USER',
      deviceCookieAvailable = json['device_cookie_available'] == true,
      maskedEmail = json['masked_email'] as String?;

  final String id;
  final Duration expiresIn;
  final Duration resendAfter;
  final bool household;
  final bool deviceCookieAvailable;
  final String? maskedEmail;
}

class PasswordResetGrant {
  PasswordResetGrant.fromJson(Map<String, dynamic> json)
    : token = _requiredText(json, 'reset_token'),
      expiresIn = _duration(json, 'expires_in');

  final String token;
  final Duration expiresIn;
}

String _requiredText(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) throw FormatException('Invalid $key');
  return value;
}

Duration _duration(Map<String, dynamic> json, String key) {
  final seconds = json[key];
  if (seconds is! int || seconds < 0) throw FormatException('Invalid $key');
  return Duration(seconds: seconds);
}
