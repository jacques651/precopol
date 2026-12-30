/// Paiement d'un participant (suivi local, sans passerelle réelle).
class Payment {
  final String id;
  final String? participantId;
  final String? formationId;
  final String participantName;
  final double amount; // montant effectivement encaisse
  final double expectedAmount; // montant attendu pour la periode
  final String? formateurCode;
  final String? method; // Orange Money, Moov, Espèces…
  final String status; // 'PAYE' / 'DU' / 'PARTIEL'
  final String? period; // ex. « Août 2026 », « Session 2026 »
  final String? note;
  final String? paidAt;
  final String? createdAt;

  const Payment({
    required this.id,
    this.participantId,
    this.formationId,
    required this.participantName,
    this.amount = 0,
    this.expectedAmount = 0,
    this.formateurCode,
    this.method,
    this.status = 'DU',
    this.period,
    this.note,
    this.paidAt,
    this.createdAt,
  });

  factory Payment.fromMap(Map<String, Object?> m) => Payment(
        id: m['id'] as String,
        participantId: m['participant_id'] as String?,
        formationId: m['formation_id'] as String?,
        participantName: (m['participant_name'] as String?) ?? '',
        amount: (m['amount'] as num?)?.toDouble() ?? 0,
        expectedAmount: (m['expected_amount'] as num?)?.toDouble() ??
            (m['amount'] as num?)?.toDouble() ??
            0,
        formateurCode: m['formateur_code'] as String?,
        method: m['method'] as String?,
        status: (m['status'] as String?) ?? 'DU',
        period: m['period'] as String?,
        note: m['note'] as String?,
        paidAt: m['paid_at'] as String?,
        createdAt: m['created_at'] as String?,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'participant_id': participantId,
        'formation_id': formationId,
        'participant_name': participantName,
        'amount': amount,
        'expected_amount': expectedAmount,
        'formateur_code': formateurCode,
        'method': method,
        'status': status,
        'period': period,
        'note': note,
        'paid_at': paidAt,
        'created_at': createdAt,
      };

  static const statuses = {
    'PAYE': 'Payé',
    'PARTIEL': 'Partiel',
    'DU': 'Dû',
  };

  String get statusLabel => statuses[status] ?? status;
}
