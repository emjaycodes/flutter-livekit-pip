import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide ConnectionState;
import 'package:livekit_client/livekit_client.dart';

import 'call_service.dart';

class LiveKitCallService implements CallService {
  LiveKitCallService() {
    _listenToRoom();
  }

  final Room _room = Room(roomOptions: const RoomOptions(adaptiveStream: true, dynacast: true));
  final _changed = StreamController<void>.broadcast();
  Stream<void> get onChanged => _changed.stream;

  @override
  Future<void> connect({required String url, required String token}) async {
    await _room.connect(url, token);
    await _room.localParticipant?.setMicrophoneEnabled(true);
    await _room.localParticipant?.setCameraEnabled(true);
  }

  @override
  Future<void> disconnect() async {
    await setPipEnabled(false);
    await _room.disconnect();
  }

  @override
  bool get isConnected => _room.connectionState == ConnectionState.connected;

  @override
  List<Object> get remoteParticipants => _room.remoteParticipants.values.toList();

  @override
  Widget videoView(Object participant, {required bool contain}) {
    final p = participant as RemoteParticipant;
    for (final pub in p.videoTrackPublications) {
      final track = pub.track;
      if (!pub.muted && track != null) {
        return IgnorePointer(
          child: VideoTrackRenderer(track, fit: contain ? VideoViewFit.contain : VideoViewFit.cover),
        );
      }
    }
    return const SizedBox.shrink();
  }

  static const _pipChannel = MethodChannel('com.example.app/call_pip');
  static const _pipEvents = EventChannel('com.example.app/call_pip/events');

  bool _pipArmed = false;
  String? _pipTrackId;
  Map<String, Object?> _pipDetails = const {};

  @override
  Future<void> setPipEnabled(bool enabled) async {
    if (_pipArmed == enabled) return;
    _pipArmed = enabled;
    _pipTrackId = enabled ? _primaryRemoteTrackId() : null;
    await _pipChannel.invokeMethod(
      enabled ? 'enable' : 'disable',
      enabled ? {'trackId': _pipTrackId, ..._pipDetails} : null,
    );
  }

  @override
  late final Stream<bool> onPipModeChanged =
      _pipEvents.receiveBroadcastStream().map((e) => e == true);

  String? _primaryRemoteTrackId() {
    for (final participant in _room.remoteParticipants.values) {
      for (final pub in participant.videoTrackPublications) {
        final track = pub.track;
        if (!pub.muted && track != null) return track.mediaStreamTrack.id;
      }
    }
    return null;
  }

  void _refreshPipTrack() {
    if (!_pipArmed) return;
    final trackId = _primaryRemoteTrackId();
    if (trackId == _pipTrackId) return;
    _pipTrackId = trackId;
    _pipChannel.invokeMethod('updateTrack', {'trackId': trackId});
  }

  void _listenToRoom() {
    _room.createListener()
      ..on<ParticipantConnectedEvent>((_) => _refreshPipTrack())
      ..on<ParticipantDisconnectedEvent>((_) => _refreshPipTrack())
      ..on<TrackSubscribedEvent>((_) => _refreshPipTrack())
      ..on<TrackUnsubscribedEvent>((_) => _refreshPipTrack())
      ..on<TrackMutedEvent>((_) => _refreshPipTrack())
      ..on<TrackUnmutedEvent>((_) => _onRoomEvent());
  }

  void _onRoomEvent() {
    _refreshPipTrack();
    _changed.add(null);
  }

  @override
  void setPipDetails({String? remoteName, String? remoteAvatarUrl, DateTime? endsAt}) {
    final details = <String, Object?>{
      'remoteName': remoteName,
      'remoteAvatarUrl': remoteAvatarUrl,
      'endsAt': endsAt?.millisecondsSinceEpoch,
    };
    if (mapEquals(details, _pipDetails)) return;
    _pipDetails = details;
    if (_pipArmed && Platform.isIOS) {
      _pipChannel.invokeMethod('updateDetails', details);
    }
  }
}
