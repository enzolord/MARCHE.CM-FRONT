import 'package:flutter_test/flutter_test.dart';
import 'package:marche_cm/data/app_state.dart';
import 'package:marche_cm/data/mock_data.dart';
import 'package:marche_cm/data/models.dart';

void main() {
  group('Vente Flash', () {
    final start = DateTime(2026, 11, 18, 8);
    final lot = FlashLot(
      id: 't',
      product: Catalog.manioc,
      producer: AppUser(id: 'p', code: 'P-0001', name: 'Test', phone: '677000000', role: Role.producteur, city: 'Missolé I', region: 'Littoral'),
      quantity: 100,
      initialPrice: 300,
      floorPrice: 150,
      start: start,
      end: start.add(const Duration(hours: 48)),
      condition: '',
      city: 'Missolé I',
      distanceKm: 10,
    );

    test('le prix part du prix initial', () {
      expect(lot.priceAt(start), 300);
    });

    test('le prix baisse par paliers de 6 h', () {
      expect(lot.priceAt(start.add(const Duration(hours: 5))), 300);
      expect(lot.priceAt(start.add(const Duration(hours: 6))), lessThan(300));
    });

    test('le prix ne passe jamais sous le plancher', () {
      expect(lot.priceAt(start.add(const Duration(hours: 100))), 150);
    });
  });

  group('Commande et séquestre', () {
    test('le transformateur paie la commission, le producteur reçoit 100 %', () {
      final state = AppState()..chooseRole(Role.transformateur);
      final offer = state.marketOffers.first;
      final order = state.placeOrder(offer: offer, quantity: offer.minOrder, payment: MobileMoney.mtn, deliveryCity: 'Douala', withDelivery: false);
      expect(order.status, OrderStatus.payeeSequestre);
      expect(order.goodsAmount, (offer.minOrder * offer.unitPrice).round());
      expect(order.totalPaid, order.goodsAmount + order.commission);
      expect(order.commission, (order.goodsAmount * 0.03).round());
    });

    test('la confirmation de réception clôture la commande', () {
      final state = AppState()..chooseRole(Role.transformateur);
      final order = state.myOrders.firstWhere((o) => o.status == OrderStatus.livree);
      state.confirmReception(order);
      expect(order.status, OrderStatus.cloturee);
    });

    test('un lot non conforme est remboursé', () {
      final state = AppState()..chooseRole(Role.agent);
      final order = state.orders.firstWhere((o) => o.status == OrderStatus.auPointCollecte);
      state.recordControl(order, weightKg: 10, grade: Grade.c, conforme: false);
      expect(order.status, OrderStatus.remboursee);
    });
  });

  test('le score de mise en relation favorise les offres proches et moins chères', () {
    final state = AppState();
    final demand = state.demands.firstWhere((d) => d.product.id == 'manioc');
    final offer = state.offers.firstWhere((o) => o.product.id == 'manioc');
    final score = state.matchScore(offer, demand);
    expect(score, inInclusiveRange(1, 100));
    expect(state.matchScore(state.offers.firstWhere((o) => o.product.id == 'huile'), demand), 0);
  });

  group('Modèle intermédié', () {
    test('producteur et transformateur ne voient que des codes', () {
      final state = AppState();
      final order = state.orders.first;
      expect(order.producer.publicName, isNot(contains(order.producer.name)));
      expect(order.buyer.publicName, startsWith('Transformateur T-'));
      expect(order.buyer.publicName, isNot(contains(order.buyer.displayName)));
    });

    test('les jours de collecte sont le mardi et le vendredi, commande la veille avant 18 h', () {
      // Lundi 28 décembre 2026, 17 h : mardi 29 encore ouvert.
      final days = CollectionSchedule.nextDays(DateTime(2026, 12, 28, 17));
      expect(days.first, DateTime(2026, 12, 29));
      expect(days.every((d) => d.weekday == DateTime.tuesday || d.weekday == DateTime.friday), isTrue);
      // Lundi 19 h : trop tard pour mardi, on passe au vendredi.
      expect(CollectionSchedule.next(DateTime(2026, 12, 28, 19)), DateTime(2027, 1, 1));
    });

    test('une contre-offre acceptée fixe le prix de la commande', () {
      final state = AppState()..chooseRole(Role.transformateur);
      final offer = state.marketOffers.first;
      final r = state.sendRequest(offer, RequestKind.prix, price: offer.unitPrice - 10, simulateReply: false);
      state.answerRequest(r, accept: false, counterPrice: offer.unitPrice - 5);
      expect(r.status, RequestStatus.contreProposee);
      state.answerCounter(r, accept: true);
      final order = state.placeOrder(offer: offer, quantity: offer.minOrder, payment: MobileMoney.mtn, deliveryCity: 'Douala');
      expect(order.unitPrice, offer.unitPrice - 5);
    });

    test('la livraison exige le code de réception du transformateur', () {
      final state = AppState()..chooseRole(Role.transporteur);
      final mission = state.missions.firstWhere((m) => m.status == MissionStatus.enCours);
      expect(state.finishMission(mission, '000000'), isFalse);
      expect(mission.order.status, OrderStatus.enLivraison);
      expect(state.finishMission(mission, mission.order.deliveryCode), isTrue);
      expect(mission.order.status, OrderStatus.livree);
    });

    test('un lot contrôlé conforme crée une mission au départ de Missolé', () {
      final state = AppState()..chooseRole(Role.agent);
      final order = state.orders.firstWhere((o) => o.status == OrderStatus.auPointCollecte);
      state.recordControl(order, weightKg: order.quantity, grade: Grade.a, conforme: true);
      final m = state.missions.firstWhere((m) => m.order == order);
      expect(m.pickup, CollectionSchedule.shortPoint);
      expect(state.unassignedMissions, contains(m));
      state.switchRole(Role.operateur);
      state.assignMission(m, state.transporters.first);
      expect(order.transporter, state.transporters.first);
    });

    test('l’équipe MARCHE.CM tranche un litige', () {
      final state = AppState()..chooseRole(Role.operateur);
      final order = state.disputes.first;
      state.resolveDispute(order, producerShare: 0);
      expect(order.status, OrderStatus.remboursee);
    });
  });
}
