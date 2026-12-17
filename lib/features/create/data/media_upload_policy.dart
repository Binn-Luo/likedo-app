class MediaUploadPolicy {
  MediaUploadPolicy._();

  // Keep below Supabase Storage's documented 50 MB Free-plan ceiling.
  // The bucket-level server limit still needs to be configured separately.
  static const int maxFileSizeBytes = 45 * 1024 * 1024;

  static const _mimeTypesByExtension = <String, String>{
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'heic': 'image/heic',
    'mp4': 'video/mp4',
    'mov': 'video/quicktime',
    'm4v': 'video/x-m4v',
    'webm': 'video/webm',
    'mkv': 'video/x-matroska',
    'mp3': 'audio/mpeg',
    'm4a': 'audio/mp4',
    'aac': 'audio/aac',
    'wav': 'audio/wav',
    'ogg': 'audio/ogg',
    'opus': 'audio/ogg',
    'flac': 'audio/flac',
  };

  static String? mimeTypeFor({
    required String fileName,
    required String? declaredMimeType,
    required bool isVideo,
    bool isAudio = false,
  }) {
    final extension = fileName.contains('.')
        ? fileName.split('.').last.toLowerCase()
        : '';
    final inferred = _mimeTypesByExtension[extension];
    if (inferred == null) return null;

    final isExpectedMedia = isAudio
        ? inferred.startsWith('audio/')
        : isVideo
            ? inferred.startsWith('video/')
            : inferred.startsWith('image/');
    if (!isExpectedMedia) return null;

    final declared = declaredMimeType?.split(';').first.trim().toLowerCase();
    if (declared != null &&
        declared.isNotEmpty &&
        declared != 'application/octet-stream') {
      final normalized = switch (declared) {
        'image/jpg' => 'image/jpeg',
        'audio/mp3' => 'audio/mpeg',
        'audio/x-m4a' => 'audio/mp4',
        'audio/x-wav' => 'audio/wav',
        'audio/x-flac' => 'audio/flac',
        _ => declared,
      };
      if (normalized != inferred) return null;
    }

    return inferred;
  }
}
