import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/create/data/media_upload_policy.dart';

void main() {
  group('MediaUploadPolicy', () {
    test('keeps the client upload cap below the documented 50 MB ceiling', () {
      expect(MediaUploadPolicy.maxFileSizeBytes, 45 * 1024 * 1024);
    });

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

    test('accepts supported audio formats and matching MIME types', () {
      expect(
        MediaUploadPolicy.mimeTypeFor(
          fileName: 'episode.mp3',
          declaredMimeType: 'audio/mpeg',
          isVideo: false,
          isAudio: true,
        ),
        'audio/mpeg',
      );
      expect(
        MediaUploadPolicy.mimeTypeFor(
          fileName: 'voice.m4a',
          declaredMimeType: 'application/octet-stream',
          isVideo: false,
          isAudio: true,
        ),
        'audio/mp4',
      );
      expect(
        MediaUploadPolicy.mimeTypeFor(
          fileName: 'voice.aac',
          declaredMimeType: 'audio/aac',
          isVideo: false,
          isAudio: true,
        ),
        'audio/aac',
      );
      expect(
        MediaUploadPolicy.mimeTypeFor(
          fileName: 'voice.wav',
          declaredMimeType: 'audio/wav',
          isVideo: false,
          isAudio: true,
        ),
        'audio/wav',
      );
    });

    test('normalizes common platform audio MIME aliases', () {
      expect(
        MediaUploadPolicy.mimeTypeFor(
          fileName: 'recording.wav',
          declaredMimeType: 'audio/x-wav',
          isVideo: false,
          isAudio: true,
        ),
        'audio/wav',
      );
      expect(
        MediaUploadPolicy.mimeTypeFor(
          fileName: 'track.m4a',
          declaredMimeType: 'audio/x-m4a',
          isVideo: false,
          isAudio: true,
        ),
        'audio/mp4',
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
      expect(
        MediaUploadPolicy.mimeTypeFor(
          fileName: 'episode.ogg',
          declaredMimeType: 'audio/ogg',
          isVideo: false,
          isAudio: true,
        ),
        isNull,
      );
    });
  });
}
