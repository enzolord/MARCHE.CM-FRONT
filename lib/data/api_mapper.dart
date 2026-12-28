import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import 'mock_data.dart';
import 'models.dart';

/// Conversion des réponses JSON de l'API en objets de l'application.
///
/// Les objets déjà affichés sont mis à jour sur place (même identifiant),
/// pour que les écrans ouverts restent synchronisés après un rafraîchissement.
class ApiMapper {
  ApiMapper(this.me);

  AppUser? Function() me;

  final Map<String, AppUser> _users = {};

  static double d(Object? v) => (v as num?)?.toDouble() ?? 0;
  static int i(Object? v) => (v as num?)?.round() ?? 0;
  static int? iOrNull(Object? v) => (v as num?)?.round();
  static DateTime t(Object? v) => v == null ? DateTime.now() : DateTime.parse(v as String).toLocal();
  static DateTime? tOrNull(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();

  static DateTime day(Object? v) {
    final p = (v as String).substring(0, 10).split('-');
    return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  }

  static String dayStr(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// en_attente_paiement → enAttentePaiement
  static String _camel(String wire) {
    final parts = wire.split('_');
    return parts.first + parts.skip(1).map((p) => p.isEmpty ? '' : p[0].toUpperCase() + p.substring(1)).join();
  }

  static T _enum<T extends Enum>(List<T> values, Object? wire, T fallback) {
    if (wire is! String) return fallback;
    final name = _camel(wire);
    for (final v in values) {
      if (v.name == name) return v;
    }
    return fallback;
  }

  /// enAttentePaiement → en_attente_paiement (pour les envois).
  static String wire(Enum e) => e.name.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');

  Role role(Object? v) => _enum(Role.values, v, Role.producteur);
  OrderStatus orderStatus(Object? v) => _enum(OrderStatus.values, v, OrderStatus.enAttentePaiement);
  RequestKind requestKind(Object? v) => _enum(RequestKind.values, v, RequestKind.question);
  RequestStatus requestStatus(Object? v) => _enum(RequestStatus.values, v, RequestStatus.enAttente);
  MissionStatus missionStatus(Object? v) => _enum(MissionStatus.values, v, MissionStatus.proposee);
  OfferStatus offerStatus(Object? v) => v == 'retiree' ? OfferStatus.expiree : _enum(OfferStatus.values, v, OfferStatus.active);
  Grade grade(Object? v) => Grade.values.firstWhere((g) => g.code == v, orElse: () => Grade.b);
  Grade? gradeOrNull(Object? v) => v == null ? null : grade(v);

  Product product(Object? json) {
    final m = json as Map;
    for (final p in Catalog.all) {
      if (p.id == m['id']) return p;
    }
    return Product(
      id: m['id'] as String,
      name: m['name'] as String? ?? '',
      category: m['category'] as String? ?? '',
      unit: m['unit'] as String? ?? 'kg',
      emoji: m['emoji'] as String? ?? '📦',
      perishable: m['perishable'] == true,
    );
  }

  /// Utilisateur connecté (vue complète renvoyée par GET /moi).
  AppUser meUser(Map json) {
    final r = json['role'];
    return AppUser(
      id: json['id'] as String,
      code: json['code'] as String? ?? '',
      name: json['name'] as String? ?? '',
      company: json['company'] as String?,
      phone: json['phone'] as String? ?? '',
      role: r == null ? Role.producteur : role(r),
      city: json['city'] as String? ?? '',
      quartier: json['quartier'] as String?,
      region: json['region'] as String? ?? 'Littoral',
      verified: json['verified'] == true,
      rating: d(json['rating']),
      reviews: i(json['reviews']),
      trustScore: d(json['trustScore']),
      members: i(json['members']),
    );
  }

  /// Partie d'en face : seulement son code public et sa zone.
  AppUser publicUser(Object? json, {Role? fallbackRole}) {
    final m = json as Map;
    final code = m['code'] as String? ?? '—';
    final mine = me();
    if (mine != null && mine.code == code) return mine;
    final u = _users.putIfAbsent(
      'pub:$code',
      () => AppUser(id: 'pub:$code', code: code, name: '', phone: '', role: m['role'] == null ? (fallbackRole ?? Role.producteur) : role(m['role']), city: m['zone'] as String? ?? '', region: 'Littoral'),
    );
    u
      ..verified = m['verified'] == true
      ..rating = d(m['rating'])
      ..reviews = i(m['reviews'])
      ..trustScore = d(m['trustScore'] ?? u.trustScore)
      ..members = i(m['members']);
    // L'agent et l'équipe reçoivent aussi le nom (jamais le producteur ni le transformateur).
    if (m['name'] is String) u.name = m['name'] as String;
    return u;
  }

  /// Membre de l'équipe ou transporteur : {id, code, name, rating}.
  AppUser staff(Object? json) {
    final m = json as Map;
    final id = m['id'] as String;
    final mine = me();
    if (mine != null && mine.id == id) return mine;
    final u = _users.putIfAbsent(id, () => AppUser(id: id, code: m['code'] as String? ?? '', name: m['name'] as String? ?? '', company: m['name'] as String?, phone: '', role: Role.transporteur, city: 'Douala', region: 'Littoral', verified: true));
    u.rating = d(m['rating']);
    return u;
  }

  AppUser anonymous(Role r) =>
      _users.putIfAbsent('anon:${r.name}', () => AppUser(id: 'anon:${r.name}', code: 'non communiqué', name: '', phone: '', role: r, city: '', region: 'Littoral'));

  Offer offer(Map json, List<Offer> existing) {
    final id = json['id'] as String;
    final producer = json['mine'] == true ? (me() ?? publicUser(json['producer'])) : publicUser(json['producer']);
    for (final o in existing) {
      if (o.id == id) {
        o
          ..quantity = d(json['quantity'])
          ..status = offerStatus(json['status'])
          ..views = i(json['views'] ?? o.views);
        return o;
      }
    }
    final point = json['collectionPoint'] as Map? ?? const {};
    return Offer(
      id: id,
      product: product(json['product']),
      producer: producer,
      quantity: d(json['quantity']),
      unitPrice: i(json['unitPrice']),
      availableFrom: day(json['availableFrom']),
      grade: grade(json['grade']),
      city: producer.city,
      distanceKm: point['distanceToDoualaKm'] == null ? CollectionSchedule.distanceKm : d(point['distanceToDoualaKm']),
      collectionPoint: point['name'] as String? ?? CollectionSchedule.point,
      description: json['description'] as String? ?? '',
      photos: i(json['photos']),
      status: offerStatus(json['status']),
      groupSale: json['groupSale'] == true,
      minOrder: d(json['minOrder']),
      views: i(json['views']),
      createdAt: t(json['createdAt']),
    );
  }

  /// Offre résumée (dans un échange) : on réutilise l'offre complète si elle est connue.
  Offer offerMini(Map json, AppUser producer, List<Offer> existing) {
    final id = json['id'] as String;
    for (final o in existing) {
      if (o.id == id) return o;
    }
    return Offer(
      id: id,
      product: product(json['product']),
      producer: producer,
      quantity: 0,
      unitPrice: i(json['unitPrice']),
      availableFrom: DateTime.now(),
      grade: Grade.b,
      city: producer.city,
      distanceKm: CollectionSchedule.distanceKm,
      collectionPoint: CollectionSchedule.point,
      status: offerStatus(json['status']),
    );
  }

  List<StatusEvent> history(Object? json) => [
        for (final e in (json as List? ?? const []))
          StatusEvent(orderStatus((e as Map)['status']), t(e['at']), e['note'] as String?),
      ];

  Order order(Map json, List<Order> existing) {
    final id = json['id'] as String;
    final as = json['as'];
    final me = this.me();
    final transporter = json['transporter'] == null ? null : staff(json['transporter']);
    for (final o in existing) {
      if (o.id == id) {
        o.history
          ..clear()
          ..addAll(history(json['history']));
        o
          ..transporter = transporter ?? o.transporter
          ..weighedKg = (json['weighedKg'] as num?)?.toDouble()
          ..grade = gradeOrNull(json['grade'])
          ..qrCode = json['qrCode'] as String?
          ..lotNumber = json['lotNumber'] as String?
          ..disputeReason = json['disputeReason'] as String?
          ..number = json['number'] as String?
          ..collectionDay = json['collectionDay'] == null ? o.collectionDay : day(json['collectionDay'])
          ..deliveryAddress = json['deliveryAddress'] as String? ?? o.deliveryAddress;
        if (json['deliveryCode'] is String) o.deliveryCode = json['deliveryCode'] as String;
        if (json['rating'] != null) {
          if (as == 'acheteur') o.buyerRating = iOrNull(json['rating']);
          if (as == 'vendeur') o.producerRating = iOrNull(json['rating']);
        }
        return o;
      }
    }
    final AppUser buyer;
    final AppUser producer;
    if (as == 'transporteur') {
      final r = json['recipient'] as Map? ?? const {};
      buyer = AppUser(id: 'dest:$id', code: '', name: r['name'] as String? ?? '', company: r['name'] as String?, phone: r['phone'] as String? ?? '', role: Role.transformateur, city: 'Douala', region: 'Littoral');
      producer = anonymous(Role.producteur);
    } else {
      buyer = json['buyer'] != null ? publicUser(json['buyer'], fallbackRole: Role.transformateur) : (me ?? anonymous(Role.transformateur));
      producer = json['producer'] != null ? publicUser(json['producer']) : (me ?? anonymous(Role.producteur));
    }
    final point = json['collectionPoint'] as Map? ?? const {};
    final o = Order(
      id: id,
      number: json['number'] as String?,
      product: product(json['product']),
      buyer: buyer,
      producer: producer,
      quantity: d(json['quantity']),
      unitPrice: i(json['unitPrice']),
      collectionPoint: point['name'] as String? ?? CollectionSchedule.point,
      deliveryCity: 'Douala',
      payment: json['payment'] == 'orange' ? MobileMoney.orange : MobileMoney.mtn,
      commissionRate: json['commissionRate'] == null ? (json['isFlash'] == true ? 0.05 : 0.03) : d(json['commissionRate']),
      isFlash: json['isFlash'] == true,
      history: history(json['history']),
      transporter: transporter,
      deliveryFee: i(json['deliveryFee']),
      weighedKg: (json['weighedKg'] as num?)?.toDouble(),
      grade: gradeOrNull(json['grade']),
      qrCode: json['qrCode'] as String?,
      disputeReason: json['disputeReason'] as String?,
      collectionDay: json['collectionDay'] == null ? null : day(json['collectionDay']),
      deliveryAddress: json['deliveryAddress'] as String?,
      lotNumber: json['lotNumber'] as String?,
      deliveryCode: json['deliveryCode'] as String? ?? '000000',
      buyerRating: as == 'acheteur' ? iOrNull(json['rating']) : null,
      producerRating: as == 'vendeur' ? iOrNull(json['rating']) : null,
      createdAt: t(json['createdAt']),
    );
    return o;
  }

  Mission mission(Map json, List<Mission> existing, List<Order> orders) {
    final id = json['id'] as String;
    final om = json['order'] as Map;
    final status = orderStatus(om['status']);
    Order? order;
    for (final o in orders) {
      if (o.id == om['id']) order = o;
    }
    final transporter = json['transporter'] == null ? null : staff(json['transporter']);
    if (order == null) {
      final r = json['recipient'] as Map?;
      order = Order(
        id: om['id'] as String,
        number: om['number'] as String?,
        product: product(om['product']),
        buyer: r == null
            ? anonymous(Role.transformateur)
            : AppUser(id: 'dest:${om['id']}', code: '', name: r['name'] as String? ?? '', company: r['name'] as String?, phone: r['phone'] as String? ?? '', role: Role.transformateur, city: 'Douala', region: 'Littoral'),
        producer: anonymous(Role.producteur),
        quantity: d(om['quantity']),
        unitPrice: 0,
        collectionPoint: json['pickup'] as String? ?? CollectionSchedule.point,
        deliveryCity: 'Douala',
        payment: MobileMoney.mtn,
        isFlash: om['isFlash'] == true,
        history: [StatusEvent(status, DateTime.now())],
        transporter: transporter,
        deliveryFee: i(json['fee']),
        grade: gradeOrNull(om['grade']),
        lotNumber: om['lotNumber'] as String?,
        deliveryAddress: json['dropoff'] as String?,
      );
      orders.add(order);
    } else {
      if (order.status != status) order.history.add(StatusEvent(status, DateTime.now()));
      order.transporter = transporter ?? order.transporter;
    }
    for (final m in existing) {
      if (m.id == id) {
        m.status = missionStatus(json['status']);
        return m;
      }
    }
    return Mission(
      id: id,
      order: order,
      pickup: CollectionSchedule.shortPoint,
      dropoff: json['dropoff'] as String? ?? 'Douala',
      distanceKm: d(json['distanceKm']),
      fee: i(json['fee']),
      when: t(json['when']),
      status: missionStatus(json['status']),
    );
  }

  TradeRequest request(Map json, List<TradeRequest> existing, List<Offer> offers) {
    final id = json['id'] as String;
    for (final r in existing) {
      if (r.id == id) {
        r
          ..status = requestStatus(json['status'])
          ..counterPrice = iOrNull(json['counterPrice'])
          ..answer = json['answer'] as String?
          ..answeredAt = tOrNull(json['answeredAt']);
        return r;
      }
    }
    final me = this.me();
    final asSeller = json['asSeller'] == true;
    final counterpart = publicUser(json['counterpart'], fallbackRole: asSeller ? Role.transformateur : Role.producteur);
    final AppUser producer;
    final AppUser buyer;
    if (json['buyer'] is String) {
      // Vue de l'équipe MARCHE.CM : codes des deux parties.
      producer = counterpart;
      buyer = publicUser({'code': json['buyer'], 'role': 'transformateur'});
    } else {
      producer = asSeller ? (me ?? counterpart) : counterpart;
      buyer = asSeller ? counterpart : (me ?? counterpart);
    }
    return TradeRequest(
      id: id,
      kind: requestKind(json['kind']),
      offer: offerMini(json['offer'] as Map, producer, offers),
      buyer: buyer,
      price: iOrNull(json['price']),
      quantity: (json['quantity'] as num?)?.toDouble(),
      date: json['date'] == null ? null : day(json['date']),
      question: json['question'] as String?,
      status: requestStatus(json['status']),
      counterPrice: iOrNull(json['counterPrice']),
      answer: json['answer'] as String?,
      createdAt: t(json['createdAt']),
      answeredAt: tOrNull(json['answeredAt']),
    );
  }

  Demand demand(Map json) => Demand(
        id: json['id'] as String,
        product: product(json['product']),
        buyer: json['mine'] == true ? (me() ?? publicUser(json['buyer'])) : publicUser(json['buyer'], fallbackRole: Role.transformateur),
        quantity: d(json['quantity']),
        maxPrice: i(json['maxPrice']),
        deadline: day(json['deadline']),
        region: 'Littoral',
        grade: gradeOrNull(json['grade']),
        recurring: json['recurring'] == true,
        responses: i(json['responses']),
        createdAt: t(json['createdAt']),
      );

  FlashLot flash(Map json) {
    final producer = publicUser(json['producer']);
    return FlashLot(
      id: json['id'] as String,
      product: product(json['product']),
      producer: producer,
      quantity: d(json['quantity']),
      initialPrice: i(json['initialPrice']),
      floorPrice: i(json['floorPrice']),
      start: t(json['start']),
      end: t(json['end']),
      condition: json['condition'] as String? ?? '',
      city: producer.city,
      distanceKm: CollectionSchedule.distanceKm,
      sold: json['sold'] == true,
    );
  }

  WalletTx walletTx(Map json) => WalletTx(
        kind: switch (json['kind']) {
          'versement' || 'commission' => TxKind.versement,
          'remboursement' => TxKind.remboursement,
          'retrait' => TxKind.retrait,
          'sequestre' => TxKind.sequestre,
          _ => TxKind.paiement,
        },
        label: json['label'] as String? ?? '',
        amount: i(json['amount']),
        at: t(json['at']),
      );

  AppNotification notification(Map json) => AppNotification(
        title: json['title'] as String? ?? '',
        body: json['body'] as String? ?? '',
        at: t(json['at']),
        icon: Icons.notifications_outlined,
        color: AppColors.green,
        read: json['read'] == true,
      );
}
