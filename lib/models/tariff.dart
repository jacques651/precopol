/// Qui peut prendre une formule créée par l'administrateur.
enum PlanAudience {
  candidate('CANDIDAT'),
  trainer('FORMATEUR');

  const PlanAudience(this.code);
  final String code;
}

/// Durées proposées en un appui. Une autre durée se saisit en jours.
const tariffPeriods = {1: 'Jour', 7: 'Semaine', 30: 'Mois', 365: 'Année'};

/// « par mois », ou « pour 45 jours ».
String periodLabel(int days) => switch (days) {
      1 => 'par jour',
      7 => 'par semaine',
      30 => 'par mois',
      365 => 'par an',
      _ => 'pour $days jours',
    };

/// « 2 000 F », sans coupure de ligne.
String francs(num amount) {
  final digits = amount.round().toString();
  final grouped =
      digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '\u00a0');
  return '$grouped\u00a0F';
}

/// Prix pour une durée : formule de l'administrateur, ou tarif d'un formateur.
class Tariff {
  const Tariff(
      {required this.name,
      required this.days,
      required this.price,
      this.details = ''});

  static const maxName = 80;
  static const maxDays = 3650;
  static const maxPrice = 100000000;

  /// Nombre de tarifs qu'un formateur peut afficher.
  static const maxCount = 12;

  final String name;
  final int days;
  final int price;
  final String details;

  factory Tariff.fromMap(Map<String, dynamic> map) => Tariff(
        name: (map['name'] as String?) ?? '',
        days: (map['days'] as num).toInt(),
        price: (map['price'] as num).toInt(),
        details: (map['details'] as String?) ?? '',
      );

  Map<String, dynamic> toMap() => {
        'name': name.trim(),
        'days': days,
        'price': price,
        'details': details.trim(),
      };
}

/// Essai et abonnement du formateur à son espace.
class TrainerAccess {
  const TrainerAccess(
      {this.locked = false,
      this.billed = false,
      this.trialEnds,
      this.paidUntil});

  /// Essai et abonnement finis : il lit ses données sans pouvoir en créer.
  final bool locked;

  /// Faux tant que l'administrateur ne propose aucune formule.
  final bool billed;
  final DateTime? trialEnds;
  final DateTime? paidUntil;

  factory TrainerAccess.fromMap(Map<String, dynamic> map) => TrainerAccess(
        locked: map['locked'] == true,
        billed: map['billed'] == true,
        trialEnds: _date(map['trial_ends']),
        paidUntil: _date(map['paid_until']),
      );

  static DateTime? _date(Object? value) =>
      DateTime.tryParse(value as String? ?? '')?.toLocal();

  /// Dernier jour ouvert, ou null si rien n'est à payer.
  DateTime? get end {
    if (!billed) return paidUntil;
    final (trial, paid) = (trialEnds, paidUntil);
    if (trial == null || paid == null) return trial ?? paid;
    return paid.isAfter(trial) ? paid : trial;
  }

  /// La période en cours est l'essai gratuit.
  bool get onTrial => paidUntil == null || end != paidUntil;
}
