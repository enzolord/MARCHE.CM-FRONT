import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/app_state.dart';
import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../orders/order_detail_screen.dart';
import 'payment_dialog.dart';

/// Commande et paiement en séquestre.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, required this.offer});

  final Offer offer;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  late final TextEditingController _quantity;
  MobileMoney _payment = MobileMoney.mtn;
  bool _delivery = true;
  late final List<DateTime> _days = CollectionSchedule.nextDays(DateTime.now()).where((d) => !d.isBefore(DateTime(widget.offer.availableFrom.year, widget.offer.availableFrom.month, widget.offer.availableFrom.day))).toList();
  late DateTime? _day = _days.isEmpty ? null : _days.first;
  late String _quartier = AppScope.read(context).me?.quartier ?? Catalog.quartiers.first;

  @override
  void initState() {
    super.initState();
    final o = widget.offer;
    final start = o.quantity < o.minOrder * 2 ? o.quantity : o.minOrder * 2;
    _quantity = TextEditingController(text: qty(start).replaceAll(' ', ''));
  }

  @override
  void dispose() {
    _quantity.dispose();
    super.dispose();
  }

  double get _q => parseNum(_quantity.text) ?? 0;

  String? get _error {
    final o = widget.offer;
    if (_q <= 0) return 'Indiquez une quantité';
    if (_q < o.minOrder) return 'Minimum ${qty(o.minOrder)} ${o.product.unit}';
    if (_q > o.quantity) return 'Maximum ${qty(o.quantity)} ${o.product.unit}';
    if (_day == null) return 'Aucun jour de collecte disponible';
    return null;
  }

  Future<void> _pay(int total) async {
    final state = AppScope.read(context);
    final ok = await payWithMobileMoney(context, amount: total, operator: _payment, phone: state.me!.phone);
    if (!ok || !mounted) return;
    final order = await state.placeOrderAsync(offer: widget.offer, quantity: _q, payment: _payment, withDelivery: _delivery, collectionDay: _day, quartier: _quartier);
    if (order == null || !mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => OrderDetailScreen(order: order)));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final o = widget.offer;
    final price = state.agreedPriceFor(o) ?? o.unitPrice;
    final goods = (_q * price).round();
    final rate = state.proSubscriber ? 0.02 : 0.03;
    final commission = (goods * rate).round();
    final delivery = _delivery ? state.estimateDelivery(o.distanceKm, _q) : 0;
    final total = goods + commission + delivery;

    return Scaffold(
      appBar: AppBar(title: const Text('Commander')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.all(12),
              leading: ProductThumb(o.product, size: 52),
              title: Text(o.product.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${fcfa(price)}/${o.product.unit}${price != o.unitPrice ? ' (prix négocié)' : ''} · ${o.producer.publicName}'),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _quantity,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Quantité',
              suffixText: o.product.unit,
              errorText: _error,
              helperText: 'Disponible : ${qty(o.quantity)} ${o.product.unit} · minimum ${qty(o.minOrder)}',
            ),
          ),
          const SizedBox(height: 20),
          const Text('Jour de collecte et de livraison', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final d in _days) ChoiceChip(label: Text(dayLabel(d)), selected: _day == d, onSelected: (_) => setState(() => _day = d)),
          ]),
          const SizedBox(height: 6),
          const Text('Le producteur dépose le lot à Missolé le matin ; il est contrôlé puis livré l’après-midi. Commandes jusqu’à la veille 18 h.', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, icon: Icon(Icons.local_shipping_outlined), label: Text('Livraison à Douala')),
              ButtonSegment(value: false, icon: Icon(Icons.warehouse_outlined), label: Text('Retrait')),
            ],
            selected: {_delivery},
            onSelectionChanged: (s) => setState(() => _delivery = s.first),
          ),
          const SizedBox(height: 12),
          if (_delivery)
            DropdownButtonFormField<String>(
              initialValue: _quartier,
              decoration: const InputDecoration(labelText: 'Quartier de livraison (Douala)', prefixIcon: Icon(Icons.place_outlined)),
              items: [for (final q in Catalog.quartiers) DropdownMenuItem(value: q, child: Text(q))],
              onChanged: (v) => setState(() => _quartier = v ?? _quartier),
            )
          else
            const InfoBanner(icon: Icons.warehouse_outlined, text: 'Vous récupérez le lot contrôlé au point de collecte de Missolé, l’après-midi du jour de collecte.'),
          const SizedBox(height: 12),
          const ProtectedNote(text: 'Le producteur ne voit ni votre nom ni votre adresse'),
          const SizedBox(height: 20),
          const Text('Paiement', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          PaymentPicker(value: _payment, onChanged: (m) => setState(() => _payment = m)),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  AmountRow('Marchandise', fcfa(goods), hint: 'Versée intégralement au producteur'),
                  AmountRow('Commission MARCHE.CM (${(rate * 100).round()} %)', fcfa(commission), hint: state.proSubscriber ? 'Tarif Pro' : 'Contrôle qualité, séquestre et suivi inclus'),
                  if (_delivery) AmountRow('Livraison Missolé – Douala', fcfa(delivery), hint: 'Transporteur partenaire vérifié'),
                  const Divider(height: 24),
                  AmountRow('Total à payer', fcfa(total), bold: true),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const InfoBanner(
            icon: Icons.lock_outline,
            color: AppColors.green,
            text: 'Séquestre : l’argent est bloqué jusqu’à la livraison. Vous recevrez un code à donner au transporteur une fois le lot vérifié. Lot non conforme au contrôle = remboursement intégral.',
          ),
          const SizedBox(height: 100),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _error == null ? () => _pay(total) : null,
            icon: const Icon(Icons.lock),
            label: Text('Payer ${fcfa(total)}'),
          ),
        ),
      ),
    );
  }
}
