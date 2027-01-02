import 'tariff.dart';

/// Moyen de payer un formateur, sans passer par PRECO-POL.
class PaymentMethod {
  const PaymentMethod({required this.name, this.number = '', this.holder = ''});

  /// « Orange Money », « Espèces au centre »…
  final String name;

  /// Vides tant que le formateur n'a pas accepté le candidat.
  final String number;
  final String holder;

  factory PaymentMethod.fromMap(Map<String, dynamic> map) => PaymentMethod(
        name: (map['name'] as String?) ?? '',
        number: (map['number'] as String?) ?? '',
        holder: (map['holder'] as String?) ?? '',
      );

  Map<String, dynamic> toMap() => {
        'name': name.trim(),
        'number': number.trim(),
        'holder': holder.trim(),
      };
}

/// Conditions d'un formateur, à lire avant de lui envoyer une demande.
class TrainerTerms {
  const TrainerTerms({
    this.trainerId = '',
    this.trainerName = '',
    this.conditions = '',
    this.methods = const [],
    this.numbersShown = false,
    this.prices = const [],
    this.accepting = true,
  });

  static const maxConditions = 1500;
  static const maxMethods = 6;
  static const maxMethodName = 40;
  static const maxNumber = 40;
  static const maxHolder = 80;

  final String trainerId;
  final String trainerName;
  final String conditions;
  final List<PaymentMethod> methods;

  /// Faux tant que le candidat n'est pas accepté : les numéros manquent.
  final bool numbersShown;
  final List<Tariff> prices;

  /// Faux quand son espace est fermé : il ne reçoit pas de nouvelle demande.
  final bool accepting;

  factory TrainerTerms.fromMap(Map<String, dynamic> map) => TrainerTerms(
        trainerId: (map['trainer_id'] as String?) ?? '',
        trainerName: (map['name'] as String?) ?? '',
        conditions: (map['conditions'] as String?) ?? '',
        methods: [
          for (final method in (map['payment_methods'] as List?) ?? const [])
            PaymentMethod.fromMap((method as Map).cast<String, dynamic>()),
        ],
        numbersShown: map['numbers_shown'] == true,
        prices: [
          for (final price in (map['prices'] as List?) ?? const [])
            Tariff.fromMap((price as Map).cast<String, dynamic>()),
        ],
        accepting: map['accepting'] != false,
      );

  /// Ce qui empêche d'enregistrer, ou null.
  String? get problem {
    if (conditions.trim().length > maxConditions) {
      return 'Vos conditions dépassent 1 500 caractères.';
    }
    if (methods.length > maxMethods) {
      return 'Indiquez 6 moyens de paiement au plus.';
    }
    for (final method in methods) {
      if (method.name.trim().isEmpty ||
          method.name.trim().length > maxMethodName ||
          method.number.trim().length > maxNumber ||
          method.holder.trim().length > maxHolder) {
        return 'Vérifiez le nom et le numéro de chaque moyen de paiement.';
      }
    }
    return null;
  }

  /// Sans les numéros, comme les reçoit une personne qui n'est pas acceptée.
  TrainerTerms get withoutNumbers => TrainerTerms(
        trainerId: trainerId,
        trainerName: trainerName,
        conditions: conditions,
        methods: [for (final m in methods) PaymentMethod(name: m.name)],
        prices: prices,
        accepting: accepting,
      );
}

/// Où payer le Premium quand l'administrateur valide lui-même les demandes.
class PremiumPaymentInfo {
  const PremiumPaymentInfo({this.instructions = '', this.methods = const []});

  static const maxInstructions = 500;
  static const maxReference = 80;

  final String instructions;
  final List<PaymentMethod> methods;

  bool get isEmpty => instructions.isEmpty && methods.isEmpty;

  factory PremiumPaymentInfo.fromMap(Map<String, dynamic> map) =>
      PremiumPaymentInfo(
        instructions: (map['instructions'] as String?) ?? '',
        methods: [
          for (final method in (map['payment_methods'] as List?) ?? const [])
            PaymentMethod.fromMap((method as Map).cast<String, dynamic>()),
        ],
      );
}
