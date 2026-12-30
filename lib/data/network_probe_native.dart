import 'dart:io';

/// Mobile et bureau : résolution DNS courte.
Future<bool> probeNetwork(Duration timeout) async {
  final result =
      await InternetAddress.lookup('one.one.one.one').timeout(timeout);
  return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
}
