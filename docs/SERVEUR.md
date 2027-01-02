# Serveur commun (Supabase)

Sans configuration, l'application garde tout sur l'appareil, comme avant. Avec
le serveur, les comptes et les rôles remplacent les codes d'accès.

## Mise en place

1. Créer un projet sur https://supabase.com (offre gratuite). Garder le mot de
   passe de la base hors du dépôt, qui est public.
2. Dans « SQL Editor », exécuter les fichiers de `backend/supabase/migrations/`,
   dans l'ordre de leur nom.
3. Dans « Authentication », fixer la longueur minimale du mot de passe à 8.
   Pour les tests seulement, désactiver « Confirm email » : le service d'envoi
   fourni n'écrit qu'aux membres du projet. Une adresse n'est alors pas vérifiée.
4. Exécuter `backend/supabase/verification/verifier.sql`. Il joue le parcours de
   comptes fictifs puis annule tout : le message attendu est « VERIFICATION
   REUSSIE », affiché comme une erreur.
5. Copier `serveur.example.json` vers `serveur.json` (ignoré par git), avec
   l'adresse du projet et la clé **publique** (`sb_publishable_...`). La clé
   secrète ne doit jamais entrer dans l'application.
6. Lancer avec `flutter run --dart-define-from-file=serveur.json`. Les scripts
   de compilation lisent ce fichier tout seuls.

## Premier administrateur

Créer le compte dans l'application, puis exécuter dans « SQL Editor » :

```sql
update public.profiles set role = 'ADMIN'
where id = (select id from auth.users where email = 'ADRESSE');
```

Les formateurs sont ensuite validés depuis l'espace administrateur.

Il n'existe aucun identifiant par défaut sur le serveur : le dépôt est public et
chacun pourrait s'en servir. L'administrateur change son mot de passe dans
« Paramètres », puis « Sécurité ».

Sans serveur (version de test comprise), l'espace administrateur s'ouvre avec
l'identifiant `admin` et un mot de passe par défaut tiré au hasard par
`scripts/mot_de_passe_admin.mjs`. Le dépôt n'en contient que l'empreinte. Un
changement de mot de passe ne vaut que sur l'appareil. Cette protection ferme
l'écran ; elle ne protège pas les données déjà présentes sur l'appareil contre
une personne qui sait modifier ses fichiers.

## Avant l'ouverture au public

Brancher un service d'envoi d'e-mails (SMTP), réactiver « Confirm email »,
afficher le code `{{ .Token }}` dans les modèles « Confirm signup » et « Reset
password », puis passer `SERVEUR_EMAIL` à `true`.

## Compiler la version publique

Avec `serveur.json` à la racine :

1. Une seule fois, `scripts/creer_cle_android.sh DOSSIER` crée la clé de
   signature Android dans un dossier hors du projet. En garder une copie sur une
   clé USB : sans elle, plus aucune mise à jour ne s'installe.
2. `scripts/compiler_web.sh` compile le site dans `build/web`.
3. `scripts/compiler_android.sh` y ajoute l'application et sa page de
   téléchargement.

Les scripts refusent une clé secrète, une adresse absente ou `PUBLIC_TEST`.
`CONTACT_PUBLIC`, dans `serveur.json`, est l'adresse ou le téléphone affiché dans
« Conditions et confidentialité » et sous « Mot de passe oublié ? ».
`CONTACT_WHATSAPP` y ajoute un numéro WhatsApp, avec l'indicatif (+226). Vides, ils
ne s'affichent pas. Les codes reçus par e-mail se saisissent dans l'application :
aucune adresse de retour n'est à régler dans Supabase.

L'application Android s'appelle `bf.precopol.app`. Elle s'installe à côté des
anciennes versions de test, qui ne se mettent plus à jour. Les données d'une
version de test restent dans celle-ci.

## Formateurs et membres

La demande de profil contient des renseignements ; l'expérience n'est lue que par
l'administrateur. Une fois validée, elle devient la fiche du formateur. La liste
publique se lit sans compte et ne montre que les formateurs qui l'acceptent ; le
téléphone n'y figure que s'ils le choisissent. Un formateur modifie ensuite sa
fiche sans nouvelle validation.

Chaque formateur écrit ses conditions et ses moyens de paiement. Tous les lisent
avant de faire une demande, sauf les numéros et leur titulaire, montrés seulement
au candidat accepté. L'argent va directement au formateur : l'application
n'encaisse rien et ne vérifie pas ces numéros.

Un candidat connecté demande à s'associer à un formateur, qui accepte ou refuse.
Cette association n'ouvre l'accès à aucune formation. Après un refus ou un
retrait, le candidat attend une semaine avant de redemander. Retirer l'accès d'un
formateur efface sa fiche et ses associations.

La migration `20270102100000_formateurs_membres.sql` doit être installée avant de
diffuser une application qui l'utilise.

## Formations

Le serveur choisit le code de chaque session et garde les demandes. Le formateur
ne voit que ses sessions et ses inscrits. Créer une session, demander, annuler
ou valider exige une connexion ; la dernière copie reste lisible hors ligne.

« Informations » règle le centre, les dates, la prochaine séance et l'annonce aux
candidats. Une session n'est annoncée que si son formateur le choisit ; son code
n'est jamais montré dans l'annonce.

Le formateur note les versements, même hors ligne. Chaque candidat lit les
siens ; la note privée du formateur reste sur son appareil. Aucun argent ne
passe par l'application.

Les documents (PDF, Word, image, 10 Mo au plus) sont dans l'espace privé
« formations » de Supabase Storage, créé par la migration. Seuls les inscrits
dont l'accès est ouvert les lisent, avec Internet. Supprimer le compte d'un
formateur ne supprime pas ses fichiers : effacez-les dans Storage.

Les sessions créées avant le serveur restent sur leur appareil et ne sont pas
transférées.

## Médiathèque

Rubriques, dossiers et fichiers (PDF, Word, Excel, image, audio, vidéo). Il faut
un compte pour les lire. Chaque médiathèque a un seul gestionnaire, qui ajoute,
renomme, déplace et supprime :

| | Candidat | Formateur | Administrateur |
|---|---|---|---|
| Médiathèque commune | lit et propose | lit | gère et valide |
| Médiathèque d'un formateur | lit s'il est son candidat | gère la sienne seule | ne la voit pas |
| Cours, fiches, questions, épreuves et annales d'un formateur | lit s'il est son candidat | gère les siens seuls | ne les voit pas |

Les candidats d'un formateur sont ses membres acceptés et les inscrits validés à
ses formations. L'application ne montre pas ces textes à l'administrateur ; la
personne qui tient le projet Supabase peut toutefois les lire dans son tableau de
bord. Une rubrique ou un dossier ne se supprime que vide. Ouvrir chaque
proposition avant de l'accepter : elle peut contenir des noms, ou un document qui
ne doit pas être diffusé.

L'offre gratuite de Supabase donne 1 Go de stockage, 5 Go de téléchargements par
mois (plus 5 Go servis par le cache) et 50 Mo par fichier, pour tout le projet.
Le serveur applique donc ces limites, écrites dans la migration
`20270102140000_mediatheque.sql` :

- 10 Mo par document ou image, 15 Mo par audio, 25 Mo par vidéo ;
- 10 Mo par fichier et 5 propositions en attente pour un candidat ;
- 150 Mo par médiathèque de formateur ;
- ajout refusé quand tous les fichiers du projet atteignent 800 Mo.

Un téléphone garde les fichiers déjà ouverts : ils se relisent hors ligne et ne
sont pas téléchargés deux fois. Un navigateur les télécharge à chaque ouverture.
Les contenus que le formateur écrit dans l'application (table
`library_items`) suivent les mêmes règles, avec trois limites : 200 Ko par
contenu, 3 000 contenus et 15 Mo par formateur.

Un formateur qui supprime son compte supprime sa médiathèque ; ses fichiers
quittent Storage quand l'administrateur ouvre ensuite la médiathèque.

La version de test garde les fichiers sur l'appareil, 10 Mo chacun et 50 Mo en
tout. Personne d'autre ne les voit, et vider le navigateur les efface.

## Progrès

Chaque appareil envoie ses propres totaux par thème et affiche la somme de tous
les appareils du compte. Personne d'autre ne peut les lire. L'historique des
examens blancs, que l'application n'affiche pas, reste sur l'appareil.

Le carnet de révision (jours, derniers résultats, erreurs à revoir, programme du
jour, date du concours) est réuni de la même façon. Une erreur corrigée sur un
appareil disparaît aussi des autres.

## Forum

Le forum général est ouvert à tous les comptes. Celui d'une session s'ouvre au
formateur et aux inscrits validés, sans code ni réglage ; il passe en lecture
seule quand la session se termine. Un message signalé attend l'administrateur,
ou aussi le formateur de la session, dans « Messages signalés ».

Le forum demande Internet. Les anciens groupes, créés avec une adresse et une
clé saisies à la main, ne sont pas repris.

## Premium

L'administrateur crée ses formules, par jour, semaine, mois, année ou une autre
durée, et indique ses numéros de paiement. Il les modifie, les masque ou les
supprime : les abonnements et les demandes déjà envoyées gardent leur prix et leur
durée.

Il fait de même pour les formateurs, à part du Premium. Tant qu'aucune formule
formateur n'est proposée, leur espace est gratuit. Ensuite, un formateur a un essai
(14 jours au départ, réglable) à partir de sa validation, ou du jour de la première
formule. Essai ou abonnement fini, il lit ses données et les supprime, mais ne crée
ni ne publie plus, et ne reçoit plus de demandes. Ses candidats gardent leur accès.
Ses brouillons gardés sur son appareil ne sont pas concernés. Masquer toutes les
formules formateur lève le blocage ; en proposer une de nouveau redonne un essai
complet à tous.

Chaque formateur écrit aussi ses propres tarifs, 12 au plus, affichés sur sa fiche.
Ses candidats le paient directement.

Le candidat voit les formules Premium avec un compte, envoie sa demande, paie en dehors de l'application et
note la référence reçue. L'administrateur vérifie l'argent sur son téléphone,
puis valide : le Premium s'ouvre. Un renouvellement prolonge la période en cours.

Rien n'est réservé au départ. L'administrateur réserve un contenu, puis utilise
« Publier ». Le serveur garde alors la partie réservée et ne l'envoie qu'aux
abonnés :

| Contenu | Visible de tous | Réservé |
|---|---|---|
| Cours, fiche | titre | texte |
| Question | nombre par thème | énoncé, réponses, explication |
| Annale | énoncé | corrigé |
| Examen blanc | titre | énoncé et corrigé |
| Fichier de la médiathèque commune | titre | fichier |

Un fichier de la médiathèque change aussitôt, sans « Publier ». Limite : un
contenu livré avec l'application reste présent dans ses fichiers, même réservé
ensuite. Une version de l'application plus ancienne que ces réglages montrerait
des cours vides : distribuer la nouvelle avant de réserver un contenu.

Un abonné pose ses questions à l'administrateur, 5 sans réponse au plus. Lui seul
et l'administrateur les lisent, même après la fin de l'abonnement.

L'appareil garde la date de fin pour fonctionner hors ligne. Les
offres créées avant le serveur sont à recréer.

## Paiement du Premium (essai seulement)

L'interrupteur « Orange Money et Moov Money » reste fermé au lancement : en mode
d'essai, un faux paiement ouvre le vrai Premium.

Le candidat choisit une offre et paie par Orange Money ou Moov Money sur la page
de PayDunya. Le serveur relit ensuite l'état chez PayDunya, compare le montant,
puis active le Premium. L'application ne peut pas se déclarer payée. La
validation par l'administrateur reste possible.

**Aucun argent réel ne passe.** L'adresse d'essai de PayDunya est écrite dans
`functions/paiement/index.ts`, et une clé qui ne commence pas par `test_` est
refusée. Passer aux vrais paiements demandera une modification du code.

1. Créer un compte PayDunya Business, puis une application en mode test. Créer
   aussi un « client fictif » : c'est lui qui paie pendant les essais.
2. Installer la fonction, depuis `backend/` :
   `npx supabase functions deploy paiement --project-ref REFERENCE`.
3. Dans « Edge Functions », « Secrets », ajouter `PAYDUNYA_CLE_PRINCIPALE`,
   `PAYDUNYA_CLE_PRIVEE` (elle commence par `test_`) et `PAYDUNYA_JETON`.
4. Dans l'application, l'administrateur ouvre « Offres » et active le paiement
   en ligne. Il est fermé au départ.

Un paiement d'essai réussi active un vrai accès Premium : ne donner le client
fictif qu'aux personnes chargées des essais. Supprimer un compte supprime aussi
la liste de ses paiements ; PayDunya garde la sienne.

## Assistant IA

La clé du fournisseur d'IA reste sur le serveur, dans la fonction `assistant`.
L'application ne la reçoit jamais. Sans cette étape, sans Internet ou une fois la
limite atteinte, l'assistant répond avec la banque de l'appareil.

1. Créer un compte payant chez un fournisseur qui accepte le format
   « chat/completions ». Y fixer aussi un plafond de dépense.
2. Installer la fonction avec l'outil Supabase, depuis `backend/` :
   `npx supabase functions deploy assistant --project-ref REFERENCE`.
3. Dans « Edge Functions », « Secrets », ajouter `IA_ADRESSE` (par exemple
   `https://api.exemple.com/v1`), `IA_CLE` et `IA_MODELE`. Si le modèle refuse
   `max_tokens`, ajouter `IA_CHAMP_LONGUEUR` = `max_completion_tokens`.
4. Dans l'application, l'administrateur ouvre « Réglages IA », choisit les
   limites, puis active l'assistant. Il est fermé au départ.

Limites de départ : 10 demandes par jour pour un candidat, 50 pour un formateur
ou un administrateur, 300 pour toute la plateforme. Une demande sans réponse est
comptée. Un sujet complet compte pour deux demandes.

## Programmes et annonces

Un programme se remplit dans « Contenus > Programmes », puis part chez les
candidats avec le bouton « Publier », comme les autres contenus. Il est remplacé
en entier à chaque envoi.

Une annonce de formateur attend la validation de l'administrateur (« Contenus >
Annonces »). La changer demande une nouvelle validation ; la masquer, non. Les
annonces d'un formateur dont l'accès est retiré disparaissent.

## Sauvegarde

La page « Sauvegarde » de l'application copie les données de l'appareil. Les
comptes, formations, paiements et messages sont sur le serveur, et l'offre
gratuite de Supabase ne les sauvegarde pas. À faire une fois par semaine, avec
la commande `supabase` et Docker installés :

```
supabase db dump --remote="ADRESSE" -f roles.sql --role-only
supabase db dump --remote="ADRESSE" -f schema.sql
supabase db dump --remote="ADRESSE" -f data.sql --use-copy --data-only -x "storage.buckets_vectors" -x "storage.vector_indexes"
```

« ADRESSE » est la chaîne de connexion affichée par « Connect » dans Supabase.
Elle contient le mot de passe de la base : ne pas l'enregistrer dans le dépôt.
Garder les trois fichiers hors du dépôt aussi, car ils contiennent des noms et
des adresses. Les documents joints aux formations et la médiathèque n'y
figurent pas : les télécharger depuis « Storage ». Pour revenir à une copie, suivre
https://supabase.com/docs/guides/platform/migrating-within-supabase/backup-restore
et faire un essai sur un projet vide avant d'en avoir besoin.

## Tests des règles d'accès

`npm install` puis `npm test`.
