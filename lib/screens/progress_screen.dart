import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/progress_repository.dart';
import '../models/progress.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Module 4 — suivi de progression par thème.
class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  final _repo = ProgressRepository();
  List<CategoryProgress> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final userId = context.read<AppState>().user!.id;
    final data = await _repo.progressForUser(userId);
    setState(() {
      _items = data;
      _loading = false;
    });
  }

  Color _colorFor(double rate) {
    if (rate >= 70) return AppTheme.success;
    if (rate >= 40) return Colors.orange;
    return AppTheme.danger;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F5F7),
      appBar: AppBar(title: const Text('Ma progression')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final p in _items) _tile(p),
                const SizedBox(height: 8),
                Text(
                  'Le taux de réussite se met à jour après chaque série de QCM.',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
    );
  }

  Widget _tile(CategoryProgress p) {
    final color = _colorFor(p.successRate);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(p.categoryName,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                Text(
                  p.questionsAnswered == 0
                      ? '—'
                      : '${p.successRate.toStringAsFixed(0)} %',
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: p.successRate / 100,
                minHeight: 8,
                backgroundColor: Colors.grey.shade200,
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
            const SizedBox(height: 6),
            Text('${p.correctAnswers}/${p.questionsAnswered} questions',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          ],
        ),
    );
  }
}
