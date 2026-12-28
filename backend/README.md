# API MARCHE.CM (NestJS + PostgreSQL)

Back end du **modèle intermédié** retenu après l'évaluation : producteur et transformateur ne se
connaissent pas, le **partenaire logistique** fait le lien physique depuis le **point de collecte de
Missolé**, et le paiement reste en **séquestre** jusqu'à la livraison prouvée par un **code de réception**.

## Les règles appliquées par l'API

| Règle | Où |
|---|---|
| Chacun ne voit que le **code public** de l'autre (`Producteur P-0412`, `Transformateur T-118`) : ni nom, ni numéro, ni adresse | `src/common/views.ts` |
| **Pas de messagerie libre** : contre-offre, quantité, photos, jour de collecte ou question **prédéfinie**, réponses **prédéfinies** | `src/exchanges` |
| Numéros, e-mails, liens et « WhatsApp » retirés des descriptions | `src/common/sanitize.ts` |
| Jours de collecte : **mardi et vendredi**, commande au plus tard **la veille à 18 h** (heure de Douala) | `src/common/schedule.ts` |
| Paiement Mobile Money → **séquestre** ; notification de l'agrégateur **signée HMAC-SHA256** | `src/orders` |
| Réception, **étiquette** `MIS-JJMM-NNN`, pesée, grade ; un lot conforme crée la **mission** | `src/collection` |
| Le transporteur part de Missolé, ne connaît pas le producteur, et valide la livraison avec le **code à 6 chiffres** du transformateur (5 essais) | `src/missions` |
| Clôture : versement au producteur (100 % du prix), au transporteur, commission à la plateforme (grand livre) | `src/core/core.module.ts` |
| Équipe MARCHE.CM : tableau de bord, attribution des missions, **arbitrage des litiges**, modération des échanges | `src/admin` |
| États de commande conformes au diagramme d'états-transitions (transition interdite = erreur 400) | `src/core/core.module.ts` |

## Lancer en local

```bash
cp .env.example .env            # puis adapter
npm ci
npm run build
npm run seed                    # produits, point de collecte de Missolé, comptes de démo
npm start                       # http://localhost:3000 — documentation interactive : /docs
```

Ou avec Docker : `docker compose up --build` puis `docker compose exec api node dist/seed/run-seed.js`.

### Comptes de démonstration (connexion par SMS, code renvoyé en démo)

| Rôle | Numéro | Code public |
|---|---|---|
| Producteur | 677123456 | P-0412 |
| Producteur | 655443322 | P-0437 |
| GIC | 699001122 | G-021 |
| Transformateur | 694556677 | T-118 |
| Transformateur | 698112233 | T-131 |
| Transporteur | 670102030 | L-07 |
| Transporteur | 691929394 | L-09 |
| Agent du point de collecte | 656565656 | A-01 |
| Équipe MARCHE.CM | 650000000 | OP-01 |

## Tests

```bash
npm test                                             # règles unitaires (jours de collecte, anti-contournement)
DATABASE_URL=postgres://…/marche_test npm run test:e2e   # parcours complet sur une vraie base PostgreSQL
```

Le test de bout en bout (`test/flow.e2e-spec.ts`) déroule tout le circuit : négociation structurée,
commande au prix négocié, paiement, dépôt à Missolé, contrôle, mission, mauvais puis bon code,
clôture et soldes, litige remboursé, webhook signé, Vente Flash, inscription.

## Points ouverts avant la mise en production

- Brancher un agrégateur Mobile Money réel (MTN MoMo / Orange Money) et un fournisseur SMS ; mettre `OTP_DEV_ECHO=false`.
- Remplacer `DB_SYNC=true` par des migrations TypeORM.
- Stockage des photos (pesée, lot) et retrait de leurs métadonnées.
- Contrats pré-récolte et préfinancement : présents dans l'application, pas encore dans l'API.
