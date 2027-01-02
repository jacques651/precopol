import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/library_service.dart';
import '../models/library.dart';
import '../screens/library_screen.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import 'study_widgets.dart';

/// Sur une page du candidat, mène à ce que son formateur y ajoute. Ne montre
/// rien sans formateur, ou s'il n'a rien ajouté de cette sorte.
class TrainerContentsCard extends StatefulWidget {
  const TrainerContentsCard(
    this.space, {
    super.key,
    this.margin = const EdgeInsets.fromLTRB(16, 12, 16, 0),
    this.service,
  });

  final LibrarySpace space;
  final EdgeInsets margin;

  /// Remplacé dans les essais.
  final LibraryService? service;

  /// La carte au-dessus d'un contenu qui occupe le reste de la page.
  static Widget above(LibrarySpace space,
          {bool shown = true, required Widget child}) =>
      shown
          ? Column(
              children: [TrainerContentsCard(space), Expanded(child: child)])
          : child;

  @override
  State<TrainerContentsCard> createState() => _TrainerContentsCardState();
}

class _TrainerContentsCardState extends State<TrainerContentsCard> {
  List<LibraryContent> _trainers = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final state = context.read<AppState>();
    final service = widget.service ??
        (LibraryService.hasSpaces ? LibraryService.instance : null);
    if (service == null || state.isAdmin || state.isFormateur) return;
    try {
      final libraries = await service.load(widget.space);
      if (!mounted) return;
      setState(() => _trainers =
          libraries.trainers.where((library) => library.size > 0).toList());
    } catch (error, stackTrace) {
      // Sans compte ou sans réseau, la page garde les contenus communs.
      logRecoverableError('trainer_contents_card', error, stackTrace);
    }
  }

  Future<void> _open() async {
    await Navigator.push<void>(
        context,
        MaterialPageRoute(
            builder: (_) =>
                LibraryScreen(space: widget.space, service: widget.service)));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_trainers.isEmpty) return const SizedBox.shrink();
    final total = _trainers.fold(0, (sum, library) => sum + library.size);
    final names = _trainers
        .map((library) => library.trainerName ?? '')
        .where((name) => name.isNotEmpty)
        .join(', ');
    return Padding(
      padding: widget.margin,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: const IconTile(Icons.school_outlined),
          title: const Text('De votre formateur',
              style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text([
            widget.space.count(total),
            if (names.isNotEmpty) names,
          ].join(' · ')),
          trailing: Icon(Icons.chevron_right, color: AppTheme.accent),
          onTap: _open,
        ),
      ),
    );
  }
}
