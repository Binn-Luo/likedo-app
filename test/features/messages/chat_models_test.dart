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

    test('uses a safe fallback when sender profile fields are missing', () {
      final message = ChatMessage.fromMap({
        'id': 'message-3',
        'conversation_id': 'conversation-3',
        'sender_id': 'user-3',
        'content': 'Hello',
        'created_at': '2026-12-17T10:00:00.000Z',
      });

      expect(message.senderName, 'LikeDo');
    });

    test('trims whitespace from fallback username', () {
      final message = ChatMessage.fromMap({
        'id': 'message-4',
        'conversation_id': 'conversation-4',
        'sender_id': 'user-4',
        'content': 'Hello',
        'created_at': '2026-12-17T10:00:00.000Z',
        'sender': {'username': '  creator  ', 'display_name': ' '},
      });

      expect(message.senderName, 'creator');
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
  group('applyConversationReadPositions', () {
    test('counts each other member independently for a sent message', () {
      final messages = [
        ChatMessage(
          id: 'mine',
          conversationId: 'conversation-1',
          senderId: 'me',
          senderName: 'Me',
          content: 'Hello',
          createdAt: DateTime.parse('2026-12-17T10:00:00.000Z'),
          readAt: null,
        ),
        ChatMessage(
          id: 'theirs',
          conversationId: 'conversation-1',
          senderId: 'other',
          senderName: 'Other',
          content: 'Reply',
          createdAt: DateTime.parse('2026-12-17T10:01:00.000Z'),
          readAt: null,
        ),
      ];
      final result = applyConversationReadPositions(
        messages: messages,
        currentUserId: 'me',
        memberships: [
          {'user_id': 'me', 'last_read_at': '2026-12-17T10:02:00.000Z'},
          {'user_id': 'reader', 'last_read_at': '2026-12-17T10:00:01.000Z'},
          {'user_id': 'not-yet', 'last_read_at': '2026-12-17T09:59:59.000Z'},
          {'user_id': 'never-opened', 'last_read_at': null},
          {
            'user_id': 'joined-later',
            'last_read_at': '2026-12-17T10:05:00.000Z',
            'joined_at': '2026-12-17T10:00:01.000Z',
          },
        ],
      );

      expect(result[0].readCount, 1);
      expect(result[0].readerCount, 3);
      expect(result[1].readCount, 0);
      expect(result[1].readerCount, 0);
    });

    test('does not count the sender as a reader', () {
      final result = applyConversationReadPositions(
        messages: [
          ChatMessage(
            id: 'mine',
            conversationId: 'conversation-1',
            senderId: 'me',
            senderName: 'Me',
            content: 'Hello',
            createdAt: DateTime.parse('2026-12-17T10:00:00.000Z'),
            readAt: null,
          ),
        ],
        currentUserId: 'me',
        memberships: [
          {'user_id': 'me', 'last_read_at': '2026-12-17T10:02:00.000Z'},
        ],
      );

      expect(result.single.readCount, 0);
      expect(result.single.readerCount, 0);
    });
  });

}
