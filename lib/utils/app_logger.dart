import 'package:flutter/foundation.dart';

/// Writes recoverable failures in debug builds without changing fallback flows.
void logRecoverableError(String scope, Object error, StackTrace stackTrace) {
  debugPrint('[$scope] $error');
  debugPrintStack(stackTrace: stackTrace, label: scope);
}
