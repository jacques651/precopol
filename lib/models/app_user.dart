import 'enums.dart';

/// Utilisateur local. Le mot de passe n'est jamais stocké côté téléphone
/// (recommandation sécurité : authentification côté serveur uniquement).
class AppUser {
  final String id;
  final String name;
  final String? email;
  final Cycle cycle;
  final ConcoursType concoursType;

  const AppUser({
    required this.id,
    required this.name,
    this.email,
    required this.cycle,
    this.concoursType = ConcoursType.professionnel,
  });

  factory AppUser.fromMap(Map<String, Object?> m) => AppUser(
        id: m['id'] as String,
        name: (m['name'] as String?) ?? 'Candidat',
        email: m['email'] as String?,
        cycle: CycleX.fromCode((m['target_cycle'] as String?) ?? 'OFFICIER'),
        concoursType:
            ConcoursTypeX.fromCode((m['concours_type'] as String?) ?? 'PRO'),
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'email': email,
        'target_cycle': cycle.code,
        'concours_type': concoursType.code,
      };
}
