import 'dart:convert';

import 'package:flutter/material.dart';

final _uppercase = RegExp(r'\p{Lu}', unicode: true);
final _symbol = RegExp(r'[\p{P}\p{S}]', unicode: true);

String? validateNewPassword(String? value) {
  final password = value ?? '';
  if (password.runes.length < 8) return 'Use at least 8 characters.';
  if (!_uppercase.hasMatch(password)) return 'Include an uppercase letter.';
  if (!_symbol.hasMatch(password)) return 'Include a special symbol.';
  if (utf8.encode(password).length > 72 || password.contains('\u0000')) {
    return 'Use at most 72 UTF-8 bytes without null characters.';
  }
  return null;
}

String? confirmNewPassword(String? value, String password) {
  if (value == null || value.isEmpty) return 'Confirm your new password.';
  return value == password ? null : 'Passwords do not match.';
}

class PasswordRequirements extends StatelessWidget {
  const PasswordRequirements({
    super.key,
    required this.controller,
    required this.focusNode,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([focusNode, controller]),
    builder: (context, _) {
      final text = controller.text;
      if (!focusNode.hasFocus && text.isEmpty) return const SizedBox.shrink();
      final theme = Theme.of(context);
      final neutral = theme.colorScheme.onSurfaceVariant;
      final success = theme.brightness == Brightness.dark
          ? const Color(0xFF7DE8AD)
          : const Color(0xFF176B43);
      final rules = [
        (text.runes.length >= 8, 'At least 8 characters'),
        (_uppercase.hasMatch(text), 'One uppercase letter'),
        (_symbol.hasMatch(text), 'One special symbol'),
      ];
      return Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (met, label) in rules)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Semantics(
                  label: '$label. ${met ? 'Met' : 'Not yet met'}.',
                  excludeSemantics: true,
                  child: Row(
                    children: [
                      Icon(
                        met ? Icons.check_rounded : Icons.remove_rounded,
                        size: 16,
                        color: met ? success : neutral,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          label,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: met ? success : neutral,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
