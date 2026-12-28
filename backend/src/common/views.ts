import { Role } from '../domain/enums';
import { Mission, Offer, Order, TradeRequest, User } from '../entities';

/**
 * Sérialisation selon la personne qui regarde. C'est ici que s'applique la
 * règle centrale du modèle intermédié : producteur et transformateur ne
 * reçoivent jamais l'identité, le numéro ni l'adresse de l'autre.
 */

export function publicName(u: User): string {
  switch (u.role) {
    case Role.Producteur:
      return `Producteur ${u.code}`;
    case Role.Cooperative:
      return `GIC ${u.code}`;
    case Role.Transformateur:
      return `Transformateur ${u.code}`;
    default:
      return u.company ?? u.name;
  }
}

export function publicUser(u: User) {
  return {
    code: u.code,
    role: u.role,
    label: publicName(u),
    zone: u.role === Role.Transformateur ? 'Douala' : u.city,
    verified: u.verified,
    rating: u.rating,
    reviews: u.reviews,
    trustScore: u.trustScore,
    members: u.members,
  };
}

export function meView(u: User) {
  return {
    id: u.id,
    phone: u.phone,
    role: u.role,
    code: u.code,
    publicLabel: u.role ? publicName(u) : null,
    name: u.name,
    company: u.company,
    city: u.city,
    quartier: u.quartier,
    region: u.region,
    verified: u.verified,
    rating: u.rating,
    reviews: u.reviews,
    trustScore: u.trustScore,
    members: u.members,
    pro: u.pro,
    profileComplete: u.role !== null,
  };
}

/** Coordonnées d'un membre de l'équipe ou d'un partenaire logistique. */
function staff(u: User) {
  return { id: u.id, code: u.code, name: u.company ?? u.name, rating: u.rating };
}

export function offerView(o: Offer, viewer: User, extra: { agreedPrice?: number | null } = {}) {
  const mine = o.producer.id === viewer.id;
  return {
    id: o.id,
    product: o.product,
    quantity: o.quantity,
    unitPrice: o.unitPrice,
    agreedPrice: extra.agreedPrice ?? null,
    minOrder: o.minOrder,
    availableFrom: o.availableFrom,
    grade: o.grade,
    description: o.description,
    photos: o.photos,
    groupSale: o.groupSale,
    status: o.status,
    views: mine ? o.views : undefined,
    createdAt: o.createdAt,
    mine,
    producer: publicUser(o.producer),
    collectionPoint: {
      id: o.collectionPoint.id,
      name: o.collectionPoint.name,
      depositHours: o.collectionPoint.depositHours,
      deliveryHours: o.collectionPoint.deliveryHours,
      distanceToDoualaKm: o.collectionPoint.distanceToDoualaKm,
    },
  };
}

export function requestView(r: TradeRequest, viewer: User) {
  const asSeller = r.offer.producer.id === viewer.id;
  return {
    id: r.id,
    kind: r.kind,
    status: r.status,
    price: r.price,
    quantity: r.quantity,
    date: r.date,
    question: r.question,
    counterPrice: r.counterPrice,
    answer: r.answer,
    agreedPrice: r.agreedPrice,
    createdAt: r.createdAt,
    answeredAt: r.answeredAt,
    offer: { id: r.offer.id, product: r.offer.product, unitPrice: r.offer.unitPrice, status: r.offer.status },
    counterpart: publicUser(asSeller ? r.buyer : r.offer.producer),
    asSeller,
  };
}

export function orderView(o: Order, viewer: User) {
  const role = viewer.role;
  const asBuyer = o.buyer.id === viewer.id;
  const asSeller = o.producer.id === viewer.id;
  const asTransporter = o.transporter?.id === viewer.id;
  const isStaff = role === Role.Agent || role === Role.Operateur;
  const base = {
    id: o.id,
    number: o.number,
    product: o.product,
    quantity: o.quantity,
    unitPrice: o.unitPrice,
    status: o.status,
    isFlash: o.isFlash,
    collectionDay: o.collectionDay,
    collectionPoint: { id: o.collectionPoint.id, name: o.collectionPoint.name, depositHours: o.collectionPoint.depositHours, deliveryHours: o.collectionPoint.deliveryHours },
    lotNumber: o.lotNumber,
    weighedKg: o.weighedKg,
    grade: o.grade,
    qrCode: o.qrCode,
    disputeReason: o.disputeReason,
    createdAt: o.createdAt,
    history: [...(o.history ?? [])].sort((a, b) => a.at.getTime() - b.at.getTime()).map((e) => ({ status: e.status, note: e.note, at: e.at })),
  };
  if (asBuyer) {
    return {
      ...base,
      as: 'acheteur',
      producer: publicUser(o.producer),
      transporter: o.transporter ? staff(o.transporter) : null,
      deliveryAddress: o.deliveryAddress,
      deliveryCode: o.deliveryCode,
      goodsAmount: o.goodsAmount,
      commission: o.commission,
      commissionRate: o.commissionRate,
      deliveryFee: o.deliveryFee,
      totalPaid: o.totalPaid,
      payment: o.payment,
      rating: o.buyerRating,
    };
  }
  if (asSeller) {
    return {
      ...base,
      as: 'vendeur',
      buyer: publicUser(o.buyer),
      goodsAmount: o.goodsAmount,
      payout: o.goodsAmount,
      payment: o.payment,
      rating: o.producerRating,
    };
  }
  if (asTransporter) {
    return {
      ...base,
      as: 'transporteur',
      deliveryAddress: o.deliveryAddress,
      recipient: { name: o.buyer.company ?? o.buyer.name, phone: o.buyer.phone },
      deliveryFee: o.deliveryFee,
    };
  }
  if (isStaff) {
    return {
      ...base,
      as: role,
      producer: role === Role.Operateur || role === Role.Agent ? { ...publicUser(o.producer), name: o.producer.name } : publicUser(o.producer),
      buyer: role === Role.Operateur ? { ...publicUser(o.buyer), name: o.buyer.company ?? o.buyer.name } : publicUser(o.buyer),
      transporter: o.transporter ? staff(o.transporter) : null,
      deliveryAddress: role === Role.Operateur ? o.deliveryAddress : undefined,
      goodsAmount: o.goodsAmount,
      commission: o.commission,
      deliveryFee: o.deliveryFee,
      totalPaid: o.totalPaid,
    };
  }
  return base;
}

export function missionView(m: Mission, viewer: User) {
  const o = m.order;
  return {
    id: m.id,
    status: m.status,
    pickup: m.pickup,
    dropoff: m.dropoff,
    distanceKm: m.distanceKm,
    fee: m.fee,
    when: m.when,
    order: {
      id: o.id,
      number: o.number,
      product: o.product,
      quantity: o.weighedKg ?? o.quantity,
      lotNumber: o.lotNumber,
      grade: o.grade,
      status: o.status,
      isFlash: o.isFlash,
    },
    transporter: o.transporter ? staff(o.transporter) : null,
    recipient:
      o.transporter?.id === viewer.id || viewer.role === Role.Operateur
        ? { name: o.buyer.company ?? o.buyer.name, phone: o.buyer.phone }
        : undefined,
    producer: 'non communiqué',
  };
}
