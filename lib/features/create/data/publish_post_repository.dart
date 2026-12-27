import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/auth/auth_service.dart';

class PublishPostRepository {
  SupabaseClient get _client => Supabase.instance.client;

  static Map<String, dynamic> buildPublishParams({
    required String draftId,
    String? thumbnailPath,
    double? latitude,
    double? longitude,
  }) {
    if ((latitude == null) != (longitude == null)) {
      throw ArgumentError('Latitude and longitude must be supplied together.');
    }
    return {
      'p_draft_id': draftId,
      'p_thumbnail_path': thumbnailPath,
      'p_latitude': latitude,
      'p_longitude': longitude,
    };
  }

  Future<String> publishFromDraft({
    required String draftId,
    String? thumbnailPath,
    double? latitude,
    double? longitude,
    AuthSessionSnapshot? expectedSession,
  }) async {
    final session = expectedSession ?? AuthService.instance.sessionSnapshot;
    final userId = session.userId;
    if (userId == null) throw StateError('Sign in to publish content.');

    final result = await _client.rpc(
      'publish_post_from_draft',
      params: buildPublishParams(
        draftId: draftId,
        thumbnailPath: thumbnailPath,
        latitude: latitude,
        longitude: longitude,
      ),
    );

    if (!AuthService.instance.isCurrentSession(session)) {
      throw StateError('The active account changed while publishing.');
    }
    if (result is! String || result.isEmpty) {
      throw StateError('The publish service returned an invalid post ID.');
    }
    return result;
  }
}
