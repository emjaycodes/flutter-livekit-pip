import 'dart:async';

import 'package:flutter/foundation.dart';

import 'call_service.dart';

class CallSession {
  CallSession({required this.callId, required this.callService, this.endsAt});

  final String callId;
  final CallService callService;
  final DateTime? endsAt;

  Future<void> close() => callService.disconnect();
}

class ActiveCallController {
  ActiveCallController({required void Function(String callId) openCall})
      : _openCall = openCall;

  final void Function(String callId) _openCall;
  final ValueNotifier<int> _revision = ValueNotifier(0);

  CallSession? _session;
  bool _minimized = false;
  Timer? _endTimer;

  Listenable get changes => _revision;
  CallSession? get session => _session;
  bool get isMinimized => _minimized && _session != null;

  void _notify() => _revision.value++;

  void start(CallSession session) {
    _session = session;
    _minimized = false;
    _notify();
  }

  CallSession? resume(String callId) {
    final session = _session;
    if (session == null || session.callId != callId) return null;
    _endTimer?.cancel();
    _minimized = false;
    _notify();
    return session;
  }

  void minimize() {
    final session = _session;
    if (session == null) return;
    _minimized = true;
    _endTimer?.cancel();
    final endsAt = session.endsAt;
    if (endsAt != null) {
      _endTimer = Timer(endsAt.difference(DateTime.now()), expand);
    }
    _notify();
  }

  void expand() {
    final session = _session;
    if (!isMinimized || session == null) return;
    _endTimer?.cancel();
    _openCall(session.callId);
  }

  Future<void> closeOther(String callId) async {
    final session = _session;
    if (session == null || session.callId == callId) return;
    _endTimer?.cancel();
    _session = null;
    _notify();
    await session.close();
  }
}
