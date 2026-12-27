import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_builder/services/app_update.dart';
import 'package:habit_builder/services/native_bridge.dart';
import 'package:habit_builder/ui/update_gate.dart';

const _native = MethodChannel('habit_builder/native');

/// Google Play, as seen by the app.
class _Play {
  bool waiting = true;
  bool busy = false;
  UpdateResult answer = UpdateResult.cancelled;
  int asked = 0;
  int shown = 0;

  late final update = AppUpdate(
    isBusy: () => busy,
    isWaiting: () async {
      asked++;
      return waiting;
    },
    showPlay: () async {
      shown++;
      return answer;
    },
  );
}

Future<void> _open(WidgetTester tester, _Play play) async {
  await tester.pumpWidget(UpdateWatcher(
    update: play.update,
    child: MaterialApp(
      builder: (_, child) => UpdateGate(child: child!),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Second page'))),
            ),
            child: const Text('Home'),
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _comeBack(WidgetTester tester) async {
  for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused,
    AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('without an update the app just opens', (tester) async {
    final play = _Play()..waiting = false;
    await _open(tester, play);
    expect((play.asked, play.shown), (1, 0));
    expect(find.text('Home'), findsOneWidget);
    await _comeBack(tester);
    expect(play.asked, 2);
  });

  testWidgets('closing the Play page leaves the app covered until it is updated', (tester) async {
    final play = _Play();
    await _open(tester, play);
    expect(play.shown, 1);
    expect(find.text('Update needed'), findsOneWidget);
    expect(find.text('Home'), findsNothing);

    // Coming back doesn't open Play by itself again, or it could never be left.
    await _comeBack(tester);
    expect((play.shown, find.text('Update needed').evaluate().length), (1, 1));

    await tester.tap(find.text('Update now'));
    await tester.pumpAndSettle();
    expect(play.shown, 2);
    expect(find.text('Update needed'), findsOneWidget);

    play.waiting = false;
    await _comeBack(tester);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('an update that fails lets the user in until the next start', (tester) async {
    final play = _Play()..answer = UpdateResult.failed;
    await _open(tester, play);
    expect(find.text('Home'), findsOneWidget);
    await _comeBack(tester);
    expect(play.shown, 1);
  });

  testWidgets('a focus session is never interrupted', (tester) async {
    final play = _Play()..busy = true;
    await _open(tester, play);
    expect((play.shown, find.text('Home').evaluate().length), (0, 1));
    play.busy = false;
    await _comeBack(tester);
    expect(find.text('Update needed'), findsOneWidget);
  });

  testWidgets('open pages survive, and back leaves the app', (tester) async {
    final left = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      left.add(call.method);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final play = _Play()..waiting = false;
    await _open(tester, play);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    play.waiting = true;
    await _comeBack(tester);
    expect(find.text('Second page'), findsNothing);

    left.clear();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(left, contains('SystemNavigator.pop'));

    play.waiting = false;
    await _comeBack(tester);
    expect(find.text('Second page'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets("Android's answers, and no answer at all", (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(_native, null));
    // An empty reply is how Flutter says that nothing on Android listens.
    messenger.setMockMessageHandler(_native.name, (_) async => null);
    expect(await NativeBridge.updateWaiting(), isFalse);
    expect(await NativeBridge.startUpdate(), UpdateResult.failed);
    for (final r in UpdateResult.values) {
      messenger.setMockMethodCallHandler(_native, (call) async => call.method == 'startUpdate' ? r.name : true);
      expect(await NativeBridge.startUpdate(), r);
      expect(await NativeBridge.updateWaiting(), isTrue);
    }
  });
}
