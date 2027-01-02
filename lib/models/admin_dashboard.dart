/// Chiffres de la plateforme, calculés par le serveur.
class AdminDashboard {
  const AdminDashboard({
    this.candidates = 0,
    this.candidatesWeek = 0,
    this.trainers = 0,
    this.trainersMonth = 0,
    this.subscribers = 0,
    this.subscribersEnding = 0,
    this.revenueMonth = 0,
    this.weeks = const [],
    this.activity = const [],
  });

  factory AdminDashboard.fromMap(Map<String, dynamic> map) {
    int number(String key) => (map[key] as num?)?.round() ?? 0;
    List<Map<String, dynamic>> rows(String key) => [
          for (final row in (map[key] as List?) ?? const [])
            (row as Map).cast<String, dynamic>(),
        ];
    return AdminDashboard(
      candidates: number('candidates'),
      candidatesWeek: number('candidates_week'),
      trainers: number('trainers'),
      trainersMonth: number('trainers_month'),
      subscribers: number('subscribers'),
      subscribersEnding: number('subscribers_ending'),
      revenueMonth: number('revenue_month'),
      weeks: rows('weeks').map(DashboardWeek.fromMap).toList(),
      activity: rows('activity').map(DashboardEvent.fromMap).toList(),
    );
  }

  final int candidates, candidatesWeek;
  final int trainers, trainersMonth;

  /// Candidats abonnés, et ceux dont l'abonnement finit sous 7 jours.
  final int subscribers, subscribersEnding;

  /// Abonnements validés ce mois-ci, en francs CFA.
  final int revenueMonth;

  /// Les huit dernières semaines, la semaine en cours à la fin.
  final List<DashboardWeek> weeks;

  /// Du plus récent au plus ancien.
  final List<DashboardEvent> activity;
}

class DashboardWeek {
  const DashboardWeek(
      {required this.start, required this.signups, required this.revenue});

  factory DashboardWeek.fromMap(Map<String, dynamic> map) => DashboardWeek(
        start: DateTime.parse(map['start'] as String),
        signups: (map['signups'] as num).round(),
        revenue: (map['revenue'] as num).round(),
      );

  /// Le lundi.
  final DateTime start;
  final int signups, revenue;
}

class DashboardEvent {
  const DashboardEvent(
      {required this.kind,
      required this.name,
      required this.detail,
      required this.at});

  factory DashboardEvent.fromMap(Map<String, dynamic> map) => DashboardEvent(
        kind: map['kind'] as String,
        name: (map['name'] as String?) ?? '',
        detail: (map['detail'] as String?) ?? '',
        at: DateTime.parse(map['at'] as String).toLocal(),
      );

  final String kind, name, detail;
  final DateTime at;
}
