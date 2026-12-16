import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/semantics.dart';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'api.dart';
import 'customer.dart';
import 'design.dart';
import 'operations.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    SemanticsBinding.instance.ensureSemantics();
  }
  runApp(Jm3a(api: Api()));
}

class Jm3a extends StatefulWidget {
  const Jm3a({super.key, required this.api});
  final Api api;
  @override
  State<Jm3a> createState() => _Jm3aState();
}

class _Jm3aState extends State<Jm3a> {
  bool opening = true;
  bool signedIn = false;
  @override
  void initState() {
    super.initState();
    start();
  }

  Future<void> start() async {
    final restored = await Future.wait<Object>([
      widget.api.restore(),
      Future.delayed(const Duration(milliseconds: 1050), () => true),
    ]);
    if (mounted) {
      setState(() {
        signedIn = restored.first as bool;
        opening = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Jm3a · Livraison de quartier',
    debugShowCheckedModeBanner: false,
    theme: jmTheme(),
    home: AnimatedSwitcher(
      transitionBuilder: flipPage,
      duration: const Duration(milliseconds: 175),
      child: opening
          ? const Scaffold(key: ValueKey('opening'), body: Entrance())
          : signedIn
          ? Home(
              key: ValueKey(widget.api.role),
              api: widget.api,
              onLogout: () async {
                await widget.api.logout();
                if (mounted) setState(() => signedIn = false);
              },
            )
          : Login(
              key: const ValueKey('login'),
              api: widget.api,
              onLogin: () => setState(() => signedIn = true),
            ),
    ),
  );
}

class Login extends StatefulWidget {
  const Login({super.key, required this.api, required this.onLogin});
  final Api api;
  final VoidCallback onLogin;
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final user = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  late String? error = widget.api.loginError;
  bool get adminUrl => Uri.base.path.startsWith('/admin');
  @override
  void dispose() {
    user.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> signIn() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.login(user.text.trim(), password.text);
      if (mounted) widget.onLogin();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> openIdentity() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.hostedLogin();
      if (mounted && widget.api.role.isNotEmpty) widget.onLogin();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: LayoutBuilder(
              builder: (context, box) {
                final hero = ClipRRect(
                  borderRadius: BorderRadius.circular(29),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Image.asset(
                          'assets/quartier.jpg',
                          fit: BoxFit.cover,
                        ),
                      ),
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomLeft,
                              end: Alignment.topRight,
                              colors: [
                                ink.withValues(alpha: .92),
                                Colors.transparent,
                              ],
                              stops: const [.05, .69],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 24,
                        left: 24,
                        right: 20,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Tag(
                              'Tabriquet · Salé',
                              icon: Icons.place,
                              color: lime,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Chacun son panier.\nUn seul trajet.',
                              style: Theme.of(context).textTheme.headlineLarge
                                  ?.copyWith(color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
                final form = Panel(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Brand(),
                      ),
                      const SizedBox(height: 22),
                      Text(
                        adminUrl ? 'Console d’exploitation' : 'Connexion',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 16),
                      if (demoMode) ...[
                        TextField(
                          controller: user,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Identifiant',
                            prefixIcon: Icon(Icons.person_outline),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: password,
                          obscureText: true,
                          onSubmitted: (_) => signIn(),
                          decoration: const InputDecoration(
                            labelText: 'Mot de passe',
                            prefixIcon: Icon(Icons.lock_outline),
                          ),
                        ),
                        const SizedBox(height: 13),
                        FilledButton(
                          onPressed: busy ? null : () => signIn(),
                          child: Text(busy ? 'Connexion…' : 'Se connecter'),
                        ),
                      ],
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            error!,
                            style: const TextStyle(color: Colors.redAccent),
                          ),
                        ),
                      if (!demoMode)
                        FilledButton.icon(
                          onPressed: busy ? null : openIdentity,
                          icon: const Icon(Icons.lock_outline),
                          label: Text(
                            busy ? 'Connexion…' : 'Connexion sécurisée',
                          ),
                        ),
                    ],
                  ),
                );
                return box.maxWidth >= 740
                    ? Row(
                        children: [
                          Expanded(
                            flex: 12,
                            child: SizedBox(height: 540, child: hero),
                          ),
                          const SizedBox(width: 20),
                          Expanded(flex: 9, child: form),
                        ],
                      )
                    : Column(
                        children: [
                          SizedBox(height: 220, child: hero),
                          const SizedBox(height: 13),
                          form,
                        ],
                      );
              },
            ),
          ),
        ),
      ),
    ),
  );
}

class Home extends StatefulWidget {
  const Home({super.key, required this.api, required this.onLogout});
  final Api api;
  final VoidCallback onLogout;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int selected = 0;
  int unseen = 0;
  Set<String>? observedNotices;
  Timer? timer;
  late String? invitation =
      widget.api.sharedSlot ?? Uri.base.queryParameters['slot'];
  @override
  void initState() {
    super.initState();
    checkInbox();
    timer = Timer.periodic(const Duration(seconds: 4), (_) => checkInbox());
    if (widget.api.role == 'COURIER') unawaited(registerCourier());
  }

  Future<void> registerCourier() async {
    try {
      await widget.api.post('/api/delivery/couriers/presence');
    } catch (_) {}
  }

  Future<void> checkInbox() async {
    try {
      final result = await widget.api.list('/api/notifications/inbox');
      if (!mounted) return;
      final previous = observedNotices;
      final current = result.map((row) => row['id'] as String).toSet();
      observedNotices = current;
      setState(
        () => unseen = result.where((row) => row['read_at'] == null).length,
      );
      if (previous != null && selected != 2) {
        final alert = result
            .where(
              (row) => row['read_at'] == null && !previous.contains(row['id']),
            )
            .firstOrNull;
        if (alert != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(textValue(alert['title'])),
              behavior: SnackBarBehavior.floating,
              action: SnackBarAction(
                label: 'Voir',
                onPressed: () => setState(() => selected = 2),
              ),
            ),
          );
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.api.role;
    final ((String, IconData), (String, IconData)) items = switch (role) {
      'CUSTOMER' => (
        ('Quartier', Icons.grid_view_rounded),
        ('Mes paniers', Icons.shopping_bag_outlined),
      ),
      'MERCHANT' => (
        ('Créneaux', Icons.calendar_month_rounded),
        ('Catalogue', Icons.inventory_2_outlined),
      ),
      'COURIER' => (
        ('Mes tournées', Icons.route_rounded),
        ('Historique', Icons.task_alt),
      ),
      _ => (
        ('Supervision', Icons.dashboard_outlined),
        ('Journal', Icons.manage_search_rounded),
      ),
    };
    final tabs = [
      items.$1,
      items.$2,
      ('Alertes', Icons.notifications_none_rounded),
    ];
    final view = selected == 2
        ? Inbox(
            api: widget.api,
            onRead: checkInbox,
            onSlot: (id) async {
              if (role == 'CUSTOMER') {
                setState(() {
                  invitation = id;
                  selected = 0;
                });
              } else if (role == 'COURIER') {
                setState(() => selected = 0);
                try {
                  final offers = await widget.api.list('/api/orders/offers');
                  if (!context.mounted) return;
                  final offer = offers.where((v) => v['id'] == id).firstOrNull;
                  if (offer == null) {
                    notice(
                      context,
                      'Cette offre est terminée ou a déjà été réservée.',
                    );
                    return;
                  }
                  await openSheet(
                    context,
                    SafeArea(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: OfferTile(
                          api: widget.api,
                          item: offer,
                          refresh: () => Navigator.of(context).pop(),
                        ),
                      ),
                    ),
                  );
                } catch (e) {
                  if (context.mounted) notice(context, e);
                }
              }
            },
            onOrder: (id) {
              if (role == 'CUSTOMER' && id.isNotEmpty) {
                openSheet(context, Tracking(api: widget.api, id: id));
              }
            },
          )
        : switch (role) {
            'CUSTOMER' =>
              selected == 0
                  ? Neighborhood(
                      api: widget.api,
                      invitation: invitation,
                      onInvitation: () => invitation = null,
                      onOrdered: () => setState(() => selected = 1),
                    )
                  : Baskets(api: widget.api),
            'MERCHANT' =>
              selected == 0
                  ? MerchantBoard(api: widget.api)
                  : CatalogBoard(api: widget.api),
            'COURIER' => CourierBoard(api: widget.api, history: selected == 1),
            _ =>
              selected == 0
                  ? AdminBoard(api: widget.api)
                  : AuditBoard(api: widget.api),
          };
    final body = AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 175),
      transitionBuilder: flipPage,
      child: KeyedSubtree(key: ValueKey(selected), child: view),
    );
    final wide = MediaQuery.sizeOf(context).width >= 850;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1340),
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 28 : 17,
                    12,
                    wide ? 28 : 17,
                    8,
                  ),
                  child: Row(
                    children: [
                      const Brand(),
                      const Spacer(),
                      if (wide) ...[
                        Text(
                          widget.api.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(width: 12),
                      ],
                      if (wide)
                        Tag(switch (role) {
                          'MERCHANT' => 'Commerçant',
                          'COURIER' => 'Livreur',
                          'ADMIN' => 'Administration',
                          _ => 'Habitant',
                        }, color: mist),
                      if (!wide)
                        Flexible(
                          flex: 4,
                          child: Text(
                            widget.api.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      IconButton(
                        tooltip: 'Notifications',
                        onPressed: () => setState(() => selected = 2),
                        icon: Badge.count(
                          count: unseen,
                          isLabelVisible: unseen > 0,
                          child: const Icon(Icons.notifications_none_rounded),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Se déconnecter',
                        onPressed: widget.onLogout,
                        icon: const Icon(Icons.logout_rounded),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 205,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  22,
                                  24,
                                  12,
                                  0,
                                ),
                                child: Dock(
                                  tabs: tabs,
                                  chosen: selected,
                                  unseen: unseen,
                                  vertical: true,
                                  onSelect: (i) => setState(() => selected = i),
                                ),
                              ),
                            ),
                            Expanded(child: body),
                          ],
                        )
                      : body,
                ),
                if (!wide)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(13, 3, 13, 8),
                    child: Dock(
                      tabs: tabs,
                      chosen: selected,
                      unseen: unseen,
                      onSelect: (i) => setState(() => selected = i),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class Dock extends StatelessWidget {
  const Dock({
    super.key,
    required this.tabs,
    required this.chosen,
    required this.unseen,
    required this.onSelect,
    this.vertical = false,
  });
  final List<(String, IconData)> tabs;
  final int chosen, unseen;
  final ValueChanged<int> onSelect;
  final bool vertical;
  @override
  Widget build(BuildContext context) {
    final entries = List.generate(tabs.length, (i) {
      final active = i == chosen;
      Widget icon = Icon(tabs[i].$2, size: 19);
      if (i == 2 && unseen > 0) {
        icon = Badge(label: Text('$unseen'), child: icon);
      }
      return Semantics(
        selected: active,
        button: true,
        label: tabs[i].$1,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => onSelect(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 210),
              height: vertical ? 53 : 51,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: active ? lime : Colors.transparent,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisAlignment: vertical
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                children: [
                  if (vertical) const SizedBox(width: 8),
                  IconTheme(
                    data: IconThemeData(color: active ? ink : Colors.white),
                    child: icon,
                  ),
                  if (vertical || active) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        tabs[i].$1,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: active ? ink : Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    });
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: ink,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x27121f38),
            blurRadius: 16,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: vertical
          ? Column(mainAxisSize: MainAxisSize.min, children: entries)
          : Row(
              children: [
                for (var i = 0; i < entries.length; i++)
                  Expanded(flex: i == chosen ? 2 : 1, child: entries[i]),
              ],
            ),
    );
  }
}

class Inbox extends StatelessWidget {
  const Inbox({
    super.key,
    required this.api,
    required this.onRead,
    required this.onOrder,
    required this.onSlot,
  });
  final Api api;
  final VoidCallback onRead;
  final ValueChanged<String> onOrder, onSlot;
  @override
  Widget build(BuildContext context) => DataFeed(
    title: 'Alertes',
    subtitle: 'Les nouvelles de vos créneaux et livraisons.',
    load: () => api.list('/api/notifications/inbox'),
    emptyTitle: 'Aucune alerte',
    emptyDetail:
        'Les mises à jour de vos commandes ou affectations apparaîtront ici.',
    row: (context, item, refresh) => Panel(
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(
          backgroundColor: item['read_at'] == null ? lime : mist,
          child: const Icon(Icons.notifications_outlined, color: ink),
        ),
        title: Text(textValue(item['title'])),
        subtitle: Text(textValue(item['body'])),
        trailing: item['slot_id'] == null
            ? null
            : const Icon(Icons.arrow_outward_rounded, color: royal),
        onTap: () async {
          try {
            await api.post('/api/notifications/inbox/${item['id']}/read');
            refresh();
            onRead();
            if (item['slot_id'] != null) {
              onSlot(item['slot_id'] as String);
            } else {
              onOrder(textValue(item['order_id'], ''));
            }
          } catch (e) {
            if (context.mounted) notice(context, e);
          }
        },
      ),
    ),
  );
}
