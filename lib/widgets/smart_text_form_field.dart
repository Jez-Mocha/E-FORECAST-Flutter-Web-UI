import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Whole-form validation belongs to explicit submission actions.
bool validateFields(FormState? form) {
  if (form == null) return false;
  final invalid = form.validateGranularly();
  if (invalid.isEmpty) return true;
  for (final field in invalid) {
    field.context.findAncestorStateOfType<_SmartFieldState>()?.markSubmitted();
  }
  invalid.first.context
      .findAncestorStateOfType<_SmartFieldState>()
      ?.focusInvalidField();
  return false;
}

/// Keeps typing, blur, and submission feedback local to each text field.
class SmartTextFormField extends StatefulWidget {
  const SmartTextFormField({
    super.key,
    this.controller,
    this.initialValue,
    this.focusNode,
    this.validator,
    this.decoration = const InputDecoration(),
    this.enabled = true,
    this.readOnly = false,
    this.obscureText = false,
    this.autofocus = false,
    this.canRequestFocus = true,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
    this.inputFormatters,
    this.onChanged,
    this.onFieldSubmitted,
    this.onTap,
    this.style,
    this.maxLength,
    this.maxLines = 1,
    this.recheckWhen,
    this.validateOnBlur = true,
  });

  final TextEditingController? controller;
  final String? initialValue;
  final FocusNode? focusNode;
  final FormFieldValidator<String>? validator;
  final InputDecoration decoration;
  final bool? enabled;
  final bool readOnly, obscureText, autofocus, canRequestFocus;
  final bool autocorrect, enableSuggestions, validateOnBlur;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged, onFieldSubmitted;
  final VoidCallback? onTap;
  final TextStyle? style;
  final int? maxLength, maxLines;
  final Listenable? recheckWhen;

  @override
  State<SmartTextFormField> createState() => _SmartFieldState();
}

class _SmartFieldState extends State<SmartTextFormField> {
  final _key = GlobalKey<FormFieldState<String>>();
  final _internalFocus = FocusNode();
  bool _edited = false;
  bool _submitted = false;
  FocusNode get _focus => widget.focusNode ?? _internalFocus;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
    widget.controller?.addListener(_recheck);
    widget.recheckWhen?.addListener(_recheck);
  }

  @override
  void didUpdateWidget(SmartTextFormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _internalFocus).removeListener(_onFocus);
      _focus.addListener(_onFocus);
    }
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_recheck);
      widget.controller?.addListener(_recheck);
    }
    if (oldWidget.recheckWhen != widget.recheckWhen) {
      oldWidget.recheckWhen?.removeListener(_recheck);
      widget.recheckWhen?.addListener(_recheck);
    }
    if (!oldWidget.readOnly && widget.readOnly) {
      _edited = false;
      _submitted = false;
    }
  }

  void markSubmitted() => _submitted = true;

  void focusInvalidField() {
    if (_focus.canRequestFocus) _focus.requestFocus();
  }

  void _onFocus() {
    if (_focus.hasFocus || !_edited) return;
    _edited = false;
    final field = _key.currentState;
    final value = field?.value ?? '';
    if (widget.validateOnBlur &&
        widget.enabled != false &&
        !widget.readOnly &&
        (value.trim().isNotEmpty || _submitted)) {
      field?.validate();
    }
  }

  void _clearCorrectedError(String? value) {
    final field = _key.currentState;
    if (field?.hasError != true) return;
    if ((!_submitted && (value ?? '').trim().isEmpty) ||
        widget.validator?.call(value) == null) {
      field?.clearError();
    }
  }

  void _recheck() {
    if (_key.currentState?.hasError != true) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _clearCorrectedError(
          widget.controller?.text ?? _key.currentState?.value,
        );
      }
    });
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    widget.controller?.removeListener(_recheck);
    widget.recheckWhen?.removeListener(_recheck);
    _internalFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextFormField(
    key: _key,
    controller: widget.controller,
    initialValue: widget.initialValue,
    focusNode: _focus,
    validator: widget.validator,
    decoration: widget.decoration,
    enabled: widget.enabled,
    readOnly: widget.readOnly,
    obscureText: widget.obscureText,
    autofocus: widget.autofocus,
    canRequestFocus: widget.canRequestFocus,
    autocorrect: widget.autocorrect,
    enableSuggestions: widget.enableSuggestions,
    keyboardType: widget.keyboardType,
    textInputAction: widget.textInputAction,
    textCapitalization: widget.textCapitalization,
    autofillHints: widget.autofillHints,
    inputFormatters: widget.inputFormatters,
    onChanged: (value) {
      _edited = true;
      widget.onChanged?.call(value);
      _clearCorrectedError(value);
    },
    onFieldSubmitted: widget.onFieldSubmitted,
    onTap: widget.onTap,
    style: widget.style,
    maxLength: widget.maxLength,
    maxLines: widget.maxLines,
  );
}
