import 'dart:typed_data';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/material.dart';

import '../models/billing_data.dart';
import '../services/api_service.dart';
import '../theme/app_effects.dart';
import '../theme/app_tokens.dart';
import '../theme/landing_colors.dart';

typedef BillImagePicker = Future<XFile?> Function();

Future<XFile?> _pickBillImage() => FileSelectorPlatform.instance.openFile(
  acceptedTypeGroups: const [
    XTypeGroup(
      label: 'Electricity bill image',
      extensions: ['jpg', 'jpeg', 'png'],
      mimeTypes: ['image/jpeg', 'image/png'],
    ),
  ],
);

class BillUploadForm extends StatefulWidget {
  const BillUploadForm({
    super.key,
    required this.householdId,
    required this.onSavingChanged,
    required this.onRecorded,
    this.pickImage,
  });

  final int? householdId;
  final ValueChanged<bool> onSavingChanged;
  final Future<void> Function(double) onRecorded;
  final BillImagePicker? pickImage;

  @override
  State<BillUploadForm> createState() => _BillUploadFormState();
}

enum _Action { picking, scanning, saving }

class _BillUploadFormState extends State<BillUploadForm> {
  static const _maxBytes = 5 * 1024 * 1024;
  final _form = GlobalKey<FormState>();
  final _month = TextEditingController();
  final _kwh = TextEditingController();
  final _amount = TextEditingController();

  MemoryImage? _preview;
  String? _mime;
  _Action? _action;
  String? _error;
  String? _reviewNote;
  bool _reviewing = false;

  @override
  void dispose() {
    _preview?.evict();
    _month.dispose();
    _kwh.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _chooseImage() async {
    if (_action != null) return;
    setState(() {
      _action = _Action.picking;
      _error = null;
    });
    try {
      final file = await (widget.pickImage ?? _pickBillImage)();
      if (file == null || !mounted) return;

      final extension = file.name.split('.').last.toLowerCase();
      final mime = switch (extension) {
        'jpg' || 'jpeg' => 'image/jpeg',
        'png' => 'image/png',
        _ => throw const FormatException('Choose a JPG, JPEG, or PNG image.'),
      };
      final length = await file.length();
      if (length > _maxBytes) {
        throw const FormatException('Choose an image of 5 MB or less.');
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.lengthInBytes > _maxBytes) {
        throw const FormatException('Choose an image of 5 MB or less.');
      }
      final size = _imageDimensions(bytes, mime);
      if (size == null) {
        throw const FormatException(
          'Choose a readable JPG, JPEG, or PNG image.',
        );
      }
      final (width, height) = size;
      if (width < 128 ||
          height < 128 ||
          width > 6000 ||
          height > 6000 ||
          width * height > 16000000) {
        throw const FormatException(
          'Use an image 128 to 6,000 pixels per side and at most 16 megapixels.',
        );
      }
      _preview?.evict();
      setState(() {
        _preview = MemoryImage(bytes);
        _mime = mime;
        _reviewing = false;
        _reviewNote = null;
        _month.clear();
        _kwh.clear();
        _amount.clear();
      });
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not open the image. Try another file.');
      }
    } finally {
      if (mounted) setState(() => _action = null);
    }
  }

  Future<void> _scan() async {
    final preview = _preview;
    final id = widget.householdId;
    if (_action != null || preview == null || id == null) return;
    setState(() {
      _action = _Action.scanning;
      _error = null;
    });
    try {
      final draft = await ApiService.previewBill(
        householdId: id,
        image: preview.bytes,
        contentType: _mime!,
      );
      if (!mounted) return;
      final month = draft.billingMonth;
      final kwh = draft.consumptionKwh;
      final amount = draft.totalBillAmount;
      setState(() {
        _month.text = month ?? '';
        _kwh.text = kwh?.toStringAsFixed(2) ?? '';
        _amount.text = amount?.toStringAsFixed(2) ?? '';
        _reviewing = true;
        _reviewNote = month == null || kwh == null || amount == null
            ? 'Some values could not be read. Fill in the required fields from your bill.'
            : null;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(
        () => _error = switch (error.code) {
          'OCR_UNAVAILABLE' => 'Bill scanning is unavailable. You can enter the bill details below.',
          'OCR_BUSY' => 'Bill scanning is busy. Try again shortly.',
          'OCR_TIMEOUT' => 'Scanning timed out. Try a smaller image or enter the bill details.',
          _ => error.message,
        },
      );
    } finally {
      if (mounted) setState(() => _action = null);
    }
  }

  Future<void> _confirm() async {
    final id = widget.householdId;
    if (_action != null ||
        id == null ||
        !(_form.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      _action = _Action.saving;
      _error = null;
    });
    widget.onSavingChanged(true);
    try {
      final saved = await ApiService.recordMonthlyConsumption(
        householdId: id,
        billingMonth: MonthlyConsumption.parseMonth(_month.text)!,
        consumptionKwh: double.parse(_kwh.text.trim()),
      );
      if (mounted) await widget.onRecorded(saved.kwh);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) {
        widget.onSavingChanged(false);
        setState(() => _action = null);
      }
    }
  }

  String? _validateMonth(String? value) {
    final month = MonthlyConsumption.parseMonth(value ?? '');
    if (month == null) return 'Enter a billing month as YYYY-MM';
    final now = DateTime.now();
    if (month.isAfter(DateTime(now.year, now.month))) {
      return 'Choose this month or earlier';
    }
    return null;
  }

  String? _validateAmount(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    if (!RegExp(r'^(?:\d+|\d{1,3}(?:,\d{3})+)(?:\.\d{1,2})?$').hasMatch(text)) {
      return 'Enter an amount such as 1250.50';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final busy = _action != null;
    final id = widget.householdId;
    final preview = _preview;
    return GlassCard(
      blur: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Upload Electricity Bill',
            style: TextStyle(
              color: LandingColors.textPrimary,
              fontSize: AppText.cardTitle,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            id == null
                ? 'Save this household before uploading a bill.'
                : 'Choose a JPG, JPEG, or PNG image up to 5 MB.',
            style: _secondaryText,
          ),
          if (id != null) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: busy ? null : _chooseImage,
                  icon: const Icon(Icons.image_outlined),
                  label: Text(
                    preview == null ? 'Choose Bill Image' : 'Change Image',
                  ),
                ),
                if (preview != null && !_reviewing)
                  FilledButton.icon(
                    onPressed: busy ? null : _scan,
                    icon: const Icon(Icons.document_scanner_outlined),
                    label: const Text('Scan Bill'),
                  ),
              ],
            ),
            if (preview != null) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: LandingColors.backgroundSoft,
                  borderRadius: BorderRadius.circular(LandingRadius.control),
                  border: Border.all(color: LandingColors.border),
                ),
                padding: const EdgeInsets.all(8),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: Image(
                    image: preview,
                    fit: BoxFit.contain,
                    semanticLabel: 'Selected electricity bill preview',
                    errorBuilder: (_, _, _) => const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        'Preview unavailable. Try a different image.',
                      ),
                    ),
                  ),
                ),
              ),
            ],
            if (_action == _Action.scanning || _action == _Action.picking) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(
                semanticsLabel: _action == _Action.scanning
                    ? 'Scanning bill'
                    : 'Opening image',
              ),
            ],
            if (preview != null && !_reviewing && _error != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        _reviewing = true;
                        _error = null;
                      }),
                child: const Text('Enter Bill Details'),
              ),
            ],
            if (_reviewing) _reviewFields(busy),
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  TextStyle get _secondaryText =>
      TextStyle(color: LandingColors.textSecondary, fontSize: AppText.body);

  Widget _reviewFields(bool busy) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Form(
      key: _form,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Review Bill Details',
            style: TextStyle(
              color: LandingColors.textPrimary,
              fontSize: AppText.cardTitle,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Check the values against your bill. Only the billing month and kWh are saved.',
            style: _secondaryText,
          ),
          if (_reviewNote case final note?) ...[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(note, style: _secondaryText),
            ),
          ],
          const SizedBox(height: 16),
          TextFormField(
            controller: _month,
            enabled: !busy,
            decoration: const InputDecoration(
              labelText: 'Billing Month',
              hintText: 'YYYY-MM',
            ),
            validator: _validateMonth,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _kwh,
            enabled: !busy,
            decoration: const InputDecoration(labelText: 'Consumption in kWh'),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: MonthlyConsumption.validateKwh,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _amount,
            enabled: !busy,
            decoration: const InputDecoration(
              labelText: 'Total Bill Amount (₱)',
              helperText: 'Optional. For review.',
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: _validateAmount,
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: busy ? null : _confirm,
            icon: const Icon(Icons.check_rounded),
            label: Text(
              _action == _Action.saving ? 'Saving…' : 'Confirm and Save',
            ),
          ),
        ],
      ),
    ),
  );
}

// Read dimensions from PNG IHDR or the JPEG Start of Frame before decoding
// the preview. The API separately verifies the full image.
(int, int)? _imageDimensions(Uint8List bytes, String mime) {
  final view = ByteData.sublistView(bytes);
  if (mime == 'image/png') {
    if (bytes.length < 33 ||
        view.getUint32(0) != 0x89504e47 ||
        view.getUint32(4) != 0x0d0a1a0a ||
        view.getUint32(8) != 13 ||
        view.getUint32(12) != 0x49484452) {
      return null;
    }
    return (view.getUint32(16), view.getUint32(20));
  }

  if (bytes.length < 4 || view.getUint16(0) != 0xffd8) return null;
  const frameMarkers = {
    0xc0,
    0xc1,
    0xc2,
    0xc3,
    0xc5,
    0xc6,
    0xc7,
    0xc9,
    0xca,
    0xcb,
    0xcd,
    0xce,
    0xcf,
  };
  var offset = 2;
  while (offset + 3 < bytes.length && bytes[offset++] == 0xff) {
    while (offset < bytes.length && bytes[offset] == 0xff) {
      offset++;
    }
    if (offset + 2 >= bytes.length) return null;
    final marker = bytes[offset++];
    if (marker == 0xda || marker == 0xd9) return null;
    final length = view.getUint16(offset);
    if (length < 2 || offset + length > bytes.length) return null;
    if (frameMarkers.contains(marker)) {
      if (length < 8) return null;
      return (view.getUint16(offset + 5), view.getUint16(offset + 3));
    }
    offset += length;
  }
  return null;
}
