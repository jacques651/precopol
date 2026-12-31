import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/public_test.dart';
import '../data/account_service.dart';
import '../data/repositories/ad_repository.dart';
import '../models/ad.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import 'study_widgets.dart';

/// Annonces validées, sur l'accueil du candidat. Rien ne s'affiche hors ligne,
/// ou s'il n'y en a pas.
class AdsCard extends StatefulWidget {
  const AdsCard({super.key, this.empty = const SizedBox.shrink()});

  /// À la place des annonces quand il n'y en a aucune.
  final Widget empty;

  @override
  State<AdsCard> createState() => _AdsCardState();
}

class _AdsCardState extends State<AdsCard> {
  List<Ad> _ads = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final service = AccountService.instance;
    if (service == null && !kPublicTest) return;
    try {
      final ads = service == null
          ? (await AdRepository().all(activeOnly: true)).take(3).toList()
          : await service.publishedAds(limit: 3);
      if (mounted) setState(() => _ads = ads);
    } on AccountException {
      // Une annonce manquante ne gêne pas la révision.
    } catch (error, stackTrace) {
      logRecoverableError('ads_card', error, stackTrace);
    }
  }

  Future<void> _open(String link) async {
    var opened = false;
    try {
      opened = await launchUrl(Uri.parse(link),
          mode: LaunchMode.externalApplication);
    } catch (_) {
      // Aucun navigateur sur l'appareil.
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Ouvrez ce lien : $link')));
    }
  }

  @override
  Widget build(BuildContext context) => _ads.isEmpty
      ? widget.empty
      : Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: StudyCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CardTitle('Annonces'),
                for (final ad in _ads) ...[
                  const SizedBox(height: 12),
                  Text(ad.title,
                      style: TextStyle(
                          fontWeight: FontWeight.w700, color: AppTheme.ink)),
                  if ((ad.author ?? '').isNotEmpty)
                    Text(ad.author!,
                        style: TextStyle(fontSize: 12, color: AppTheme.muted)),
                  if ((ad.body ?? '').isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(ad.body!,
                          style: TextStyle(color: AppTheme.muted, height: 1.4)),
                    ),
                  if ((ad.link ?? '').isNotEmpty)
                    TextButton(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: () => _open(ad.link!),
                      child: const Text('En savoir plus'),
                    ),
                ],
              ],
            ),
          ),
        );
}
