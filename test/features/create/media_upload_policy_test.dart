import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/create/data/media_upload_policy.dart';

void main() {
  group('MediaUploadPolicy', () {
    test('accepts supported image extensions and matching MIME types', () {
      expect(
        MediaUploadPolicy.mimeTypeFor(
          fileName: 'cover.JPG',
          declaredMimeType: 'image/jpeg',
          isVideo: false,
        ),
        'image/jpeg',
      );
      expect(
        MediaUploadPolicy.mimeTypeFor(
          fileName: 'cover.webp',
          declaredMimeType: null,
          isVideo: false,
        ),
        'image/webp',
      );
    });

    test('accepts supported video extensions and generic platform MIME', () {
      expect(
        MediaUploadPolicy.mimeTypeFor(
          fileName: 'clip.mp4',
          declaredMimeType: 'application/octet-stream',
          isVideo: true,
        ),
        'video/mp4',
      );
    });

    test('rejects unsupported, mismatched, and wrong-kind media', () {
      expect(
        MediaUploadPolicy.mimeTypeFor(
          fileName: 'archive.zip',
          declaredMimeType: 'application/zip',
          isVideo: false,
        ),
        isNull,
      );
      expect(
        MediaUploadPolicy.mimeTypeFor(
          fileName: 'clip.mp4',
          declaredMimeType: 'image/jpeg',
          isVideo: true,
        ),
        isNull,
      );
      expect(
        MediaUploadPolicy.mimeTypeFor(
          fileName: 'cover.png',
          declaredMimeType: 'image/png',
          isVideo: true,
        ),
        isNull,
      );
    });
  });
}
