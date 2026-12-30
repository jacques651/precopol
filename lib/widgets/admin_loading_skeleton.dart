import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'package:shimmer/shimmer.dart';

/// Placeholder displayed while administrative data is loading.
class AdminLoadingSkeleton extends StatelessWidget {
  const AdminLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Shimmer.fromColors(
        baseColor: AppTheme.border,
        highlightColor: AppTheme.surfaceAlt,
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: 6,
          itemBuilder: (_, __) => Container(
            margin: const EdgeInsets.only(bottom: 12),
            height: 70,
            decoration: BoxDecoration(
              color: AppTheme.card,
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      );
}
