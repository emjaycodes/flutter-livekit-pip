import 'package:flutter/widgets.dart';

abstract class CallService {
  Future<void> connect({required String url, required String token});
  Future<void> disconnect();
  bool get isConnected;
  List<Object> get remoteParticipants;
  Widget videoView(Object participant, {required bool contain});

  /// Allow or block entering PiP.
  Future<void> setPipEnabled(bool enabled);

  /// Who is on the other end, for the PiP window's empty state (iOS).
  void setPipDetails({String? remoteName, String? remoteAvatarUrl, DateTime? endsAt});

  /// Emits true when the app enters PiP and false when it leaves.
  Stream<bool> get onPipModeChanged;
}
