import 'package:flutter/widgets.dart';

abstract class CallService {
  Future<void> connect({required String url, required String token});
  Future<void> disconnect();
  bool get isConnected;
  List<Object> get remoteParticipants;
  Widget videoView(Object participant, {required bool contain});

  Future<void> setPipEnabled(bool enabled);

  void setPipDetails({String? remoteName, String? remoteAvatarUrl, DateTime? endsAt});

  Stream<bool> get onPipModeChanged;
}
