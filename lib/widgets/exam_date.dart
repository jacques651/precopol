import 'package:flutter/material.dart';

import '../data/repositories/study_repository.dart';
import '../models/study.dart';

const List<String> _months = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

String monthName(DateTime date) => _months[date.month - 1];

/// Par exemple « 12 mars ».
String dayAndMonth(DateTime date) =>
    '${date.day == 1 ? '1er' : date.day} ${_months[date.month - 1]}';

/// Pour un graphique, par exemple « 9 nov. ».
String shortDate(DateTime date) => '${date.day} ${const [
      'janv.',
      'févr.',
      'mars',
      'avr.',
      'mai',
      'juin',
      'juil.',
      'août',
      'sept.',
      'oct.',
      'nov.',
      'déc.'
    ][date.month - 1]}';

/// Par exemple « Il y a 12 minutes », « Hier à 18:20 » ou « 9 mars à 10:05 ».
String momentAgo(DateTime date, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final minutes = today.difference(date).inMinutes;
  if (minutes < 1) return 'À l\'instant';
  if (minutes < 60) return 'Il y a $minutes minute${minutes > 1 ? 's' : ''}';
  final hour = '${date.hour}:${date.minute.toString().padLeft(2, '0')}';
  final days = DateTime(today.year, today.month, today.day)
      .difference(DateTime(date.year, date.month, date.day))
      .inDays;
  if (days == 0) {
    final hours = minutes ~/ 60;
    return 'Il y a $hours heure${hours > 1 ? 's' : ''}';
  }
  return '${days == 1 ? 'Hier' : dayAndMonth(date)} à $hour';
}

/// Date en toutes lettres, par exemple « 12 mars 2027 ».
String longDate(DateTime date) =>
    '${date.day == 1 ? '1er' : date.day} ${_months[date.month - 1]} ${date.year}';

const List<String> _weekdays = [
  'Lundi',
  'Mardi',
  'Mercredi',
  'Jeudi',
  'Vendredi',
  'Samedi',
  'Dimanche',
];

/// Date et heure d'une séance, par exemple « Samedi 9 janvier, 9 h 30 ».
String meetingDate(DateTime date) =>
    '${_weekdays[date.weekday - 1]} ${date.day == 1 ? '1er' : date.day} '
    '${_months[date.month - 1]}, ${date.hour} h'
    '${date.minute == 0 ? '' : ' ${date.minute.toString().padLeft(2, '0')}'}';

/// Période d'une formation, ou null si aucune date n'est connue.
String? period(DateTime? start, DateTime? end) => switch ((start, end)) {
      (final from?, final to?) => 'Du ${longDate(from)} au ${longDate(to)}',
      (final from?, null) => 'À partir du ${longDate(from)}',
      (null, final to?) => 'Jusqu\'au ${longDate(to)}',
      _ => null,
    };

/// Demande la date du concours et l'enregistre. Elle est facultative.
/// Renvoie vrai si elle a changé.
Future<bool> editExamDate(
    BuildContext context, String userId, DateTime? current) async {
  final today = DateTime.now();
  var date = current == null || daysBetween(today, current) < 0
      ? DateTime(today.year, today.month + 3, 1)
      : current;
  final action = await showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) {
        void change({int? year, int? month, int? day}) => setLocal(() {
              final y = year ?? date.year;
              final m = month ?? date.month;
              final last = DateTime(y, m + 1, 0).day;
              final d = day ?? date.day;
              date = DateTime(y, m, d > last ? last : d);
            });
        final lastDay = DateTime(date.year, date.month + 1, 0).day;
        return AlertDialog(
          title: const Text('Date de mon concours'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Elle sert au compte à rebours. Vous pouvez la '
                  'changer ou la retirer à tout moment.'),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                key: ValueKey('jour-$lastDay-${date.day}'),
                initialValue: date.day,
                decoration: const InputDecoration(labelText: 'Jour'),
                items: [
                  for (var i = 1; i <= lastDay; i++)
                    DropdownMenuItem(value: i, child: Text('$i')),
                ],
                onChanged: (value) => change(day: value),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: date.month,
                decoration: const InputDecoration(labelText: 'Mois'),
                items: [
                  for (var i = 1; i <= 12; i++)
                    DropdownMenuItem(value: i, child: Text(_months[i - 1])),
                ],
                onChanged: (value) => change(month: value),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: date.year,
                decoration: const InputDecoration(labelText: 'Année'),
                items: [
                  for (var i = today.year;
                      i <=
                          (date.year > today.year + 3
                              ? date.year
                              : today.year + 3);
                      i++)
                    DropdownMenuItem(value: i, child: Text('$i')),
                ],
                onChanged: (value) => change(year: value),
              ),
              if (daysBetween(today, date) < 0)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text('Cette date est déjà passée.'),
                ),
            ],
          ),
          actions: [
            if (current != null)
              TextButton(
                  onPressed: () => Navigator.pop(context, 'retirer'),
                  child: const Text('Retirer')),
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Annuler')),
            TextButton(
                onPressed: () => Navigator.pop(context, 'enregistrer'),
                child: const Text('Enregistrer')),
          ],
        );
      },
    ),
  );
  if (action == null) return false;
  await StudyRepository()
      .setExamDate(userId, action == 'retirer' ? null : date);
  return true;
}
