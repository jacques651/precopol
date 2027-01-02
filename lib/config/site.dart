import 'package:flutter/foundation.dart';

/// Adresse du site, à donner aux candidats et aux formateurs.
String siteAddress() {
  if (kIsWeb) {
    return Uri.base
        .replace(query: '', fragment: '')
        .toString()
        .replaceAll(RegExp(r'[?#]+$'), '');
  }
  return const String.fromEnvironment('SITE_ADDRESS',
      defaultValue: 'https://preco-pn-test.onrender.com/');
}
