import 'package:flutter/material.dart';

class AppNotification {
  final String id;
  final String type;
  final String title;
  final String body;
  final DateTime timestamp;
  final bool isRead;
  final String? relatedJobId;
  final String? disputeId;
  final IconData icon;

  const AppNotification({
    required this.id,
    this.type = 'GENERAL',
    required this.title,
    required this.body,
    required this.timestamp,
    this.isRead = false,
    this.relatedJobId,
    this.disputeId,
    required this.icon,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final type = json['type']?.toString() ?? 'GENERAL';
    return AppNotification(
      id: json['id']?.toString() ?? '',
      type: type,
      title: json['title']?.toString() ?? '',
      body: json['body']?.toString() ?? '',
      timestamp: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      isRead: json['isRead'] as bool? ?? false,
      relatedJobId: json['jobRequestId']?.toString(),
      disputeId: json['disputeId']?.toString(),
      icon: _iconForType(type),
    );
  }

  static IconData _iconForType(String type) {
    switch (type) {
      case 'NEW_BID':
        return Icons.local_offer_outlined;
      case 'COUNTER_OFFER':
      case 'COUNTER_OFFER_ACCEPTED':
        return Icons.swap_horiz_rounded;
      case 'BID_ACCEPTED':
        return Icons.handshake_outlined;
      case 'JOB_PHASE':
        return Icons.directions_run_rounded;
      case 'DISPUTE_OPENED':
      case 'DISPUTE_RESOLVED':
        return Icons.gavel_rounded;
      case 'RATING_RECEIVED':
        return Icons.star_rounded;
      case 'SUPPORT_TICKET_UPDATED':
        return Icons.support_agent_rounded;
      default:
        return Icons.notifications_outlined;
    }
  }

  AppNotification copyWith({
    bool? isRead,
  }) {
    return AppNotification(
      id: id,
      type: type,
      title: title,
      body: body,
      timestamp: timestamp,
      isRead: isRead ?? this.isRead,
      relatedJobId: relatedJobId,
      disputeId: disputeId,
      icon: icon,
    );
  }
}
