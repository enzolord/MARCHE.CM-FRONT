/** Rôles. L'équipe MARCHE.CM (operateur) et les agents sont créés en interne. */
export enum Role {
  Producteur = 'producteur',
  Cooperative = 'cooperative',
  Transformateur = 'transformateur',
  Transporteur = 'transporteur',
  Agent = 'agent',
  Operateur = 'operateur',
}

export const SELF_SERVICE_ROLES = [Role.Producteur, Role.Cooperative, Role.Transformateur, Role.Transporteur];
export const SELLER_ROLES = [Role.Producteur, Role.Cooperative];

export enum Grade {
  A = 'A',
  B = 'B',
  C = 'C',
}

export enum OfferStatus {
  Active = 'active',
  Reservee = 'reservee',
  Vendue = 'vendue',
  Retiree = 'retiree',
}

/** États d'une commande (diagramme d'états-transitions du cahier des charges). */
export enum OrderStatus {
  EnAttentePaiement = 'en_attente_paiement',
  PayeeSequestre = 'payee_sequestre',
  EnPreparation = 'en_preparation',
  AuPointCollecte = 'au_point_collecte',
  ControleeConforme = 'controlee_conforme',
  EnLivraison = 'en_livraison',
  Livree = 'livree',
  EnLitige = 'en_litige',
  Cloturee = 'cloturee',
  Remboursee = 'remboursee',
  Annulee = 'annulee',
}

export const FINAL_STATUSES = [OrderStatus.Cloturee, OrderStatus.Remboursee, OrderStatus.Annulee];

export enum MobileMoney {
  Mtn = 'mtn',
  Orange = 'orange',
}

export enum RequestKind {
  Prix = 'prix',
  Quantite = 'quantite',
  Photos = 'photos',
  Date = 'date',
  Question = 'question',
}

export enum RequestStatus {
  EnAttente = 'en_attente',
  Acceptee = 'acceptee',
  Refusee = 'refusee',
  ContreProposee = 'contre_proposee',
  Repondue = 'repondue',
}

export enum MissionStatus {
  Proposee = 'proposee',
  Acceptee = 'acceptee',
  EnCours = 'en_cours',
  Terminee = 'terminee',
}

export enum LedgerKind {
  Paiement = 'paiement',
  Sequestre = 'sequestre',
  Versement = 'versement',
  Remboursement = 'remboursement',
  Commission = 'commission',
  Retrait = 'retrait',
}

/** Questions et réponses prédéfinies : aucun texte libre ne circule entre les parties. */
export const QUESTIONS: Record<string, string[]> = {
  'Quelle est la variété ?': ['Variété locale', 'Variété améliorée', 'Mélange de variétés'],
  'Comment le produit est-il conditionné ?': ['En sacs', 'En cageots', 'En régimes / vrac', 'En bidons'],
  'Le produit est-il récolté ou à récolter ?': ['Déjà récolté', 'Récolte la veille du dépôt', 'Récolte le jour du dépôt'],
  'Des engrais ou traitements chimiques ont-ils été utilisés ?': ['Aucun', 'Engrais organique uniquement', 'Traitements chimiques légers'],
  'Pouvez-vous fournir chaque semaine ?': ['Oui, chaque semaine', 'Toutes les deux semaines', 'Non, lot ponctuel'],
};

/** Motifs de litige prédéfinis. */
export const DISPUTE_REASONS = [
  'Poids inférieur à la pesée de Missolé',
  'Produit abîmé à la livraison',
  'Produit différent de la commande',
  'Livraison incomplète',
  'Retard important',
];

export const QUARTIERS_DOUALA = ['Bassa', 'Ndokoti', 'PK 14', 'Bonabéri', 'Akwa', 'Japoma', 'Logbessou', 'New-Bell'];
