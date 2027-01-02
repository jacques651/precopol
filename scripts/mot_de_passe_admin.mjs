// Tire au hasard le mot de passe par défaut de l'administrateur.
// Le mot de passe va dans identifiants-administrateur.txt, hors du dépôt.
// Seule son empreinte s'affiche : à copier dans lib/data/admin_account.dart.
import { pbkdf2Sync, randomBytes, randomInt } from 'node:crypto';
import { writeFileSync } from 'node:fs';

const letters = 'abcdefghjkmnpqrstuvwxyz23456789';
const group = () =>
  Array.from({ length: 4 }, () => letters[randomInt(letters.length)]).join('');
const password = [group(), group(), group(), group()].join('-');
const salt = randomBytes(16).toString('hex');
const hash = pbkdf2Sync(password, salt, 20000, 32, 'sha256').toString('hex');
writeFileSync(
  'identifiants-administrateur.txt',
  `PRECO-POL · espace administrateur\r\n\r\nIdentifiant : admin\r\n` +
    `Mot de passe : ${password}\r\n\r\n` +
    'À changer après la première connexion : Paramètres, Sécurité, ' +
    'Changer mon mot de passe.\r\n',
  { flag: 'wx' },
);
console.log(`${salt}:${hash}`);
