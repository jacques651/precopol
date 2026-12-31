import 'enums.dart';
import 'trainer_card.dart';

/// Compte en ligne. Le rôle vient toujours du serveur.
class Account {
  const Account({
    required this.id,
    required this.email,
    required this.name,
    required this.cycle,
    required this.concoursType,
    this.role = UserRole.candidat,
    this.trainerName,
  });

  final String id;
  final String email;
  final String name;
  final Cycle cycle;
  final ConcoursType concoursType;
  final UserRole role;
  final String? trainerName;

  factory Account.fromMap(Map<String, dynamic> map, {String? email}) => Account(
        id: map['id'] as String,
        email: email ?? (map['email'] as String?) ?? '',
        name: (map['name'] as String?) ?? 'Candidat',
        cycle: CycleX.fromCode((map['cycle'] as String?) ?? 'OFFICIER'),
        concoursType:
            ConcoursTypeX.fromCode((map['concours_type'] as String?) ?? 'PRO'),
        role: UserRoleX.fromCode(map['role'] as String?),
        trainerName: map['trainer_name'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'email': email,
        'name': name,
        'cycle': cycle.code,
        'concours_type': concoursType.code,
        'role': role.code,
        'trainer_name': trainerName,
      };
}

/// Demande d'accès formateur, telle que le serveur la connaît.
class TrainerRequest {
  const TrainerRequest({
    required this.id,
    required this.userId,
    required this.displayName,
    required this.status,
    this.candidateName,
    this.card,
  });

  final String id;
  final String userId;
  final String displayName;
  final String status;
  final String? candidateName;

  /// Renseignements donnés avec la demande.
  final TrainerCard? card;

  factory TrainerRequest.fromMap(Map<String, dynamic> map) => TrainerRequest(
        id: map['id'] as String,
        userId: map['user_id'] as String,
        displayName: map['display_name'] as String,
        status: map['status'] as String,
        candidateName: map['candidate_name'] as String?,
        card: TrainerCard.fromMap({...map, 'name': map['display_name']}),
      );
}
