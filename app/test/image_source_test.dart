import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:harness_mobile/src/platform/image_source.dart';

/// Minimal byte fixtures: the sniffing logic is offsets and magic numbers, which
/// is exactly the kind of code that silently returns the wrong answer.
Uint8List bytes(List<int> values) => Uint8List.fromList(values);

final png = bytes([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0]);
final jpeg = bytes([0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0, 0, 0, 0, 0]);
final gif = bytes([0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 0, 0, 0, 0, 0, 0]);
final webp = bytes([
  0x52, 0x49, 0x46, 0x46, // RIFF
  0x24, 0x00, 0x00, 0x00, // size
  0x57, 0x45, 0x42, 0x50, // WEBP
]);

void main() {
  group('sniffMediaType', () {
    test('recognises the four types the Host accepts', () {
      expect(sniffMediaType(png), 'image/png');
      expect(sniffMediaType(jpeg), 'image/jpeg');
      expect(sniffMediaType(gif), 'image/gif');
      expect(sniffMediaType(webp), 'image/webp');
    });

    test('rejects a RIFF container that is not WEBP', () {
      // WAV also starts with RIFF; asserting on the first four bytes alone would
      // declare a sound file an image and the Host would reject the prompt.
      final wav = bytes([
        0x52, 0x49, 0x46, 0x46,
        0x24, 0x00, 0x00, 0x00,
        0x57, 0x41, 0x56, 0x45,
      ]);
      expect(sniffMediaType(wav), isNull);
    });

    test('rejects unknown and truncated data instead of guessing', () {
      expect(sniffMediaType(bytes([1, 2, 3, 4])), isNull);
      expect(sniffMediaType(bytes([])), isNull);
      // Truncated PNG signature is not a PNG.
      expect(sniffMediaType(bytes([0x89, 0x50])), isNull);
    });
  });

  group('PickedImage.toContentBlock', () {
    test('produces the prompt block the Host expects', () {
      final image = PickedImage(
        bytes: png,
        mediaType: 'image/png',
        name: 'shot.png',
      );
      final block = image.toContentBlock();

      expect(block['type'], 'image');
      expect(block['mediaType'], 'image/png');
      expect(block['name'], 'shot.png');
      // The Host decodes this back to bytes and verifies the declared type.
      expect(base64Decode(block['data']! as String), png);
    });

    test('round-trips bytes without loss', () {
      final odd = bytes([0x89, 0x50, 0x4E, 0x47, 1, 2, 3, 0, 255, 128]);
      final image = PickedImage(bytes: odd, mediaType: 'image/png', name: 'x');
      final decoded = base64Decode(image.toContentBlock()['data']! as String);
      expect(decoded, odd);
    });
  });
}
