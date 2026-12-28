import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../buyer/checkout_screen.dart';
import '../buyer/offer_detail_screen.dart';

/// Échanges structurés entre transformateurs et producteurs.
///
/// Il n'y a pas de messagerie libre : chaque échange est une demande
/// (prix, quantité, photos, jour, question) avec des réponses prédéfinies,
/// relayée par MARCHE.CM. Aucun numéro ni adresse ne peut passer.
class ExchangesScreen extends StatelessWidget {
  const ExchangesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final todo = state.requestsToHandle;
    final all = state.myRequests;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Échanges'),
          bottom: TabBar(tabs: [
            Tab(text: 'À traiter (${todo.length})'),
            Tab(text: 'Tous (${all.length})'),
          ]),
        ),
        body: TabBarView(
          children: [
            _list(context, todo, 'Rien à traiter', 'Les demandes qui attendent votre réponse apparaîtront ici.'),
            _list(context, all, 'Aucun échange', state.isSeller
                ? 'Les transformateurs peuvent vous envoyer des contre-offres et des questions sur vos offres.'
                : 'Depuis une offre, touchez « Négocier » pour faire une contre-offre ou poser une question.'),
          ],
        ),
      ),
    );
  }

  Widget _list(BuildContext context, List<TradeRequest> list, String title, String message) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const InfoBanner(
          icon: Icons.shield_outlined,
          color: AppColors.green,
          text: 'Pas de messagerie libre : les échanges passent par des demandes prédéfinies relayées par MARCHE.CM. Ni numéro, ni nom, ni adresse ne sont partagés.',
          margin: EdgeInsets.only(bottom: 12),
        ),
        if (list.isEmpty) Padding(padding: const EdgeInsets.only(top: 40), child: EmptyState(icon: Icons.swap_horiz, title: title, message: message)),
        for (final r in list) Padding(padding: const EdgeInsets.only(bottom: 10), child: RequestCard(request: r)),
      ],
    );
  }
}

class RequestCard extends StatelessWidget {
  const RequestCard({super.key, required this.request, this.showOffer = true});

  final TradeRequest request;
  final bool showOffer;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final r = request;
    final asSeller = r.producer == state.me;
    final other = asSeller ? r.buyer : r.producer;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(radius: 18, backgroundColor: AppColors.greenLight, child: Icon(r.kind.icon, size: 18, color: AppColors.green)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.kind.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('${asSeller ? 'De' : 'À'} ${other.publicName} · ${ago(r.answeredAt ?? r.createdAt)}', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                    ],
                  ),
                ),
                Pill(r.status.label, color: r.status.color),
              ],
            ),
            if (showOffer) ...[
              const SizedBox(height: 10),
              InkWell(
                onTap: () => go<void>(context, OfferDetailScreen(offer: r.offer)),
                child: Row(children: [
                  Text(r.offer.product.emoji, style: const TextStyle(fontSize: 18)),
                  const SizedBox(width: 6),
                  Expanded(child: Text('${r.offer.product.name} · ${fcfa(r.offer.unitPrice)}/${r.offer.product.unit}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: AppColors.muted))),
                ]),
              ),
            ],
            const SizedBox(height: 8),
            Text(r.summary, style: const TextStyle(fontWeight: FontWeight.w600)),
            if (r.answer != null) ...[
              const SizedBox(height: 6),
              Row(children: [
                const Icon(Icons.subdirectory_arrow_right, size: 18, color: AppColors.green),
                const SizedBox(width: 4),
                Expanded(child: Text(r.answer!, style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w600))),
              ]),
            ],
            ..._actions(context, state, asSeller),
          ],
        ),
      ),
    );
  }

  List<Widget> _actions(BuildContext context, AppState state, bool asSeller) {
    final r = request;
    Widget row(List<Widget> children) => Padding(padding: const EdgeInsets.only(top: 12), child: Row(children: children));
    const gap = SizedBox(width: 8);
    ButtonStyle small() => FilledButton.styleFrom(minimumSize: const Size(0, 42), padding: const EdgeInsets.symmetric(horizontal: 12));
    ButtonStyle smallOutline() => OutlinedButton.styleFrom(minimumSize: const Size(0, 42), padding: const EdgeInsets.symmetric(horizontal: 12));

    if (asSeller && r.status == RequestStatus.enAttente) {
      switch (r.kind) {
        case RequestKind.question:
          final options = Questions.answers[r.question] ?? const ['Oui', 'Non'];
          return [
            const SizedBox(height: 10),
            const Text('Choisissez votre réponse :', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final a in options) ActionChip(label: Text(a), onPressed: () => state.answerRequest(r, accept: true, answer: a)),
            ]),
          ];
        case RequestKind.photos:
          return [
            row([
              Expanded(
                child: FilledButton.icon(
                  style: small(),
                  onPressed: () {
                    state.answerRequest(r, accept: true, answer: '3 photos du lot ajoutées par le vendeur');
                    toast(context, 'Photos envoyées. Les métadonnées (lieu, téléphone) sont retirées.');
                  },
                  icon: const Icon(Icons.photo_camera, size: 18),
                  label: const Text('Prendre 3 photos'),
                ),
              ),
            ]),
          ];
        case RequestKind.prix:
          return [
            row([
              Expanded(child: OutlinedButton(style: smallOutline(), onPressed: () => state.answerRequest(r, accept: false), child: const Text('Refuser'))),
              gap,
              Expanded(child: OutlinedButton(style: smallOutline(), onPressed: () => _counter(context, state), child: const Text('Contre-offre'))),
              gap,
              Expanded(child: FilledButton(style: small(), onPressed: () => state.answerRequest(r, accept: true), child: const Text('Accepter'))),
            ]),
          ];
        case RequestKind.quantite || RequestKind.date:
          return [
            row([
              Expanded(child: OutlinedButton(style: smallOutline(), onPressed: () => state.answerRequest(r, accept: false), child: const Text('Refuser'))),
              gap,
              Expanded(child: FilledButton(style: small(), onPressed: () => state.answerRequest(r, accept: true), child: const Text('Accepter'))),
            ]),
          ];
      }
    }
    if (!asSeller && r.status == RequestStatus.contreProposee) {
      return [
        row([
          Expanded(child: OutlinedButton(style: smallOutline(), onPressed: () => state.answerCounter(r, accept: false), child: const Text('Refuser'))),
          gap,
          Expanded(flex: 2, child: FilledButton(style: small(), onPressed: () => state.answerCounter(r, accept: true), child: Text('Accepter ${groupThousands(r.counterPrice ?? 0)} F'))),
        ]),
      ];
    }
    if (!asSeller && r.agreedPrice != null && r.offer.status == OfferStatus.active) {
      return [
        row([
          Expanded(
            child: FilledButton.icon(
              style: small(),
              onPressed: () => go<void>(context, CheckoutScreen(offer: r.offer)),
              icon: const Icon(Icons.shopping_cart_checkout, size: 18),
              label: Text('Commander à ${groupThousands(r.agreedPrice!)} F'),
            ),
          ),
        ]),
      ];
    }
    return const [];
  }

  Future<void> _counter(BuildContext context, AppState state) async {
    final r = request;
    final suggestion = (((r.price ?? r.offer.unitPrice) + r.offer.unitPrice) / 2 / 10).round() * 10;
    final price = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _PriceSheet(title: 'Votre contre-proposition', unit: r.offer.product.unit, initial: suggestion),
    );
    if (price != null) state.answerRequest(r, accept: false, counterPrice: price);
  }
}

class _PriceSheet extends StatefulWidget {
  const _PriceSheet({required this.title, required this.unit, required this.initial});

  final String title;
  final String unit;
  final int initial;

  @override
  State<_PriceSheet> createState() => _PriceSheetState();
}

class _PriceSheetState extends State<_PriceSheet> {
  late final _c = TextEditingController(text: '${widget.initial}');

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          TextField(
            controller: _c,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: 'Prix', suffixText: 'FCFA / ${widget.unit}'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              final v = parseNum(_c.text);
              if (v != null && v > 0) Navigator.pop(context, v.round());
            },
            child: const Text('Envoyer'),
          ),
        ],
      ),
    );
  }
}

/// Feuille « Négocier » ouverte par le transformateur depuis une offre.
Future<void> showRequestSheet(BuildContext context, Offer offer) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _RequestSheet(offer: offer),
  );
  if (sent == true && context.mounted) {
    toast(context, 'Demande envoyée au ${offer.producer.publicName} via MARCHE.CM');
  }
}

class _RequestSheet extends StatefulWidget {
  const _RequestSheet({required this.offer});

  final Offer offer;

  @override
  State<_RequestSheet> createState() => _RequestSheetState();
}

class _RequestSheetState extends State<_RequestSheet> {
  RequestKind _kind = RequestKind.prix;
  late final _price = TextEditingController(text: '${(widget.offer.unitPrice * 0.92 / 10).round() * 10}');
  late final _quantity = TextEditingController(text: qty(widget.offer.minOrder * 2).replaceAll(' ', ''));
  late DateTime _date = CollectionSchedule.nextDays(DateTime.now())[1];
  String _question = Questions.answers.keys.first;

  @override
  void dispose() {
    _price.dispose();
    _quantity.dispose();
    super.dispose();
  }

  void _send() {
    final state = AppScope.read(context);
    final o = widget.offer;
    switch (_kind) {
      case RequestKind.prix:
        final p = parseNum(_price.text);
        if (p == null || p <= 0) return toast(context, 'Indiquez un prix');
        state.sendRequest(o, _kind, price: p.round());
      case RequestKind.quantite:
        final q = parseNum(_quantity.text);
        if (q == null || q <= 0) return toast(context, 'Indiquez une quantité');
        state.sendRequest(o, _kind, quantity: q);
      case RequestKind.date:
        state.sendRequest(o, _kind, date: _date);
      case RequestKind.question:
        state.sendRequest(o, _kind, question: _question);
      case RequestKind.photos:
        state.sendRequest(o, _kind);
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.offer;
    final days = CollectionSchedule.nextDays(DateTime.now());
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Négocier', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('${o.product.name} · ${o.producer.publicName}', style: const TextStyle(color: AppColors.muted)),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final k in RequestKind.values)
                ChoiceChip(
                  avatar: Icon(k.icon, size: 18),
                  label: Text(k.label),
                  selected: _kind == k,
                  onSelected: (_) => setState(() => _kind = k),
                ),
            ]),
            const SizedBox(height: 16),
            switch (_kind) {
              RequestKind.prix => TextField(
                  controller: _price,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: 'Votre prix', suffixText: 'FCFA / ${o.product.unit}', helperText: 'Prix affiché : ${fcfa(o.unitPrice)}'),
                ),
              RequestKind.quantite => TextField(
                  controller: _quantity,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: 'Quantité souhaitée', suffixText: o.product.unit, helperText: 'Disponible : ${qty(o.quantity)} ${o.product.unit}'),
                ),
              RequestKind.date => Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final d in days)
                    ChoiceChip(label: Text(dayLabel(d)), selected: _date == d, onSelected: (_) => setState(() => _date = d)),
                ]),
              RequestKind.question => Column(children: [
                  for (final q in Questions.answers.keys)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: Icon(_question == q ? Icons.radio_button_checked : Icons.radio_button_off, color: _question == q ? AppColors.green : AppColors.muted),
                      title: Text(q, style: const TextStyle(fontSize: 14)),
                      onTap: () => setState(() => _question = q),
                    ),
                ]),
              RequestKind.photos => const Text('Le producteur prend 3 photos récentes du lot. Elles sont publiées sans lieu ni coordonnées.', style: TextStyle(color: AppColors.muted)),
            },
            const SizedBox(height: 16),
            const ProtectedNote(text: 'MARCHE.CM relaie la demande : aucun contact direct'),
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _send, icon: const Icon(Icons.send), label: const Text('Envoyer la demande'))),
          ],
        ),
      ),
    );
  }
}
