import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Debug utility to monitor real-time events for direct messaging.
///
/// Usage:
/// ```dart
/// final monitor = RealtimeMonitor(supabase.client);
/// monitor.startMonitoring(threadId: 'your_thread_id');
///
/// // Later:
/// monitor.stopMonitoring();
/// monitor.printReport();
/// ```
class RealtimeMonitor {
  RealtimeMonitor(this._client);

  final SupabaseClient _client;
  RealtimeChannel? _channel;

  final List<RealtimeEvent> _events = [];
  final _eventController = StreamController<RealtimeEvent>.broadcast();

  DateTime? _startTime;
  DateTime? _stopTime;

  bool get isMonitoring => _channel != null;

  Stream<RealtimeEvent> get eventStream => _eventController.stream;

  /// Start monitoring real-time events for a specific thread
  void startMonitoring({required String threadId}) {
    if (isMonitoring) {
      developer.log(
        'Already monitoring. Stop first.',
        name: 'pathfinders.dm.monitor',
      );
      return;
    }

    _startTime = DateTime.now();
    _events.clear();

    _logEvent(
      RealtimeEvent(
        type: EventType.monitorStart,
        timestamp: _startTime!,
        message: 'Started monitoring thread: $threadId',
      ),
    );

    _channel =
        _client.channel(
            'dm:$threadId',
            opts: const RealtimeChannelConfig(private: true),
          )
          ..onBroadcast(
            event: '*',
            callback: (message) => _onBroadcast(message),
          )
          ..subscribe((status, error) {
            _onSubscriptionStatus(status, error);
          });
  }

  /// Stop monitoring
  void stopMonitoring() {
    if (!isMonitoring) return;

    _stopTime = DateTime.now();

    _logEvent(
      RealtimeEvent(
        type: EventType.monitorStop,
        timestamp: _stopTime!,
        message: 'Stopped monitoring',
      ),
    );

    final channel = _channel;
    _channel = null;

    if (channel != null) {
      _client.removeChannel(channel);
    }
  }

  void _onBroadcast(Map<String, dynamic> message) {
    final event = RealtimeEvent(
      type: EventType.broadcast,
      timestamp: DateTime.now(),
      message: 'Broadcast received',
      data: message,
    );

    _logEvent(event);

    // Parse specific message events
    final eventType = message['event'] as String?;
    final payload = message['payload'];

    if (eventType == 'INSERT' && payload is Map<String, dynamic>) {
      final messageId = payload['id'] as String?;
      final senderId = payload['sender_id'] as String?;
      final body = payload['body'] as String?;

      _logEvent(
        RealtimeEvent(
          type: EventType.messageInsert,
          timestamp: DateTime.now(),
          message: 'New message: ${body?.substring(0, 30)}...',
          data: {
            'message_id': messageId,
            'sender_id': senderId,
            'body_length': body?.length,
          },
        ),
      );
    }
  }

  void _onSubscriptionStatus(RealtimeSubscribeStatus status, [Object? error]) {
    final event = RealtimeEvent(
      type: EventType.subscription,
      timestamp: DateTime.now(),
      message: 'Subscription status: ${status.name}',
      data: {
        'status': status.name,
        if (error != null) 'error': error.toString(),
      },
    );

    _logEvent(event);

    if (status == RealtimeSubscribeStatus.subscribed) {
      developer.log(
        '✅ Successfully subscribed to real-time channel',
        name: 'pathfinders.dm.monitor',
      );
    } else if (status == RealtimeSubscribeStatus.channelError ||
        status == RealtimeSubscribeStatus.timedOut) {
      developer.log(
        '❌ Subscription failed: ${error?.toString()}',
        name: 'pathfinders.dm.monitor',
        error: error,
      );
    }
  }

  void _logEvent(RealtimeEvent event) {
    _events.add(event);
    _eventController.add(event);

    if (kDebugMode) {
      developer.log(
        event.toString(),
        name: 'pathfinders.dm.monitor',
        time: event.timestamp,
      );
    }
  }

  /// Print a detailed report of all monitored events
  void printReport() {
    if (_events.isEmpty) {
      debugPrint('No events recorded');
      return;
    }

    final buffer = StringBuffer();
    buffer.writeln('\n${'=' * 60}');
    buffer.writeln('REAL-TIME MONITORING REPORT');
    buffer.writeln('=' * 60);

    if (_startTime != null) {
      buffer.writeln('Started: ${_startTime!.toIso8601String()}');
    }

    if (_stopTime != null) {
      buffer.writeln('Stopped: ${_stopTime!.toIso8601String()}');
      final duration = _stopTime!.difference(_startTime!);
      buffer.writeln('Duration: ${duration.inSeconds}s');
    } else {
      buffer.writeln('Status: Still monitoring');
    }

    buffer.writeln('\nEvent Summary:');
    buffer.writeln('-' * 60);

    final eventCounts = <EventType, int>{};
    for (final event in _events) {
      eventCounts[event.type] = (eventCounts[event.type] ?? 0) + 1;
    }

    for (final entry in eventCounts.entries) {
      buffer.writeln('${entry.key.name}: ${entry.value}');
    }

    buffer.writeln('\nDetailed Events:');
    buffer.writeln('-' * 60);

    for (var i = 0; i < _events.length; i++) {
      final event = _events[i];
      buffer.writeln('${i + 1}. ${event.format()}');
    }

    // Calculate latency statistics for message inserts
    final messageEvents = _events.where(
      (e) => e.type == EventType.messageInsert,
    );
    if (messageEvents.isNotEmpty) {
      buffer.writeln('\nMessage Statistics:');
      buffer.writeln('-' * 60);
      buffer.writeln('Total messages received: ${messageEvents.length}');

      // Calculate time between messages
      if (messageEvents.length > 1) {
        final intervals = <Duration>[];
        final eventList = messageEvents.toList();
        for (var i = 1; i < eventList.length; i++) {
          intervals.add(
            eventList[i].timestamp.difference(eventList[i - 1].timestamp),
          );
        }

        final avgInterval =
            intervals.fold<int>(0, (sum, d) => sum + d.inMilliseconds) /
            intervals.length;

        buffer.writeln(
          'Average time between messages: ${avgInterval.toStringAsFixed(0)}ms',
        );
      }
    }

    buffer.writeln('=' * 60 + '\n');

    debugPrint(buffer.toString());
  }

  /// Export events as JSON for analysis
  Map<String, dynamic> toJson() {
    return {
      'start_time': _startTime?.toIso8601String(),
      'stop_time': _stopTime?.toIso8601String(),
      'duration_seconds': _stopTime != null && _startTime != null
          ? _stopTime!.difference(_startTime!).inSeconds
          : null,
      'events': _events.map((e) => e.toJson()).toList(),
    };
  }

  /// Clear all recorded events
  void clearEvents() {
    _events.clear();
  }

  void dispose() {
    stopMonitoring();
    _eventController.close();
  }
}

enum EventType {
  monitorStart,
  monitorStop,
  subscription,
  broadcast,
  messageInsert,
  error,
}

class RealtimeEvent {
  const RealtimeEvent({
    required this.type,
    required this.timestamp,
    required this.message,
    this.data,
  });

  final EventType type;
  final DateTime timestamp;
  final String message;
  final Map<String, dynamic>? data;

  String format() {
    final time = timestamp.toIso8601String().substring(11, 23);
    final typeStr = type.name.padRight(15);
    return '[$time] $typeStr: $message';
  }

  Map<String, dynamic> toJson() {
    return {
      'type': type.name,
      'timestamp': timestamp.toIso8601String(),
      'message': message,
      if (data != null) 'data': data,
    };
  }

  @override
  String toString() => format();
}

/// Widget to display real-time monitor in debug builds
///
/// Usage:
/// ```dart
/// if (kDebugMode) {
///   return Stack(
///     children: [
///       DirectChatScreen(...),
///       RealtimeMonitorOverlay(threadId: threadId),
///     ],
///   );
/// }
/// ```
class RealtimeMonitorOverlay extends StatefulWidget {
  const RealtimeMonitorOverlay({super.key, required this.threadId});

  final String threadId;

  @override
  State<RealtimeMonitorOverlay> createState() => _RealtimeMonitorOverlayState();
}

class _RealtimeMonitorOverlayState extends State<RealtimeMonitorOverlay> {
  late RealtimeMonitor _monitor;
  final List<RealtimeEvent> _recentEvents = [];
  bool _isExpanded = false;

  @override
  void initState() {
    super.initState();
    _monitor = RealtimeMonitor(Supabase.instance.client);
    _monitor.startMonitoring(threadId: widget.threadId);

    _monitor.eventStream.listen((event) {
      setState(() {
        _recentEvents.add(event);
        if (_recentEvents.length > 20) {
          _recentEvents.removeAt(0);
        }
      });
    });
  }

  @override
  void dispose() {
    _monitor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) return const SizedBox.shrink();

    return Positioned(
      top: 100,
      right: 16,
      child: Material(
        elevation: 8,
        borderRadius: BorderRadius.circular(8),
        color: Colors.black87,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: _isExpanded ? 300 : 60,
          constraints: BoxConstraints(maxHeight: _isExpanded ? 400 : 60),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: () => setState(() => _isExpanded = !_isExpanded),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: _monitor.isMonitoring
                              ? Colors.green
                              : Colors.red,
                          shape: BoxShape.circle,
                        ),
                      ),
                      if (_isExpanded) ...[
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'RT Monitor',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Text(
                          '${_recentEvents.length}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (_isExpanded) ...[
                const Divider(height: 1, color: Colors.white24),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(8),
                    itemCount: _recentEvents.length,
                    itemBuilder: (context, index) {
                      final event = _recentEvents[index];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          event.format(),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 9,
                            fontFamily: 'monospace',
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    },
                  ),
                ),
                const Divider(height: 1, color: Colors.white24),
                Padding(
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      TextButton(
                        onPressed: () => _monitor.clearEvents(),
                        child: const Text(
                          'Clear',
                          style: TextStyle(fontSize: 10, color: Colors.white70),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _monitor.printReport(),
                        child: const Text(
                          'Report',
                          style: TextStyle(fontSize: 10, color: Colors.white70),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
