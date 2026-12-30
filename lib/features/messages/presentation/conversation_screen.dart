import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/auth/auth_service.dart';
import '../../../core/auth/auth_session_aware_state.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../shared/widgets/auth_dialog.dart';
import '../data/chat_models.dart';
import '../data/messages_repository.dart';

class ConversationScreen extends StatefulWidget {
  const ConversationScreen({super.key, required this.conversationId, required this.title, required this.isGroup});
  final String conversationId;
  final String title;
  final bool isGroup;
  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> with AuthSessionAwareState<ConversationScreen> {
  final _repository = MessagesRepository();
  final _composer = TextEditingController();
  final _scroll = ScrollController();
  List<ChatMessage> _messages = [];
  RealtimeChannel? _channel;
  Future<void> _channelCleanup = Future<void>.value();
  int _channelGeneration = 0;
  bool _loading = true;
  bool _sending = false;
  String? _error;
  String? _activeUserId;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _activeUserId = AuthService.instance.currentUser?.id;
    if (AuthService.instance.isSignedIn) {
      _load(markRead: true);
      _subscribe();
    } else {
      _loading = false;
    }
  }

  @override
  void onAuthSessionChanged(AuthSessionChange change) {
    if (!mounted) return;
    final currentUserId = change.currentUserId;
    final accountChanged = currentUserId != _activeUserId;
    if (accountChanged) {
      _loadGeneration++;
      _activeUserId = currentUserId;
      _removeConversationChannel();
      // Never display one account's private conversation data to another account.
      _composer.clear();
      _sending = false;
      setState(() {
        _messages = [];
        _loading = currentUserId != null;
        _error = null;
      });
    }
    if (currentUserId != null) {
      _subscribe();
      _load(markRead: true);
    } else if (!accountChanged) {
      setState(() {
        _messages = [];
        _loading = false;
        _error = null;
      });
    }
  }

  void _subscribe() {
    if (!AuthService.instance.isConfigured || !AuthService.instance.isSignedIn || _channel != null) return;
    final session = AuthService.instance.sessionSnapshot;
    final generation = ++_channelGeneration;
    unawaited(_attachChannel(session, generation));
  }

  Future<void> _attachChannel(AuthSessionSnapshot session, int generation) async {
    await _channelCleanup;
    if (!mounted ||
        generation != _channelGeneration ||
        !isCurrentAuthSession(session) ||
        _channel != null) return;
    final channel = Supabase.instance.client
        .channel('conversation:${widget.conversationId}:${session.revision}')
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'messages',
        filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'conversation_id', value: widget.conversationId),
        callback: (_) {
          if (isCurrentAuthSession(session)) _load(markRead: true);
        },
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'conversation_members',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'conversation_id',
          value: widget.conversationId,
        ),
        callback: (_) {
          if (isCurrentAuthSession(session)) _load(markRead: false);
        },
      );
    _channel = channel;
    channel.subscribe();
  }

  void _removeConversationChannel() {
    final channel = _channel;
    _channel = null;
    _channelGeneration++;
    if (channel == null || !AuthService.instance.isConfigured) return;
    _channelCleanup = _channelCleanup.then((_) async {
      await Supabase.instance.client.removeChannel(channel);
    }).catchError((_) {});
  }

  Future<void> _load({bool markRead = false}) async {
    final session = AuthService.instance.sessionSnapshot;
    final generation = ++_loadGeneration;
    if (session.userId == null) {
      if (mounted) setState(() { _messages = []; _loading = false; _error = null; });
      return;
    }
    final requestedUserId = session.userId;
    if (requestedUserId == null) {
      if (mounted) setState(() { _messages = []; _loading = false; _error = null; });
      return;
    }
    try {
      final rows = await _repository.fetchMessages(
        widget.conversationId,
        expectedUserId: requestedUserId,
      );
      if (!mounted || generation != _loadGeneration || !isCurrentAuthSession(session)) return;
      setState(() { _messages = rows; _loading = false; _error = null; });
      if (markRead && rows.isNotEmpty) {
        if (generation == _loadGeneration && isCurrentAuthSession(session)) {
          await _repository.markConversationRead(
            widget.conversationId,
            expectedUserId: requestedUserId,
          );
        }
      }
      if (mounted && generation == _loadGeneration && isCurrentAuthSession(session) && _scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    } catch (_) {
      if (!mounted || generation != _loadGeneration || !isCurrentAuthSession(session)) return;
      setState(() { _loading = false; _error = AppStrings.of(context).isZh ? '消息加载失败，请检查网络后重试。' : 'Could not load messages. Check your connection and retry.'; });
    }
  }

  Future<void> _send() async {
    final session = AuthService.instance.sessionSnapshot;
    final requestedUserId = session.userId;
    final value = _composer.text.trim();
    if (requestedUserId == null || requestedUserId != _activeUserId ||
        value.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await _repository.sendMessage(
        widget.conversationId,
        value,
        expectedUserId: requestedUserId,
      );
      if (!mounted || !isCurrentAuthSession(session)) return;
      _composer.clear();
      await _load(markRead: true);
    } catch (_) {
      if (mounted && isCurrentAuthSession(session)) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppStrings.of(context).isZh ? '发送失败，请稍后重试。' : 'Message could not be sent. Try again.')));
      }
    } finally {
      if (mounted && isCurrentAuthSession(session)) {
        setState(() => _sending = false);
      }
    }
  }

  @override
  void dispose() {
    _loadGeneration++;
    _composer.dispose();
    _scroll.dispose();
    _removeConversationChannel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isZh = AppStrings.of(context).isZh;
    final me = AuthService.instance.currentUser?.id;
    return Scaffold(
      appBar: AppBar(title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.title),
        Text(widget.isGroup ? (isZh ? '群聊' : 'Group conversation') : (isZh ? '私信' : 'Direct message'), style: Theme.of(context).textTheme.labelSmall),
      ])),
      body: !AuthService.instance.isSignedIn
          ? Center(child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.lock_outline, size: 40),
                const SizedBox(height: 12),
                Text(isZh ? '登录后继续查看这段对话' : 'Sign in to continue this conversation', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(onPressed: () => requireSignIn(context, reason: 'messages'), child: Text(isZh ? '登录' : 'Sign in')),
              ]),
            ))
          : Column(children: [
        Expanded(child: _loading ? const Center(child: CircularProgressIndicator())
          : _error != null && _messages.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!),
                      TextButton(
                        onPressed: _load,
                        child: Text(isZh ? '重试' : 'Retry'),
                      ),
                    ],
                  ),
                )
              : _messages.isEmpty
                  ? Center(child: Text(isZh ? '发送第一条消息' : 'Send the first message'))
          : ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.all(12),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final message = _messages[index];
                final mine = message.senderId == me;
                final receiptLabel = widget.isGroup
                    ? (isZh
                        ? '已读 ${message.readCount}/${message.readerCount}'
                        : 'Read ${message.readCount}/${message.readerCount}')
                    : (message.readCount > 0
                        ? (isZh ? '已读' : 'Read')
                        : (isZh ? '已发送' : 'Sent'));
                return Align(
                  alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .78),
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: mine ? Theme.of(context).colorScheme.primaryContainer : Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (widget.isGroup && !mine) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(message.senderName, style: Theme.of(context).textTheme.labelSmall)),
                      Text(message.content),
                      const SizedBox(height: 3),
                      Text(
                        mine && message.readReceiptAvailable
                            ? '${_time(message.createdAt)} · $receiptLabel'
                            : _time(message.createdAt),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ]),
                  ),
                );
              },
            )),
        SafeArea(top: false, child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: TextField(
              controller: _composer, minLines: 1, maxLines: 5, maxLength: 5000,
              decoration: InputDecoration(hintText: isZh ? '发送消息…' : 'Write a message…', counterText: '', border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)), contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10)),
            )),
            const SizedBox(width: 8),
            IconButton.filled(onPressed: _sending ? null : _send, icon: _sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send)),
          ]),
        )),
      ]),
    );
  }

  String _time(DateTime value) {
    final local = value.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}