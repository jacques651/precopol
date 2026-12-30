import 'package:flutter/material.dart';

/// Grille de tuiles : 2 colonnes sur téléphone, 3 ou 4 sur grand écran.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children, this.tileHeight = 148});

  final List<Widget> children;
  final double tileHeight;

  static int columnsFor(double width) =>
      width < 600 ? 2 : (width < 960 ? 3 : 4);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) => GridView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columnsFor(constraints.maxWidth),
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            // La tuile grandit avec la taille de texte choisie par l'usager.
            mainAxisExtent: MediaQuery.textScalerOf(context).scale(tileHeight),
          ),
          children: children,
        ),
      );
}
