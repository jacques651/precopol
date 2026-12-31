import 'enums.dart';

/// Présentation d'un formateur. La liste publique ne contient que ce qu'il
/// accepte de montrer.
class TrainerCard {
  const TrainerCard({
    this.id = '',
    required this.name,
    this.city = '',
    this.specialties = '',
    this.bio = '',
    this.phone = '',
    this.showPhone = false,
    this.listed = true,
    this.experience = '',
  });

  final String id;
  final String name;
  final String city;
  final String specialties;
  final String bio;

  /// Vide dans la liste publique si le formateur ne veut pas le montrer.
  final String phone;
  final bool showPhone;

  /// Le formateur accepte de figurer dans la liste publique.
  final bool listed;

  /// Écrite dans la demande, lue seulement par l'administrateur.
  final String experience;

  /// Un renseignement absent veut dire que rien n'a été accepté.
  factory TrainerCard.fromMap(Map<String, dynamic> map) => TrainerCard(
        id: (map['id'] as String?) ?? '',
        name: (map['name'] as String?) ?? '',
        city: (map['city'] as String?) ?? '',
        specialties: (map['specialties'] as String?) ?? '',
        bio: (map['bio'] as String?) ?? '',
        phone: (map['phone'] as String?) ?? '',
        showPhone: map['show_phone'] == true,
        listed: map['listed'] == true,
        experience: (map['experience'] as String?) ?? '',
      );

  /// Renseignements seuls : le nom et l'expérience ont leur propre place.
  Map<String, dynamic> details() => {
        'city': city.trim(),
        'specialties': specialties.trim(),
        'bio': bio.trim(),
        'phone': phone.trim(),
        'show_phone': showPhone,
        'listed': listed,
      };
}

enum TrainerLinkStatus {
  pending('PENDING', 'En attente'),
  accepted('ACCEPTED', 'Membre'),
  refused('REFUSED', 'Non acceptée');

  const TrainerLinkStatus(this.code, this.label);

  final String code;
  final String label;

  static TrainerLinkStatus fromCode(String? code) =>
      values.firstWhere((s) => s.code == code, orElse: () => pending);
}

/// Association entre un candidat et un formateur. [name] est celui de l'autre
/// personne : le formateur pour le candidat, le candidat pour le formateur.
class TrainerLink {
  const TrainerLink({
    required this.id,
    required this.name,
    required this.status,
    this.trainerId = '',
    this.city = '',
    this.phone = '',
    this.message = '',
    this.cycle,
    this.concoursType,
  });

  final String id;
  final String name;
  final TrainerLinkStatus status;

  /// Renseignés dans la liste du candidat.
  final String trainerId;
  final String city;
  final String phone;

  /// Renseignés dans la liste du formateur.
  final String message;
  final Cycle? cycle;
  final ConcoursType? concoursType;

  factory TrainerLink.fromMap(Map<String, dynamic> map) => TrainerLink(
        id: map['id'] as String,
        name: (map['name'] as String?) ?? '',
        status: TrainerLinkStatus.fromCode(map['status'] as String?),
        trainerId: (map['trainer_id'] as String?) ?? '',
        city: (map['city'] as String?) ?? '',
        phone: (map['phone'] as String?) ?? '',
        message: (map['message'] as String?) ?? '',
        cycle: map['cycle'] == null
            ? null
            : CycleX.fromCode(map['cycle'] as String),
        concoursType: map['concours_type'] == null
            ? null
            : ConcoursTypeX.fromCode(map['concours_type'] as String),
      );
}
