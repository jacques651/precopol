/// Moyens de joindre l'administrateur, donnés à la compilation dans
/// `serveur.json`. Tant qu'ils sont vides, rien ne s'affiche.
library;

/// Téléphone ou adresse e-mail.
const String kPublicContact = String.fromEnvironment('CONTACT_PUBLIC');

/// Numéro WhatsApp, avec l'indicatif du pays : `+226 70 00 00 00`.
const String kWhatsAppContact = String.fromEnvironment('CONTACT_WHATSAPP');

typedef ContactLink = ({String label, Uri url});

/// Liens à toucher pour joindre l'administrateur.
List<ContactLink> contactLinks({
  String contact = kPublicContact,
  String whatsApp = kWhatsAppContact,
}) {
  final text = contact.trim();
  final phone = text.replaceAll(RegExp(r'[^\d+]'), '');
  final number = whatsApp.replaceAll(RegExp(r'\D'), '');
  return [
    if (number.isNotEmpty)
      (
        label: 'WhatsApp : ${whatsApp.trim()}',
        url: Uri.https('wa.me', '/$number')
      ),
    if (text.contains('@'))
      (label: 'Écrire à $text', url: Uri(scheme: 'mailto', path: text))
    else if (phone.isNotEmpty)
      (label: 'Appeler le $text', url: Uri(scheme: 'tel', path: phone)),
  ];
}
