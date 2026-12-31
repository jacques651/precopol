import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:open_filex/open_filex.dart';

import '../data/repositories/study_repository.dart';
import '../models/mock_exam.dart';
import '../models/study.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import '../widgets/page_body.dart';

/// Passage d'une épreuve : minuteur + composition.
///
/// Le corrigé n'est visible qu'à la FIN du temps imparti,
/// même si le candidat termine sa composition plus tôt.
class ComposeExamScreen extends StatefulWidget {
  final MockExam exam;

  const ComposeExamScreen({
    super.key,
    required this.exam,
  });

  @override
  State<ComposeExamScreen> createState() => _ComposeExamScreenState();
}

class _ComposeExamScreenState extends State<ComposeExamScreen>
    with ExerciseInProgress {
  final TextEditingController _answer = TextEditingController();

  Timer? _timer;

  /// Temps restant en secondes.
  late int _remaining;

  /// True lorsque le candidat a terminé sa composition
  /// ou lorsque le temps est arrivé à zéro.
  bool _finished = false;

  /// True uniquement lorsque le temps imparti est totalement écoulé.
  bool _corrigeUnlocked = false;

  @override
  void initState() {
    super.initState();

    _remaining = widget.exam.durationMins * 60;

    _startTimer();
  }

  /// Démarre le minuteur.
  void _startTimer() {
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) {
        if (!mounted) return;

        if (_remaining <= 1) {
          _timer?.cancel();

          setState(() {
            _remaining = 0;
            _finished = true;
            _corrigeUnlocked = true;
          });
          unawaited(_logStudied());

          return;
        }

        setState(() {
          _remaining--;
        });
      },
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _answer.dispose();
    super.dispose();
  }

  /// Termine la composition avant la fin du temps.
  ///
  /// Important :
  /// le corrigé reste verrouillé jusqu'à ce que le minuteur
  /// arrive réellement à zéro.
  void _finishEarly() {
    if (_finished) return;

    setState(() {
      _finished = true;
    });
    unawaited(_logStudied());
  }

  /// Une épreuve rédigée compte dans la série de jours de révision.
  Future<void> _logStudied() async {
    final userId = context.read<AppState>().user?.id;
    if (userId == null || _answer.text.trim().isEmpty) return;
    try {
      await StudyRepository().record(userId, StudyLog.exam);
    } catch (error, stackTrace) {
      logRecoverableError('compose_exam_screen', error, stackTrace);
    }
  }

  /// Format du temps restant.
  String get _clock {
    final hours = _remaining ~/ 3600;
    final minutes = (_remaining % 3600) ~/ 60;
    final seconds = _remaining % 60;

    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');

    if (hours > 0) {
      return '$hours:$mm:$ss';
    }

    return '$mm:$ss';
  }

  /// Ouvre le sujet PDF.
  Future<void> _openFile() async {
    final path = widget.exam.filePath;

    if (path == null || path.trim().isEmpty) {
      return;
    }

    await OpenFilex.open(path);
  }

  /// Demande confirmation avant de quitter une composition en cours.
  Future<bool> _confirmQuit() async {
    if (_finished) {
      return true;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Quitter l\'épreuve ?'),
          content: const Text(
            'Ta composition en cours sera perdue.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text('Rester'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('Quitter'),
            ),
          ],
        );
      },
    );

    return ok ?? false;
  }

  /// Gestion du retour système / bouton retour.
  Future<void> _handlePop() async {
    final shouldQuit = await _confirmQuit();

    if (!mounted) return;

    if (shouldQuit) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.exam;

    /// Moins de 5 minutes restantes.
    final lowTime = _remaining <= 300;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;

        _handlePop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(e.subject ?? 'Épreuve'),
          actions: [
            if (_remaining > 0)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Center(
                  child: Row(
                    children: [
                      Icon(
                        Icons.timer_outlined,
                        size: 18,
                        color:
                            lowTime ? AppTheme.frameWarning : AppTheme.onFill,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _clock,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color:
                              lowTime ? AppTheme.frameWarning : AppTheme.onFill,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        body: PageBody.narrow(
            child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              e.title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppTheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            _sectionTitle('Énoncé'),
            const SizedBox(height: 6),
            SelectableText(
              e.statement,
              style: const TextStyle(
                fontSize: 14,
                height: 1.5,
              ),
            ),
            if ((e.filePath ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: const Icon(Icons.visibility_outlined),
                label: const Text('Voir le sujet (PDF)'),
                onPressed: _openFile,
              ),
            ],
            const Divider(height: 28),
            if (!_finished) ...[
              // ============================================================
              // COMPOSITION EN COURS
              // ============================================================

              _sectionTitle('Ta composition'),

              const SizedBox(height: 6),

              TextField(
                controller: _answer,
                minLines: 8,
                maxLines: 30,
                decoration: const InputDecoration(
                  hintText: 'Rédige ta réponse ici…',
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 16),

              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  icon: const Icon(Icons.flag_outlined),
                  label: const Text('Terminer la composition'),
                  onPressed: _finishEarly,
                ),
              ),
            ] else ...[
              // ============================================================
              // COMPOSITION TERMINÉE
              // ============================================================

              _sectionTitle('Ta composition'),

              const SizedBox(height: 6),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.muted.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppTheme.border.withValues(alpha: 0.20),
                  ),
                ),
                child: SelectableText(
                  _answer.text.trim().isEmpty ? '(vide)' : _answer.text,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
              ),

              const SizedBox(height: 18),

              _sectionTitle('Corrigé'),

              const SizedBox(height: 6),

              // ============================================================
              // CORRIGÉ DÉVERROUILLÉ
              // ============================================================

              if (_corrigeUnlocked)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.border,
                    ),
                  ),
                  child: SelectableText(
                    e.correction.trim().isEmpty
                        ? 'Aucun corrigé fourni pour cette épreuve.'
                        : e.correction,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                )

              // ============================================================
              // CORRIGÉ ENCORE VERROUILLÉ
              // ============================================================

              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.warning.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.warning.withValues(alpha: 0.40),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.lock_clock,
                        color: AppTheme.warning,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Corrigé verrouillé. Il sera visible à la fin '
                          'du temps imparti · $_clock restant.',
                          style: TextStyle(
                            color: AppTheme.warning,
                            fontWeight: FontWeight.w600,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 8),

              // ============================================================
              // BOUTON CORRIGÉ
              // ============================================================

              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: Icon(
                    _corrigeUnlocked
                        ? Icons.visibility_outlined
                        : Icons.lock_outline,
                  ),
                  label: Text(
                    _corrigeUnlocked
                        ? 'Corrigé affiché'
                        : 'Voir le corrigé (verrouillé)',
                  ),
                  onPressed: _corrigeUnlocked ? () {} : null,
                ),
              ),

              const SizedBox(height: 20),

              // ============================================================
              // QUITTER
              // ============================================================

              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                  },
                  child: const Text('Quitter'),
                ),
              ),
            ],
            const SizedBox(height: 20),
          ],
        )),
      ),
    );
  }

  /// Titre des différentes sections.
  Widget _sectionTitle(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: AppTheme.accent,
      ),
    );
  }
}
