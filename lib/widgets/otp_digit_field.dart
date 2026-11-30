import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Six positions backed by one native editing field for paste and autofill.
class OtpDigitField extends StatelessWidget {
  const OtpDigitField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.onChanged,
    required this.onSubmitted,
    this.error,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final ValueChanged<String> onChanged, onSubmitted;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const gap = 8.0;
    final available = (MediaQuery.sizeOf(context).width - 80).clamp(0.0, 384.0);
    final cellWidth = (available - 5 * gap) / 6;
    return Stack(
      children: [
        PositionedDirectional(
          start: 0,
          end: 0,
          top: 0,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: ListenableBuilder(
                listenable: Listenable.merge([controller, focusNode]),
                builder: (context, _) {
                  final code = controller.text;
                  final active = controller.selection.extentOffset.clamp(0, 5);
                  return Row(
                    textDirection: TextDirection.ltr,
                    children: [
                      for (var index = 0; index < 6; index++) ...[
                        if (index > 0) const SizedBox(width: gap),
                        Expanded(
                          child: Container(
                            alignment: Alignment.center,
                            height: 52,
                            decoration: BoxDecoration(
                              color: !enabled
                                  ? colors.surfaceContainerHighest
                                  : colors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                width: focusNode.hasFocus && active == index
                                    ? 2
                                    : 1,
                                color: error != null && active == index
                                    ? colors.error
                                    : focusNode.hasFocus && active == index
                                    ? colors.primary
                                    : colors.outlineVariant,
                              ),
                            ),
                            child: Text(
                              index < code.length ? code[index] : '',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        Semantics(
          label: 'Six-digit verification code',
          child: TextFormField(
            controller: controller,
            focusNode: focusNode,
            enabled: enabled,
            showCursor: false,
            textDirection: TextDirection.ltr,
            style: TextStyle(
              color: Colors.transparent,
              fontFamily: 'monospace',
              fontSize: 16,
              letterSpacing: (cellWidth + gap - 10).clamp(0.0, 70.0),
            ),
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.oneTimeCode],
            autocorrect: false,
            enableSuggestions: false,
            inputFormatters: [
              TextInputFormatter.withFunction(_replaceWithPastedCode),
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            decoration: InputDecoration(
              filled: false,
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              constraints: const BoxConstraints(minHeight: 52),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              errorBorder: InputBorder.none,
              focusedErrorBorder: InputBorder.none,
              errorText: error,
              errorMaxLines: 2,
            ),
            onChanged: onChanged,
            onFieldSubmitted: onSubmitted,
          ),
        ),
      ],
    );
  }
}

TextEditingValue _replaceWithPastedCode(
  TextEditingValue old,
  TextEditingValue next,
) {
  final selection = old.selection;
  if (!selection.isValid || selection.end > old.text.length) return next;
  final insertionEnd = next.text.length - (old.text.length - selection.end);
  if (insertionEnd < selection.start) return next;
  final inserted = next.text
      .substring(selection.start, insertionEnd)
      .replaceAll(RegExp(r'[^0-9]'), '');
  if (inserted.length != 6) return next;
  return TextEditingValue(
    text: inserted,
    selection: const TextSelection.collapsed(offset: 6),
  );
}
