import '../data/library_service.dart';
import '../models/enums.dart';
import '../models/library.dart';
import '../utils/app_logger.dart';
import 'shell_nav.dart';

/// Met à jour la carte « Médiathèque » du menu.
Future<void> refreshLibraryFact(UserRole role) async {
  final service = LibraryService.instance;
  if (service == null) return;
  try {
    showLibraryFact(role, await service.load());
  } catch (error, stackTrace) {
    // Le menu garde alors la description de la carte.
    logRecoverableError('library_fact', error, stackTrace);
  }
}

void showLibraryFact(UserRole role, Libraries libraries) {
  int count(LibraryContent? library) =>
      library?.files
          .where((file) => file.status == LibraryStatus.accepted)
          .length ??
      0;
  String files(int n, [String word = 'fichier']) =>
      '$n $word${n > 1 ? 's' : ''}';
  final common = count(libraries.common);
  final mine = count(libraries.mine);
  final trainers =
      libraries.trainers.fold(0, (total, library) => total + count(library));
  final waiting = libraries.common.proposals.length;
  final text = switch (role) {
    UserRole.candidat => common + trainers == 0
        ? null
        : '${files(common, 'texte')} pour tous'
            '${trainers == 0 ? '' : ' et $trainers de votre formateur'}.',
    UserRole.formateur => mine == 0
        ? 'Vos textes, visibles par vos candidats seulement.'
        : '${files(mine)}. Seuls vos candidats les voient.',
    UserRole.admin => waiting > 0
        ? '${files(waiting, 'proposition')} de candidats à valider.'
        : common == 0
            ? null
            : '${files(common)} pour les candidats.',
  };
  ShellNav.instance.facts.value = {
    ...ShellNav.instance.facts.value,
    'mediatheque':
        MenuFact(text: text, pending: role == UserRole.admin ? waiting : 0),
  };
}
