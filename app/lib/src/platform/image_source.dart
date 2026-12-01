import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// One image the user attached, ready to become a prompt content block.
final class PickedImage {
  const PickedImage({
    required this.bytes,
    required this.mediaType,
    required this.name,
  });

  final Uint8List bytes;

  /// One of `image/png|jpeg|webp|gif`.
  final String mediaType;

  final String name;

  /// Encoded size, for the composer chip.
  int get byteLength => bytes.length;

  /// What the prompt block looks like on the wire.
  ///
  /// The Host verifies the declared media type against the decoded bytes, so a
  /// guessed type fails the prompt rather than the upload. [sniffMediaType] is
  /// therefore the only source of this value.
  Map<String, Object?> toContentBlock() => <String, Object?>{
        'type': 'image',
        'mediaType': mediaType,
        // The Host accepts inline base64 for prompt images; no upload receipt
        // is needed for this path.
        'data': base64Encode(bytes),
        'name': name,
      };
}

/// Result of asking the platform for an image.
sealed class PickResult {
  const PickResult();
}

final class PickCancelled extends PickResult {
  const PickCancelled();
}

final class PickSuccess extends PickResult {
  const PickSuccess(this.image);

  final PickedImage image;
}

/// The platform cannot provide this capability.
///
/// Not an error: HarmonyOS has no `image_picker` implementation yet, and a
/// release build must degrade rather than crash or silently do nothing.
final class PickUnsupported extends PickResult {
  const PickUnsupported(this.reason);

  final String reason;
}

/// Result of a failed pick that is not a capability gap.
final class PickFailure extends PickResult {
  const PickFailure(this.message);

  final String message;
}

/// Picks images from the gallery or camera.
///
/// Wrapped in a facade because the underlying plugin is native: it exists on
/// Android and iOS, and does not exist on OpenHarmony. Every call is therefore
/// allowed to fail, and the UI states that plainly instead of pretending.
final class ImageSourceFacade {
  ImageSourceFacade({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// Cap on what the app will attempt to send.
  ///
  /// The Host enforces its own per-message image budget; failing here with a
  /// clear message beats a rejected prompt after a slow base64 encode.
  static const int maxBytes = 8 * 1024 * 1024;

  Future<PickResult> pick({bool fromCamera = false}) async {
    try {
      final file = await _picker.pickImage(
        source: fromCamera ? ImageSource.camera : ImageSource.gallery,
        // The Host downscales nothing; asking the platform for a reasonable
        // capture keeps the base64 payload sane on a phone camera.
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 88,
      );
      if (file == null) return const PickCancelled();

      final bytes = await file.readAsBytes();
      if (bytes.length > maxBytes) {
        return const PickFailure('图片太大（超过 8 MB），请选小一点的。');
      }
      final mediaType = sniffMediaType(bytes);
      if (mediaType == null) {
        return const PickFailure('只支持 PNG / JPEG / WebP / GIF 图片。');
      }
      return PickSuccess(PickedImage(
        bytes: bytes,
        mediaType: mediaType,
        name: file.name.isEmpty ? 'image' : file.name,
      ));
    } on MissingPluginException {
      return const PickUnsupported('当前平台还没有选图实现');
    } on UnimplementedError {
      return const PickUnsupported('当前平台还没有选图实现');
    } on PlatformException catch (error) {
      return PickFailure('无法打开相册或相机：${error.message ?? error.code}');
    }
  }
}

/// Identify an image by its magic bytes.
///
/// The Host validates the declared type against the actual bytes, so trusting a
/// file extension would produce a rejected prompt for any mislabelled file.
String? sniffMediaType(Uint8List bytes) {
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return 'image/png';
  }
  if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
    return 'image/jpeg';
  }
  if (bytes.length >= 6 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x38) {
    return 'image/gif';
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 && // R
      bytes[1] == 0x49 && // I
      bytes[2] == 0x46 && // F
      bytes[3] == 0x46 && // F
      bytes[8] == 0x57 && // W
      bytes[9] == 0x45 && // E
      bytes[10] == 0x42 && // B
      bytes[11] == 0x50) {
    return 'image/webp';
  }
  return null;
}
