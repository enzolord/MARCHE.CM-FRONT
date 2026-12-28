import 'package:material_ui/material_ui.dart';

import '../../core/widgets.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../buyer/buyer_home.dart';
import '../buyer/flash_market_screen.dart';
import '../buyer/market_screen.dart';
import '../common/notifications_screen.dart';
import '../common/profile_screen.dart';
import '../common/wallet_screen.dart';
import '../logistics/agent_screens.dart';
import '../logistics/transporter_screens.dart';
import '../exchanges/exchanges_screen.dart';
import '../operator/operator_screens.dart';
import '../orders/orders_screen.dart';
import '../producer/my_offers_screen.dart';
import '../producer/producer_home.dart';

class _Tab {
  const _Tab(this.label, this.icon, this.selectedIcon, this.page, {this.orders = false});
  final String label;
  final bool orders;
  final IconData icon;
  final IconData selectedIcon;
  final Widget page;
}

/// Coquille principale : barre de navigation adaptée au rôle.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late int _index = widget.initialIndex;
  Role? _lastRole;

  List<_Tab> _tabsFor(Role role) => switch (role) {
        Role.producteur || Role.cooperative => const [
            _Tab('Accueil', Icons.home_outlined, Icons.home, ProducerHome()),
            _Tab('Offres', Icons.storefront_outlined, Icons.storefront, MyOffersScreen()),
            _Tab('Ventes', Icons.receipt_long_outlined, Icons.receipt_long, OrdersScreen(), orders: true),
            _Tab('Solde', Icons.account_balance_wallet_outlined, Icons.account_balance_wallet, WalletScreen()),
            _Tab('Plus', Icons.menu, Icons.menu, ProfileScreen()),
          ],
        Role.transformateur => const [
            _Tab('Accueil', Icons.home_outlined, Icons.home, BuyerHome()),
            _Tab('Marché', Icons.search, Icons.search, MarketScreen()),
            _Tab('Flash', Icons.bolt_outlined, Icons.bolt, FlashMarketScreen()),
            _Tab('Achats', Icons.receipt_long_outlined, Icons.receipt_long, OrdersScreen(), orders: true),
            _Tab('Plus', Icons.menu, Icons.menu, ProfileScreen()),
          ],
        Role.transporteur => const [
            _Tab('Missions', Icons.route_outlined, Icons.route, TransporterHome()),
            _Tab('Gains', Icons.account_balance_wallet_outlined, Icons.account_balance_wallet, WalletScreen()),
            _Tab('Plus', Icons.menu, Icons.menu, ProfileScreen()),
          ],
        Role.agent => const [
            _Tab('Contrôles', Icons.fact_check_outlined, Icons.fact_check, AgentHome()),
            _Tab('Remises', Icons.local_shipping_outlined, Icons.local_shipping, HandoverScreen()),
            _Tab('Historique', Icons.history, Icons.history, AgentHistoryScreen()),
            _Tab('Plus', Icons.menu, Icons.menu, ProfileScreen()),
          ],
        Role.operateur => const [
            _Tab('Pilotage', Icons.dashboard_outlined, Icons.dashboard, OperatorHome()),
            _Tab('Missions', Icons.route_outlined, Icons.route, OperatorMissionsScreen()),
            _Tab('Litiges', Icons.gavel_outlined, Icons.gavel, DisputesScreen()),
            _Tab('Plus', Icons.menu, Icons.menu, ProfileScreen()),
          ],
      };

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final role = state.role;
    final tabs = _tabsFor(role);
    if (_lastRole != role) {
      if (_lastRole != null) _index = 0;
      _lastRole = role;
    }
    if (_index >= tabs.length) _index = 0;
    return Scaffold(
      body: Column(
        children: [
          const OfflineBanner(),
          Expanded(
            child: IndexedStack(
              key: ValueKey(role),
              index: _index,
              children: [for (final t in tabs) t.page],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) {
          setState(() => _index = i);
          if (state.connected) state.refresh();
        },
        destinations: [
          for (final t in tabs)
            NavigationDestination(
              icon: t.orders
                  ? CountBadge(count: state.activeOrders.where((o) => o.status == OrderStatus.payeeSequestre || o.status == OrderStatus.livree).length, child: Icon(t.icon))
                  : Icon(t.icon),
              selectedIcon: Icon(t.selectedIcon),
              label: t.label,
            ),
        ],
      ),
    );
  }
}

/// Icônes « échanges » et « notifications » des barres de titre.
class TopActions extends StatelessWidget {
  const TopActions({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (state.role.sells || state.role == Role.transformateur)
          IconButton(
            tooltip: 'Échanges',
            onPressed: () => go<void>(context, const ExchangesScreen()),
            icon: CountBadge(count: state.pendingRequests, child: const Icon(Icons.swap_horiz)),
          ),
        IconButton(
          tooltip: 'Notifications',
          onPressed: () => go<void>(context, const NotificationsScreen()),
          icon: CountBadge(count: state.unreadNotifications, child: const Icon(Icons.notifications_outlined)),
        ),
        const SizedBox(width: 4),
      ],
    );
  }
}
