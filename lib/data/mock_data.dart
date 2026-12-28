import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import 'models.dart';

/// Données de démonstration du projet pilote Missolé → Douala.
/// Toutes les personnes et entreprises ci-dessous sont fictives.
class Catalog {
  Catalog._();

  static const huile = Product(id: 'huile', name: 'Huile de palme brute', category: 'Palmier à huile', unit: 'litre', emoji: '🫙');
  static const palme = Product(id: 'palme', name: 'Régimes de noix de palme', category: 'Palmier à huile', unit: 'régime', emoji: '🌴', perishable: true);
  static const manioc = Product(id: 'manioc', name: 'Manioc frais', category: 'Tubercules', unit: 'kg', emoji: '🥔', perishable: true);
  static const macabo = Product(id: 'macabo', name: 'Macabo', category: 'Tubercules', unit: 'kg', emoji: '🍠', perishable: true);
  static const plantain = Product(id: 'plantain', name: 'Plantain', category: 'Fruits', unit: 'régime', emoji: '🍌', perishable: true);
  static const ananas = Product(id: 'ananas', name: 'Ananas', category: 'Fruits', unit: 'pièce', emoji: '🍍', perishable: true);
  static const piment = Product(id: 'piment', name: 'Piment', category: 'Légumes', unit: 'kg', emoji: '🌶️', perishable: true);
  static const gombo = Product(id: 'gombo', name: 'Gombo', category: 'Légumes', unit: 'kg', emoji: '🫛', perishable: true);
  static const mais = Product(id: 'mais', name: 'Maïs frais', category: 'Céréales', unit: 'kg', emoji: '🌽', perishable: true);
  static const cacao = Product(id: 'cacao', name: 'Fèves de cacao', category: 'Cultures de rente', unit: 'kg', emoji: '🍫');

  static const all = [huile, palme, manioc, macabo, plantain, ananas, piment, gombo, mais, cacao];

  static List<String> get categories => {for (final p in all) p.category}.toList();

  static const regions = [
    'Adamaoua', 'Centre', 'Est', 'Extrême-Nord', 'Littoral',
    'Nord', 'Nord-Ouest', 'Ouest', 'Sud', 'Sud-Ouest',
  ];

  /// Villages couverts par le point de collecte pilote.
  static const villages = ['Missolé I', 'Missolé II', 'Dibamba'];

  /// Quartiers de livraison à Douala.
  static const quartiers = ['Bassa', 'Ndokoti', 'PK 14', 'Bonabéri', 'Akwa', 'Japoma', 'Logbessou', 'New-Bell'];

  /// Pour l'instant, un seul point de collecte : Missolé.
  static const collectionPoints = [CollectionSchedule.point];
}

class MockData {
  MockData(this.now) {
    _build();
  }

  final DateTime now;

  // Personnes (fictives)
  late final AppUser producteur;
  late final AppUser cooperative;
  late final AppUser producteur2;
  late final AppUser producteur3;
  late final AppUser transformateur;
  late final AppUser transformateur2;
  late final AppUser transformateur3;
  late final AppUser transformateur4;
  late final AppUser transporteur;
  late final AppUser transporteur2;
  late final AppUser agent;
  late final AppUser operateur;

  late final List<Offer> offers;
  late final List<FlashLot> flashLots;
  late final List<Demand> demands;
  late final List<Order> orders;
  late final List<TradeRequest> requests;
  late final Map<Role, List<AppNotification>> notifications;
  late final List<PreHarvestContract> contracts;
  late final Map<Role, List<WalletTx>> wallet;
  late final List<Mission> missions;
  late final List<MarketPrice> prices;
  late final List<WeatherDay> weather;
  late final List<Prefinancing> prefinancing;

  List<AppUser> get transporters => [transporteur, transporteur2];

  DateTime _ago({int days = 0, int hours = 0, int minutes = 0}) =>
      now.subtract(Duration(days: days, hours: hours, minutes: minutes));
  DateTime _in({int days = 0, int hours = 0}) => now.add(Duration(days: days, hours: hours));

  void _build() {
    const pt = CollectionSchedule.point;
    const km = CollectionSchedule.distanceKm;
    final days = CollectionSchedule.nextDays(now);
    final next = days.first;
    final after = days[1];
    // Dernier jour de collecte passé (pour l'historique).
    var last = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 1));
    while (!CollectionSchedule.weekdays.contains(last.weekday)) {
      last = last.subtract(const Duration(days: 1));
    }

    producteur = AppUser(id: 'u1', code: 'P-0412', name: 'Emmanuel Ngando', phone: '677123456', role: Role.producteur, city: 'Missolé I', region: 'Littoral', verified: true, rating: 4.7, reviews: 23, trustScore: 0.92);
    cooperative = AppUser(id: 'u2', code: 'G-021', name: 'GIC Les Palmeraies de la Dibamba', company: 'GIC Les Palmeraies de la Dibamba', phone: '699001122', role: Role.cooperative, city: 'Dibamba', region: 'Littoral', verified: true, rating: 4.8, reviews: 41, trustScore: 0.95, members: 36);
    producteur2 = AppUser(id: 'u3', code: 'P-0437', name: 'Marie-Claire Ebongue', phone: '655443322', role: Role.producteur, city: 'Missolé II', region: 'Littoral', verified: true, rating: 4.5, reviews: 12, trustScore: 0.88);
    producteur3 = AppUser(id: 'u4', code: 'P-0451', name: 'Joseph Mbappe Ekwa', phone: '690778899', role: Role.producteur, city: 'Missolé I', region: 'Littoral', verified: false, rating: 4.2, reviews: 5, trustScore: 0.74);
    transformateur = AppUser(id: 'u6', code: 'T-118', name: 'Paul Ekwalla', company: 'Saveurs du Littoral SARL', phone: '694556677', role: Role.transformateur, city: 'Douala', quartier: 'Bassa', region: 'Littoral', verified: true, rating: 4.6, reviews: 18, trustScore: 0.9);
    transformateur2 = AppUser(id: 'u7', code: 'T-124', name: 'Mireille Tchami', company: 'Savonnerie de Ndokoti', phone: '675889900', role: Role.transformateur, city: 'Douala', quartier: 'Ndokoti', region: 'Littoral', verified: true, rating: 4.4, reviews: 9, trustScore: 0.86);
    transformateur3 = AppUser(id: 'u8', code: 'T-131', name: 'Hervé Nkoulou', company: 'Gari Express', phone: '698112233', role: Role.transformateur, city: 'Douala', quartier: 'PK 14', region: 'Littoral', verified: true, rating: 4.1, reviews: 7, trustScore: 0.8);
    transformateur4 = AppUser(id: 'u12', code: 'T-140', name: 'Brice Kotto', company: 'Chips Mboa', phone: '696223344', role: Role.transformateur, city: 'Douala', quartier: 'Bonabéri', region: 'Littoral', verified: true, rating: 4.3, reviews: 4, trustScore: 0.82);
    transporteur = AppUser(id: 'u9', code: 'L-07', name: 'Samuel Ndzana', company: 'Ndzana Transport (pick-up)', phone: '670102030', role: Role.transporteur, city: 'Douala', region: 'Littoral', verified: true, rating: 4.8, reviews: 40, trustScore: 0.93);
    transporteur2 = AppUser(id: 'u10', code: 'L-09', name: 'Ibrahim Moussa', company: 'Moussa Tricycles', phone: '691929394', role: Role.transporteur, city: 'Douala', region: 'Littoral', verified: true, rating: 4.5, reviews: 15);
    agent = AppUser(id: 'u11', code: 'A-01', name: 'Lucie Ngo Bassong', phone: '656565656', role: Role.agent, city: 'Missolé I', region: 'Littoral', verified: true);
    operateur = AppUser(id: 'u13', code: 'OP-1', name: 'Équipe MARCHE.CM', company: 'MARCHE.CM — supervision', phone: '650000000', role: Role.operateur, city: 'Douala', region: 'Littoral', verified: true);

    offers = [
      Offer(id: 'of1', product: Catalog.manioc, producer: producteur, quantity: 1500, unitPrice: 130, availableFrom: next, grade: Grade.a, city: 'Missolé I', distanceKm: km, collectionPoint: pt, description: 'Manioc doux, arraché la veille du dépôt. En sacs de 50 kg.', minOrder: 100, views: 87, createdAt: _ago(hours: 5)),
      Offer(id: 'of2', product: Catalog.huile, producer: cooperative, quantity: 2400, unitPrice: 1050, availableFrom: next, grade: Grade.a, city: 'Dibamba', distanceKm: km, collectionPoint: pt, description: 'Vente groupée de 36 membres. Huile rouge pressée artisanalement, filtrée, en bidons de 20 litres.', groupSale: true, minOrder: 100, views: 203, createdAt: _ago(days: 1)),
      Offer(id: 'of3', product: Catalog.palme, producer: cooperative, quantity: 600, unitPrice: 1800, availableFrom: after, grade: Grade.b, city: 'Dibamba', distanceKm: km, collectionPoint: pt, description: 'Régimes de variété tenera, coupés le matin du dépôt.', groupSale: true, minOrder: 50, views: 64, createdAt: _ago(days: 2)),
      Offer(id: 'of4', product: Catalog.plantain, producer: producteur2, quantity: 250, unitPrice: 3200, availableFrom: next, grade: Grade.a, city: 'Missolé II', distanceKm: km, collectionPoint: pt, description: 'Régimes « big ebanga », 30 à 40 doigts, verts.', minOrder: 20, views: 31, createdAt: _ago(hours: 20)),
      Offer(id: 'of5', product: Catalog.cacao, producer: producteur3, quantity: 800, unitPrice: 2100, availableFrom: after, grade: Grade.b, city: 'Missolé I', distanceKm: km, collectionPoint: pt, description: 'Fèves fermentées 6 jours et séchées au soleil.', minOrder: 100, views: 42, createdAt: _ago(days: 3)),
      Offer(id: 'of6', product: Catalog.macabo, producer: producteur, quantity: 600, unitPrice: 280, availableFrom: next, grade: Grade.a, city: 'Missolé I', distanceKm: km, collectionPoint: pt, description: 'Macabo blanc, calibre moyen.', minOrder: 50, views: 22, createdAt: _ago(days: 1, hours: 3)),
      Offer(id: 'of7', product: Catalog.piment, producer: producteur2, quantity: 150, unitPrice: 900, availableFrom: next, grade: Grade.b, city: 'Missolé II', distanceKm: km, collectionPoint: pt, description: 'Piment rouge « Penja », en sacs de 25 kg.', minOrder: 25, views: 18, createdAt: _ago(days: 2, hours: 8)),
      Offer(id: 'of8', product: Catalog.gombo, producer: producteur3, quantity: 120, unitPrice: 600, availableFrom: next, grade: Grade.b, city: 'Missolé I', distanceKm: km, collectionPoint: pt, minOrder: 20, views: 9, createdAt: _ago(days: 2)),
      Offer(id: 'of9', product: Catalog.ananas, producer: producteur, quantity: 300, unitPrice: 350, availableFrom: after, grade: Grade.b, city: 'Missolé I', distanceKm: km, collectionPoint: pt, status: OfferStatus.reservee, views: 40, createdAt: _ago(days: 3)),
    ];

    flashLots = [
      FlashLot(id: 'fl1', product: Catalog.plantain, producer: producteur2, quantity: 40, initialPrice: 2800, floorPrice: 1500, start: _ago(hours: 13), end: _in(hours: 35), condition: 'Régimes bien mûrs, idéal pour chips et farine de plantain.', city: 'Missolé II', distanceKm: km, watchers: 14),
      FlashLot(id: 'fl2', product: Catalog.ananas, producer: producteur, quantity: 200, initialPrice: 300, floorPrice: 150, start: _ago(hours: 30), end: _in(hours: 18), condition: 'Ananas très mûrs, pour jus et confitures.', city: 'Missolé I', distanceKm: km, watchers: 9),
      FlashLot(id: 'fl3', product: Catalog.palme, producer: cooperative, quantity: 80, initialPrice: 1600, floorPrice: 900, start: _ago(hours: 2), end: _in(hours: 46), condition: 'Régimes coupés depuis 3 jours : à presser rapidement.', city: 'Dibamba', distanceKm: km, watchers: 4),
    ];

    demands = [
      Demand(id: 'dm1', product: Catalog.manioc, buyer: transformateur3, quantity: 2000, maxPrice: 140, deadline: _in(days: 6), region: 'Littoral', grade: Grade.a, recurring: true, responses: 3, createdAt: _ago(hours: 9)),
      Demand(id: 'dm2', product: Catalog.huile, buyer: transformateur2, quantity: 1500, maxPrice: 1100, deadline: _in(days: 12), region: 'Littoral', recurring: true, responses: 2, createdAt: _ago(days: 1)),
      Demand(id: 'dm3', product: Catalog.plantain, buyer: transformateur4, quantity: 120, maxPrice: 3300, deadline: _in(days: 4), region: 'Littoral', responses: 1, createdAt: _ago(days: 2)),
      Demand(id: 'dm4', product: Catalog.piment, buyer: transformateur, quantity: 200, maxPrice: 1000, deadline: _in(days: 9), region: 'Littoral', responses: 1, createdAt: _ago(hours: 30)),
      Demand(id: 'dm5', product: Catalog.macabo, buyer: transformateur, quantity: 300, maxPrice: 300, deadline: _in(days: 8), region: 'Littoral', responses: 0, createdAt: _ago(hours: 4)),
    ];

    Order order(String id, Product p, AppUser buyer, AppUser seller, double q, int price, List<(OrderStatus, int)> steps, DateTime day,
        {MobileMoney pay = MobileMoney.mtn, bool flash = false, AppUser? truck, int fee = 0, Grade? grade, double? kg, int? rating, String? lot, required String code}) {
      final o = Order(
        id: id, product: p, buyer: buyer, producer: seller, quantity: q, unitPrice: price,
        collectionPoint: pt, deliveryCity: 'Douala', payment: pay,
        isFlash: flash, commissionRate: flash ? 0.05 : 0.03, transporter: truck, deliveryFee: fee,
        grade: grade, weighedKg: kg, qrCode: grade == null ? null : 'MCM-$id-${p.id}'.toUpperCase(),
        buyerRating: rating, createdAt: _ago(hours: steps.first.$2),
        collectionDay: day, deliveryAddress: '${buyer.displayName} — ${buyer.quartier}, Douala',
        lotNumber: lot, deliveryCode: code,
      );
      for (final (s, hoursAgo) in steps) {
        o.history.add(StatusEvent(s, _ago(hours: hoursAgo)));
      }
      return o;
    }

    String lotOf(DateTime d, int n) => 'MIS-${d.day.toString().padLeft(2, '0')}${d.month.toString().padLeft(2, '0')}-${n.toString().padLeft(3, '0')}';

    orders = [
      // En livraison aujourd'hui (dernier jour de collecte).
      order('c1042', Catalog.manioc, transformateur3, producteur, 800, 130, [(OrderStatus.payeeSequestre, 30), (OrderStatus.enPreparation, 26), (OrderStatus.auPointCollecte, 6), (OrderStatus.controleeConforme, 5), (OrderStatus.enLivraison, 2)], last, truck: transporteur, fee: 9500, grade: Grade.a, kg: 796, lot: lotOf(last, 14), code: '482913'),
      // Payée, à confirmer par le producteur.
      order('c1043', Catalog.plantain, transformateur4, producteur, 60, 3150, [(OrderStatus.payeeSequestre, 3)], next, pay: MobileMoney.orange, fee: 5500, code: '305871'),
      // Clôturée.
      order('c1038', Catalog.piment, transformateur, producteur, 100, 900, [(OrderStatus.payeeSequestre, 120), (OrderStatus.enPreparation, 110), (OrderStatus.auPointCollecte, 96), (OrderStatus.controleeConforme, 95), (OrderStatus.enLivraison, 92), (OrderStatus.livree, 88), (OrderStatus.cloturee, 70)], last.subtract(const Duration(days: 4)), truck: transporteur2, fee: 5000, grade: Grade.b, kg: 101, rating: 5, lot: lotOf(last.subtract(const Duration(days: 4)), 3), code: '118204'),
      // Confirmée, à déposer au prochain jour de collecte.
      order('c1040', Catalog.huile, transformateur2, cooperative, 400, 1050, [(OrderStatus.payeeSequestre, 50), (OrderStatus.enPreparation, 40)], next, fee: 6500, code: '772610'),
      // Litige.
      order('c1036', Catalog.manioc, transformateur, producteur3, 300, 125, [(OrderStatus.payeeSequestre, 200), (OrderStatus.enPreparation, 190), (OrderStatus.auPointCollecte, 170), (OrderStatus.controleeConforme, 169), (OrderStatus.enLivraison, 166), (OrderStatus.livree, 162), (OrderStatus.enLitige, 148)], last.subtract(const Duration(days: 7)), truck: transporteur2, fee: 6000, grade: Grade.b, kg: 280, lot: lotOf(last.subtract(const Duration(days: 7)), 8), code: '640359'),
      // Livrée, réception à confirmer.
      order('c1041', Catalog.ananas, transformateur, producteur, 150, 260, [(OrderStatus.payeeSequestre, 20), (OrderStatus.enPreparation, 16), (OrderStatus.auPointCollecte, 6), (OrderStatus.controleeConforme, 5), (OrderStatus.enLivraison, 3), (OrderStatus.livree, 1)], last, flash: true, truck: transporteur2, fee: 5000, grade: Grade.b, kg: 148, lot: lotOf(last, 15), code: '927418'),
      // Déposée au point de collecte, à contrôler.
      order('c1044', Catalog.macabo, transformateur, producteur2, 200, 270, [(OrderStatus.payeeSequestre, 40), (OrderStatus.enPreparation, 30), (OrderStatus.auPointCollecte, 1)], last, fee: 5500, lot: lotOf(last, 16), code: '553102'),
    ];
    orders[4].disputeReason = 'Environ 20 kg de manioc abîmé à la livraison (photos jointes).';

    requests = [
      TradeRequest(id: 'rq1', kind: RequestKind.prix, offer: offers[0], buyer: transformateur3, price: 120, createdAt: _ago(minutes: 50)),
      TradeRequest(id: 'rq2', kind: RequestKind.question, offer: offers[0], buyer: transformateur, question: 'Le produit est-il récolté ou à récolter ?', createdAt: _ago(hours: 3)),
      TradeRequest(id: 'rq3', kind: RequestKind.prix, offer: offers[3], buyer: transformateur, price: 3000, status: RequestStatus.contreProposee, counterPrice: 3100, createdAt: _ago(hours: 6), answeredAt: _ago(hours: 5)),
      TradeRequest(id: 'rq4', kind: RequestKind.photos, offer: offers[1], buyer: transformateur, status: RequestStatus.repondue, answer: '3 photos du lot ajoutées par le vendeur', createdAt: _ago(days: 1), answeredAt: _ago(hours: 20)),
      TradeRequest(id: 'rq5', kind: RequestKind.quantite, offer: offers[5], buyer: transformateur, quantity: 300, createdAt: _ago(hours: 2)),
    ];

    notifications = {
      Role.producteur: [
        AppNotification(title: 'Nouvelle commande payée', body: 'Le transformateur T-140 a payé 60 régimes de plantain. Dépôt : ${dayLabel(next)}.', at: _ago(hours: 3), icon: Icons.lock, color: AppColors.blue),
        AppNotification(title: 'Contre-offre reçue', body: 'Le transformateur T-131 propose 120 F/kg pour votre manioc.', at: _ago(minutes: 50), icon: Icons.price_change_outlined, color: AppColors.flash),
        AppNotification(title: 'Jour de collecte', body: 'Prochain dépôt à Missolé : ${dayLabel(next)}, ${CollectionSchedule.depositHours}.', at: _ago(hours: 9), icon: Icons.warehouse),
        AppNotification(title: 'Versement reçu', body: '90 000 FCFA versés sur votre compte MTN pour la commande #C1038.', at: _ago(days: 3), icon: Icons.payments, read: true),
      ],
      Role.transformateur: [
        AppNotification(title: 'Livrée', body: 'Commande #C1041 livrée. Confirmez la réception ou signalez un problème sous 24 h.', at: _ago(hours: 1), icon: Icons.inventory, color: AppColors.blue),
        AppNotification(title: 'Contre-proposition', body: 'Le producteur P-0437 propose 3 100 F le régime de plantain.', at: _ago(hours: 5), icon: Icons.price_change_outlined, color: AppColors.flash),
        AppNotification(title: 'Vente Flash à Missolé', body: 'Ananas très mûrs à -25 %, livrés à Douala.', at: _ago(hours: 6), icon: Icons.bolt, color: AppColors.flash),
        AppNotification(title: 'Commandez avant 18 h', body: 'Les commandes pour ${dayLabel(next)} ferment la veille à 18 h.', at: _ago(hours: 8), icon: Icons.schedule, read: true),
      ],
      Role.transporteur: [
        AppNotification(title: 'Nouvelle mission', body: 'Missolé – Douala (Bassa), 200 kg, 5 500 FCFA.', at: _ago(hours: 1), icon: Icons.route, color: AppColors.flash),
      ],
      Role.agent: [
        AppNotification(title: 'Dépôts attendus', body: '${dayLabel(next)} : 2 lots annoncés.', at: _ago(hours: 2), icon: Icons.warehouse),
      ],
      Role.operateur: [
        AppNotification(title: 'Litige ouvert', body: 'Commande #C1036 : manioc abîmé signalé par T-118.', at: _ago(hours: 6), icon: Icons.gavel, color: AppColors.red),
        AppNotification(title: 'Mission à attribuer', body: 'Lot ${lotOf(last, 16)} (macabo) attend un transporteur.', at: _ago(hours: 1), icon: Icons.local_shipping, color: AppColors.flash),
      ],
    };
    notifications[Role.cooperative] = notifications[Role.producteur]!;

    contracts = [
      PreHarvestContract(id: 'ct1', product: Catalog.manioc, buyer: transformateur3, producer: producteur, quantity: 5000, fixedPrice: 125, harvestDate: _in(days: 75), depositRate: 0.2, status: ContractStatus.signe),
      PreHarvestContract(id: 'ct2', product: Catalog.huile, buyer: transformateur2, producer: producteur, quantity: 1000, fixedPrice: 1000, harvestDate: _in(days: 110), depositRate: 0.15),
    ];

    wallet = {
      Role.producteur: [
        WalletTx(kind: TxKind.sequestre, label: 'Commande #C1043 — plantain', amount: 189000, at: _ago(hours: 3)),
        WalletTx(kind: TxKind.sequestre, label: 'Commande #C1042 — manioc', amount: 104000, at: _ago(hours: 30)),
        WalletTx(kind: TxKind.versement, label: 'Commande #C1038 — piment', amount: 90000, at: _ago(days: 3)),
        WalletTx(kind: TxKind.acompte, label: 'Contrat pré-récolte manioc', amount: 125000, at: _ago(days: 9)),
        WalletTx(kind: TxKind.retrait, label: 'Retrait vers MTN MoMo', amount: -150000, at: _ago(days: 10)),
      ],
      Role.transformateur: [
        WalletTx(kind: TxKind.paiement, label: 'Commande #C1044 — macabo', amount: -61120, at: _ago(hours: 40)),
        WalletTx(kind: TxKind.paiement, label: 'Commande #C1041 — ananas (Flash)', amount: -45950, at: _ago(hours: 20)),
        WalletTx(kind: TxKind.paiement, label: 'Abonnement Pro — décembre', amount: -15000, at: _ago(days: 17)),
      ],
      Role.transporteur: [
        WalletTx(kind: TxKind.versement, label: 'Mission Missolé – Bassa', amount: 5000, at: _ago(days: 3)),
      ],
      Role.agent: [],
      Role.operateur: [],
    };
    wallet[Role.cooperative] = wallet[Role.producteur]!;

    String drop(Order o) => o.deliveryAddress ?? 'Douala';
    missions = [
      Mission(id: 'ms1', order: orders[0], pickup: CollectionSchedule.shortPoint, dropoff: drop(orders[0]), distanceKm: 32, fee: 9500, when: _ago(hours: 2), status: MissionStatus.enCours),
      Mission(id: 'ms2', order: orders[5], pickup: CollectionSchedule.shortPoint, dropoff: drop(orders[5]), distanceKm: 30, fee: 5000, when: _ago(hours: 3), status: MissionStatus.terminee),
      Mission(id: 'ms3', order: orders[2], pickup: CollectionSchedule.shortPoint, dropoff: drop(orders[2]), distanceKm: 30, fee: 5000, when: _ago(days: 4), status: MissionStatus.terminee),
    ];
    for (final m in missions) {
      m.order.transporter ??= transporteur;
    }

    prices = [
      const MarketPrice(product: Catalog.manioc, market: 'Douala (Sandaga)', price: 140, trend: 4.0, history: [120, 125, 125, 130, 130, 135, 135, 140]),
      const MarketPrice(product: Catalog.huile, market: 'Douala (Mboppi)', price: 1150, trend: 2.5, history: [1050, 1060, 1080, 1090, 1100, 1120, 1120, 1150]),
      const MarketPrice(product: Catalog.palme, market: 'Douala (Sandaga)', price: 2000, trend: -1.5, history: [2100, 2100, 2050, 2050, 2000, 2050, 2030, 2000]),
      const MarketPrice(product: Catalog.plantain, market: 'Douala (Mboppi)', price: 3500, trend: -4.0, history: [3900, 3800, 3800, 3700, 3650, 3600, 3650, 3500]),
      const MarketPrice(product: Catalog.macabo, market: 'Douala (New-Deido)', price: 300, trend: 1.0, history: [280, 285, 290, 290, 295, 295, 297, 300]),
      const MarketPrice(product: Catalog.piment, market: 'Douala (Sandaga)', price: 1000, trend: 6.0, history: [850, 870, 880, 900, 920, 940, 950, 1000]),
      const MarketPrice(product: Catalog.cacao, market: 'Douala (port)', price: 2150, trend: 1.4, history: [1980, 2000, 2050, 2080, 2100, 2090, 2120, 2150]),
      const MarketPrice(product: Catalog.ananas, market: 'Douala (Mboppi)', price: 400, trend: 0.0, history: [400, 380, 400, 400, 420, 400, 400, 400]),
    ];

    weather = const [
      WeatherDay("Aujourd'hui", Icons.wb_sunny, 32, 23, 0),
      WeatherDay('Demain', Icons.wb_cloudy, 31, 23, 2),
      WeatherDay('J+2', Icons.wb_sunny, 32, 24, 0),
      WeatherDay('J+3', Icons.grain, 30, 23, 6),
      WeatherDay('J+4', Icons.wb_sunny, 32, 23, 0),
    ];

    prefinancing = [
      Prefinancing(partner: 'Microfinance partenaire (démo)', amount: 250000, months: 6, rate: 0.015, status: 'Pré-éligible'),
    ];
  }
}
