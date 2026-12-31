import 'package:flutter/material.dart';

import '../data/account_service.dart';
import '../models/enums.dart';
import '../screens/admis_screen.dart';
import '../screens/ads_screen.dart';
import '../screens/ai_generate_screen.dart';
import '../screens/chat_screen.dart';
import '../screens/concours_blanc_screen.dart';
import '../screens/flashcards_screen.dart';
import '../screens/forum_reports_screen.dart';
import '../screens/forum_screen.dart';
import '../screens/groups_screen.dart';
import '../screens/knowledge_base_screen.dart';
import '../screens/learning_admin_screen.dart';
import '../screens/mock_exam_admin_screen.dart';
import '../screens/participants_screen.dart';
import '../screens/past_paper_admin_screen.dart';
import '../screens/past_papers_screen.dart';
import '../screens/payments_screen.dart';
import '../screens/premium_admin_screen.dart';
import '../screens/progress_screen.dart';
import '../screens/quiz_admin_screen.dart';
import '../screens/quiz_setup_screen.dart';
import '../screens/trainer_applications_admin_screen.dart';
import '../screens/trainer_sessions_screen.dart';
import 'shell_nav.dart';

/// Plan du menu pour chaque espace. Chaque fonction n'y figure qu'une fois.
List<NavSection> sectionsFor(UserRole role) => switch (role) {
      UserRole.candidat => candidateSections,
      UserRole.formateur => trainerSections,
      UserRole.admin => adminSections,
    };

final List<NavSection> candidateSections = <NavSection>[
  NavSection(
    id: 'accueil',
    icon: Icons.home_outlined,
    label: 'Accueil',
    items: [
      NavItem(
        id: 'progression',
        icon: Icons.insights_outlined,
        label: 'Ma progression',
        subtitle: 'Résultats et points faibles par thème',
        builder: (_) => const ProgressScreen(),
      ),
    ],
  ),
  NavSection(
    id: 'apprendre',
    icon: Icons.menu_book_outlined,
    label: 'Apprendre',
    items: [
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
      NavItem(
        id: 'annales',
        icon: Icons.folder_open_outlined,
        label: 'Annales et corrigés',
        subtitle: 'Anciens sujets de votre concours',
        builder: (_) => const PastPapersScreen(),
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
        label: 'Quiz et QCM',
        subtitle: 'Pratique par thème et difficulté',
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
        id: 'generation',
        icon: Icons.auto_awesome_outlined,
        label: 'Génération par IA',
        subtitle: 'Créer des exercices ou des sujets',
        builder: (_) => const AiGenerateScreen(),
        needsServer: true,
      ),
    ],
  ),
  const NavSection(
    id: 'formation',
    icon: Icons.school_outlined,
    label: 'Formation',
  ),
  NavSection(
    id: 'communaute',
    icon: Icons.forum_outlined,
    label: 'Communauté',
    items: [
      NavItem(
        id: 'forum',
        icon: Icons.forum_outlined,
        label: 'Forum général',
        subtitle: 'Entraide et questions ouvertes à tous',
        builder: (_) => const ForumScreen(),
        needsServer: true,
      ),
      NavItem(
        id: 'groupes',
        icon: Icons.groups_outlined,
        label: 'Forums de session',
        subtitle: 'Groupes privés, réservés aux membres validés',
        builder: (_) => const GroupsScreen(),
        needsServer: true,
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
  NavSection(
    id: 'pedagogie',
    icon: Icons.menu_book_outlined,
    label: 'Pédagogie',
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
  NavSection(
    id: 'gestion',
    icon: Icons.folder_shared_outlined,
    label: 'Gestion',
    items: [
      NavItem(
        id: 'sessions',
        icon: Icons.workspace_premium_outlined,
        label: 'Sessions',
        subtitle: 'Créer, valider et clôturer',
        builder: (_) => const TrainerSessionsScreen(),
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
    ],
  ),
  NavSection(
    id: 'communication',
    icon: Icons.campaign_outlined,
    label: 'Communication',
    items: [
      NavItem(
        id: 'groupes',
        icon: Icons.forum_outlined,
        label: 'Forums de session',
        subtitle: 'Échanges avec les participants',
        builder: (_) => const GroupsScreen(),
      ),
      if (AccountService.instance != null) _reports,
      NavItem(
        id: 'publicite',
        icon: Icons.campaign_outlined,
        label: 'Publicité',
        subtitle: 'Bannières de votre centre',
        builder: (_) => const AdsScreen(),
      ),
    ],
  ),
];

final List<NavSection> adminSections = <NavSection>[
  const NavSection(
    id: 'accueil',
    icon: Icons.dashboard_outlined,
    label: 'Tableau de bord',
  ),
  NavSection(
    id: 'gestion',
    icon: Icons.folder_shared_outlined,
    label: 'Gestion',
    items: [
      NavItem(
        id: 'demandes',
        icon: Icons.fact_check_outlined,
        label: 'Demandes formateur',
        subtitle: 'Valider ou refuser les accès',
        builder: (_) => const TrainerApplicationsAdminScreen(),
      ),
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
      NavItem(
        id: 'premium',
        icon: Icons.workspace_premium_outlined,
        label: 'Premium',
        subtitle: 'Offres et demandes d\'activation',
        builder: (_) => const PremiumAdminScreen(),
      ),
      if (AccountService.instance != null) _reports,
    ],
  ),
  // Avec un serveur, les droits d'un compte remplacent les codes.
  AccountService.instance == null
      ? const NavSection(
          id: 'codes',
          icon: Icons.vpn_key_outlined,
          label: 'Codes formateur',
        )
      : const NavSection(
          id: 'formateurs',
          icon: Icons.school_outlined,
          label: 'Formateurs',
        ),
  const NavSection(
    id: 'parametres',
    icon: Icons.settings_outlined,
    label: 'Paramètres',
  ),
];
