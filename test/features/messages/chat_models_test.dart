import 'package:flutter_test/flutter_test.dart';
import 'package:likedo/features/messages/data/chat_models.dart';

void main() {
  group('chatMessagesFromNewestFirst', () {
    test('keeps the newest page and presents it in chronological order', () {
      final messages = chatMessagesFromNewestFirst([
        {
          'id': 'newest',
          'conversation_id': 'conversation-1',
          'sender_id': 'user-1',
          'content': 'Newest',
          'created_at': '2026-12-17T10:02:00.000Z',
          'read_at': null,
          'sender': {'username': 'binn'},
        },
        {
          'id': 'middle',
          'conversation_id': 'conversation-1',
          'sender_id': 'user-1',
          'content': 'Middle',
          'created_at': '2026-12-17T10:01:00.000Z',
          'read_at': null,
          'sender': {'username': 'binn'},
        },
        {
          'id': 'oldest_in_page',
          'conversation_id': 'conversation-1',
          'sender_id': 'user-1',
          'content': 'Oldest in page',
          'created_at': '2026-12-17T10:00:00.000Z',
          'read_at': null,
          'sender': {'username': 'binn'},
        },
      ]);

      expect(messages.map((message) => message.id),
          ['oldest_in_page', 'middle', 'newest']);
    });
  });

  group('ChatMessage.fromMap', () {
    test('maps a message and joined sender profile', () {
      final message = ChatMessage.fromMap({
        'id': 'message-1',
        'conversation_id': 'conversation-1',
        'sender_id': 'user-1',
        'content': 'Hello LikeDo',
        'created_at': '2026-12-13T10:00:00.000Z',
        'read_at': null,
        'sender': {'username': 'binn', 'display_name': 'Bin'},
      });

      expect(message.id, 'message-1');
      expect(message.conversationId, 'conversation-1');
      expect(message.senderId, 'user-1');
      expect(message.senderName, 'Bin');
      expect(message.content, 'Hello LikeDo');
      expect(message.readAt, isNull);
    });

    test('falls back to username when display name is empty', () {
      final message = ChatMessage.fromMap({
        'id': 'message-2',
        'conversation_id': 'conversation-2',
        'sender_id': 'user-2',
        'content': 'Hi',
        'created_at': 'invalid',
        'read_at': '2026-12-13T10:01:00.000Z',
        'sender': {'username': 'creator', 'display_name': ' '},
      });

      expect(message.senderName, 'creator');
      expect(message.createdAt, DateTime.fromMillisecondsSinceEpoch(0));
      expect(message.readAt, DateTime.parse('2026-12-13T10:01:00.000Z'));
    });
  });
}
