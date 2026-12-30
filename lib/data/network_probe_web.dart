import 'dart:js_interop';

@JS('navigator.onLine')
external bool get _navigatorOnLine;

/// Web : `dart:io` n'existe pas dans le navigateur, on lui demande donc
/// directement son état de connexion.
Future<bool> probeNetwork(Duration timeout) async => _navigatorOnLine;
