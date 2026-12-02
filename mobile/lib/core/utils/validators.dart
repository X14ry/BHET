import 'dart:convert';

import '../l10n/app_strings.dart';

/// Form validators that mirror the server's rules (backend/src/modules/auth/
/// schema.js), so most mistakes are caught before a request is sent. The
/// server stays the authority and its field errors are shown too.
abstract final class Validators {
  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static final _letter = RegExp(r'\p{L}', unicode: true);
  static final _digit = RegExp(r'\p{Nd}', unicode: true);
  static final _otp = RegExp(r'^\d{6}$');
  static final _nameAllowed = RegExp(
    r"^[\p{L}\p{M}\p{N}][\p{L}\p{M}\p{N} .'-]*$",
    unicode: true,
  );

  /// Display name: 2-50 characters of letters, numbers, spaces and . ' -
  /// (backend/src/modules/profile/schema.js).
  static String? displayName(String? value) {
    final name = (value ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.length < 2 || name.length > 50) return S.displayNameRequired;
    if (!_nameAllowed.hasMatch(name)) return S.displayNameInvalid;
    return null;
  }

  static String? email(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return S.emailRequired;
    if (text.length > 254 || !_email.hasMatch(text)) return S.emailInvalid;
    return null;
  }

  /// For logging in: any non-empty password (rules apply when setting one).
  static String? existingPassword(String? value) =>
      (value == null || value.isEmpty) ? S.passwordRequired : null;

  /// For a new password: 8+ characters, a letter, a digit, at most 72 UTF-8 bytes.
  static String? newPassword(String? value) {
    final text = value ?? '';
    if (text.isEmpty) return S.passwordRequired;
    if (text.length < 8) return S.passwordTooShort;
    if (!_letter.hasMatch(text)) return S.passwordNeedsLetter;
    if (!_digit.hasMatch(text)) return S.passwordNeedsNumber;
    if (utf8.encode(text).length > 72) return S.passwordTooLong;
    return null;
  }

  static String? Function(String?) confirmPassword(String Function() original) {
    return (value) => value == original() ? null : S.passwordsDontMatch;
  }

  static String? otp(String? value) =>
      _otp.hasMatch(value?.trim() ?? '') ? null : S.codeInvalid;

  // Trusted contacts (backend/src/modules/trustedContacts/schema.js).
  static final _phoneSeparators = RegExp(r'[\s().-]');
  static final _phone = RegExp(r'^\+?\d{7,15}$');

  static String? contactName(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return S.contactNameRequired;
    if (text.length > 80) return S.contactNameTooLong;
    return null;
  }

  /// Optional; spaces, dashes, dots and brackets are allowed.
  static String? contactPhone(String? value) {
    final text = (value ?? '').replaceAll(_phoneSeparators, '');
    if (text.isEmpty) return null;
    return _phone.hasMatch(text) ? null : S.contactPhoneInvalid;
  }

  /// Optional.
  static String? contactEmail(String? value) =>
      (value?.trim() ?? '').isEmpty ? null : email(value);
}
