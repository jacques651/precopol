/// Rôle d'accès à l'application :
///  - Candidat : préparation au concours ;
///  - Formateur : espace pédagogique (abonnement, code d'accès) ;
///  - Administrateur : gestion de la plateforme (création des codes formateurs).
enum UserRole { candidat, formateur, admin }

extension UserRoleX on UserRole {
  String get label {
    switch (this) {
      case UserRole.admin:
        return 'Administrateur';
      case UserRole.formateur:
        return 'Formateur';
      case UserRole.candidat:
        return 'Candidat';
    }
  }

  String get code {
    switch (this) {
      case UserRole.admin:
        return 'ADMIN';
      case UserRole.formateur:
        return 'FORMATEUR';
      case UserRole.candidat:
        return 'CANDIDAT';
    }
  }

  static UserRole fromCode(String? value) {
    switch (value) {
      case 'ADMIN':
        return UserRole.admin;
      case 'FORMATEUR':
        return UserRole.formateur;
      default:
        return UserRole.candidat;
    }
  }
}

/// Cycle (corps) de concours choisi par le candidat.
enum Cycle { sousOfficier, officier, commissaire }

extension CycleX on Cycle {
  String get label {
    switch (this) {
      case Cycle.sousOfficier:
        return 'Sous-officier de Police';
      case Cycle.officier:
        return 'Officier de Police';
      case Cycle.commissaire:
        return 'Commissaire de Police';
    }
  }

  /// Code stocké en base : 'SOUS_OFFICIER' / 'OFFICIER' / 'COMMISSAIRE'.
  String get code {
    switch (this) {
      case Cycle.sousOfficier:
        return 'SOUS_OFFICIER';
      case Cycle.officier:
        return 'OFFICIER';
      case Cycle.commissaire:
        return 'COMMISSAIRE';
    }
  }

  static Cycle fromCode(String value) {
    switch (value) {
      case 'SOUS_OFFICIER':
        return Cycle.sousOfficier;
      case 'COMMISSAIRE':
        return Cycle.commissaire;
      default:
        return Cycle.officier;
    }
  }
}

/// Type de concours visé.
enum ConcoursType { professionnel, direct }

extension ConcoursTypeX on ConcoursType {
  String get label => this == ConcoursType.professionnel
      ? 'Concours professionnel'
      : 'Concours direct';
  String get short =>
      this == ConcoursType.professionnel ? 'Professionnel' : 'Direct';
  String get code => this == ConcoursType.professionnel ? 'PRO' : 'DIRECT';

  static ConcoursType fromCode(String value) =>
      value == 'DIRECT' ? ConcoursType.direct : ConcoursType.professionnel;

  /// Corps disponibles selon le type de concours.
  /// Direct : sous-officier, officier, commissaire.
  /// Professionnel : officier, commissaire.
  List<Cycle> get corps => this == ConcoursType.direct
      ? const [Cycle.sousOfficier, Cycle.officier, Cycle.commissaire]
      : const [Cycle.officier, Cycle.commissaire];
}

/// Genre (civilité) de l'utilisateur
enum Gender {
  camarade,
  monsieur,
  madame,
}

extension GenderExtension on Gender {
  String get label {
    switch (this) {
      case Gender.camarade:
        return 'Camarade';
      case Gender.monsieur:
        return 'Monsieur';
      case Gender.madame:
        return 'Madame';
    }
  }

  String get salutation {
    switch (this) {
      case Gender.camarade:
        return 'Camarade';
      case Gender.monsieur:
        return 'M.';
      case Gender.madame:
        return 'Mme';
    }
  }

  String get emoji {
    switch (this) {
      case Gender.camarade:
        return '🤝';
      case Gender.monsieur:
        return '👨';
      case Gender.madame:
        return '👩';
    }
  }
}

/// Cycle de vie d'une session de formation encadrée.
enum TrainingSessionStatus { draft, open, active, closed, archived }

extension TrainingSessionStatusX on TrainingSessionStatus {
  String get code => switch (this) {
        TrainingSessionStatus.draft => 'DRAFT',
        TrainingSessionStatus.open => 'OPEN',
        TrainingSessionStatus.active => 'ACTIVE',
        TrainingSessionStatus.closed => 'CLOSED',
        TrainingSessionStatus.archived => 'ARCHIVED',
      };

  String get label => switch (this) {
        TrainingSessionStatus.draft => 'Brouillon',
        TrainingSessionStatus.open => 'Inscriptions ouvertes',
        TrainingSessionStatus.active => 'Session active',
        TrainingSessionStatus.closed => 'Clôturée',
        TrainingSessionStatus.archived => 'Archivée',
      };

  static TrainingSessionStatus fromCode(String? value) => switch (value) {
        'DRAFT' => TrainingSessionStatus.draft,
        'ACTIVE' => TrainingSessionStatus.active,
        'CLOSED' => TrainingSessionStatus.closed,
        'ARCHIVED' => TrainingSessionStatus.archived,
        _ => TrainingSessionStatus.open,
      };
}

/// Décision pédagogique portée sur une demande d'inscription.
enum TrainingEnrollmentStatus { pending, approved, refused, cancelled }

extension TrainingEnrollmentStatusX on TrainingEnrollmentStatus {
  String get code => switch (this) {
        TrainingEnrollmentStatus.pending => 'PENDING',
        TrainingEnrollmentStatus.approved => 'APPROVED',
        TrainingEnrollmentStatus.refused => 'REFUSED',
        TrainingEnrollmentStatus.cancelled => 'CANCELLED',
      };

  String get label => switch (this) {
        TrainingEnrollmentStatus.pending => 'En attente de validation',
        TrainingEnrollmentStatus.approved => 'Inscription validée',
        TrainingEnrollmentStatus.refused => 'Demande refusée',
        TrainingEnrollmentStatus.cancelled => 'Demande annulée',
      };

  static TrainingEnrollmentStatus fromCode(String? value) => switch (value) {
        'APPROVED' => TrainingEnrollmentStatus.approved,
        'REFUSED' => TrainingEnrollmentStatus.refused,
        'CANCELLED' => TrainingEnrollmentStatus.cancelled,
        _ => TrainingEnrollmentStatus.pending,
      };
}

/// Niveau d'accès technique à une session après validation.
enum TrainingAccessStatus { locked, active, suspended, readOnly }

extension TrainingAccessStatusX on TrainingAccessStatus {
  String get code => switch (this) {
        TrainingAccessStatus.locked => 'LOCKED',
        TrainingAccessStatus.active => 'ACTIVE',
        TrainingAccessStatus.suspended => 'SUSPENDED',
        TrainingAccessStatus.readOnly => 'READ_ONLY',
      };

  String get label => switch (this) {
        TrainingAccessStatus.locked => 'Accès en attente',
        TrainingAccessStatus.active => 'Accès actif',
        TrainingAccessStatus.suspended => 'Accès suspendu',
        TrainingAccessStatus.readOnly => 'Consultation seule',
      };

  static TrainingAccessStatus fromCode(String? value) => switch (value) {
        'ACTIVE' => TrainingAccessStatus.active,
        'SUSPENDED' => TrainingAccessStatus.suspended,
        'READ_ONLY' => TrainingAccessStatus.readOnly,
        _ => TrainingAccessStatus.locked,
      };
}
