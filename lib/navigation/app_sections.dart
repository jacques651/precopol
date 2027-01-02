import 'package:flutter/material.dart';

import '../screens/trainer_terms_screen.dart';
import '../config/features.dart';
import '../config/public_test.dart';
import '../data/account_service.dart';
import '../data/library_service.dart';
import '../data/sharing_service.dart';
import '../models/enums.dart';
import '../screens/admis_screen.dart';
import '../screens/ads_screen.dart';
import '../screens/ai_generate_screen.dart';
import '../screens/candidates_admin_screen.dart';
import '../screens/chat_screen.dart';
import '../screens/concours_blanc_screen.dart';
import '../screens/flashcards_admin_screen.dart';
import '../screens/flashcards_screen.dart';
import '../screens/forum_reports_screen.dart';
import '../screens/knowledge_base_screen.dart';
import '../screens/learning_admin_screen.dart';
import '../screens/library_screen.dart';
import '../screens/mock_exam_admin_screen.dart';
import '../screens/participants_screen.dart';
import '../screens/past_paper_admin_screen.dart';
import '../screens/past_papers_screen.dart';
import '../screens/program_screen.dart';
import '../screens/payments_screen.dart';
import '../screens/quiz_admin_screen.dart';
import '../screens/quiz_setup_screen.dart';
import '../screens/trainer_applications_admin_screen.dart';
import '../screens/trainer_members_screen.dart';
import 'shell_nav.dart';
import '../models/library.dart';
import '../screens/library_item_screen.dart';

/// Les pages permanentes de chaque espace. Les autres fonctions s'ouvrent depuis
/// les cartes du menu, voir [menuFor].
List<NavSection> sectionsFor(UserRole role) => switch (role) {
      UserRole.candidat => candidateSections,
      UserRole.formateur => trainerSections,
      UserRole.admin => adminSections,
    };

/// Les cartes du menu, par groupe. Chaque fonction n'y figure qu'une fois.
List<MenuGroup> menuFor(UserRole role) => switch (role) {
      UserRole.candidat => _candidateMenu,
      UserRole.formateur => _trainerMenu,
      UserRole.admin => _adminMenu,
    };

/// Les cartes toujours visibles en bas du téléphone, entre « Accueil » et
/// « Menu ».
List<MenuCard> phoneBarFor(UserRole role) {
  final ids = switch (role) {
    UserRole.candidat => const ['cours', 'quiz', 'mediatheque'],
    UserRole.formateur => const ['formations', 'participants', 'mediatheque'],
    UserRole.admin => const ['demandes', 'qcm', 'mediatheque'],
  };
  return [
    for (final id in ids)
      if (menuCard(role, id) case final card?) card,
  ];
}

MenuCard? menuCard(UserRole role, String id) {
  for (final group in menuFor(role)) {
    for (final card in group.cards) {
      if (card.id == id) return card;
    }
  }
  return null;
}

/// Ouvre une carte du menu par son nom technique.
void openMenu(UserRole role, String id) => menuCard(role, id)?.open();

const NavSection _home = NavSection(
  id: 'accueil',
  icon: Icons.home_outlined,
  label: 'Accueil',
  subtitle: 'Revenir à l\'accueil',
);

/// Première carte de la bande d'icônes et de la barre du téléphone.
final MenuCard homeCard = MenuCard.page(0, _home);

/// Le profil et l'assistant sont en haut de chaque page : ils ne figurent donc
/// pas ici.
final List<NavSection> candidateSections = <NavSection>[
  _home,
  NavSection(
    id: 'cours',
    icon: Icons.menu_book_outlined,
    label: 'Cours',
    subtitle: 'Lire et réviser par matière',
    items: [
      NavItem(
        id: 'programme',
        icon: Icons.account_tree_outlined,
        label: 'Programme du concours',
        subtitle: 'Matières et chapitres à connaître',
        builder: (_) => const ProgramScreen(),
      ),
      NavItem(
        id: 'banque',
        icon: Icons.library_books_outlined,
        label: 'Cours et documents',
        subtitle: 'Textes et cours classés par matière',
        builder: (_) => const KnowledgeBaseScreen(),
      ),
      NavItem(
        id: 'fiches',
        icon: Icons.collections_bookmark_outlined,
        label: 'Fiches de révision',
        subtitle: 'Synthèses prêtes à relire',
        builder: (_) => const FlashcardsScreen(),
      ),
    ],
  ),
  NavSection(
    id: 'quiz',
    icon: Icons.quiz_outlined,
    label: 'Quiz',
    subtitle: 'Questions avec réponses expliquées',
    items: [
      NavItem(
        id: 'composer',
        icon: Icons.tune_outlined,
        label: 'Composer mon quiz',
        subtitle: 'Choisir le thème et le nombre de questions',
        builder: (_) => const QuizSetupScreen(),
      ),
      if (kAiReady)
        NavItem(
          id: 'generation',
          icon: Icons.auto_awesome_outlined,
          label: 'Questions par IA',
          subtitle: 'Créer des exercices ou des sujets',
          builder: (_) => const AiGenerateScreen(),
        ),
    ],
  ),
  // Le groupe de discussion s'ouvre depuis la formation concernée.
  const NavSection(
    id: 'formations',
    icon: Icons.school_outlined,
    label: 'Formations',
    subtitle: 'Avec un formateur',
  ),
  const NavSection(
    id: 'forum',
    icon: Icons.forum_outlined,
    label: 'Forum',
    subtitle: 'Poser une question, s\'entraider',
  ),
];

final List<MenuGroup> _candidateMenu = [
  MenuGroup(null, [
    MenuCard.page(1, candidateSections[1]),
    MenuCard.page(2, candidateSections[2]),
    MenuCard.tool(NavItem(
      id: 'examens',
      icon: Icons.timer_outlined,
      label: 'Examens blancs',
      shortLabel: 'Examens',
      subtitle: 'Épreuves chronométrées',
      builder: (_) => const ConcoursBlancScreen(),
    )),
    MenuCard.tool(NavItem(
      id: 'annales',
      icon: Icons.description_outlined,
      label: 'Annales',
      subtitle: 'Anciens sujets et corrigés',
      builder: (_) => const PastPapersScreen(),
    )),
    MenuCard.page(3, candidateSections[3]),
    if (LibraryService.instance != null)
      MenuCard.tool(NavItem(
        id: 'mediatheque',
        icon: Icons.local_library_outlined,
        label: 'Médiathèque',
        shortLabel: 'Médiathèque',
        subtitle: 'Lois, décrets, modules et modèles',
        builder: (_) => const LibraryScreen(),
      )),
    MenuCard.page(4, candidateSections[4]),
  ]),
];

/// Modération : l'administrateur partout, le formateur dans ses sessions.
final NavItem _reports = NavItem(
  id: 'signalements',
  icon: Icons.flag_outlined,
  label: 'Signalements',
  subtitle: 'Messages à garder ou supprimer',
  builder: (_) => const ForumReportsScreen(),
);

final List<NavSection> trainerSections = <NavSection>[
  _home,
  // Demandes et groupe de discussion se trouvent sur chaque formation.
  const NavSection(
    id: 'formations',
    icon: Icons.school_outlined,
    label: 'Sessions',
    subtitle: 'Créer, ouvrir et clôturer vos formations',
  ),
  const NavSection(
    id: 'promotion',
    icon: Icons.campaign_outlined,
    label: 'Promotion',
    subtitle: 'Annoncer vos formations aux candidats',
  ),
];

/// Contenus que le formateur gère comme sa médiathèque. [common] ouvre ceux de
/// l'administrateur, en lecture.
MenuCard _trainerSpace(
        String id, LibrarySpace space, String subtitle, WidgetBuilder common) =>
    MenuCard.tool(NavItem(
      id: id,
      icon: space.icon,
      label: space.label,
      subtitle: subtitle,
      builder: (_) =>
          LibraryScreen(key: ValueKey(space), space: space, common: common),
    ));

final List<MenuGroup> _trainerMenu = [
  MenuGroup('Mes formations', [
    MenuCard.page(1, trainerSections[1]),
    if (SharingService.instance != null)
      MenuCard.tool(NavItem(
        id: 'membres',
        icon: Icons.group_add_outlined,
        label: 'Demandes',
        subtitle: 'Candidats à accepter et membres',
        builder: (_) => const TrainerMembersScreen(),
      )),
    MenuCard.tool(NavItem(
      id: 'participants',
      icon: Icons.people_alt_outlined,
      label: 'Participants',
      subtitle: 'Gérer les inscrits de vos sessions',
      builder: (_) => const ParticipantsScreen(),
    )),
    MenuCard.tool(NavItem(
      id: 'paiements',
      icon: Icons.payments_outlined,
      label: 'Paiements',
      subtitle: 'Suivre les versements',
      builder: (_) => const PaymentsScreen(),
    )),
    if (SharingService.instance != null)
      MenuCard.tool(NavItem(
        id: 'conditions',
        icon: Icons.handshake_outlined,
        label: 'Tarifs',
        subtitle: 'Vos tarifs, conditions et moyens de paiement',
        builder: (_) => const TrainerTermsScreen(),
      )),
    MenuCard.tool(NavItem(
      id: 'admis',
      icon: Icons.emoji_events_outlined,
      label: 'Admis',
      subtitle: 'Liste de vos reçus au concours',
      builder: (_) => const AdmisScreen(),
    )),
    if (SharingService.instance != null) MenuCard.tool(_reports),
  ]),
  MenuGroup('Mes contenus', [
    if (LibraryService.hasSpaces) ...[
      _trainerSpace('banque', LibrarySpace.courses,
          'Vos cours, pour vos candidats', (_) => const KnowledgeBaseScreen()),
      _trainerSpace(
          'fiches',
          LibrarySpace.cards,
          'Vos fiches de révision, pour vos candidats',
          (_) => const FlashcardsScreen()),
      _trainerSpace('qcm', LibrarySpace.questions,
          'Vos questions, à faire en quiz', (_) => const QuizSetupScreen()),
      _trainerSpace(
          'sujets',
          LibrarySpace.exams,
          'Vos sujets chronométrés, avec corrigé',
          (_) => const ConcoursBlancScreen()),
      _trainerSpace('annales', LibrarySpace.papers,
          'Vos anciens sujets et corrigés', (_) => const PastPapersScreen()),
    ] else ...[
      MenuCard.tool(NavItem(
        id: 'sujets',
        icon: Icons.post_add_outlined,
        label: 'Sujets',
        subtitle: 'Proposer et traiter les sujets',
        builder: (_) => const MockExamAdminScreen(),
      )),
      MenuCard.tool(NavItem(
        id: 'banque',
        icon: Icons.menu_book_outlined,
        label: 'Cours',
        subtitle: 'Textes et fiches de cours',
        builder: (_) => const KnowledgeBaseScreen(),
      )),
    ],
    if (LibraryService.instance != null)
      MenuCard.tool(NavItem(
        id: 'mediatheque',
        icon: Icons.local_library_outlined,
        label: 'Ma médiathèque',
        shortLabel: 'Médiathèque',
        subtitle: 'Vos textes, visibles par vos candidats seulement',
        builder: (_) => const LibraryScreen(),
      )),
    if (kAiReady)
      MenuCard.tool(NavItem(
        id: 'assistant',
        icon: Icons.auto_awesome_outlined,
        label: 'Assistant IA',
        subtitle: 'Aide à la correction',
        builder: (_) => const ChatScreen(),
      )),
    MenuCard.page(2, trainerSections[2]),
  ]),
];

final List<NavSection> adminSections = <NavSection>[
  _home,
  const NavSection(
    id: 'formateurs',
    icon: Icons.school_outlined,
    label: 'Formateurs',
    subtitle: 'Accès déjà donnés aux formateurs',
  ),
  const NavSection(
    id: 'offres',
    icon: Icons.workspace_premium_outlined,
    label: 'Premium',
    subtitle: 'Abonnés, contenus réservés et questions',
  ),
  const NavSection(
    id: 'parametres',
    icon: Icons.settings_outlined,
    label: 'Paramètres',
    subtitle: 'Mot de passe, sauvegarde et réglages',
  ),
];

final List<MenuGroup> _adminMenu = [
  MenuGroup('Personnes', [
    MenuCard.tool(NavItem(
      id: 'demandes',
      icon: Icons.fact_check_outlined,
      label: 'Demandes formateur',
      shortLabel: 'Demandes',
      subtitle: 'Valider ou refuser les accès',
      builder: (_) => const TrainerApplicationsAdminScreen(),
    )),
    MenuCard.page(1, adminSections[1]),
    if (AccountService.instance != null)
      MenuCard.tool(NavItem(
        id: 'candidats',
        icon: Icons.people_outline,
        label: 'Candidats',
        subtitle: 'Comptes inscrits',
        builder: (_) => const CandidatesAdminScreen(),
      )),
    if (SharingService.instance != null) MenuCard.tool(_reports),
  ]),
  MenuGroup('Contenus', [
    MenuCard.tool(NavItem(
      id: 'programmes',
      icon: Icons.account_tree_outlined,
      label: 'Programmes',
      subtitle: 'Matières et contenus par concours',
      builder: (_) => const LearningAdminScreen(),
    )),
    MenuCard.tool(NavItem(
      id: 'qcm',
      icon: Icons.quiz_outlined,
      label: 'Questions QCM',
      shortLabel: 'QCM',
      subtitle: 'Ajouter, corriger et publier',
      builder: (_) => const QuizAdminScreen(),
    )),
    MenuCard.tool(NavItem(
      id: 'fiches',
      icon: Icons.style_outlined,
      label: 'Fiches de révision',
      shortLabel: 'Fiches',
      subtitle: 'Écrire, corriger, supprimer',
      builder: (_) => const FlashcardsAdminScreen(),
    )),
    MenuCard.tool(NavItem(
      id: 'banque',
      icon: Icons.menu_book_outlined,
      label: 'Cours',
      subtitle: 'Textes et fiches de cours',
      builder: (_) => const KnowledgeBaseScreen(),
    )),
    if (LibraryService.instance != null)
      MenuCard.tool(NavItem(
        id: 'mediatheque',
        icon: Icons.local_library_outlined,
        label: 'Médiathèque',
        shortLabel: 'Médiathèque',
        subtitle: 'Textes et fichiers des candidats',
        builder: (_) => const LibraryScreen(),
      )),
    MenuCard.tool(NavItem(
      id: 'epreuves',
      icon: Icons.timer_outlined,
      label: 'Épreuves',
      subtitle: 'Sujets des examens blancs',
      builder: (_) => const MockExamAdminScreen(),
    )),
    MenuCard.tool(NavItem(
      id: 'annales',
      icon: Icons.description_outlined,
      label: 'Annales',
      subtitle: 'Anciens sujets et corrigés',
      builder: (_) => const PastPaperAdminScreen(),
    )),
    if (AccountService.instance != null || kPublicTest)
      MenuCard.tool(NavItem(
        id: 'annonces',
        icon: Icons.campaign_outlined,
        label: 'Annonces',
        subtitle: kPublicTest
            ? 'Celles de l\'accueil des candidats'
            : 'Valider celles des formateurs',
        builder: (_) => const AdsScreen(review: !kPublicTest),
      )),
  ]),
  MenuGroup('Plateforme', [
    MenuCard.page(2, adminSections[2]),
    MenuCard.page(3, adminSections[3]),
  ]),
];
