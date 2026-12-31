/// Arborescence officielle de la banque documentaire PRECO-POL.
/// Les documents sont rangés par [KnowledgeFolder.id], un identifiant qui
/// évite les collisions entre dossiers ayant le même libellé (ex. « Codes »).
class KnowledgeFolder {
  final String id;
  final String label;

  const KnowledgeFolder({required this.id, required this.label});
}

class KnowledgeSection {
  final String name;
  final List<KnowledgeFolder> folders;

  const KnowledgeSection({required this.name, required this.folders});
}

const List<KnowledgeSection> kKnowledgeTaxonomy = <KnowledgeSection>[
  KnowledgeSection(name: 'Police administrative', folders: <KnowledgeFolder>[
    KnowledgeFolder(
        id: 'Réunions et manifestations', label: 'Réunions et manifestations'),
    KnowledgeFolder(id: 'Armes et munitions', label: 'Armes et munitions'),
    KnowledgeFolder(id: 'Jeux de hasard', label: 'Jeux de hasard'),
    KnowledgeFolder(
        id: 'Police des cimetières', label: 'Police des cimetières'),
    KnowledgeFolder(id: 'Tabac et stupéfiants', label: 'Tabac et stupéfiants'),
    KnowledgeFolder(
        id: 'Déconcentration et décentralisation',
        label: 'Déconcentration et décentralisation'),
    KnowledgeFolder(
        id: 'Culture et environnement', label: 'Culture et environnement'),
    KnowledgeFolder(
        id: 'Urbanisme et construction', label: 'Urbanisme et construction'),
    KnowledgeFolder(id: 'Élection', label: 'Élection'),
    KnowledgeFolder(
        id: 'Communication et télécommunication',
        label: 'Communication et télécommunication'),
    KnowledgeFolder(id: 'Enseignement', label: 'Enseignement'),
  ]),
  KnowledgeSection(name: 'Sécurité', folders: <KnowledgeFolder>[
    KnowledgeFolder(id: 'Sécurité intérieure', label: 'Sécurité intérieure'),
    KnowledgeFolder(
        id: 'Gestion des catastrophes', label: 'Gestion des catastrophes'),
    KnowledgeFolder(id: 'Police de proximité', label: 'Police de proximité'),
    KnowledgeFolder(id: "Sûreté de l'État", label: "Sûreté de l'État"),
    KnowledgeFolder(
        id: 'Sécurité routière et des transports',
        label: 'Sécurité routière et des transports'),
    KnowledgeFolder(id: 'Sécurité privée', label: 'Sécurité privée'),
    KnowledgeFolder(
        id: 'Sûreté nucléaire et sécurité biotechnologique',
        label: 'Sûreté nucléaire et sécurité biotechnologique'),
    KnowledgeFolder(id: 'Sécurité routière', label: 'Sécurité routière'),
    KnowledgeFolder(
        id: 'Journées scientifiques', label: 'Journées scientifiques'),
    KnowledgeFolder(
        id: 'Formation certifiante', label: 'Formation certifiante'),
  ]),
  KnowledgeSection(name: 'Police judiciaire', folders: <KnowledgeFolder>[
    KnowledgeFolder(id: 'Police judiciaire · Codes', label: 'Codes'),
    KnowledgeFolder(id: 'Femmes et mineurs', label: 'Femmes et mineurs'),
    KnowledgeFolder(id: 'Corruption', label: 'Corruption'),
    KnowledgeFolder(id: 'Contravention', label: 'Contravention'),
    KnowledgeFolder(id: 'Cybercriminalité', label: 'Cybercriminalité'),
    KnowledgeFolder(id: 'Grand banditisme', label: 'Grand banditisme'),
    KnowledgeFolder(id: 'Terrorisme', label: 'Terrorisme'),
  ]),
  KnowledgeSection(name: 'Droits humains', folders: <KnowledgeFolder>[
    KnowledgeFolder(id: 'International', label: 'International'),
    KnowledgeFolder(id: 'National', label: 'National'),
    KnowledgeFolder(
        id: 'Écoles de police - IDDH', label: 'Écoles de police - IDDH'),
    KnowledgeFolder(
        id: "Bulletin d'information POLI.DH",
        label: "Bulletin d'information POLI.DH"),
  ]),
  KnowledgeSection(name: 'Police nationale', folders: <KnowledgeFolder>[
    KnowledgeFolder(
        id: 'École nationale de police', label: 'École nationale de police'),
    KnowledgeFolder(id: 'Académie de police', label: 'Académie de police'),
    KnowledgeFolder(
        id: 'Textes législatifs et réglementaires',
        label: 'Textes législatifs et réglementaires'),
  ]),
  KnowledgeSection(
      name: 'Autres textes législatifs et réglementaires',
      folders: <KnowledgeFolder>[
        KnowledgeFolder(id: 'Autres textes · Codes', label: 'Codes'),
      ]),
];

const List<String> kKnowledgeTaxonomyLeaves = <String>[
  'Réunions et manifestations',
  'Armes et munitions',
  'Jeux de hasard',
  'Police des cimetières',
  'Tabac et stupéfiants',
  'Déconcentration et décentralisation',
  'Culture et environnement',
  'Urbanisme et construction',
  'Élection',
  'Communication et télécommunication',
  'Enseignement',
  'Sécurité intérieure',
  'Gestion des catastrophes',
  'Police de proximité',
  "Sûreté de l'État",
  'Sécurité routière et des transports',
  'Sécurité privée',
  'Sûreté nucléaire et sécurité biotechnologique',
  'Sécurité routière',
  'Journées scientifiques',
  'Formation certifiante',
  'Police judiciaire · Codes',
  'Femmes et mineurs',
  'Corruption',
  'Contravention',
  'Cybercriminalité',
  'Grand banditisme',
  'Terrorisme',
  'International',
  'National',
  'Écoles de police - IDDH',
  "Bulletin d'information POLI.DH",
  'École nationale de police',
  'Académie de police',
  'Textes législatifs et réglementaires',
  'Autres textes · Codes',
];
