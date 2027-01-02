/// Fonctions qui dépendent d'un service extérieur. Elles restent cachées tant
/// que ce service n'est pas branché : aucun bouton ne doit mener nulle part.
library;

/// Assistant et sujets rédigés par l'intelligence artificielle.
const bool kAiReady = bool.fromEnvironment('IA_ACTIVE');

/// Paiement du Premium sur la page d'un prestataire. Sans lui, le candidat
/// envoie sa demande et l'administrateur l'active après avoir reçu l'argent.
const bool kOnlinePayment = bool.fromEnvironment('PAIEMENT_EN_LIGNE');
