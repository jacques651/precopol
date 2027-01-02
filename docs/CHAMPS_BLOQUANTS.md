# Champs bloquants

Un champ n'est obligatoire que pour une raison métier notée ici.

| Écran | Champ | Raison |
| --- | --- | --- |
| Créer votre parcours | Nom, prénom | Identité affichée et transmise au formateur |
| Créer un compte | Nom | Identité affichée et transmise au formateur |
| Créer un compte, se connecter | Adresse e-mail | Identifiant unique du compte |
| Créer un compte, nouveau mot de passe | Mot de passe (8 caractères) | Protection du compte |
| Se connecter | Mot de passe | Protection du compte |
| Espace administrateur | Identifiant, mot de passe | Seul l'administrateur peut entrer |
| Changer mon mot de passe | Mot de passe actuel, nouveau (8 caractères) deux fois | Protection du compte et erreur de frappe |
| Confirmer l'adresse, nouveau mot de passe | Code reçu par e-mail | Preuve que l'adresse appartient à la personne |
| Nouvelle session | Nom de la session | Permet au candidat de reconnaître sa formation |
| Informations de la formation | Jour et heure de la séance, si l'un des deux est rempli | Une séance sans heure, ou sans jour, induirait le candidat en erreur |
| Nouveau paiement, depuis une formation | Participant | Le paiement ouvre l'accès de cette personne |
| Rejoindre une formation | Code de session | Désigne la session et son formateur |
| Nouveau sujet du forum | Titre, message | Un sujet vide n'aide personne |
| Assistant IA (administrateur) | Les trois limites, en nombres entiers | Une limite vide laisserait la dépense sans plafond |
| Nouvelle annonce | Titre ; lien en https:// s'il est rempli | Une annonce sans titre ne dit rien, un autre lien ne s'ouvrirait pas |
| Devenir formateur | Nom à afficher | L'administrateur et les candidats doivent savoir de qui il s'agit |
| Médiathèque, importer ou proposer | Fichier | Sans fichier, il n'y a rien à publier |
| Médiathèque, rubrique ou dossier | Nom | Permet de retrouver les textes |
| Formule de l'administrateur, tarif d'un formateur | Durée, prix | Ce que la personne accepte de payer ; un prix vide serait gratuit |
| Fiche de révision | Titre, texte | Une fiche vide n'apprend rien au candidat |
| Contenu du formateur (cours, fiche, question, épreuve, annale) | Titre ou énoncé ; texte d'un cours ou d'une fiche ; énoncé d'une épreuve | Un contenu vide n'apprend rien au candidat |
| Question du formateur | Deux réponses au moins, dont la bonne | Sans elles, le quiz ne peut pas corriger |
| Essai gratuit des formateurs | Nombre de jours | Sans durée, le serveur ne saurait pas quand l'essai finit |

Le compte lui-même n'est pas obligatoire : un candidat peut réviser sans.
Il est demandé pour rejoindre une session, car le formateur doit savoir à qui il
répond, et pour le forum, où chacun écrit sous son nom.
