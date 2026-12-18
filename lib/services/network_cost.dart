import 'package:flutter/services.dart';

/// The channel the app's Android and iOS code answer on.
const networkCostChannel = MethodChannel('nz.co.antala.rlp_app/network');

/// Whether the phone's network costs the user to use heavily, such as mobile data, a phone's hotspot or a data
/// saver. True when the platform cannot say.
Future<bool> isNetworkMetered() async {
  try {
    return await networkCostChannel.invokeMethod<bool>('isMetered') ?? true;
  } on PlatformException {
    return true;
  } on MissingPluginException {
    return true;
  }
}
