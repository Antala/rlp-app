import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rlp_app/services/network_cost.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void answer(Object? Function(MethodCall call) handler) =>
      messenger.setMockMethodCallHandler(networkCostChannel, (call) async => handler(call));

  tearDown(() => messenger.setMockMethodCallHandler(networkCostChannel, null));

  test('reports what the platform says of the network', () async {
    answer((call) => call.method == 'isMetered' ? true : null);
    expect(await isNetworkMetered(), isTrue);

    answer((call) => call.method == 'isMetered' ? false : null);
    expect(await isNetworkMetered(), isFalse);
  });

  test('is the channel the Android and iOS code answer on', () {
    final android = Directory('android/app/src/main/kotlin')
        .listSync(recursive: true)
        .whereType<File>()
        .firstWhere((file) => file.path.endsWith('MainActivity.kt'));
    final ios = File('ios/Runner/AppDelegate.swift');

    expect(android.readAsStringSync(), contains('"${networkCostChannel.name}"'));
    expect(ios.readAsStringSync(), contains('"${networkCostChannel.name}"'));
  });

  test('counts a network as metered when the platform cannot say', () async {
    expect(await isNetworkMetered(), isTrue);

    answer((call) => throw PlatformException(code: 'unavailable'));
    expect(await isNetworkMetered(), isTrue);

    answer((call) => null);
    expect(await isNetworkMetered(), isTrue);
  });
}
