import 'dart:async';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'api.dart';
import 'design.dart';
import 'geo.dart';
import 'presentation.dart';

import 'package:latlong2/latlong.dart';

class Neighborhood extends StatefulWidget {
  const Neighborhood({
    super.key,
    required this.api,
    required this.onOrdered,
    required this.onInvitation,
    this.invitation,
  });
  final Api api;
  final VoidCallback onOrdered, onInvitation;
  final String? invitation;
  @override
  State<Neighborhood> createState() => _NeighborhoodState();
}

class _NeighborhoodState extends State<Neighborhood> {
  LatLng? here;
  @override
  void initState() {
    super.initState();
    final id = widget.invitation;
    if (id != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => loadInvite(id));
    }
  }

  Future<void> loadInvite(String id) async {
    widget.onInvitation();
    try {
      final slot = await widget.api.get(
        '/api/orders/slots/${Uri.encodeComponent(id)}',
      );
      if (mounted) await openSlot(slot);
    } catch (e) {
      if (mounted) notice(context, e);
    }
  }

  Future<void> openSlot(Data item) async {
    final ready = await openSheet<bool>(
      context,
      SlotShop(api: widget.api, initial: item),
    );
    if (mounted && ready == true) widget.onOrdered();
  }

  @override
  Widget build(BuildContext context) => DataFeed(
    title: 'Les prochains départs',
    subtitle: 'Choisissez un point de remise et composez votre panier.',
    header: Column(
      children: [
        FeatureHero(name: widget.api.name),
        if (demoMode)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: FilledButton.icon(
              icon: const Icon(Icons.delivery_dining),
              label: const Text('Simulation de livraison'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const DeliveryPresentation(),
                ),
              ),
            ),
          ),
        Semantics(
          container: true,
          child: Locate(changed: (p) => setState(() => here = p)),
        ),
      ],
    ),
    load: () => widget.api.list('/api/orders/slots/list'),
    emptyTitle: 'Aucun créneau ouvert',
    emptyDetail: 'Les départs publiés par l’épicier apparaîtront ici.',
    row: (context, item, refresh) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (here != null && destination(item) != null)
          Tag(
            distanceLabel(const Distance()(here!, destination(item)!)),
            icon: Icons.near_me,
          ),
        SlotTile(slot: item, onOpen: () => openSlot(item)),
      ],
    ),
  );
}

class FeatureHero extends StatelessWidget {
  const FeatureHero({super.key, required this.name});
  final String name;
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 650;
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: SizedBox(
        height: wide ? 204 : 195,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const NeighborhoodArtwork(),
            Positioned(
              left: 22,
              right: 20,
              bottom: 22,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Tag('Tabriquet · Salé', color: lime, icon: Icons.place),
                  const SizedBox(height: 9),
                  Text(
                    'Bonjour, $name.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      color: Colors.white,
                      fontSize: wide ? 48 : 39,
                    ),
                  ),
                  const SizedBox(height: 7),
                  const Text(
                    'Les prochaines livraisons près de chez toi.',
                    style: TextStyle(color: Colors.white, fontSize: 14),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SlotTile extends StatelessWidget {
  const SlotTile({super.key, required this.slot, required this.onOpen});
  final Data slot;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final joined = integer(slot['joined']), minimum = integer(slot['minimum']);
    final missing = math.max(0, minimum - joined);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 47,
                height: 47,
                decoration: BoxDecoration(
                  color: mist,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.storefront_rounded, color: royal),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      textValue(slot['merchant_name']),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      textValue(slot['point']),
                      style: const TextStyle(color: quiet),
                    ),
                  ],
                ),
              ),
              Tag(
                schedule(slot['handoff_at']),
                icon: Icons.schedule,
                color: lime,
              ),
            ],
          ),
          const SizedBox(height: 16),
          LinearProgressIndicator(
            value: minimum == 0 ? 0 : (joined / minimum).clamp(0, 1),
            minHeight: 7,
            borderRadius: BorderRadius.circular(8),
            backgroundColor: mist,
            color: royal,
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 10,
            runSpacing: 4,
            children: [
              Text(
                missing > 0
                    ? 'Encore $missing panier${missing == 1 ? '' : 's'} pour confirmer'
                    : 'Seuil de départ atteint',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text(
                '${cash(slot['max_fee'])} / panier',
                style: const TextStyle(
                  color: royal,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: onOpen,
            icon: const Icon(Icons.arrow_outward, size: 17),
            label: const Text('Voir le créneau'),
          ),
        ],
      ),
    );
  }
}

class SlotShop extends StatefulWidget {
  const SlotShop({super.key, required this.api, required this.initial});
  final Api api;
  final Data initial;
  @override
  State<SlotShop> createState() => _SlotShopState();
}

class _SlotShopState extends State<SlotShop> {
  late Data slot = widget.initial;
  late Future<List<Data>> products = loadProducts();
  final quantities = <String, int>{};
  String category = 'Tout';
  String key = requestKey();
  bool sending = false;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 5), (_) => refreshSlot());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<List<Data>> loadProducts() => widget.api.list(
    '/api/catalog/products?merchant=${Uri.encodeQueryComponent(textValue(slot['merchant_id']))}',
  );
  Future<void> refreshSlot() async {
    try {
      final fresh = await widget.api.get('/api/orders/slots/${slot['id']}');
      if (mounted) setState(() => slot = fresh);
    } catch (_) {}
  }

  Future<void> share(BuildContext context) async {
    final link = widget.api.invitation(textValue(slot['id']));
    final box = context.findRenderObject() as RenderBox?;
    try {
      final result = await SharePlus.instance.share(
        ShareParams(
          text:
              'Un départ groupé chez ${slot['merchant_name']} à ${schedule(slot['handoff_at'])} · $link',
          sharePositionOrigin: box != null
              ? box.localToGlobal(Offset.zero) & box.size
              : null,
        ),
      );
      if (result.status == ShareResultStatus.unavailable) {
        await Clipboard.setData(ClipboardData(text: '$link'));
        if (context.mounted) notice(context, 'Lien copié.');
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: '$link'));
      if (context.mounted) notice(context, 'Lien copié.');
    }
  }

  Future<void> checkout(List<Data> selected, int subtotal) async {
    final answer = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmer votre panier ?'),
        content: Text(
          'Vos produits : ${cash(subtotal)}\nLivraison : ${cash(slot['max_fee'])} (fixe).\n\nTotal à la remise · ${cash(subtotal + integer(slot['max_fee']))}.\nDépart confirmé quand tous les paniers sont réunis.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Revenir'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );
    if (answer != true || !mounted) return;
    setState(() => sending = true);
    try {
      await widget.api.post('/api/orders/checkout/${slot['id']}', {
        'requestKey': key,
        'items': [
          for (final p in selected)
            {
              'productId': p['id'],
              'quantity': quantities[p['id']],
              'price': p['price'],
            },
        ],
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      if (e is ApiError && e.status == 409) {
        setState(() {
          key = requestKey();
          category = 'Tout';
          quantities.clear();
          products = loadProducts();
        });
      }
      notice(context, e);
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final minimum = integer(slot['minimum']);
    final open =
        slot['status'] == 'OPEN' &&
        (dateValue(slot['closes_at'])?.isAfter(DateTime.now()) ?? false);
    return FutureBuilder<List<Data>>(
      future: products,
      builder: (context, snapshot) {
        final all = snapshot.data ?? [];
        final categories = [
          'Tout',
          ...all.map((p) => textValue(p['category'])).toSet(),
        ];
        final list = all
            .where((p) => category == 'Tout' || p['category'] == category)
            .toList();
        final selected = all
            .where((p) => (quantities[p['id']] ?? 0) > 0)
            .toList();
        final subtotal = selected.fold<int>(
          0,
          (sum, p) => sum + integer(p['price']) * quantities[p['id']]!,
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          textValue(slot['merchant_name']),
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      ),
                      Builder(
                        builder: (context) => IconButton.filledTonal(
                          tooltip: 'Partager le créneau',
                          onPressed: () => share(context),
                          icon: const Icon(Icons.ios_share_rounded),
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Fermer',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 7,
                    runSpacing: 5,
                    children: [
                      Tag(
                        'Remise à ${schedule(slot['handoff_at'])}',
                        icon: Icons.schedule,
                        color: lime,
                      ),
                      Tag(
                        'Commande avant ${schedule(slot['closes_at'])}',
                        icon: Icons.hourglass_bottom,
                      ),
                      Tag(labelState(slot['status'])),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    textValue(slot['point']),
                    style: const TextStyle(color: quiet),
                  ),
                  const SizedBox(height: 12),
                  Panel(
                    color: mist,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '${integer(slot['joined'])} sur $minimum paniers requis · ${cash(slot['max_fee'])} de livraison par panier',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          "Trajet de ${cash(slot['trip_fee'])} partagé entre $minimum voisins · Tarif fixe",
                        ),
                        const SizedBox(height: 10),
                        LinearProgressIndicator(
                          value: minimum > 0
                              ? (integer(slot['joined']) / minimum).clamp(
                                  0.0,
                                  1.0,
                                )
                              : 0,
                          borderRadius: BorderRadius.circular(6),
                          minHeight: 6,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 15),
                  if (!open)
                    const EmptyView(
                      'Ce créneau est clôturé',
                      'Réouvrez le quartier pour choisir un nouveau départ.',
                    ),
                  if (open &&
                      snapshot.connectionState == ConnectionState.waiting)
                    const Center(child: CircularProgressIndicator()),
                  if (snapshot.hasError)
                    EmptyView(
                      'Catalogue indisponible',
                      '${snapshot.error}',
                      action: TextButton(
                        onPressed: () =>
                            setState(() => products = loadProducts()),
                        child: const Text('Réessayer'),
                      ),
                    ),
                  if (open && all.isNotEmpty) ...[
                    Wrap(
                      spacing: 7,
                      children: [
                        for (final cat in categories)
                          ChoiceChip(
                            label: Text(cat),
                            selected: category == cat,
                            onSelected: (_) => setState(() => category = cat),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (final p in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Panel(
                          padding: const EdgeInsets.fromLTRB(11, 10, 6, 10),
                          child: Row(
                            children: [
                              ProductPicture(
                                index: p['photo'] as int?,
                                size: 94,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      textValue(p['name']),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    if (textValue(
                                      p['description'],
                                      '',
                                    ).isNotEmpty)
                                      Text(
                                        textValue(p['description']),
                                        style: const TextStyle(
                                          color: quiet,
                                          fontSize: 13,
                                        ),
                                      ),
                                    const SizedBox(height: 6),
                                    Text(
                                      "${cash(p['price'])} · ${p['unit']}",
                                      style: const TextStyle(
                                        color: royal,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    if (integer(p['remaining']) == 0)
                                      const Text('Rupture de stock'),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          tooltip: 'Retirer ${p['name']}',
                                          onPressed:
                                              sending ||
                                                  (quantities[p['id']] ?? 0) ==
                                                      0
                                              ? null
                                              : () => change(p, -1),
                                          icon: const Icon(
                                            Icons.remove_circle_outline,
                                          ),
                                        ),
                                        Text('${quantities[p['id']] ?? 0}'),
                                        IconButton(
                                          tooltip: 'Ajouter ${p['name']}',
                                          onPressed:
                                              sending ||
                                                  (quantities[p['id']] ?? 0) >=
                                                      math.min(
                                                        integer(p['remaining']),
                                                        99,
                                                      )
                                              ? null
                                              : () => change(p, 1),
                                          icon: const Icon(
                                            Icons.add_circle,
                                            color: royal,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
            if (open && selected.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 15),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: sending
                        ? null
                        : () => checkout(selected, subtotal),
                    icon: const Icon(Icons.shopping_bag_outlined),
                    label: Text(
                      sending
                          ? 'Envoi…'
                          : 'Commander · ${cash(subtotal + integer(slot['max_fee']))}',
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  void change(Data p, int delta) => setState(() {
    final id = p['id'] as String;
    quantities[id] = (quantities[id] ?? 0) + delta;
    key = requestKey();
  });
}

class Baskets extends StatelessWidget {
  const Baskets({super.key, required this.api});
  final Api api;
  @override
  Widget build(BuildContext context) => DataFeed(
    title: 'Mes paniers',
    subtitle: 'Suivez chaque panier jusqu’à sa remise.',
    load: () => api.list('/api/orders/mine'),
    emptyTitle: 'Aucun panier',
    emptyDetail: 'Les paniers confirmés apparaîtront ici.',
    row: (context, item, refresh) => Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Text(
                textValue(item['merchant_name']),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Tag(
                item['slot_status'] == 'OPEN' && item['status'] == 'CONFIRMED'
                    ? 'Panier confirmé · Groupe en cours'
                    : labelState(item['status']),
                color: lime,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(textValue(item['point']), style: const TextStyle(color: quiet)),
          Text(
            'Produits ${cash(item['subtotal'])} · ${item['final_fee'] == null ? 'Livraison fixe ${cash(item['max_fee'])}' : 'Livraison ${cash(item['final_fee'])}'}',
          ),
          const SizedBox(height: 12),
          if (item['can_withdraw'] == true)
            TextButton(
              onPressed: () => basketAction(context, api, item, refresh, true),
              child: const Text('Annuler mon panier'),
            ),
          if (item['status'] == 'DELIVERED')
            if (item['reviewed'] == true)
              const Text('Merci pour votre avis !')
            else
              FilledButton.icon(
                onPressed: () =>
                    basketAction(context, api, item, refresh, false),
                icon: const Icon(Icons.star_outline),
                label: const Text('Donner mon avis'),
              ),
          if (item['status'] != 'CANCELLED' && item['status'] != 'REJECTED')
            OutlinedButton.icon(
              onPressed: () => openSheet(
                context,
                Tracking(api: api, id: item['id'] as String, basket: item),
              ),
              icon: const Icon(Icons.radar, size: 18),
              label: const Text('Suivre mon panier'),
            ),
        ],
      ),
    ),
  );
}

class Tracking extends StatefulWidget {
  const Tracking({super.key, required this.api, required this.id, this.basket});
  final Data? basket;
  final Api api;
  final String id;
  @override
  State<Tracking> createState() => _TrackingState();
}

class _TrackingState extends State<Tracking> {
  Timer? timer;
  Data? data;
  Data? waiting;
  String? error;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    refresh();
    timer = Timer.periodic(const Duration(seconds: 2), (_) => refresh());
  }

  Future<void> refresh() async {
    if (busy) return;
    busy = true;
    try {
      final basket = widget.basket;
      if (data == null && basket != null && basket['slot_status'] == 'OPEN') {
        final slot = await widget.api.get(
          '/api/orders/slots/${basket['slot_id']}',
        );
        if (!mounted) return;
        if (slot['status'] == 'OPEN') {
          setState(() {
            waiting = {...slot, 'state': 'OPEN'};
            error = null;
          });
          return;
        }
        if (slot['status'] == 'CANCELLED') {
          setState(() {
            waiting = null;
            error = 'Créneau annulé.';
          });
          return;
        }
      }
      final next = await widget.api.get('/api/delivery/track/${widget.id}');
      if (mounted) {
        setState(() {
          data = next;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      busy = false;
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = data;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Suivi du panier',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            IconButton(
              tooltip: 'Fermer',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        if (item == null && waiting != null) ...[
          Text(
            "${waiting!['merchant_name']} · ${waiting!['joined']} / ${waiting!['capacity']} paniers",
          ),
          Text(textValue(waiting!['point'])),
          const SizedBox(height: 12),
          DeliveryMap(data: waiting!),
          const Text(
            'La position du livreur apparaîtra après validation du groupe, préparation et départ.',
          ),
          if (error != null) Text(error!),
        ] else if (item == null)
          EmptyView(
            'En attente du lot',
            error ?? 'Nous actualisons le suivi.',
            icon: Icons.radar,
          ),
        if (item != null) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 7,
            runSpacing: 6,
            children: [
              Tag(labelState(item['state']), color: lime, icon: Icons.sensors),
              Tag('Panier ${labelState(item['order_state']).toLowerCase()}'),
              if (item['courier_name'] != null)
                Tag(
                  textValue(item['courier_name']),
                  icon: Icons.directions_bike,
                ),
            ],
          ),
          const SizedBox(height: 12),
          DeliveryMap(data: item),
          const SizedBox(height: 12),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  textValue(item['point']),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  'Remise prévue à ${clockTime(item['handoff_at'])} · À régler : ${cash(item['due'])}',
                ),
                if (item['code'] != null) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Code à montrer au livreur',
                    style: TextStyle(color: quiet),
                  ),
                  SelectableText(
                    textValue(item['code']),
                    style: const TextStyle(
                      color: royal,
                      fontSize: 34,
                      letterSpacing: 7,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
                if (item['received'] != null)
                  Text('Encaissé : ${cash(item['received'])}'),
                if (error != null)
                  Text(
                    'Dernière mise à jour conservée · $error',
                    style: const TextStyle(color: quiet),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

Future<void> basketAction(
  BuildContext context,
  Api api,
  Data item,
  VoidCallback refresh,
  bool cancel,
) async {
  int stars = 0;
  bool? spontaneous;
  final accepted = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) => AlertDialog(
        title: Text(cancel ? 'Annuler ce panier ?' : 'Votre expérience'),
        scrollable: true,
        content: cancel
            ? Text(
                "Votre place chez ${item['merchant_name']} sera libérée. Les autres paniers restent inchangés.",
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Comment s’est passée la commande ?'),
                  Wrap(
                    children: [
                      for (var i = 1; i <= 5; i++)
                        IconButton(
                          tooltip: '$i sur 5',
                          onPressed: () => update(() => stars = i),
                          icon: Icon(
                            i <= stars ? Icons.star : Icons.star_border,
                            color: ink,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'L’invitation vous a-t-elle décidé à faire un achat imprévu ? (facultatif)',
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final answer in [true, false])
                        ChoiceChip(
                          label: Text(answer ? 'Oui' : 'Non'),
                          selected: spontaneous == answer,
                          onSelected: (v) =>
                              update(() => spontaneous = v ? answer : null),
                        ),
                    ],
                  ),
                ],
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Retour'),
          ),
          FilledButton(
            onPressed: cancel || stars > 0
                ? () => Navigator.pop(ctx, true)
                : null,
            child: Text(cancel ? 'Annuler le panier' : 'Envoyer'),
          ),
        ],
      ),
    ),
  );
  if (accepted != true || !context.mounted) return;
  try {
    await api.post(
      "/api/orders/mine/${item['id']}/${cancel ? 'withdraw' : 'feedback'}",
      cancel ? null : {'stars': stars, 'spontaneous': spontaneous},
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }
  if (context.mounted) refresh();
}
