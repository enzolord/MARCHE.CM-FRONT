import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../orders/order_detail_screen.dart';
import '../shell/home_shell.dart';

/// Espace de l'équipe MARCHE.CM : pilotage du jour de collecte,
/// attribution des missions et arbitrage des litiges.
class OperatorHome extends StatelessWidget {
  const OperatorHome({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final next = CollectionSchedule.next(DateTime.now());
    final active = state.orders.where((o) => !o.status.isFinal).toList();
    int count(OrderStatus s) => active.where((o) => o.status == s).length;
    final pendingRequests = state.requests.where((r) => r.status.open).length;
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pilotage'),
            Text('Pilote Missolé – Douala', style: TextStyle(fontSize: 13, color: AppColors.muted, fontWeight: FontWeight.w400)),
          ],
        ),
        actions: const [TopActions()],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [AppColors.green, AppColors.greenDark], begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Prochain jour de collecte', style: TextStyle(color: Colors.white70)),
                Text(dayLabel(next), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text('${state.ordersFor(next).length} commande(s) · dépôts ${CollectionSchedule.depositHours}', style: const TextStyle(color: Colors.white)),
              ],
            ),
          ),
          const SectionTitle('Circuit en cours', padding: EdgeInsets.fromLTRB(0, 20, 0, 8)),
          _Flow(steps: [
            ('Payées', count(OrderStatus.payeeSequestre), Icons.lock),
            ('À déposer', count(OrderStatus.enPreparation), Icons.inventory_2),
            ('À Missolé', count(OrderStatus.auPointCollecte) + count(OrderStatus.controleeConforme), Icons.warehouse),
            ('En route', count(OrderStatus.enLivraison), Icons.local_shipping),
            ('Livrées', count(OrderStatus.livree), Icons.inventory),
          ]),
          const SizedBox(height: 16),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: KpiCard(label: 'Fonds en séquestre', value: fcfa(state.escrowTotal), icon: Icons.lock_clock, color: AppColors.blue)),
                const SizedBox(width: 10),
                Expanded(child: KpiCard(label: 'Commissions encaissées', value: fcfa(state.commissionsTotal), icon: Icons.savings_outlined)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: KpiCard(label: 'Missions à attribuer', value: '${state.unassignedMissions.length}', icon: Icons.route, color: AppColors.flash)),
                const SizedBox(width: 10),
                Expanded(child: KpiCard(label: 'Litiges ouverts', value: '${state.disputes.length}', icon: Icons.gavel, color: AppColors.red)),
                const SizedBox(width: 10),
                Expanded(child: KpiCard(label: 'Échanges en cours', value: '$pendingRequests', icon: Icons.swap_horiz, color: AppColors.muted)),
              ],
            ),
          ),
          const SectionTitle('Échanges relayés', padding: EdgeInsets.fromLTRB(0, 20, 0, 8)),
          const Text('Aucun texte libre : seuls des échanges structurés circulent entre les parties.', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
          const SizedBox(height: 8),
          for (final r in state.requests.take(5))
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: Icon(r.kind.icon, color: AppColors.green),
                title: Text('${r.buyer.code} / ${r.producer.code} · ${r.offer.product.name}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                subtitle: Text(r.summary, maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: Pill(r.status.label, color: r.status.color),
              ),
            ),
        ],
      ),
    );
  }
}

class _Flow extends StatelessWidget {
  const _Flow({required this.steps});

  final List<(String, int, IconData)> steps;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        child: Row(
          children: [
            for (final (label, n, icon) in steps)
              Expanded(
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: n > 0 ? AppColors.greenLight : AppColors.page,
                      child: Icon(icon, size: 18, color: n > 0 ? AppColors.green : AppColors.muted),
                    ),
                    const SizedBox(height: 6),
                    Text('$n', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                    Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Attribution des missions de livraison aux transporteurs partenaires.
class OperatorMissionsScreen extends StatelessWidget {
  const OperatorMissionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final todo = state.unassignedMissions;
    final others = state.missions.where((m) => !todo.contains(m)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Missions de livraison')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const InfoBanner(
            icon: Icons.verified_user_outlined,
            color: AppColors.green,
            text: 'Transporteurs sous contrat : CNI, permis, carte grise et caution vérifiés. Ils partent toujours du point de collecte et ne connaissent pas le producteur.',
            margin: EdgeInsets.only(bottom: 12),
          ),
          SectionTitle('À attribuer (${todo.length})', padding: const EdgeInsets.fromLTRB(0, 8, 0, 8)),
          if (todo.isEmpty) const Text('Toutes les missions ont un transporteur.', style: TextStyle(color: AppColors.muted)),
          for (final m in todo) _MissionTile(mission: m, assign: true),
          const SectionTitle('Attribuées', padding: EdgeInsets.fromLTRB(0, 20, 0, 8)),
          for (final m in others) _MissionTile(mission: m),
        ],
      ),
    );
  }
}

class _MissionTile extends StatelessWidget {
  const _MissionTile({required this.mission, this.assign = false});

  final Mission mission;
  final bool assign;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.read(context);
    final o = mission.order;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              ProductThumb(o.product, size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${o.lotNumber ?? o.shortId} · ${qty(o.weighedKg ?? o.quantity)} ${o.product.unit}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text('Missolé – ${mission.dropoff}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                ]),
              ),
              Text(fcfa(mission.fee), style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.green)),
            ]),
            const SizedBox(height: 8),
            if (assign)
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final t in state.transporters)
                  ActionChip(
                    avatar: const Icon(Icons.local_shipping, size: 18),
                    label: Text('${t.displayName} · ${t.rating.toStringAsFixed(1).replaceAll('.', ',')}★'),
                    onPressed: () {
                      state.assignMission(mission, t);
                      toast(context, 'Mission attribuée à ${t.displayName}');
                    },
                  ),
              ])
            else
              Row(children: [
                Expanded(child: Text(o.transporter?.displayName ?? '—', style: const TextStyle(fontSize: 13))),
                Pill(mission.status.label, color: mission.status.color),
              ]),
          ],
        ),
      ),
    );
  }
}

final _compact = OutlinedButton.styleFrom(minimumSize: const Size(0, 42), padding: const EdgeInsets.symmetric(horizontal: 8));
final _compactFilled = FilledButton.styleFrom(minimumSize: const Size(0, 42), padding: const EdgeInsets.symmetric(horizontal: 8));

/// Litiges : décision sur la base de la pesée et des photos de Missolé.
class DisputesScreen extends StatelessWidget {
  const DisputesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final list = state.disputes;
    return Scaffold(
      appBar: AppBar(title: const Text('Litiges')),
      body: list.isEmpty
          ? const EmptyState(icon: Icons.gavel, title: 'Aucun litige ouvert', message: 'Les problèmes signalés par les transformateurs apparaissent ici. Les fonds restent bloqués jusqu’à votre décision.')
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final o = list[i];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InkWell(
                          onTap: () => go<void>(context, OrderDetailScreen(order: o)),
                          child: Row(children: [
                            ProductThumb(o.product, size: 44),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${o.shortId} · ${o.product.name}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                Text('${o.buyer.code} contre ${o.producer.code} · ${fcfa(o.goodsAmount)}', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                              ]),
                            ),
                            const Icon(Icons.chevron_right, color: AppColors.muted),
                          ]),
                        ),
                        const SizedBox(height: 10),
                        InfoBanner(icon: Icons.report_problem_outlined, color: AppColors.red, text: o.disputeReason ?? 'Problème signalé', margin: EdgeInsets.zero),
                        const SizedBox(height: 8),
                        Text(
                          'Contrôle à Missolé : ${qty(o.weighedKg ?? o.quantity)} kg pesés, grade ${o.grade?.code ?? '—'}, étiquette ${o.lotNumber ?? '—'}.',
                          style: const TextStyle(fontSize: 13),
                        ),
                        const SizedBox(height: 12),
                        const Text('Part versée au producteur (le reste est remboursé au transformateur) :', style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                        const SizedBox(height: 6),
                        Row(children: [
                          Expanded(child: OutlinedButton(style: _compact, onPressed: () => _decide(context, state, o, 0), child: const Text('0 %'))),
                          const SizedBox(width: 8),
                          Expanded(child: OutlinedButton(style: _compact, onPressed: () => _decide(context, state, o, 0.9), child: const Text('90 %'))),
                          const SizedBox(width: 8),
                          Expanded(child: FilledButton(style: _compactFilled, onPressed: () => _decide(context, state, o, 1), child: const Text('100 %'))),
                        ]),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _decide(BuildContext context, AppState state, Order o, double share) async {
    final pct = (share * 100).round();
    final ok = await confirm(
      context,
      title: 'Confirmer la décision ?',
      message: pct == 0
          ? 'Le transformateur est remboursé de ${fcfa(o.totalPaid)}.'
          : pct == 100
              ? '${fcfa(o.goodsAmount)} sont versés au producteur.'
              : '${fcfa((o.goodsAmount * share).round())} au producteur, le reste remboursé au transformateur.',
    );
    if (ok) state.resolveDispute(o, producerShare: share);
  }
}
