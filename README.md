# MARCHE.CM — Application mobile (Flutter)

Plateforme de mise en relation entre **producteurs agricoles** et **transformateurs agroalimentaires** au Cameroun.
Projet DUT — IUT de Douala : NLOKA Victor Emmanuel, MANDENG Emmanuel James, NGUEMTCHUENG Manuella.

## Version 0.2 — modèle intermédié, pilote Missolé → Douala

Suite aux recommandations des évaluateurs, l'application est d'abord une **plateforme de mise en relation
intermédiée** : le **partenaire logistique** sépare le producteur du transformateur.

- **Anonymat** : chacun ne voit que le code de l'autre (`Producteur P-0412`, `Transformateur T-118`) et sa zone, jamais son nom, son numéro ni son adresse.
- **Plus de messagerie libre** : les échanges sont des demandes structurées (contre-offre, quantité, photos, jour de collecte, question prédéfinie) avec réponses prédéfinies, relayées par MARCHE.CM.
- **Point de collecte de Missolé I** : dépôts le mardi et le vendredi (7 h – 11 h), commande au plus tard la veille à 18 h, étiquette `MIS-JJMM-NNN`, pesée et contrôle par l'agent.
- **Transporteur partenaire** : il part toujours du point de collecte, ne connaît pas le producteur, et la livraison est prouvée par le **code de réception à 6 chiffres** du transformateur.
- **Espace « Équipe MARCHE.CM »** : pilotage du jour de collecte, attribution des missions, arbitrage des litiges, modération des échanges.

Le **back end** (NestJS + PostgreSQL) est dans [`backend/`](backend/README.md).

## Deux modes

| Mode | Comment | Données |
|---|---|---|
| Démonstration (par défaut) | `flutter run` | `lib/data/mock_data.dart`, aucun serveur nécessaire |
| Connecté à l'API | `flutter run --dart-define=API_URL=http://10.0.2.2:3000` (émulateur) ou l'adresse du serveur déployé | API NestJS : connexion par SMS, offres, échanges, commandes, collecte, missions, litiges |

Pour obtenir un **APK connecté** sans installer Flutter : onglet **Actions** du dépôt → *Flutter CI* → *Run workflow*,
saisir l'adresse de l'API. L'APK est publié dans la release `apk-api`. L'APK de démonstration est dans la release `apk-latest`.

## Lancer l'application

```bash
flutter create . --org cm.marche --project-name marche_cm --platforms=android,ios,web   # une seule fois : génère android/, ios/, web/
flutter pub get
flutter run            # sur un téléphone Android ou un émulateur
flutter run -d chrome  # dans le navigateur
```

Connexion de démo : n'importe quel numéro `6XXXXXXXX`, puis n'importe quel code à 6 chiffres.
Dans l'onglet **Plus**, la section *Démonstration* permet de passer d'un espace à l'autre sans se déconnecter.

## Ce que contient le front end

| Espace | Écrans |
|---|---|
| Accès | Démarrage, présentation, connexion par SMS (code à 6 chiffres), choix du profil, création du profil (RCCM/NIU pour les transformateurs) |
| Producteur / coopérative | Accueil (ventes, séquestre, tâches, demandes, prix, météo), mes offres, publication d'offre, Vente Flash à prix dégressif, demandes des transformateurs, contrats pré-récolte, préfinancement, portefeuille et retraits |
| Transformateur | Accueil (suivi, Ventes Flash, recommandations), marché avec recherche et filtres, fiche offre, commande et paiement Mobile Money en séquestre, Ventes Flash avec réservation 30 min, besoins publiés, abonnement Pro |
| Commandes | Liste, suivi en frise (12 états), contrôle qualité et QR code, confirmation de réception, notation, litige |
| Transporteur | Missions au départ de Missolé, producteur non communiqué, livraison validée par le code du transformateur, gains |
| Agent du point de collecte | Dépôts annoncés par jour de collecte, réception avec étiquette, pesée, grade, conformité, QR code, remise au transporteur, historique |
| Équipe MARCHE.CM | Pilotage du jour de collecte, circuit en cours, séquestre et commissions, attribution des missions, litiges, échanges relayés |
| Commun | Échanges structurés (pas de messagerie libre), notifications, bourse des prix, météo, mode hors ligne simulé, charte de confiance |

## Organisation du code

```
lib/
  main.dart, app.dart        point d'entrée, thème, localisation française
  core/                      thème, mise en forme (FCFA, dates), widgets et cartes réutilisables
  data/                      modèles, données de démo, état de l'application (AppState)
  features/
    auth/                    démarrage, présentation, téléphone + code, rôle, profil
    shell/                   barre de navigation adaptée au rôle
    producer/                espace producteur
    buyer/                   espace transformateur
    orders/                  suivi de commande, litige
    exchanges/               échanges structurés (contre-offres, questions prédéfinies)
    operator/                espace de l'équipe MARCHE.CM
    common/                  profil, portefeuille, prix, contrats, notifications
    logistics/               transporteur et agent terrain
test/                        tests unitaires (prix Flash, séquestre, mise en relation, masquage) et tests d'écrans
```

Aucune dépendance externe en dehors du SDK Flutter : l'état est géré avec `ChangeNotifier` + `InheritedNotifier`.

## Intégration continue

À chaque push, GitHub Actions analyse le code, lance les tests et construit la version web et l'APK Android
(onglet **Actions** du dépôt, section *Artifacts*).
