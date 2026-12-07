import 'dart:io' show Platform;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'active_call_controller.dart';
import 'livekit_call_service.dart';

void main() => runApp(const MaterialApp(home: CallPage()));

class CallPage extends StatefulWidget {
  const CallPage({super.key});

  @override
  State<CallPage> createState() => _CallPageState();
}

class _CallPageState extends State<CallPage> with WidgetsBindingObserver {
  final callService = LiveKitCallService();
  late final controller = ActiveCallController(openCall: (_) {});
  final urlField = TextEditingController(text: const String.fromEnvironment('LK_URL'));
  final tokenField = TextEditingController(text: const String.fromEnvironment('LK_TOKEN'));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    callService.onChanged.listen((_) => setState(() {}));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final backgrounded = Platform.isAndroid
        ? state == AppLifecycleState.paused
        : state == AppLifecycleState.paused || state == AppLifecycleState.inactive;
    debugPrint('lifecycle $state backgrounded=$backgrounded');
  }

  Future<void> _join() async {
    await callService.connect(url: urlField.text, token: tokenField.text);
    controller.start(CallSession(callId: 'demo', callService: callService));
    callService.setPipDetails(remoteName: 'Remote Person');
    final isConnected = callService.isConnected;
    const isShowingCallLayout = true;
    callService.setPipEnabled(isConnected && isShowingCallLayout);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (!callService.isConnected) {
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              TextField(controller: urlField, decoration: const InputDecoration(labelText: 'LiveKit URL')),
              TextField(controller: tokenField, decoration: const InputDecoration(labelText: 'Token')),
              ElevatedButton(onPressed: _join, child: const Text('Join')),
            ]),
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: StreamBuilder<bool>(
        stream: callService.onPipModeChanged,
        initialData: false,
        builder: (context, snapshot) {
          final remote = callService.remoteParticipants.firstOrNull;
          if (snapshot.data == true && remote != null) {
            return callService.videoView(remote, contain: false);
          }
          return const CallLayout();
        },
      ),
    );
  }
}

class CallLayout extends StatelessWidget {
  const CallLayout({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.findAncestorStateOfType<_CallPageState>()!;
    final remote = state.callService.remoteParticipants.firstOrNull;
    return Stack(children: [
      if (remote != null) Positioned.fill(child: state.callService.videoView(remote, contain: false))
      else const Center(child: Text('Waiting for the other person', style: TextStyle(color: Colors.white))),
      Positioned(
        top: 60, right: 16,
        child: ElevatedButton(
          onPressed: () => FilePicker.pickFiles(),
          child: const Text('Pick file'),
        ),
      ),
      Positioned(
        bottom: 40, left: 0, right: 0,
        child: Center(child: Text(Platform.isIOS ? 'Swipe home to test PiP' : 'Press home or back to test PiP',
            style: const TextStyle(color: Colors.white))),
      ),
    ]);
  }
}
