import 'package:flutter/material.dart';

import '../data/account_service.dart';
import '../data/library_service.dart';
import '../data/premium_access.dart';
import '../models/library.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import 'content_publish_card.dart';
import 'pill_tabs.dart';
import 'study_widgets.dart';

typedef _Line = ({
  String title,
  String detail,
  bool premium,
  Future<void> Function(bool premium) set
});

/// L'administrateur choisit, contenu par contenu, ce qui est gratuit et ce qui
/// est réservé aux abonnés.
class PremiumContentsAdmin extends StatefulWidget {
  const PremiumContentsAdmin({super.key});

  @override
  State<PremiumContentsAdmin> createState() => _PremiumContentsAdminState();
}

class _PremiumContentsAdminState extends State<PremiumContentsAdmin> {
  final _contents = PremiumContents();
  final _query = TextEditingController();

  /// Null : les fichiers de la médiathèque commune.
  PremiumKind? _kind = PremiumKind.courses;
  List<_Line>? _lines;
  String? _error;
  bool _busy = false;
  int _changes = 0;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<List<_Line>> _read() async {
    final kind = _kind;
    if (kind != null) {
      return [
        for (final item in await _contents.titles(kind))
          (
            title: item.title,
            detail: item.detail,
            premium: item.premium,
            set: (premium) =>
                _contents.setPremium(kind, [item.id], premium: premium),
          ),
      ];
    }
    final service = LibraryService.instance!;
    final library = (await service.load()).common;
    final names = {for (final s in library.sections) s.id: s.name};
    return [
      for (final file in library.files)
        if (file.status == LibraryStatus.accepted)
          (
            title: file.title,
            detail: names[file.sectionId] ?? '',
            premium: file.isPremium,
            set: (premium) => service.setPremium(file, premium: premium),
          ),
    ];
  }

  Future<void> _load() async {
    final request = ++_request;
    List<_Line>? lines;
    String? error;
    try {
      lines = await _read();
    } on AccountException catch (failed) {
      error = failed.message;
    } catch (failed, stackTrace) {
      logRecoverableError('premium_contents_admin', failed, stackTrace);
      error = 'Cette liste n\'a pas pu s\'ouvrir.';
    }
    if (!mounted || request != _request) return;
    setState(() {
      _lines = lines;
      _error = error;
    });
  }

  Future<void> _set(Iterable<_Line> lines, bool premium) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      for (final line in lines) {
        if (line.premium != premium) await line.set(premium);
      }
    } on AccountException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
    await _load();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _changes++;
    });
  }

  Future<void> _setAll(List<_Line> lines, bool premium) async {
    final n = lines.where((line) => line.premium != premium).length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title:
            Text(premium ? 'Tout réserver au Premium' : 'Tout rendre gratuit'),
        content: Text(premium
            ? '$n contenu${n > 1 ? 's' : ''} de cette liste ne ser'
                '${n > 1 ? 'ont' : 'a'} plus lisible${n > 1 ? 's' : ''} sans '
                'abonnement.'
            : '$n contenu${n > 1 ? 's' : ''} de cette liste ser'
                '${n > 1 ? 'ont' : 'a'} ouvert${n > 1 ? 's' : ''} à tous les '
                'candidats.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirmer')),
        ],
      ),
    );
    if (confirmed == true && mounted) await _set(lines, premium);
  }

  @override
  Widget build(BuildContext context) {
    final words = foldAccents(_query.text).trim();
    final all = _lines ?? const <_Line>[];
    final lines = words.isEmpty
        ? all
        : [
            for (final line in all)
              if (foldAccents('${line.title} ${line.detail}').contains(words))
                line,
          ];
    final premium = all.where((line) => line.premium).length;
    final kinds = <PremiumKind?>[
      ...PremiumKind.values,
      if (LibraryService.instance != null) null,
    ];
    final head = [
      Text(
          'Choisissez ce que tout le monde peut lire et ce qui est réservé aux '
          'abonnés.',
          style: TextStyle(color: AppTheme.muted)),
      const SizedBox(height: 12),
      if (AccountService.instance != null && _kind != null) ...[
        // Recompte les changements à envoyer après chaque choix.
        ContentPublishCard(key: ValueKey(_changes)),
        const SizedBox(height: 12),
      ],
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final kind in kinds)
            ChoiceChip(
              label: Text(kind?.label ?? 'Documents'),
              selected: kind == _kind,
              onSelected: (_) {
                setState(() {
                  _kind = kind;
                  _lines = null;
                  _query.clear();
                });
                _load();
              },
            ),
        ],
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _query,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(
            hintText: 'Rechercher un contenu',
            isDense: true,
            prefixIcon: Icon(Icons.search)),
      ),
      const SizedBox(height: 10),
      if (_lines != null && all.isNotEmpty)
        Wrap(
          spacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
                '${all.length - premium} gratuit'
                '${all.length - premium > 1 ? 's' : ''} · $premium Premium',
                style: TextStyle(color: AppTheme.muted)),
            if (lines.any((line) => !line.premium))
              TextButton(
                  onPressed: _busy ? null : () => _setAll(lines, true),
                  child: const Text('Tout réserver')),
            if (lines.any((line) => line.premium))
              TextButton(
                  onPressed: _busy ? null : () => _setAll(lines, false),
                  child: const Text('Tout rendre gratuit')),
          ],
        ),
      if (_error != null)
        StudyCard(
          child: Row(children: [
            Expanded(
                child:
                    Text(_error!, style: TextStyle(color: AppTheme.warning))),
            TextButton(onPressed: _load, child: const Text('Réessayer')),
          ]),
        )
      else if (_lines == null)
        const Center(child: CircularProgressIndicator())
      else if (lines.isEmpty)
        StudyCard(
            child: Text(all.isEmpty
                ? 'Rien de publié ici pour le moment. Ajoutez des contenus '
                    'depuis l\'accueil.'
                : 'Aucun contenu ne correspond à cette recherche.')),
    ];
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      itemCount: head.length + lines.length,
      itemBuilder: (context, i) =>
          i < head.length ? head[i] : _row(lines[i - head.length]),
    );
  }

  Widget _row(_Line line) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: LayoutBuilder(builder: (context, constraints) {
            final text = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(line.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: AppTheme.ink, fontWeight: FontWeight.w600)),
                if (line.detail.isNotEmpty)
                  Text(line.detail,
                      style: TextStyle(fontSize: 13, color: AppTheme.muted)),
              ],
            );
            final choice = PillTabs(
              labels: const ['Gratuit', 'Premium'],
              index: line.premium ? 1 : 0,
              onSelected: (i) => _set([line], i == 1),
            );
            return constraints.maxWidth >= 520
                ? Row(children: [
                    Expanded(child: text),
                    const SizedBox(width: 12),
                    choice,
                  ])
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [text, const SizedBox(height: 8), choice],
                  );
          }),
        ),
      );
}
