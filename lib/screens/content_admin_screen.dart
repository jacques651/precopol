import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import '../data/app_database.dart';
import '../data/content_importer.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Gestion du contenu : compteurs + réimport depuis content.json.
class ContentAdminScreen extends StatefulWidget {
  const ContentAdminScreen({super.key});

  @override
  State<ContentAdminScreen> createState() => _ContentAdminScreenState();
}

class _ContentAdminScreenState extends State<ContentAdminScreen> {
  Map<String, int> _counts = {};
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadCounts();
  }

  Future<void> _loadCounts() async {
    final db = await AppDatabase.instance.database;
    Future<int> c(String t) async =>
        Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM $t')) ??
        0;
    final counts = {
      'Épreuves': await c('subjects'),
      'Thèmes': await c('categories'),
      'Questions': await c('questions'),
      'Fiches': await c('flashcards'),
      'Anciens sujets': await c('past_papers'),
    };
    setState(() {
      _counts = counts;
      _loading = false;
    });
  }

  Future<void> _reimport() async {
    setState(() => _busy = true);
    try {
      final db = await AppDatabase.instance.database;
      final n = await ContentImporter.importFromAsset(db);
      await _loadCounts();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Contenu réimporté : $n questions.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Erreur d\'import : $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Gestion du contenu')),
      body: PageBody.narrow(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Contenu actuel',
                                style: TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 16)),
                            const SizedBox(height: 10),
                            for (final e in _counts.entries)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 3),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(e.key),
                                    Text('${e.value}',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: AppTheme.primary)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Pour modifier les questions et les anciens sujets, éditez le '
                      'fichier assets/data/content.json, relancez l\'application, '
                      'puis appuyez sur « Réimporter ». L\'import remplace le '
                      'contenu existant et réinitialise la progression.',
                      style: TextStyle(fontSize: 13, color: AppTheme.muted),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      icon: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: AppTheme.onFill))
                          : const Icon(Icons.refresh),
                      label: Text(_busy
                          ? 'Import en cours…'
                          : 'Réimporter depuis content.json'),
                      onPressed: _busy ? null : _reimport,
                    ),
                  ],
                )),
    );
  }
}
