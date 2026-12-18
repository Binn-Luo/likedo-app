class ConversationSummary {
  const ConversationSummary({
    required this.id,
    required this.isGroup,
    required this.title,
    required this.displayName,
    required this.avatarUrl,
    required this.lastMessage,
    required this.updatedAt,
  });

  final String id;
  final bool isGroup;
  final String? title;
  final String displayName;
  final String? avatarUrl;
  final String? lastMessage;
  final DateTime updatedAt;
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.senderName,
    required this.content,
    required this.createdAt,
    required this.readAt,
    this.readCount = 0,
    this.readerCount = 0,
    this.readReceiptAvailable = true,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String senderName;
  final String content;
  final DateTime createdAt;

  /// Legacy global receipt. Kept for decoding older rows only.
  final DateTime? readAt;

  /// Number of other conversation members whose read position covers this message.
  final int readCount;
  final int readerCount;
  final bool readReceiptAvailable;

  ChatMessage withReadCounts({
    required int readCount,
    required int readerCount,
    bool readReceiptAvailable = true,
  }) {
    return ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      senderName: senderName,
      content: content,
      createdAt: createdAt,
      readAt: readAt,
      readCount: readCount,
      readerCount: readerCount,
      readReceiptAvailable: readReceiptAvailable,
    );
  }

  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    final sender = map['sender'] is Map<String, dynamic>
        ? map['sender'] as Map<String, dynamic>
        : <String, dynamic>{};
    final displayName = (sender['display_name'] as String?)?.trim();
    final username = (sender['username'] as String? ?? '').trim();

    return ChatMessage(
      id: map['id'] as String,
      conversationId: map['conversation_id'] as String,
      senderId: map['sender_id'] as String,
      senderName: displayName?.isNotEmpty == true
          ? displayName!
          : (username.isNotEmpty ? username : 'LikeDo'),
      content: map['content'] as String? ?? '',
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      readAt: DateTime.tryParse(map['read_at'] as String? ?? ''),
    );
  }
}

/// Converts a descending (newest-first) database page into chronological UI order.
List<ChatMessage> chatMessagesFromNewestFirst(
  Iterable<Map<String, dynamic>> rows,
) {
  return rows.map(ChatMessage.fromMap).toList(growable: false).reversed.toList(growable: false);
}

/// Derives per-message read counts from per-member read positions.
List<ChatMessage> applyConversationReadPositions({
  required Iterable<ChatMessage> messages,
  required Iterable<Map<String, dynamic>> memberships,
  required String currentUserId,
}) {
  final positions = <String, Map<String, DateTime?>>{};
  for (final member in memberships) {
    final userId = member['user_id'] as String?;
    if (userId == null) continue;
    positions[userId] = {
      'lastReadAt': DateTime.tryParse(member['last_read_at'] as String? ?? ''),
      'joinedAt': DateTime.tryParse(member['joined_at'] as String? ?? ''),
    };
  }

  return messages.map((message) {
    if (message.senderId != currentUserId) return message;
    // A member who joined after a message was sent should not be included in
    // that message's read-receipt denominator.
    final readers = positions.entries.where((entry) {
      if (entry.key == message.senderId) return false;
      final joinedAt = entry.value['joinedAt'];
      return joinedAt == null || !joinedAt.isAfter(message.createdAt);
    });
    final readCount = readers.where((entry) {
      final lastReadAt = entry.value['lastReadAt'];
      return lastReadAt != null && !lastReadAt.isBefore(message.createdAt);
    }).length;
    return message.withReadCounts(
      readCount: readCount,
      readerCount: readers.length,
    );
  }).toList(growable: false);
}
