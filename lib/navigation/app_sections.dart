import 'package:flutter/material.dart';

import '../config/public_test.dart';
import '../data/account_service.dart';
import '../data/sharing_service.dart';
import '../models/enums.dart';
import '../screens/admis_screen.dart';
import '../screens/ads_screen.dart';
import '../screens/ai_generate_screen.dart';
import '../screens/candidates_admin_screen.dart';
import '../screens/chat_screen.dart';
import '../screens/concours_blanc_screen.dart';
import '../screens/flashcards_screen.dart';
import '../screens/forum_reports_screen.dart';
import '../screens/forum_screen.dart';
import '../screens/knowledge_base_screen.dart';
import '../screens/learning_admin_screen.dart';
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

/// Plan du menu pour chaque espace. Chaque fonction n'y figure qu'une fois.
List<NavSection> sectionsFor(UserRole role) => switch (role) {
      UserRole.candidat => candidateSections,
      UserRole.formateur => trainerSections,
      UserRole.admin => adminSections,
    };

/// Le profil et l'assistant sont en haut de chaque page : ils ne figurent donc
/// pas ici.
final List<NavSection> candidateSections = <NavSection>[
  const NavSection(
    id: 'accueil',
    icon: Icons.home_outlined,
    label: 'Accueil',
  ),
  NavSection(
    id: 'cours',
    icon: Icons.menu_book_outlined,
    label: 'Cours',
    items: [
      NavItem(
        id: 'programme',
        icon: Icons.account_tree_outlined,
        label: 'Programme du concours',
        subtitle: 'Matières et chapitres à connaître',
        builder: (_) => const ProgramScreen(),
      ),
      NavItem(
        id: 'cours',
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
    id: 'entrainer',
    icon: Icons.edit_note_outlined,
    label: 'S\'entraîner',
    items: [
      NavItem(
        id: 'quiz',
        icon: Icons.quiz_outlined,
        label: 'Composer mon quiz',
        subtitle: 'Choisir le thème et le nombre de questions',
        builder: (_) => const QuizSetupScreen(),
      ),
      NavItem(
        id: 'examens',
        icon: Icons.timer_outlined,
        label: 'Examens blancs',
        subtitle: 'Épreuves chronométrées',
        builder: (_) => const ConcoursBlancScreen(),
      ),
      NavItem(
        id: 'annales',
        icon: Icons.folder_open_outlined,
        label: 'Annales et corrigés',
        subtitle: 'Anciens sujets de votre concours',
        builder: (_) => const PastPapersScreen(),
      ),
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
  ),
  NavSection(
    id: 'forum',
    icon: Icons.forum_outlined,
    label: 'Forum',
    items: [
      NavItem(
        id: 'forum',
        icon: Icons.forum_outlined,
        label: 'Forum',
        subtitle: 'Entraide et questions ouvertes à tous',
        builder: (_) => const ForumScreen(),
      ),
    ],
  ),
];

/// Modération : l'administrateur partout, le formateur dans ses sessions.
final NavItem _reports = NavItem(
  id: 'signalements',
  icon: Icons.flag_outlined,
  label: 'Messages signalés',
  subtitle: 'Garder ou supprimer',
  builder: (_) => const ForumReportsScreen(),
);

final List<NavSection> trainerSections = <NavSection>[
  const NavSection(
    id: 'accueil',
    icon: Icons.home_outlined,
    label: 'Accueil',
  ),
  // Demandes et groupe de discussion se trouvent sur chaque formation. Les
  // listes ci-dessous réunissent toutes les formations.
  NavSection(
    id: 'formations',
    icon: Icons.school_outlined,
    label: 'Mes formations',
    items: [
      if (SharingService.instance != null)
        NavItem(
          id: 'membres',
          icon: Icons.group_add_outlined,
          label: 'Membres',
          subtitle: 'Demandes des candidats et fiche publique',
          builder: (_) => const TrainerMembersScreen(),
        ),
      NavItem(
        id: 'participants',
        icon: Icons.people_alt_outlined,
        label: 'Participants',
        subtitle: 'Gérer les inscrits',
        builder: (_) => const ParticipantsScreen(),
      ),
      NavItem(
        id: 'paiements',
        icon: Icons.payments_outlined,
        label: 'Paiements',
        subtitle: 'Suivi financier',
        builder: (_) => const PaymentsScreen(),
      ),
      NavItem(
        id: 'admis',
        icon: Icons.emoji_events_outlined,
        label: 'Admis',
        subtitle: 'Liste des reçus',
        builder: (_) => const AdmisScreen(),
      ),
      if (SharingService.instance != null) _reports,
    ],
  ),
  NavSection(
    id: 'contenus',
    icon: Icons.menu_book_outlined,
    label: 'Contenus',
    items: [
      NavItem(
        id: 'sujets',
        icon: Icons.post_add_outlined,
        label: 'Sujets',
        subtitle: 'Proposer et traiter les sujets',
        builder: (_) => const MockExamAdminScreen(),
      ),
      NavItem(
        id: 'banque',
        icon: Icons.library_books_outlined,
        label: 'Cours et documents',
        subtitle: 'Textes et fiches',
        builder: (_) => const KnowledgeBaseScreen(),
      ),
      NavItem(
        id: 'assistant',
        icon: Icons.smart_toy_outlined,
        label: 'Assistant IA',
        subtitle: 'Aide à la correction',
        builder: (_) => const ChatScreen(),
      ),
    ],
  ),
  const NavSection(
    id: 'promotion',
    icon: Icons.campaign_outlined,
    label: 'Promotion',
  ),
];

final List<NavSection> adminSections = <NavSection>[
  const NavSection(
    id: 'accueil',
    icon: Icons.dashboard_outlined,
    label: 'Tableau de bord',
    tabLabel: 'Accueil',
  ),
  NavSection(
    id: 'utilisateurs',
    icon: Icons.people_alt_outlined,
    label: 'Utilisateurs',
    items: [
      NavItem(
        id: 'demandes',
        icon: Icons.fact_check_outlined,
        label: 'Demandes formateur',
        subtitle: 'Valider ou refuser les accès',
        builder: (_) => const TrainerApplicationsAdminScreen(),
      ),
      if (AccountService.instance != null)
        NavItem(
          id: 'candidats',
          icon: Icons.people_outline,
          label: 'Candidats',
          subtitle: 'Comptes inscrits',
          builder: (_) => const CandidatesAdminScreen(),
        ),
      if (SharingService.instance != null) _reports,
    ],
  ),
  NavSection(
    id: 'contenus',
    icon: Icons.menu_book_outlined,
    label: 'Contenus',
    items: [
      NavItem(
        id: 'programmes',
        icon: Icons.account_tree_outlined,
        label: 'Programmes',
        subtitle: 'Matières et contenus par concours',
        builder: (_) => const LearningAdminScreen(),
      ),
      NavItem(
        id: 'qcm',
        icon: Icons.quiz_outlined,
        label: 'Questions QCM',
        subtitle: 'Ajouter, corriger et publier',
        builder: (_) => const QuizAdminScreen(),
      ),
      NavItem(
        id: 'banque',
        icon: Icons.library_books_outlined,
        label: 'Cours et documents',
        subtitle: 'Textes et fiches',
        builder: (_) => const KnowledgeBaseScreen(),
      ),
      NavItem(
        id: 'epreuves',
        icon: Icons.timer_outlined,
        label: 'Épreuves',
        subtitle: 'Sujets des examens blancs',
        builder: (_) => const MockExamAdminScreen(),
      ),
      NavItem(
        id: 'annales',
        icon: Icons.folder_open_outlined,
        label: 'Annales',
        subtitle: 'Anciens sujets et corrigés',
        builder: (_) => const PastPaperAdminScreen(),
      ),
      if (AccountService.instance != null || kPublicTest)
        NavItem(
          id: 'annonces',
          icon: Icons.campaign_outlined,
          label: 'Annonces',
          subtitle: kPublicTest
              ? 'Celles de l\'accueil des candidats'
              : 'Valider celles des formateurs',
          builder: (_) => const AdsScreen(review: !kPublicTest),
        ),
    ],
  ),
  const NavSection(
    id: 'offres',
    icon: Icons.workspace_premium_outlined,
    label: 'Offres',
  ),
  const NavSection(
    id: 'parametres',
    icon: Icons.settings_outlined,
    label: 'Paramètres',
  ),
];
