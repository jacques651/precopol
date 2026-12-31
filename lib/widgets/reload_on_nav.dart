import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/progress_sync.dart';
import '../models/enums.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../utils/app_logger.dart';

/// État d'une rubrique du candidat : relit ses données quand on y revient, ou
/// quand le candidat ou son concours change.
mixin ReloadOnNav<T extends StatefulWidget, D> on State<T> {
  D? data;
  bool failed = false;
  String? _profile;
  int _request = 0;

  Future<D> fetch(AppState state);

  @override
  void initState() {
    super.initState();
    ShellNav.instance.addListener(reload);
  }

  @override
  void dispose() {
    ShellNav.instance.removeListener(reload);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = context.watch<AppState>();
    final profile =
        '${state.user?.id}/${state.cycle?.code}/${state.concoursType?.code}';
    if (profile == _profile) return;
    _profile = profile;
    reload();
  }

  /// Affiche d'abord ce qui est sur l'appareil, puis ce qui vient des autres.
  Future<void> reload() async {
    await _read();
    if (mounted && await ProgressSync.instance.sync() && mounted) {
      await _read();
    }
  }

  Future<void> _read() async {
    final state = context.read<AppState>();
    if (state.user == null) return;
    final request = ++_request;
    try {
      final value = await fetch(state);
      if (!mounted || request != _request) return;
      setState(() {
        data = value;
        failed = false;
      });
    } catch (error, stackTrace) {
      logRecoverableError('$T', error, stackTrace);
      if (mounted && request == _request) setState(() => failed = true);
    }
  }
}
