import 'dart:async';

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

import '../data/connectivity_service.dart';

/// Bandeau discret affiché uniquement lorsque l'appareil est hors ligne.
///
/// Rappelle que l'application reste pleinement utilisable sans Internet.
/// La connectivité est une dimension indépendante du rôle et de la formation.
class OfflineBanner extends StatefulWidget {
  const OfflineBanner({super.key});

  @override
  State<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends State<OfflineBanner> {
  static const _connectivity = ConnectivityService();
  Timer? _timer;
  bool _online = true;

  @override
  void initState() {
    super.initState();
    _check();
    _timer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _check(),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    final online = await _connectivity.isOnline();
    if (!mounted || online == _online) return;
    setState(() => _online = online);
  }

  @override
  Widget build(BuildContext context) {
    if (_online) return const SizedBox.shrink();

    return const Material(
      color: AppTheme.warningFill,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.cloud_off, size: 15, color: AppTheme.onFill),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Mode hors ligne · l\'application reste utilisable localement.',
                  style: TextStyle(
                    color: AppTheme.onFill,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
