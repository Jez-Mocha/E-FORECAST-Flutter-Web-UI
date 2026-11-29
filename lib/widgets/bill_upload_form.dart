import 'dart:async';
import 'dart:typed_data';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/material.dart';

import '../models/billing_data.dart';
import '../services/api_service.dart';
import '../theme/app_icons.dart';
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
    required this.onDraft,
    this.enabled = true,
    this.pickImage,
  });

  final int? householdId;
  final ValueChanged<BillOcrDraft?> onDraft;
  final bool enabled;
  final BillImagePicker? pickImage;

  @override
  State<BillUploadForm> createState() => _BillUploadFormState();
}

enum _Action { picking, warming, scanning }

class _BillUploadFormState extends State<BillUploadForm> {
  static const _maxBytes = 5 * 1024 * 1024;
  MemoryImage? _preview;
  String? _mime;
  _Action? _action;
  String? _error;
  bool _reviewing = false;
  Timer? _retryTimer;

  bool get _waitingToRetry => _retryTimer?.isActive ?? false;

  @override
  void dispose() {
    _preview?.evict();
    _retryTimer?.cancel();
    super.dispose();
  }

  Future<void> _chooseImage() async {
    if (_action != null || !widget.enabled) return;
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
      });
      widget.onDraft(null);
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
    if (!widget.enabled ||
        _action != null ||
        _waitingToRetry ||
        preview == null ||
        id == null) {
      return;
    }
    setState(() {
      _action = _Action.scanning;
      _error = null;
    });
    try {
      final draft = await ApiService.previewBill(
        householdId: id,
        image: preview.bytes,
        contentType: _mime!,
        includeHistory: true,
        onWarmingChanged: (warming) {
          if (mounted) {
            setState(
              () => _action = warming ? _Action.warming : _Action.scanning,
            );
          }
        },
      );
      if (!mounted) return;
      setState(() => _reviewing = true);
      widget.onDraft(draft);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(
        () => _error = switch (error.code) {
          'OCR_UNAVAILABLE' => 'Bill scanning is unavailable. You can enter the bill details below.',
          'OCR_BUSY' => _waitToRetry(error.retryAfter!),
          'OCR_TIMEOUT' || 'IMAGE_UPLOAD_TIMEOUT' =>
            'Scanning timed out. Retry the scan or enter the bill details.',
          _ => error.message,
        },
      );
    } finally {
      if (mounted) setState(() => _action = null);
    }
  }

  String _waitToRetry(Duration delay) {
    if (delay == Duration.zero) {
      return 'Bill scanning is busy. Try scanning again.';
    }
    final seconds = (delay.inMilliseconds / 1000).ceil();
    final message =
        'Bill scanning is busy. Wait $seconds ${seconds == 1 ? 'second' : 'seconds'} to retry.';
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      if (!mounted) return;
      setState(() {
        if (_error == message) {
          _error = 'Bill scanning was busy. You can retry now.';
        }
      });
    });
    return message;
  }

  @override
  Widget build(BuildContext context) {
    final busy = _action != null || !widget.enabled;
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
                  icon: const Icon(AppIcons.image),
                  label: Text(
                    preview == null ? 'Choose Bill Image' : 'Change Image',
                  ),
                ),
                if (preview != null && !_reviewing)
                  FilledButton.icon(
                    onPressed: busy || _waitingToRetry ? null : _scan,
                    icon: const Icon(AppIcons.scanBill),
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
            if (_action case final action?) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(
                semanticsLabel: switch (action) {
                  _Action.warming => 'Connecting to the server',
                  _Action.scanning => 'Scanning bill',
                  _Action.picking => 'Opening image',
                },
              ),
              if (action == _Action.warming) ...[
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: const Text('Connecting to the server…'),
                ),
              ],
            ],
            if (preview != null && !_reviewing && _error != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: busy
                    ? null
                    : () {
                        setState(() {
                          _reviewing = true;
                          _error = null;
                        });
                        widget.onDraft(const BillOcrDraft());
                      },
                child: const Text('Enter Bill Details'),
              ),
            ],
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
