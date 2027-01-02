import 'package:flutter/material.dart';

/// Cartes de même largeur, et de même hauteur sur une ligne. Leur hauteur suit
/// leur texte.
class CardRows extends StatelessWidget {
  const CardRows({
    super.key,
    required this.columns,
    required this.children,
    this.gap = 12,
  });

  final int columns;
  final double gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (var row = 0; row < children.length; row += columns)
            Padding(
              padding: EdgeInsets.only(top: row == 0 ? 0 : gap),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = row; i < row + columns; i++)
                      // Une carte seule sur sa ligne prend toute la largeur du
                      // téléphone.
                      if (i < children.length ||
                          columns > 2 ||
                          children.length - row > 1) ...[
                        if (i > row) SizedBox(width: gap),
                        Expanded(
                            child: i < children.length
                                ? children[i]
                                : const SizedBox.shrink()),
                      ],
                  ],
                ),
              ),
            ),
        ],
      );
}
