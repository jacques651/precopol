import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/local_backup.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import '../widgets/page_body.dart';
import '../widgets/study_widgets.dart';

/// Sauvegarde des données de cet appareil, et restauration.
class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  final _backup = LocalBackup();
  bool _busy = false;

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(String failure, Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on FormatException catch (error) {
      _say(error.message);
    } catch (error, stackTrace) {
      logRecoverableError('backup_screen', error, stackTrace);
      _say(failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() =>
      _run('La sauvegarde n\'a pas pu être enregistrée.', () async {
        final bytes = utf8.encode(await _backup.export());
        final day = DateFormat('yyyy-MM-dd-HHmm').format(DateTime.now());
        final name = 'preco-pol-sauvegarde-$day.json';
        final file =
            XFile.fromData(bytes, name: name, mimeType: 'application/json');
        if (kIsWeb) {
          await file.saveTo(name);
          _say('Sauvegarde téléchargée.');
        } else if (Platform.isAndroid || Platform.isIOS) {
          await Share.shareXFiles([file], fileNameOverrides: [name]);
        } else {
          final path = await FilePicker.platform.saveFile(fileName: name);
          if (path == null) return;
          await File(path).writeAsBytes(bytes);
          _say('Sauvegarde enregistrée.');
        }
      });

  Future<void> _restore() =>
      _run('La restauration a échoué. Vos données n\'ont pas changé.',
          () async {
        final picked = await FilePicker.platform.pickFiles(
            type: FileType.custom, allowedExtensions: ['json'], withData: true);
        final bytes = picked?.files.single.bytes;
        if (bytes == null) return;
        final content = utf8.decode(bytes);
        final date = await _backup.check(content);
        if (!mounted) return;
        final day = date == null
            ? ''
            : ' du ${DateFormat('dd/MM/yyyy à HH:mm').format(date)}';
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Remplacer les données'),
            content: Text('La sauvegarde$day remplacera toutes les données de '
                'cet appareil. Ce qui a été ajouté depuis sera perdu.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Annuler')),
              FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundBuilder: AppTheme.plainBackground,
                      backgroundColor: AppTheme.dangerFill),
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Remplacer')),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
        final state = context.read<AppState>();
        await _backup.restore(content);
        _say('Données restaurées.');
        // Les pages ouvertes affichent encore les anciennes données.
        if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
        await state.load();
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Sauvegarde')),
        body: PageBody.narrow(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _card(
                title: 'Enregistrer une copie',
                text: 'La copie contient les contenus, les participants, les '
                    'paiements et les résultats présents sur cet appareil. '
                    'Gardez-la en lieu sûr : elle contient des noms.\n\n'
                    'Elle ne contient ni les fichiers joints, ni les réglages, '
                    'ni ce qui est gardé par le serveur.',
                button: FilledButton.icon(
                    onPressed: _busy ? null : _save,
                    icon: const Icon(Icons.save_alt),
                    label: const Text('Enregistrer une copie')),
              ),
              const SizedBox(height: 14),
              _card(
                title: 'Revenir à une copie',
                text: 'Les données de la copie remplacent celles de cet '
                    'appareil. Une confirmation est demandée.',
                button: OutlinedButton.icon(
                    onPressed: _busy ? null : _restore,
                    icon: const Icon(Icons.restore),
                    label: const Text('Choisir une copie')),
              ),
            ],
          ),
        ),
      );

  Widget _card(
          {required String title,
          required String text,
          required Widget button}) =>
      StudyCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CardTitle(title),
            const SizedBox(height: 8),
            Text(text, style: TextStyle(color: AppTheme.muted, height: 1.4)),
            const SizedBox(height: 14),
            button,
          ],
        ),
      );
}
