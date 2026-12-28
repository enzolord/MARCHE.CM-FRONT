import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';
import 'api_client.dart';
import 'api_mapper.dart';
import 'mock_data.dart';
import 'models.dart';

/// État global de l'application (démo hors ligne).
///
/// Chaque méthode correspond à un point d'API prévu dans l'étude
/// (POST /offres, POST /commandes, …) : il suffira de remplacer le corps
/// des méthodes par des appels HTTP.
class AppState extends ChangeNotifier {
  AppState({DateTime? now, this.api}) : data = MockData(now ?? DateTime.now()) {
    mapper = ApiMapper(() => me);
    offers = data.offers;
    flashLots = data.flashLots;
    demands = data.demands;
    orders = data.orders;
    requests = data.requests;
    contracts = data.contracts;
    missions = data.missions;
    if (api != null) {
      // Mode connecté : les données viennent de l'API, pas de la démo.
      for (final l in <List<Object>>[offers, flashLots, demands, orders, requests, missions, contracts]) {
        l.clear();
      }
      data.wallet.clear();
      data.notifications.clear();
    }
  }

  // ---------------------------------------------------------------- Mode connecté (API)

  /// Client de l'API NestJS ; null = mode démonstration hors ligne.
  final ApiClient? api;
  late final ApiMapper mapper;
  bool get connected => api != null;

  /// En démo serveur, le code SMS est renvoyé par l'API et affiché.
  String? devCode;
  bool loading = false;

  /// Affichage des erreurs et confirmations (branché sur le ScaffoldMessenger).
  void Function(String message)? onMessage;

  int? _remoteEscrow;
  int? _remoteCommissions;
  List<AppUser> _remoteTransporters = [];

  void _report(Object e) {
    onMessage?.call(e is ApiException ? e.message : 'Erreur inattendue : $e');
  }

  /// Appelle l'API puis recharge les données. Retourne la réponse, ou null en cas d'erreur.
  Future<dynamic> _remote(Future<dynamic> Function(ApiClient a) call, {String? success}) async {
    try {
      final res = await call(api!);
      await refresh();
      if (success != null) onMessage?.call(success);
      return res;
    } catch (e) {
      _report(e);
      return null;
    }
  }

  List<Map> _list(Object? json) => (json as List? ?? const []).cast<Map>();

  /// Recharge tout ce dont l'espace du rôle connecté a besoin.
  Future<void> refresh() async {
    final a = api;
    if (a == null || me == null || a.token == null) return;
    loading = true;
    notifyListeners();
    try {
      final r = role;
      final notifs = await a.get('/notifications');
      data.notifications[r] = [for (final n in _list(notifs)) mapper.notification(n)];
      final wallet = await a.get('/portefeuille') as Map;
      data.wallet[r] = [for (final e in _list(wallet['entries'])) mapper.walletTx(e)];
      if (r.sells || r == Role.transformateur) {
        final all = await a.get('/offres');
        final next = [for (final o in _list(all)) mapper.offer(o, offers)];
        if (r.sells) {
          final mine = await a.get('/offres?mine=true');
          for (final o in _list(mine)) {
            final x = mapper.offer(o, offers);
            if (!next.contains(x)) next.add(x);
          }
        }
        offers
          ..clear()
          ..addAll(next);
        final reqs = [for (final q in _list(await a.get('/echanges'))) mapper.request(q, requests, offers)];
        requests
          ..clear()
          ..addAll(reqs);
        final ds = [for (final d in _list(await a.get('/demandes'))) mapper.demand(d)];
        demands
          ..clear()
          ..addAll(ds);
        final fl = [for (final f in _list(await a.get('/flash'))) mapper.flash(f)];
        flashLots
          ..clear()
          ..addAll(fl);
        final os = [for (final o in _list(await a.get('/commandes'))) mapper.order(o, orders)];
        orders
          ..clear()
          ..addAll(os);
      }
      if (r == Role.agent || r == Role.operateur) {
        final dep = await a.get('/collecte/depots') as Map;
        final os = <Order>[];
        for (final key in ['expected', 'present', 'toHandOver']) {
          for (final o in _list(dep[key])) {
            final x = mapper.order(o, orders);
            if (!os.contains(x)) os.add(x);
          }
        }
        if (r == Role.operateur) {
          for (final o in _list(await a.get('/admin/litiges'))) {
            final x = mapper.order(o, orders);
            if (!os.contains(x)) os.add(x);
          }
        }
        orders
          ..clear()
          ..addAll(os);
      }
      if (r == Role.transporteur || r == Role.operateur) {
        final list = await a.get(r == Role.operateur ? '/admin/missions' : '/missions');
        final ms = [for (final m in _list(list)) mapper.mission(m, missions, orders)];
        missions
          ..clear()
          ..addAll(ms);
      }
      if (r == Role.operateur) {
        final dash = await a.get('/admin/tableau-de-bord') as Map;
        _remoteEscrow = ApiMapper.i(dash['escrow']);
        _remoteCommissions = ApiMapper.i(dash['commissions']);
        _remoteTransporters = [for (final t in _list(dash['transporters'])) mapper.staff(t)];
        final reqs = [for (final q in _list(await a.get('/admin/echanges'))) mapper.request(q, requests, offers)];
        requests
          ..clear()
          ..addAll(reqs);
      }
    } catch (e) {
      _report(e);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  final MockData data;
  final _random = Random(7);

  // Session
  AppUser? me;
  String pendingPhone = '';
  bool offline = false;
  bool proSubscriber = false;
  bool onboardingSeen = false;

  late List<Offer> offers;
  late List<FlashLot> flashLots;
  late List<Demand> demands;
  late List<Order> orders;
  late List<TradeRequest> requests;
  late List<PreHarvestContract> contracts;
  late List<Mission> missions;

  List<MarketPrice> get prices => data.prices;
  List<WeatherDay> get weather => data.weather;
  List<Prefinancing> get prefinancing => data.prefinancing;

  Role get role => me?.role ?? Role.producteur;
  bool get isSeller => role.sells;

  // ---------------------------------------------------------------- Auth

  /// POST /auth/otp
  void requestOtp(String phone) {
    pendingPhone = phone.replaceAll(RegExp(r'\D'), '');
    devCode = null;
    notifyListeners();
    final a = api;
    if (a != null) {
      a.post('/auth/otp', {'phone': pendingPhone}).then((r) {
        devCode = (r as Map)['devCode'] as String?;
        notifyListeners();
      }).catchError((Object e) {
        _report(e);
      });
    }
  }

  /// Vérifie le code. En mode connecté, un compte déjà complet va directement
  /// à son espace ; sinon on passe par le choix du profil.
  Future<VerifyResult> verify(String code) async {
    final a = api;
    if (a == null) return verifyOtp(code) ? VerifyResult.needsProfile : VerifyResult.invalid;
    try {
      final res = await a.post('/auth/verifier', {'phone': pendingPhone, 'code': code}) as Map;
      a.token = res['token'] as String;
      final user = res['user'] as Map;
      me = mapper.meUser(user);
      if (user['profileComplete'] == true) {
        await refresh();
        return VerifyResult.ready;
      }
      return VerifyResult.needsProfile;
    } catch (e) {
      _report(e);
      return VerifyResult.invalid;
    }
  }

  /// POST /auth/verify — en démo, tout code à 6 chiffres est accepté.
  bool verifyOtp(String code) => RegExp(r'^\d{6}$').hasMatch(code);

  /// Choix du rôle : on reprend le personnage de démo correspondant.
  void chooseRole(Role role) {
    if (api != null && me != null) {
      me!.role = role;
      notifyListeners();
      return;
    }
    me = personaFor(role);
    if (pendingPhone.isNotEmpty) me!.phone = pendingPhone;
    notifyListeners();
  }

  AppUser personaFor(Role role) => switch (role) {
        Role.producteur => data.producteur,
        Role.cooperative => data.cooperative,
        Role.transformateur => data.transformateur,
        Role.transporteur => data.transporteur,
        Role.agent => data.agent,
        Role.operateur => data.operateur,
      };

  /// PUT /utilisateurs/moi
  Future<bool> updateProfile({required String name, required String city, required String region, String? company, String? quartier}) async {
    final u = me;
    if (u == null) return false;
    final a = api;
    if (a != null) {
      try {
        final res = await a.put('/moi', {
          'role': u.role.name,
          'name': name,
          'company': company == null || company.trim().isEmpty ? null : company.trim(),
          'city': city,
          'region': region,
          'quartier': u.role == Role.transformateur ? quartier : null,
        });
        me = mapper.meUser(res as Map);
        await refresh();
        return true;
      } catch (e) {
        _report(e);
        return false;
      }
    }
    if (quartier != null) u.quartier = quartier;
    u
      ..name = name
      ..city = city
      ..region = region;
    if (company != null && company.trim().isNotEmpty) u.company = company.trim();
    notifyListeners();
    return true;
  }

  /// Démo : passer d'un espace à l'autre sans se déconnecter.
  void switchRole(Role role) {
    me = personaFor(role);
    notifyListeners();
  }

  /// Déconnexion. Le personnage de démo est gardé en mémoire pour éviter
  /// que les écrans encore affichés pendant la transition ne le perdent ;
  /// il est remplacé au prochain choix de rôle.
  void logout() {
    api?.token = null;
    pendingPhone = '';
    offline = false;
  }

  void setOffline(bool value) {
    offline = value;
    notifyListeners();
  }

  void subscribePro(MobileMoney via) {
    proSubscriber = true;
    _wallet.insert(0, WalletTx(kind: TxKind.paiement, label: 'Abonnement Pro (${via.label})', amount: -15000, at: DateTime.now()));
    _notify('Abonnement Pro activé', 'Commission réduite à 2 % et alertes prioritaires.', Icons.workspace_premium);
    notifyListeners();
  }

  // ---------------------------------------------------------------- Vues filtrées

  List<Offer> get myOffers => offers.where((o) => o.producer == me).toList();
  List<FlashLot> get myFlashLots => flashLots.where((f) => f.producer == me).toList();
  List<Demand> get myDemands => demands.where((d) => d.buyer == me).toList();
  List<PreHarvestContract> get myContracts =>
      contracts.where((c) => c.producer == me || c.buyer == me).toList();

  List<Order> get myOrders {
    final list = orders.where((o) => o.buyer == me || o.producer == me).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  List<Order> get activeOrders => myOrders.where((o) => !o.status.isFinal).toList();

  List<Offer> get marketOffers => offers
      .where((o) => o.status == OfferStatus.active && o.producer != me)
      .toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  List<FlashLot> openFlashLots(DateTime now) => flashLots.where((f) => f.isOpen(now)).toList()
    ..sort((a, b) => a.end.compareTo(b.end));

  List<AppNotification> get notifications => data.notifications[role] ?? const [];
  int get unreadNotifications => notifications.where((n) => !n.read).length;
  /// Échanges structurés qui attendent une action de ma part.
  int get pendingRequests => requestsToHandle.length;

  List<WalletTx> get _wallet => data.wallet.putIfAbsent(role, () => []);
  List<WalletTx> get walletTx => _wallet;

  /// Fonds bloqués en séquestre pour le producteur (commandes non clôturées).
  int get escrowBalance => orders
      .where((o) => o.producer == me && !o.status.isFinal && o.status != OrderStatus.enAttentePaiement)
      .fold(0, (s, o) => s + o.goodsAmount);

  /// Solde disponible (démo) : versements + acomptes - retraits.
  int get availableBalance => _wallet
      .where((t) => t.kind != TxKind.sequestre)
      .fold(0, (s, t) => s + t.amount);

  int get monthSales => orders
      .where((o) => o.producer == me && o.status != OrderStatus.annulee && o.status != OrderStatus.remboursee)
      .fold(0, (s, o) => s + o.goodsAmount);

  int get monthPurchases => orders
      .where((o) => o.buyer == me && o.status != OrderStatus.annulee && o.status != OrderStatus.remboursee)
      .fold(0, (s, o) => s + o.totalPaid);

  /// Score de mise en relation (algorithme MVP de l'étude) :
  /// 40 % distance, 30 % prix, 20 % quantité, 10 % note du vendeur.
  int matchScore(Offer offer, Demand demand) {
    if (offer.product.id != demand.product.id) return 0;
    final distance = (1 - (offer.distanceKm / 600)).clamp(0.0, 1.0);
    final price = offer.unitPrice <= demand.maxPrice
        ? 1.0
        : (1 - (offer.unitPrice - demand.maxPrice) / demand.maxPrice * 4).clamp(0.0, 1.0);
    final quantity = (offer.quantity / demand.quantity).clamp(0.0, 1.0);
    final rating = (offer.producer.rating / 5).clamp(0.0, 1.0);
    return (100 * (0.4 * distance + 0.3 * price + 0.2 * quantity + 0.1 * rating)).round();
  }

  /// Pour un producteur : demandes qui correspondent à ses produits.
  List<(Demand, int)> get opportunities {
    final mine = myOffers;
    final result = <(Demand, int)>[];
    for (final d in demands) {
      var best = 0;
      for (final o in mine) {
        best = max(best, matchScore(o, d));
      }
      if (best == 0 && d.region == me?.region) best = 55;
      if (best > 0) result.add((d, best));
    }
    result.sort((a, b) => b.$2.compareTo(a.$2));
    return result;
  }

  /// Pour un transformateur : meilleures offres par rapport à ses demandes.
  List<(Offer, int)> get recommendedOffers {
    final result = <(Offer, int)>[];
    for (final o in marketOffers) {
      var best = 0;
      for (final d in myDemands) {
        best = max(best, matchScore(o, d));
      }
      if (best >= 60) result.add((o, best));
    }
    result.sort((a, b) => b.$2.compareTo(a.$2));
    return result;
  }

  MarketPrice? priceOf(Product p) {
    for (final m in prices) {
      if (m.product.id == p.id) return m;
    }
    return null;
  }

  // ---------------------------------------------------------------- Producteur

  /// POST /offres
  Offer publishOffer({
    required Product product,
    required double quantity,
    required int unitPrice,
    required DateTime availableFrom,
    required Grade grade,
    required String collectionPoint,
    String description = '',
    int photos = 0,
    double minOrder = 1,
  }) {
    final offer = Offer(
      id: 'of${offers.length + 100}',
      product: product,
      producer: me!,
      quantity: quantity,
      unitPrice: unitPrice,
      availableFrom: availableFrom,
      grade: grade,
      city: me!.city,
      distanceKm: 0,
      collectionPoint: collectionPoint,
      description: description,
      photos: photos,
      groupSale: me!.role == Role.cooperative,
      minOrder: minOrder,
    );
    if (api != null) {
      _remote(
        (a) => a.post('/offres', {
          'productId': product.id,
          'quantity': quantity,
          'unitPrice': unitPrice,
          'minOrder': minOrder,
          'availableFrom': ApiMapper.dayStr(availableFrom),
          'grade': grade.code,
          'description': description,
          'photos': photos,
        }),
      );
      return offer;
    }
    offers.insert(0, offer);
    final matches = demands.where((d) => matchScore(offer, d) >= 60).length;
    _notify(
      offline ? 'Offre enregistrée hors ligne' : 'Offre publiée',
      offline
          ? 'Elle sera envoyée dès le retour du réseau.'
          : matches > 0
              ? '$matches transformateur(s) correspondant(s) ont été alertés.'
              : 'Les transformateurs de votre zone verront votre offre.',
      Icons.campaign,
    );
    notifyListeners();
    return offer;
  }

  void withdrawOffer(Offer offer) {
    if (api != null) {
      _remote((a) => a.post('/offres/${offer.id}/retirer'));
      return;
    }
    offer.status = OfferStatus.expiree;
    notifyListeners();
  }

  /// POST /flash
  FlashLot publishFlash({
    required Product product,
    required double quantity,
    required int initialPrice,
    required int floorPrice,
    required int hours,
    required String condition,
  }) {
    final now = DateTime.now();
    final lot = FlashLot(
      id: 'fl${flashLots.length + 100}',
      product: product,
      producer: me!,
      quantity: quantity,
      initialPrice: initialPrice,
      floorPrice: floorPrice,
      start: now,
      end: now.add(Duration(hours: hours)),
      condition: condition,
      city: me!.city,
      distanceKm: 0,
    );
    if (api != null) {
      _remote((a) => a.post('/flash', {'productId': product.id, 'quantity': quantity, 'initialPrice': initialPrice, 'floorPrice': floorPrice, 'hours': hours, 'condition': condition}));
      return lot;
    }
    flashLots.insert(0, lot);
    _notify('Vente Flash lancée', 'Les transformateurs à moins de 300 km sont alertés par notification et SMS.', Icons.bolt, AppColors.flash);
    notifyListeners();
    return lot;
  }

  /// Le producteur confirme qu'il prépare la commande.
  void producerConfirm(Order order) {
    if (api != null) {
      _remote((a) => a.post('/commandes/${order.id}/confirmer'));
      return;
    }
    order.move(OrderStatus.enPreparation, 'Commande confirmée par le producteur');
    notifyListeners();
  }

  /// Le producteur refuse : le transformateur est remboursé.
  void producerDecline(Order order) {
    if (api != null) {
      _remote((a) => a.post('/commandes/${order.id}/refuser'));
      return;
    }
    order.move(OrderStatus.remboursee, 'Refusée par le producteur — transformateur remboursé');
    notifyListeners();
  }

  /// Le producteur déclare avoir déposé le lot.
  void declareDeposit(Order order) {
    receiveLot(order);
  }

  void respondToDemand(Demand demand) {
    if (api != null) {
      Offer? mine;
      for (final o in myOffers) {
        if (o.product.id == demand.product.id && o.status == OfferStatus.active) mine = o;
      }
      if (mine == null) {
        onMessage?.call('Publiez d’abord une offre de ${demand.product.name.toLowerCase()}.');
        return;
      }
      final id = mine.id;
      _remote((a) => a.post('/demandes/${demand.id}/proposer', {'offerId': id}));
      return;
    }
    demand.responses++;
    _notify('Proposition envoyée', '${demand.buyer.publicName} a reçu votre proposition, via MARCHE.CM.', Icons.send);
    notifyListeners();
  }

  void signContract(PreHarvestContract c) {
    c.status = ContractStatus.signe;
    if (c.producer == me) {
      _wallet.insert(0, WalletTx(kind: TxKind.acompte, label: 'Acompte — ${c.product.name}', amount: c.deposit, at: DateTime.now()));
    }
    notifyListeners();
  }

  PreHarvestContract proposeContract({required Product product, required double quantity, required int price, required DateTime harvest, required AppUser buyer}) {
    final c = PreHarvestContract(
      id: 'ct${contracts.length + 10}',
      product: product,
      buyer: buyer,
      producer: me!,
      quantity: quantity,
      fixedPrice: price,
      harvestDate: harvest,
      depositRate: 0.2,
    );
    contracts.insert(0, c);
    notifyListeners();
    return c;
  }

  void withdraw(int amount, MobileMoney to) {
    if (api != null) {
      _remote((a) => a.post('/portefeuille/retrait', {'amount': amount, 'operator': to.name}));
      return;
    }
    _wallet.insert(0, WalletTx(kind: TxKind.retrait, label: 'Retrait vers ${to.label}', amount: -amount, at: DateTime.now()));
    notifyListeners();
  }

  void requestPrefinancing(int amount, int months) {
    data.prefinancing.insert(0, Prefinancing(partner: 'Microfinance partenaire (démo)', amount: amount, months: months, rate: 0.015, status: 'Demande envoyée'));
    _notify('Demande de préfinancement envoyée', 'Le partenaire répond sous 72 h, sur la base de votre historique de ventes.', Icons.account_balance);
    notifyListeners();
  }

  // ---------------------------------------------------------------- Transformateur

  /// POST /commandes puis paiement Mobile Money : les fonds vont en séquestre.
  /// Le producteur ne connaît pas l'acheteur ; il dépose le lot au point de
  /// collecte le jour choisi.
  Order placeOrder({
    required Offer offer,
    required double quantity,
    required MobileMoney payment,
    required String deliveryCity,
    bool withDelivery = true,
    DateTime? collectionDay,
    String? quartier,
  }) {
    final rate = proSubscriber ? 0.02 : 0.03;
    final day = collectionDay ?? CollectionSchedule.next(DateTime.now());
    final q = quartier ?? me!.quartier ?? 'Bassa';
    final order = Order(
      id: 'c${1045 + orders.length}',
      product: offer.product,
      buyer: me!,
      producer: offer.producer,
      quantity: quantity,
      unitPrice: agreedPriceFor(offer) ?? offer.unitPrice,
      collectionPoint: offer.collectionPoint,
      deliveryCity: deliveryCity,
      payment: payment,
      commissionRate: rate,
      offerId: offer.id,
      deliveryFee: withDelivery ? estimateDelivery(offer.distanceKm, quantity) : 0,
      collectionDay: day,
      deliveryAddress: withDelivery ? '${me!.displayName} — $q, Douala' : null,
      deliveryCode: _newCode(),
    );
    order.move(OrderStatus.enAttentePaiement);
    order.move(OrderStatus.payeeSequestre, 'Paiement ${payment.label} reçu — fonds bloqués');
    orders.insert(0, order);
    offer.quantity = max(0, offer.quantity - quantity);
    if (offer.quantity == 0) offer.status = OfferStatus.vendue;
    _wallet.insert(0, WalletTx(kind: TxKind.paiement, label: 'Commande ${order.shortId} — ${offer.product.name}', amount: -order.totalPaid, at: DateTime.now()));
    _notify('Paiement reçu', 'Commande ${order.shortId} : ${fcfa(order.totalPaid)} bloqués. Livraison prévue ${dayLabel(day)}.', Icons.lock, AppColors.blue);
    notifyListeners();
    return order;
  }

  String _newCode() => List.generate(6, (_) => _random.nextInt(10)).join();

  /// Réservation d'un lot Flash (30 min pour payer) puis paiement.
  Order buyFlash({required FlashLot lot, required MobileMoney payment}) {
    final now = DateTime.now();
    lot
      ..reservedBy = me
      ..sold = true;
    final order = Order(
      id: 'c${1044 + orders.length}',
      product: lot.product,
      buyer: me!,
      producer: lot.producer,
      quantity: lot.quantity,
      unitPrice: lot.priceAt(now),
      collectionPoint: CollectionSchedule.point,
      deliveryCity: me!.city,
      payment: payment,
      commissionRate: 0.05,
      isFlash: true,
      deliveryFee: estimateDelivery(lot.distanceKm, lot.quantity),
      collectionDay: CollectionSchedule.next(now),
      deliveryAddress: '${me!.displayName} — ${me!.quartier ?? 'Bassa'}, Douala',
      deliveryCode: _newCode(),
    );
    order.move(OrderStatus.enAttentePaiement);
    order.move(OrderStatus.payeeSequestre, 'Lot Flash payé — enlèvement express demandé');
    orders.insert(0, order);
    _wallet.insert(0, WalletTx(kind: TxKind.paiement, label: 'Flash ${order.shortId} — ${lot.product.name}', amount: -order.totalPaid, at: now));
    _notify('Lot Flash acheté', '${qty(lot.quantity)} ${lot.product.unit} de ${lot.product.name.toLowerCase()} à ${fcfa(order.unitPrice)}/${lot.product.unit}.', Icons.bolt, AppColors.flash);
    notifyListeners();
    return order;
  }

  /// Commande + paiement, en démo comme en mode connecté.
  /// En mode connecté, le paiement Mobile Money est simulé côté serveur
  /// (`paiement-demo`) ; en production il est confirmé par l'agrégateur.
  Future<Order?> placeOrderAsync({
    required Offer offer,
    required double quantity,
    required MobileMoney payment,
    bool withDelivery = true,
    DateTime? collectionDay,
    String? quartier,
  }) async {
    final a = api;
    if (a == null) {
      return placeOrder(offer: offer, quantity: quantity, payment: payment, deliveryCity: 'Douala', withDelivery: withDelivery, collectionDay: collectionDay, quartier: quartier);
    }
    try {
      final res = await a.post('/commandes', {
        'offerId': offer.id,
        'quantity': quantity,
        'collectionDay': ApiMapper.dayStr(collectionDay ?? CollectionSchedule.next(DateTime.now())),
        'payment': payment.name,
        'delivery': withDelivery,
        'quartier': withDelivery ? (quartier ?? me?.quartier) : null,
      }) as Map;
      final id = (res['order'] as Map)['id'] as String;
      await a.post('/commandes/$id/paiement-demo');
      await refresh();
      for (final o in orders) {
        if (o.id == id) return o;
      }
    } catch (e) {
      _report(e);
    }
    return null;
  }

  Future<Order?> buyFlashAsync({required FlashLot lot, required MobileMoney payment}) async {
    final a = api;
    if (a == null) return buyFlash(lot: lot, payment: payment);
    try {
      final res = await a.post('/flash/${lot.id}/acheter', {'payment': payment.name, 'quartier': me?.quartier}) as Map;
      final id = (res['order'] as Map)['id'] as String;
      await a.post('/commandes/$id/paiement-demo');
      await refresh();
      for (final o in orders) {
        if (o.id == id) return o;
      }
    } catch (e) {
      _report(e);
    }
    return null;
  }

  /// Tarif du trajet Missolé → Douala : forfait + distance + poids.
  int estimateDelivery(double km, double quantity) {
    final base = 3000 + km * 60 + quantity * 6;
    return (base / 500).round() * 500;
  }

  /// POST /demandes
  Demand publishDemand({required Product product, required double quantity, required int maxPrice, required DateTime deadline, required String region, Grade? grade, bool recurring = false}) {
    final d = Demand(
      id: 'dm${demands.length + 100}',
      product: product,
      buyer: me!,
      quantity: quantity,
      maxPrice: maxPrice,
      deadline: deadline,
      region: region,
      grade: grade,
      recurring: recurring,
    );
    if (api != null) {
      _remote((a) => a.post('/demandes', {
            'productId': product.id,
            'quantity': quantity,
            'maxPrice': maxPrice,
            'deadline': ApiMapper.dayStr(deadline),
            'grade': grade?.code,
            'recurring': recurring,
          }));
      return d;
    }
    demands.insert(0, d);
    final matching = offers.where((o) => matchScore(o, d) >= 60).length;
    _notify('Demande publiée', matching > 0 ? '$matching offre(s) correspondent déjà à votre besoin.' : 'Les producteurs de la zone sont alertés.', Icons.campaign);
    notifyListeners();
    return d;
  }

  void closeDemand(Demand d) {
    if (api != null) {
      _remote((a) => a.post('/demandes/${d.id}/fermer'));
      return;
    }
    demands.remove(d);
    notifyListeners();
  }

  /// PUT /commandes/{id}/reception : libère les fonds au producteur.
  void confirmReception(Order order, {int? rating, String? comment}) {
    if (api != null) {
      _remote((a) => a.post('/commandes/${order.id}/reception'));
      return;
    }
    order.move(OrderStatus.cloturee, 'Réception confirmée — ${fcfa(order.goodsAmount)} versés au producteur');
    order.buyerRating = rating;
    notifyListeners();
  }

  /// Fait avancer une commande (étapes gérées par d'autres acteurs en démo).
  void advance(Order order, OrderStatus status, [String? note]) {
    order.move(status, note);
    notifyListeners();
  }

  /// POST /litiges : les fonds restent gelés.
  void openDispute(Order order, String reason) {
    if (api != null) {
      _remote((a) => a.post('/commandes/${order.id}/litige', {'reason': reason}));
      return;
    }
    order
      ..disputeReason = reason
      ..move(OrderStatus.enLitige, 'Litige ouvert : $reason');
    _notify('Litige ouvert', 'L’équipe MARCHE.CM arbitre sous 48 h à partir des photos du point de collecte. Les fonds restent bloqués.', Icons.gavel, AppColors.red);
    notifyListeners();
  }

  void rate(Order order, int stars) {
    if (api != null) {
      _remote((a) => a.post('/commandes/${order.id}/note', {'stars': stars}));
      return;
    }
    if (order.buyer == me) {
      order.buyerRating = stars;
    } else {
      order.producerRating = stars;
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------- Transport et contrôle

  List<AppUser> get transporters => api != null ? _remoteTransporters : data.transporters;

  /// Missions visibles par le transporteur connecté : les siennes et celles
  /// qui ne sont encore attribuées à personne.
  List<Mission> get myMissions => missions
      .where((m) => me?.role != Role.transporteur || m.order.transporter == null || m.order.transporter == me)
      .toList();

  void acceptMission(Mission m) {
    if (api != null) {
      _remote((a) => a.post('/missions/${m.id}/accepter'));
      return;
    }
    m.status = MissionStatus.acceptee;
    m.order.transporter = me;
    notifyListeners();
  }

  /// Remise du lot au transporteur au point de collecte (scan de l'étiquette).
  void startMission(Mission m) {
    if (api != null) {
      _remote((a) => a.post('/collecte/commandes/${m.order.id}/remise'));
      return;
    }
    m.status = MissionStatus.enCours;
    if (m.order.status == OrderStatus.controleeConforme) {
      m.order.move(OrderStatus.enLivraison, 'Lot ${m.order.lotNumber ?? ''} remis à ${(m.order.transporter ?? me)!.displayName}');
    }
    notifyListeners();
  }

  /// L'agent remet le lot contrôlé au transporteur (scan de l'étiquette).
  void handOver(Order order) {
    if (api != null) {
      _remote((a) => a.post('/collecte/commandes/${order.id}/remise'));
      return;
    }
    for (final m in missions) {
      if (m.order == order) startMission(m);
    }
  }

  /// Le transporteur saisit le code donné par le transformateur.
  /// Retourne false si le code est faux.
  bool finishMission(Mission m, String code) {
    if (code.replaceAll(' ', '') != m.order.deliveryCode) return false;
    m.status = MissionStatus.terminee;
    if (m.order.status == OrderStatus.enLivraison) {
      m.order.move(OrderStatus.livree, 'Code de réception vérifié — remis à ${m.dropoff}');
    }
    _wallet.insert(0, WalletTx(kind: TxKind.versement, label: 'Mission Missolé – ${m.order.deliveryAddress?.split(' — ').last.split(',').first ?? 'Douala'}', amount: m.fee, at: DateTime.now()));
    notifyListeners();
    return true;
  }

  Future<bool> finishMissionAsync(Mission m, String code) async {
    final a = api;
    if (a == null) return finishMission(m, code);
    try {
      await a.post('/missions/${m.id}/livrer', {'code': code.replaceAll(' ', '')});
      await refresh();
      return true;
    } catch (e) {
      _report(e);
      return false;
    }
  }

  /// Lots attendus ou présents au point de collecte.
  List<Order> get lotsToControl => orders
      .where((o) => o.status == OrderStatus.auPointCollecte || o.status == OrderStatus.enPreparation || o.status == OrderStatus.payeeSequestre)
      .toList();

  List<Order> get controlledLots => orders.where((o) => o.grade != null).toList();

  /// Lots contrôlés qui attendent leur transporteur.
  List<Order> get lotsToHandOver => orders.where((o) => o.status == OrderStatus.controleeConforme).toList();

  int _lotCounter = 20;

  /// Réception d'un lot au point de collecte : étiquette numérotée.
  void receiveLot(Order order) {
    if (api != null) {
      _remote((a) => a.post('/collecte/commandes/${order.id}/reception'));
      return;
    }
    final d = order.collectionDay ?? DateTime.now();
    order.lotNumber ??= 'MIS-${d.day.toString().padLeft(2, '0')}${d.month.toString().padLeft(2, '0')}-${(_lotCounter++).toString().padLeft(3, '0')}';
    order.move(OrderStatus.auPointCollecte, 'Déposé au point de collecte de Missolé — étiquette ${order.lotNumber}');
    notifyListeners();
  }

  /// Contrôle qualité : pesée, grade et QR code de traçabilité.
  /// Un lot conforme crée une mission de livraison.
  void recordControl(Order order, {required double weightKg, required Grade grade, required bool conforme, String? note}) {
    if (api != null) {
      _remote((a) => a.post('/collecte/commandes/${order.id}/controle', {'weightKg': weightKg, 'grade': grade.code, 'conforme': conforme, 'note': note == null || note.isEmpty ? null : note}));
      return;
    }
    order
      ..weighedKg = weightKg
      ..grade = grade
      ..qrCode = 'MCM-${order.id}-${order.product.id}'.toUpperCase();
    if (conforme) {
      order.move(OrderStatus.controleeConforme, 'Pesé ${qty(weightKg)} kg — grade ${grade.code}${note == null || note.isEmpty ? '' : ' — $note'}');
      if (order.deliveryFee > 0 && !missions.any((m) => m.order == order)) {
        missions.insert(0, Mission(
          id: 'ms${missions.length + 10}',
          order: order,
          pickup: CollectionSchedule.shortPoint,
          dropoff: order.deliveryAddress ?? 'Douala',
          distanceKm: 30,
          fee: order.deliveryFee,
          when: DateTime.now().add(const Duration(hours: 2)),
        ));
      }
    } else {
      order.move(OrderStatus.remboursee, 'Lot non conforme — transformateur remboursé${note == null || note.isEmpty ? '' : ' ($note)'}');
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------- Équipe MARCHE.CM

  List<Mission> get unassignedMissions =>
      missions.where((m) => m.order.transporter == null && m.status == MissionStatus.proposee).toList();

  List<Order> get disputes => orders.where((o) => o.status == OrderStatus.enLitige).toList();

  /// Fonds actuellement bloqués sur la plateforme.
  int get escrowTotal => _remoteEscrow ?? orders
      .where((o) => !o.status.isFinal && o.status != OrderStatus.enAttentePaiement)
      .fold(0, (s, o) => s + o.totalPaid);

  int get commissionsTotal => _remoteCommissions ?? orders
      .where((o) => o.status == OrderStatus.cloturee)
      .fold(0, (s, o) => s + o.commission);

  List<Order> ordersFor(DateTime day) => orders
      .where((o) => o.collectionDay != null && o.collectionDay!.year == day.year && o.collectionDay!.month == day.month && o.collectionDay!.day == day.day)
      .toList();

  void assignMission(Mission m, AppUser transporter) {
    if (api != null) {
      _remote((a) => a.post('/admin/missions/${m.id}/attribuer', {'transporterId': transporter.id}));
      return;
    }
    m.order.transporter = transporter;
    m.status = MissionStatus.acceptee;
    notifyListeners();
  }

  /// Décision sur un litige : remboursement, versement ou partage.
  void resolveDispute(Order order, {required double producerShare}) {
    if (api != null) {
      _remote((a) => a.post('/admin/litiges/${order.id}/decision', {'producerShare': producerShare}));
      return;
    }
    final pct = (producerShare * 100).round();
    if (pct == 0) {
      order.move(OrderStatus.remboursee, 'Décision MARCHE.CM : transformateur remboursé intégralement');
    } else {
      order.move(OrderStatus.cloturee, pct == 100 ? 'Décision MARCHE.CM : paiement versé au producteur' : 'Décision MARCHE.CM : $pct % au producteur, ${100 - pct} % remboursés');
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------- Échanges structurés

  /// Échanges où j'ai une action à faire : producteur qui doit répondre,
  /// transformateur qui doit accepter ou refuser une contre-proposition.
  List<TradeRequest> get requestsToHandle => requests.where((r) {
        if (r.producer == me) return r.status == RequestStatus.enAttente;
        if (r.buyer == me) return r.status == RequestStatus.contreProposee;
        return false;
      }).toList();

  List<TradeRequest> get myRequests => requests.where((r) => r.producer == me || r.buyer == me).toList()
    ..sort((a, b) => (b.answeredAt ?? b.createdAt).compareTo(a.answeredAt ?? a.createdAt));

  List<TradeRequest> requestsOn(Offer offer) =>
      requests.where((r) => r.offer == offer && (r.buyer == me || r.producer == me)).toList();

  /// Prix négocié pour le transformateur connecté, s'il y en a un.
  int? agreedPriceFor(Offer offer) {
    for (final r in requests) {
      if (r.offer == offer && r.buyer == me && r.agreedPrice != null) return r.agreedPrice;
    }
    return null;
  }

  /// POST /echanges — le transformateur envoie une demande structurée.
  TradeRequest sendRequest(Offer offer, RequestKind kind, {int? price, double? quantity, DateTime? date, String? question, bool simulateReply = true}) {
    final r = TradeRequest(
      id: 'rq${requests.length + 10}',
      kind: kind,
      offer: offer,
      buyer: me!,
      price: price,
      quantity: quantity,
      date: date,
      question: question,
    );
    if (api != null) {
      _remote((a) => a.post('/offres/${offer.id}/echanges', {
            'kind': kind.name,
            'price': price,
            'quantity': quantity,
            'date': date == null ? null : ApiMapper.dayStr(date),
            'question': question,
          }));
      return r;
    }
    requests.insert(0, r);
    notifyListeners();
    if (simulateReply) _simulateProducerReply(r);
    return r;
  }

  /// PUT /echanges/{id} — réponse du producteur.
  void answerRequest(TradeRequest r, {required bool accept, int? counterPrice, String? answer}) {
    if (api != null) {
      _remote((a) => a.post('/echanges/${r.id}/reponse', {'accept': accept, 'counterPrice': counterPrice, 'answer': answer}));
      return;
    }
    r.answeredAt = DateTime.now();
    if (answer != null) {
      r
        ..answer = answer
        ..status = RequestStatus.repondue;
    } else if (counterPrice != null) {
      r
        ..counterPrice = counterPrice
        ..status = RequestStatus.contreProposee;
    } else {
      r.status = accept ? RequestStatus.acceptee : RequestStatus.refusee;
    }
    notifyListeners();
  }

  /// Le transformateur accepte ou refuse la contre-proposition.
  void answerCounter(TradeRequest r, {required bool accept}) {
    if (api != null) {
      _remote((a) => a.post('/echanges/${r.id}/contre-reponse', {'accept': accept}));
      return;
    }
    r
      ..status = accept ? RequestStatus.acceptee : RequestStatus.refusee
      ..answeredAt = DateTime.now();
    if (accept) {
      _notify('Prix négocié', '${r.offer.product.name} : ${fcfa(r.agreedPrice ?? 0)}/${r.offer.product.unit}. Vous pouvez commander à ce prix.', Icons.handshake);
    }
    notifyListeners();
  }

  /// Démo : le producteur répond au bout de quelques secondes.
  Future<void> _simulateProducerReply(TradeRequest r) async {
    await Future<void>.delayed(const Duration(seconds: 3));
    if (r.status != RequestStatus.enAttente) return;
    final o = r.offer;
    switch (r.kind) {
      case RequestKind.prix:
        final asked = r.price ?? o.unitPrice;
        if (asked >= o.unitPrice * 0.95) {
          answerRequest(r, accept: true);
        } else {
          answerRequest(r, accept: false, counterPrice: ((asked + o.unitPrice) / 2 / 10).round() * 10);
        }
      case RequestKind.question:
        answerRequest(r, accept: true, answer: (Questions.answers[r.question] ?? const ['Oui']).first);
      case RequestKind.photos:
        answerRequest(r, accept: true, answer: '3 photos du lot ajoutées par le vendeur');
      case RequestKind.quantite || RequestKind.date:
        answerRequest(r, accept: true);
    }
  }

  void markAllNotificationsRead() {
    if (api != null) {
      _remote((a) => a.post('/notifications/lues'));
      return;
    }
    for (final n in notifications) {
      n.read = true;
    }
    notifyListeners();
  }

  void _notify(String title, String body, IconData icon, [Color color = AppColors.green]) {
    data.notifications.putIfAbsent(role, () => []).insert(0, AppNotification(title: title, body: body, at: DateTime.now(), icon: icon, color: color));
  }
}

enum VerifyResult { invalid, needsProfile, ready }

/// Donne accès à [AppState] dans l'arbre de widgets.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  /// Accès avec reconstruction quand l'état change.
  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Accès ponctuel (dans un callback), sans abonnement.
  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
