import 'package:flutter/material.dart';

import '../data/repositories/formation_repository.dart';
import '../models/formation.dart';
import '../theme/app_theme.dart';

/// Centre, dates, prochaine séance et annonce d'une session. Tout est
/// facultatif. Renvoie vrai après l'enregistrement.
class TrainingDetailsDialog extends StatefulWidget {
  const TrainingDetailsDialog({super.key, required this.session});

  final Formation session;

  /// Date saisie sous la forme JJ/MM/AAAA, ou null si elle n'existe pas.
  static DateTime? parseDay(String text) {
    final parts = RegExp(r'^(\d{1,2})[/. -](\d{1,2})[/. -](\d{4})$')
        .firstMatch(text.trim());
    if (parts == null) return null;
    final [day, month, year] =
        [1, 2, 3].map((i) => int.parse(parts.group(i)!)).toList();
    final date = DateTime.utc(year, month, day);
    return date.day == day && date.month == month ? date : null;
  }

  /// Heure saisie sous la forme 9 h, 9h30 ou 09:30.
  static Duration? parseTime(String text) {
    final parts = RegExp(r'^(\d{1,2})\s*(?:[h:]\s*(\d{2})?)?$')
        .firstMatch(text.trim().toLowerCase());
    if (parts == null) return null;
    final hour = int.parse(parts.group(1)!);
    final minute = int.parse(parts.group(2) ?? '0');
    return hour > 23 || minute > 59
        ? null
        : Duration(hours: hour, minutes: minute);
  }

  @override
  State<TrainingDetailsDialog> createState() => _TrainingDetailsDialogState();
}

class _TrainingDetailsDialogState extends State<TrainingDetailsDialog> {
  late final Formation _session = widget.session;
  late final _center = TextEditingController(text: _session.center);
  late final _start = TextEditingController(
      text: _day(DateTime.tryParse(_session.startsAt ?? '')));
  late final _end = TextEditingController(
      text: _day(DateTime.tryParse(_session.endsAt ?? '')));
  late final _meetingDay =
      TextEditingController(text: _day(_session.nextMeetingAt));
  late final _meetingTime =
      TextEditingController(text: _time(_session.nextMeetingAt));
  late bool _listed = _session.listed;
  bool _saving = false;
  String? _error;

  static String _two(int value) => value.toString().padLeft(2, '0');
  static String _day(DateTime? date) =>
      date == null ? '' : '${_two(date.day)}/${_two(date.month)}/${date.year}';
  static String _time(DateTime? date) =>
      date == null ? '' : '${date.hour} h ${_two(date.minute)}';

  @override
  void dispose() {
    for (final field in [_center, _start, _end, _meetingDay, _meetingTime]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    DateTime? read(TextEditingController field) {
      if (field.text.trim().isEmpty) return null;
      final date = TrainingDetailsDialog.parseDay(field.text);
      if (date == null) {
        throw FormatException(
            '« ${field.text.trim()} » n\'est pas une date. Écrivez par exemple '
            '09/01/2027.');
      }
      return date;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final start = read(_start), end = read(_end), day = read(_meetingDay);
      final hour = _meetingTime.text.trim();
      final time = TrainingDetailsDialog.parseTime(hour);
      if (start != null && end != null && end.isBefore(start)) {
        throw const FormatException(
            'La date de fin vient avant la date de début.');
      }
      if ((day == null) != hour.isEmpty) {
        throw const FormatException(
            'Indiquez le jour et l\'heure de la séance, ou aucun des deux.');
      }
      if (day != null && time == null) {
        throw const FormatException(
            'Écrivez l\'heure de la séance ainsi : 9 h 30.');
      }
      await FormationRepository().setDetails(
        _session.id,
        listed: _listed,
        center: _center.text.trim(),
        startsOn: start,
        endsOn: end,
        nextMeetingAt: day?.add(time!),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is FormatException ? error.message : '$error';
        _saving = false;
      });
    }
  }

  Widget _field(TextEditingController controller, String label, String hint,
          {TextInputType type = TextInputType.datetime}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: controller,
          keyboardType: type,
          decoration: InputDecoration(labelText: label, hintText: hint),
        ),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Informations de la formation'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Annoncer aux candidats'),
                  subtitle: const Text(
                      'Visible dans « Autres formations ouvertes » tant que les '
                      'inscriptions sont ouvertes.'),
                  value: _listed,
                  onChanged: (value) => setState(() => _listed = value),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _center,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'Centre'),
                ),
                _field(_start, 'Début', 'JJ/MM/AAAA'),
                _field(_end, 'Fin', 'JJ/MM/AAAA'),
                _field(
                    _meetingDay, 'Jour de la prochaine séance', 'JJ/MM/AAAA'),
                _field(_meetingTime, 'Heure de la prochaine séance', '9 h 30',
                    type: TextInputType.text),
                if (_error != null)
                  Text(_error!, style: TextStyle(color: AppTheme.danger)),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: _saving ? null : () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: _saving ? null : _save,
              child: const Text('Enregistrer')),
        ],
      );
}
