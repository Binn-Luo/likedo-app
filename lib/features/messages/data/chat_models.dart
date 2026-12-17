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
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String senderName;
  final String content;
  final DateTime createdAt;
  final DateTime? readAt;

  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    final sender = map['sender'] is Map<String, dynamic>
        ? map['sender'] as Map<String, dynamic>
        : <String, dynamic>{};
    final displayName = (sender['display_name'] as String?)?.trim();
    final username = sender['username'] as String? ?? '';

    return ChatMessage(
      id: map['id'] as String,
      conversationId: map['conversation_id'] as String,
      senderId: map['sender_id'] as String,
      senderName: displayName?.isNotEmpty == true ? displayName! : username,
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
