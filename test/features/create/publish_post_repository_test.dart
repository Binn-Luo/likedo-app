import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/create/data/publish_post_repository.dart';

void main() {
  group('PublishPostRepository.buildPublishParams', () {
    test('uses the durable draft ID as the idempotency key', () {
      final params = PublishPostRepository.buildPublishParams(
        draftId: 'draft-123',
        thumbnailPath: 'user-1/thumb.jpg',
        latitude: 31.2304,
        longitude: 121.4737,
      );

      expect(params, {
        'p_draft_id': 'draft-123',
        'p_thumbnail_path': 'user-1/thumb.jpg',
        'p_latitude': 31.2304,
        'p_longitude': 121.4737,
      });
    });

    test('allows posts without optional thumbnail or location', () {
      final params = PublishPostRepository.buildPublishParams(
        draftId: 'draft-text',
      );

      expect(params['p_draft_id'], 'draft-text');
      expect(params['p_thumbnail_path'], isNull);
      expect(params['p_latitude'], isNull);
      expect(params['p_longitude'], isNull);
    });

    test('rejects incomplete location coordinates before RPC', () {
      expect(
        () => PublishPostRepository.buildPublishParams(
          draftId: 'draft-invalid',
          latitude: 31.2,
        ),
        throwsArgumentError,
      );
    });
  });
}
