import 'package:flutter/foundation.dart';

/// A stored message (`docs/API.md` -> Chat). Bodies are plain text; they are
/// always shown with Text widgets, never as HTML or markdown.
@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.connectionId,
    required this.senderId,
    required this.body,
    required this.createdAt,
    this.clientId,
    this.readAt,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    id: json['id'] as int,
    connectionId: json['connectionId'] as int,
    senderId: json['senderId'] as int,
    body: json['body'] as String,
    clientId: json['clientId'] as String?,
    createdAt: DateTime.parse(json['createdAt'] as String),
    readAt: json['readAt'] == null
        ? null
        : DateTime.parse(json['readAt'] as String),
  );

  final int id;
  final int connectionId;
  final int senderId;
  final String body;
  final String? clientId;
  final DateTime createdAt;
  final DateTime? readAt;

  ChatMessage markedRead(DateTime at) => ChatMessage(
    id: id,
    connectionId: connectionId,
    senderId: senderId,
    body: body,
    clientId: clientId,
    createdAt: createdAt,
    readAt: readAt ?? at,
  );
}

/// One page of history, oldest first.
@immutable
class MessagePage {
  const MessagePage({required this.messages, required this.nextBefore});

  final List<ChatMessage> messages;

  /// Pass as `before` to load older messages; null at the start of the chat.
  final int? nextBefore;
}

/// `chat:read` / `POST /connections/:id/read`.
@immutable
class ReadReceipt {
  const ReadReceipt({
    required this.connectionId,
    required this.readerId,
    required this.upToMessageId,
    required this.readAt,
  });

  factory ReadReceipt.fromJson(Map<String, dynamic> json) => ReadReceipt(
    connectionId: json['connectionId'] as int,
    readerId: json['readerId'] as int,
    upToMessageId: json['upToMessageId'] as int?,
    readAt: DateTime.parse(json['readAt'] as String),
  );

  final int connectionId;
  final int readerId;
  final int? upToMessageId;
  final DateTime readAt;
}
