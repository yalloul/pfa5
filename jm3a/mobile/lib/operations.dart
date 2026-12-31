import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import 'api.dart';
import 'design.dart';
import 'geo.dart';

import 'package:latlong2/latlong.dart';

class MerchantBoard extends StatelessWidget {
  const MerchantBoard({super.key, required this.api});
  final Api api;
  @override
  Widget build(BuildContext context) => DataFeed(
    header: ImpactButton(api: api),
    title: api.role == 'ADMIN' ? 'Tous les créneaux' : 'Mes créneaux',
    subtitle: 'Publiez les départs et préparez les paniers par lot.',
    load: () => api.list('/api/orders/manage/slots'),
    emptyTitle: 'Aucun départ publié',
    emptyDetail:
        'Créez un créneau pour ouvrir les commandes de votre quartier.',
    action: api.role == 'ADMIN'
        ? null
        : (refresh) => FilledButton.icon(
            onPressed: () async {
              if (await openSheet<bool>(context, PublishSlot(api: api)) ==
                  true) {
                refresh();
              }
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Publier un créneau'),
          ),
    row: (context, item, refresh) => Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeadlineRow(
            title: textValue(item['merchant_name']),
            state: labelState(item['status']),
          ),
          const SizedBox(height: 6),
          Text(
            '${item['joined']} / ${item['minimum']} paniers requis · Remise ${schedule(item['handoff_at'])}',
          ),
          Text("${item['point']} · ${cash(item['trip_fee'])}"),
          if (item['courier_name'] != null)
            Text("Livreur · ${item['courier_name']}"),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (item['status'] != 'OFFERED')
                OutlinedButton.icon(
                  onPressed: () async {
                    await openSheet(context, Preparation(api: api, slot: item));
                    refresh();
                  },
                  icon: const Icon(Icons.inventory_2_outlined, size: 17),
                  label: const Text('Voir la préparation'),
                ),
              if (demoMode && item['status'] == 'OPEN')
                OutlinedButton(
                  onPressed: () async {
                    if (!await confirm(
                      context,
                      'Clôturer en simulation ?',
                      'Les paniers actuels seront utilisés pour décider si le départ est validé.',
                    )) {
                      return;
                    }
                    if (context.mounted) {
                      await perform(
                        context,
                        () => api.post(
                          '/api/orders/manage/slots/${item['id']}/close?simulation=true',
                        ),
                        refresh,
                      );
                    }
                  },
                  child: const Text('Simuler la clôture'),
                ),
              if (['OPEN', 'OFFERED'].contains(item['status']))
                TextButton(
                  onPressed: () async {
                    final reason = await askText(
                      context,
                      'Annuler le créneau',
                      'Motif',
                    );
                    if (reason != null && context.mounted) {
                      await perform(
                        context,
                        () => api.post(
                          '/api/orders/manage/slots/${item['id']}/cancel',
                          {'reason': reason},
                        ),
                        refresh,
                      );
                    }
                  },
                  child: const Text('Annuler'),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

class PublishSlot extends StatefulWidget {
  const PublishSlot({super.key, required this.api});
  final Api api;
  @override
  State<PublishSlot> createState() => _PublishSlotState();
}

class _PublishSlotState extends State<PublishSlot> {
  LatLng? drop;
  final point = TextEditingController(text: 'Entrée de la résidence Amal');
  final count = TextEditingController(text: '3');
  final price = TextEditingController(text: '15');
  late DateTime when = moroccoNow().add(const Duration(days: 1));
  TimeOfDay time = const TimeOfDay(hour: 18, minute: 0);
  bool saving = false;
  int get n => int.tryParse(count.text) ?? 0;
  int get fee => toCents(price.text);
  bool get valid =>
      point.text.trim().isNotEmpty &&
      n >= 2 &&
      n <= 80 &&
      fee > 0 &&
      fee <= 20000 &&
      fee % n == 0;
  @override
  void dispose() {
    point.dispose();
    count.dispose();
    price.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving || !valid) return;
    setState(() => saving = true);
    try {
      await widget.api.post('/api/orders/manage/slots', {
        'point': point.text.trim(),
        'dropLat': drop?.latitude,
        'dropLon': drop?.longitude,
        'minimum': n,
        'capacity': n,
        'tripFee': fee,
        'handoffAt': moroccoTime(
          when,
          time.hour,
          time.minute,
        ).toUtc().toIso8601String(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) notice(context, e);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    shrinkWrap: true,
    padding: EdgeInsets.fromLTRB(
      20,
      0,
      20,
      20 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    children: [
      Text(
        'Nouveau créneau',
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 12),
      TextField(
        controller: point,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(labelText: 'Point de remise'),
      ),
      OutlinedButton.icon(
        icon: Icon(
          drop == null
              ? Icons.location_on_outlined
              : Icons.check_circle_outline,
        ),
        label: Text(
          drop == null ? 'Choisir sur la carte' : 'Point choisi · Modifier',
        ),
        onPressed: () async {
          final result = await openSheet<ResidenceSelection>(
            context,
            ResidencePicker(name: point.text.trim(), initial: drop),
          );
          if (mounted && result != null) {
            setState(() {
              drop = result.point;
              if (result.name.isNotEmpty) point.text = result.name;
            });
          }
        },
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.calendar_today),
        title: Text('Remise le ${when.day}/${when.month}/${when.year}'),
        onTap: () async {
          final now = moroccoNow();
          final day = await showDatePicker(
            context: context,
            initialDate: when,
            firstDate: now,
            lastDate: now.add(const Duration(days: 7)),
          );
          if (day != null && mounted) setState(() => when = day);
        },
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.access_time),
        title: Text(time.format(context)),
        subtitle: const Text('Heure du Maroc · clôture 30 min avant'),
        onTap: () async {
          final v = await showTimePicker(context: context, initialTime: time);
          if (v != null && mounted) setState(() => time = v);
        },
      ),
      TextField(
        controller: count,
        keyboardType: TextInputType.number,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(labelText: 'Nombre fixe de clients'),
      ),
      const SizedBox(height: 14),
      TextField(
        controller: price,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(labelText: 'Prix du trajet (DH)'),
      ),
      const SizedBox(height: 12),
      Panel(
        color: mist,
        child: Text(
          valid
              ? '${cash(fee)} pour le livreur · ${cash(fee ~/ n)} par client.\nLes voisins seront invités dès qu’un livreur accepte.'
              : 'Choisissez un lieu, 2 à 80 clients et un prix divisible en parts égales.',
        ),
      ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: valid && !saving ? save : null,
        child: Text(saving ? 'Envoi…' : 'Proposer aux livreurs'),
      ),
    ],
  );
}

class Preparation extends StatefulWidget {
  const Preparation({super.key, required this.api, required this.slot});
  final Api api;
  final Data slot;
  @override
  State<Preparation> createState() => _PreparationState();
}

class _PreparationState extends State<Preparation> {
  late Future<(List<Data>, List<Data>)> data = load();
  Future<(List<Data>, List<Data>)> load() async {
    final result = await Future.wait([
      widget.api.list('/api/orders/manage/slots/${widget.slot['id']}/baskets'),
      widget.api.list('/api/delivery/batches'),
    ]);
    return (
      result.first,
      result.last.where((j) => j['slot_id'] == widget.slot['id']).toList(),
    );
  }

  void refresh() => setState(() => data = load());
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: data,
    builder: (context, snapshot) {
      final values = snapshot.data;
      final batch = values?.$2.firstOrNull;
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        children: [
          Text(
            'Préparation des paniers',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 12),
          if (snapshot.hasError)
            EmptyView(
              'Préparation indisponible',
              '${snapshot.error}',
              action: TextButton(
                onPressed: refresh,
                child: const Text('Réessayer'),
              ),
            )
          else if (values == null)
            const Center(child: CircularProgressIndicator())
          else ...[
            if (values.$1.isEmpty)
              const EmptyView(
                'Aucun panier enregistré',
                'Les confirmations s’affichent ici.',
              ),
            for (final p in values.$1)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      HeadlineRow(
                        title: 'Panier · ${p['customer_name']}',
                        state: labelState(p['status']),
                      ),
                      for (final line in (p['items'] as List? ?? []))
                        Text("${line['quantity']} × ${line['name']}"),
                    ],
                  ),
                ),
              ),
            if (batch != null && batch['prepared'] != true)
              FilledButton.icon(
                onPressed: () => perform(
                  context,
                  () => widget.api.post(
                    '/api/delivery/batches/${batch['id']}/ready',
                  ),
                  refresh,
                ),
                icon: const Icon(Icons.check),
                label: const Text('Marquer tous les sacs prêts'),
              ),
            if (batch?['prepared'] == true)
              const Tag(
                'Sacs prêts',
                color: lime,
                icon: Icons.check_circle_outline,
              ),
            if (batch == null)
              TextButton(
                onPressed: refresh,
                child: const Text('Actualiser le lot'),
              ),
          ],
        ],
      );
    },
  );
}

class CatalogBoard extends StatelessWidget {
  const CatalogBoard({super.key, required this.api});
  final Api api;
  @override
  Widget build(BuildContext context) => DataFeed(
    title: 'Catalogue',
    subtitle: 'Gérez les prix, la disponibilité et le stock.',
    load: () => api.list('/api/catalog/manage'),
    emptyTitle: 'Aucun produit',
    emptyDetail: 'Ajoutez un article à votre commerce.',
    action: (refresh) => FilledButton.icon(
      onPressed: () async {
        if (await openSheet<bool>(context, ProductEditor(api: api)) == true) {
          refresh();
        }
      },
      icon: const Icon(Icons.add),
      label: const Text('Ajouter un produit'),
    ),
    row: (context, p, refresh) => Panel(
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: ProductPicture(index: p['photo'] as int?, size: 49),
        title: Text(
          textValue(p['name']),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        subtitle: Text(
          '${cash(p['price'])} · ${p['stock']} en stock · ${p['reserved']} réservé(s)',
        ),
        trailing: IconButton(
          tooltip: 'Modifier ${p['name']}',
          icon: const Icon(Icons.edit_outlined),
          onPressed: () async {
            if (await openSheet<bool>(
                  context,
                  ProductEditor(api: api, item: p),
                ) ==
                true) {
              refresh();
            }
          },
        ),
      ),
    ),
  );
}

class ProductEditor extends StatefulWidget {
  const ProductEditor({super.key, required this.api, this.item});
  final Api api;
  final Data? item;
  @override
  State<ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends State<ProductEditor> {
  late final fields = [
    for (final key in ['name', 'unit', 'category'])
      TextEditingController(text: textValue(widget.item?[key], '')),
    TextEditingController(
      text: widget.item == null
          ? ''
          : (integer(widget.item!['price']) / 100).toStringAsFixed(2),
    ),
    TextEditingController(text: textValue(widget.item?['stock'], '')),
  ];
  late bool available = widget.item?['available'] != false;
  bool busy = false;
  @override
  void dispose() {
    for (final c in fields) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
    setState(() => busy = true);
    final payload = {
      'name': fields[0].text,
      'unit': fields[1].text,
      'category': fields[2].text,
      'price': toCents(fields[3].text),
      'stock': int.tryParse(fields[4].text) ?? -1,
      'available': available,
    };
    try {
      if (widget.item == null) {
        await widget.api.post('/api/catalog/manage', payload);
      } else {
        await widget.api.put(
          '/api/catalog/manage/${widget.item!['id']}',
          payload,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) notice(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    shrinkWrap: true,
    padding: EdgeInsets.fromLTRB(
      20,
      0,
      20,
      20 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    children: [
      Text(
        widget.item == null ? 'Ajouter un produit' : 'Modifier le produit',
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 12),
      for (final (i, label) in [
        'Nom',
        'Unité',
        'Catégorie',
        'Prix en DH',
        'Stock',
      ].indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(
            controller: fields[i],
            enabled: !busy,
            decoration: InputDecoration(labelText: label),
            keyboardType: i >= 3
                ? const TextInputType.numberWithOptions(decimal: true)
                : TextInputType.text,
          ),
        ),
      SwitchListTile(
        title: const Text('Visible dans le catalogue'),
        value: available,
        onChanged: busy ? null : (value) => setState(() => available = value),
      ),
      FilledButton(
        onPressed: busy ? null : save,
        child: const Text('Enregistrer'),
      ),
    ],
  );
}

class OfferTile extends StatelessWidget {
  const OfferTile({
    super.key,
    required this.api,
    required this.item,
    required this.refresh,
  });
  final Api api;
  final Data item;
  final VoidCallback refresh;
  @override
  Widget build(BuildContext context) {
    final offered = item['status'] == 'OFFERED';
    final price = cash(item['trip_fee']);
    return Panel(
      color: offered ? mist : Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            textValue(item['merchant_name']),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text('${schedule(item['handoff_at'])} · ${item['point']}'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Tag('$price · fixe', color: lime),
              Tag("${item['joined']} / ${item['capacity']} paniers"),
            ],
          ),
          const SizedBox(height: 12),
          if (offered)
            FilledButton.icon(
              icon: const Icon(Icons.directions_bike),
              label: Text('Accepter · $price'),
              onPressed: () async {
                if (!await confirm(
                  context,
                  'Réserver cette course ?',
                  'Le tarif est fixé à $price. Le départ sera confirmé une fois les paniers réunis.',
                )) {
                  return;
                }
                if (!context.mounted) return;
                await perform(
                  context,
                  () => api.post("/api/orders/offers/${item['id']}/accept"),
                  refresh,
                );
              },
            )
          else
            const Text(
              'Course réservée · En attente des paniers',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
        ],
      ),
    );
  }
}

class CourierBoard extends StatelessWidget {
  const CourierBoard({super.key, required this.api, required this.history});
  final Api api;
  final bool history;
  @override
  Widget build(BuildContext context) => DataFeed(
    header: history
        ? OutlinedButton.icon(
            icon: const Icon(Icons.timer_outlined),
            label: const Text('Bilan de mes tournées'),
            onPressed: () async {
              try {
                final jobs = await api.list('/api/delivery/batches');
                if (!context.mounted) return;
                showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Mes tournées'),
                    scrollable: true,
                    content: Text(courierSummary(jobs)),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Fermer'),
                      ),
                    ],
                  ),
                );
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text('$e')));
                }
              }
            },
          )
        : null,
    title: history ? 'Historique des tournées' : 'Mes tournées',
    subtitle: history
        ? 'Vos livraisons terminées.'
        : 'Les nouvelles courses sont proposées à tarif fixe.',
    interval: 4,
    load: () async {
      final jobs = await api.list('/api/delivery/batches');
      return [
        if (!history) ...await api.list('/api/orders/offers'),
        ...jobs.where((e) => (e['state'] == 'FINISHED') == history),
      ];
    },
    emptyTitle: 'Aucune tournée',
    emptyDetail: history
        ? 'Vos courses terminées apparaîtront ici.'
        : 'Les nouvelles propositions apparaîtront ici.',
    row: (context, b, refresh) =>
        b.containsKey('trip_fee') && b.containsKey('status')
        ? OfferTile(api: api, item: b, refresh: refresh)
        : BatchTile(
            item: b,
            onOpen: () async {
              await openSheet(
                context,
                BatchDetails(api: api, batchId: b['id'] as String),
              );
              refresh();
            },
          ),
  );
}

class AdminBoard extends StatefulWidget {
  const AdminBoard({super.key, required this.api});
  final Api api;
  @override
  State<AdminBoard> createState() => _AdminBoardState();
}

class _AdminBoardState extends State<AdminBoard> {
  List<Data> slots = [];
  List<Data> batches = [];
  String filter = 'Tous';
  Future<List<Data>> load() async {
    final result = await Future.wait([
      widget.api.list('/api/delivery/batches'),
      widget.api.list('/api/orders/manage/slots'),
    ]);
    if (mounted) {
      setState(() {
        batches = result.first;
        slots = result.last;
      });
    }
    return visible(result.first);
  }

  List<Data> visible(List<Data> rows) => rows
      .where(
        (b) => switch (filter) {
          'À affecter' => b['state'] == 'WAITING',
          'En cours' => [
            'EN_ROUTE',
            'ARRIVED',
            'ASSIGNED',
          ].contains(b['state']),
          'Terminés' => b['state'] == 'FINISHED',
          _ => true,
        },
      )
      .toList();

  @override
  Widget build(BuildContext context) {
    return DataFeed(
      title: 'Tournées',
      action: (_) => OutlinedButton.icon(
        onPressed: () => openSheet(context, StoresAdmin(api: widget.api)),
        icon: const Icon(Icons.storefront_outlined),
        label: const Text('Commerces'),
      ),
      subtitle: 'Affectez les livreurs et suivez les sacs jusqu’à la remise.',
      load: load,
      emptyTitle: 'Aucune tournée',
      emptyDetail: 'Un lot apparaît lorsqu’un créneau atteint son minimum.',
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ImpactButton(api: widget.api),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => openSheet(context, MerchantBoard(api: widget.api)),
            icon: const Icon(Icons.calendar_month),
            label: const Text('Gérer les créneaux'),
          ),
          const SizedBox(height: 10),
          Panel(
            color: ink,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Tag(
                  'Console d’exploitation',
                  color: lime,
                  icon: Icons.sensors,
                ),
                const SizedBox(height: 13),
                Text(
                  'Le quartier en direct',
                  style: Theme.of(context).textTheme.headlineLarge
                      ?.copyWith(color: Colors.white, fontSize: 35),
                ),
                const SizedBox(height: 15),
                Wrap(
                  spacing: 9,
                  runSpacing: 8,
                  children: [
                    Tag(
                      '${slots.where((s) => s['status'] == 'OPEN').length} créneau(x) ouvert(s)',
                      color: mist,
                    ),
                    Tag(
                      '${batches.where((s) => s['state'] == 'WAITING').length} à affecter',
                      color: mist,
                    ),
                    Tag(
                      '${batches.fold<int>(0, (n, b) => n + integer(b['delivered']))} panier(s) remis',
                      color: lime,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 5,
            children: [
              for (final label in [
                'Tous',
                'À affecter',
                'En cours',
                'Terminés',
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: filter == label,
                  onSelected: (_) => setState(() => filter = label),
                ),
            ],
          ),
        ],
      ),
      row: (context, b, refresh) => BatchTile(
        item: b,
        onOpen: () async {
          await openSheet(
            context,
            BatchDetails(api: widget.api, batchId: b['id'] as String),
          );
          refresh();
        },
      ),
      key: ValueKey(filter),
    );
  }
}

class StoresAdmin extends StatefulWidget {
  const StoresAdmin({super.key, required this.api});
  final Api api;
  @override
  State<StoresAdmin> createState() => _StoresAdminState();
}

class _StoresAdminState extends State<StoresAdmin> {
  late Future<List<Data>> stores = widget.api.list('/api/catalog/stores');
  final owner = TextEditingController(),
      name = TextEditingController(),
      zone = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    owner.dispose();
    name.dispose();
    zone.dispose();
    super.dispose();
  }

  Future<void> add() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.api.post('/api/catalog/stores', {
        'ownerId': owner.text.trim(),
        'name': name.text.trim(),
        'zone': zone.text.trim(),
      });
      if (!mounted) return;
      owner.clear();
      name.clear();
      zone.clear();
      setState(() => stores = widget.api.list('/api/catalog/stores'));
      notice(context, 'Commerce ajouté.');
    } catch (e) {
      if (mounted) notice(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: stores,
    builder: (context, snapshot) => ListView(
      shrinkWrap: true,
      padding: EdgeInsets.fromLTRB(
        19,
        0,
        19,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      children: [
        Text(
          'Commerces par quartier',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 12),
        if (snapshot.hasError) Text('${snapshot.error}'),
        if (!snapshot.hasData && !snapshot.hasError)
          const Center(child: CircularProgressIndicator()),
        for (final row in snapshot.data ?? <Data>[])
          ListTile(
            title: Text(textValue(row['name'])),
            subtitle: Text(textValue(row['zone'])),
            leading: const Icon(Icons.storefront_outlined, color: royal),
          ),
        const SizedBox(height: 9),
        Text(
          'Rattacher un commerce',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 5),
        const Text(
          'Utilisez l’identifiant d’un compte Keycloak qui possède le rôle commerçant.',
        ),
        const SizedBox(height: 9),
        for (final (controller, label) in [
          (owner, 'Identifiant Keycloak'),
          (name, 'Nom du commerce'),
          (zone, 'Quartier ou zone'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              controller: controller,
              enabled: !busy,
              decoration: InputDecoration(labelText: label),
            ),
          ),
        FilledButton(
          onPressed: busy ? null : add,
          child: const Text('Ajouter le commerce'),
        ),
      ],
    ),
  );
}

class BatchTile extends StatelessWidget {
  const BatchTile({super.key, required this.item, required this.onOpen});
  final Data item;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HeadlineRow(
          title: textValue(item['merchant']),
          state: labelState(item['state']),
        ),
        const SizedBox(height: 5),
        Text(textValue(item['point']), style: const TextStyle(color: quiet)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 7,
          runSpacing: 5,
          children: [
            Tag('${item['bags']} sac(s)', icon: Icons.shopping_bag_outlined),
            if (item['trip_fee'] != null)
              Tag("Tarif · ${cash(item['trip_fee'])}", color: lime),
            if (item['courier_name'] != null)
              Tag(textValue(item['courier_name']), icon: Icons.directions_bike),
            if (item['elapsed_seconds'] != null)
              Tag(
                "${integer(item['elapsed_seconds']) ~/ 60} min ${integer(item['elapsed_seconds']) % 60} s · ${item['simulated'] == true ? 'Simulation' : 'Collecte → fin'}",
              ),
            if (item['state'] == 'FINISHED')
              Tag("Encaissé · ${cash(item['collected_cash'])}"),
            if (item['prepared'] == true)
              const Tag('Prêt', color: lime, icon: Icons.check),
          ],
        ),
        const SizedBox(height: 11),
        OutlinedButton.icon(
          onPressed: onOpen,
          icon: const Icon(Icons.arrow_outward, size: 17),
          label: const Text('Ouvrir le lot'),
        ),
      ],
    ),
  );
}

class BatchDetails extends StatefulWidget {
  const BatchDetails({super.key, required this.api, required this.batchId});
  final Api api;
  final String batchId;
  @override
  State<BatchDetails> createState() => _BatchDetailsState();
}

class _BatchDetailsState extends State<BatchDetails> {
  Data? data;
  String? error;
  bool loading = false, acting = false;
  Timer? timer;
  StreamSubscription<Position>? gps;
  DateTime? lastLocation;
  String get path => '/api/delivery/batches/${widget.batchId}';
  bool get admin => widget.api.role == 'ADMIN';
  bool get courier => widget.api.role == 'COURIER';
  @override
  void initState() {
    super.initState();
    refresh();
    timer = Timer.periodic(const Duration(seconds: 4), (_) => refresh());
  }

  Future<void> refresh() async {
    if (loading) return;
    loading = true;
    try {
      final next = await widget.api.get(path);
      if (next['state'] != 'EN_ROUTE' && gps != null) {
        await gps!.cancel();
        gps = null;
      }
      if (mounted) {
        setState(() {
          data = next;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      loading = false;
    }
  }

  Future<void> act(String subpath, [Data? body]) async {
    if (acting) return;
    setState(() => acting = true);
    try {
      await widget.api.post('$path/$subpath', body);
      await refresh();
    } catch (e) {
      if (mounted) notice(context, e);
    } finally {
      if (mounted) setState(() => acting = false);
    }
  }

  Future<void> toggleGps() async {
    if (gps != null) {
      await gps!.cancel();
      gps = null;
      if (mounted) setState(() {});
      return;
    }
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const ApiError('Activez la localisation du téléphone.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw const ApiError(
          'Autorisez la localisation pour partager votre position.',
        );
      }
      if (!mounted || gps != null) return;
      gps =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.best,
              distanceFilter: 10,
            ),
          ).listen(
            (position) async {
              final now = DateTime.now();
              if (lastLocation != null &&
                  now.difference(lastLocation!).inSeconds < 4) {
                return;
              }
              lastLocation = now;
              try {
                await widget.api.post('$path/position', {
                  'latitude': position.latitude,
                  'longitude': position.longitude,
                });
              } catch (e) {
                if (mounted) notice(context, e);
              }
            },
            onError: (Object e) {
              if (mounted) notice(context, 'Localisation interrompue.');
            },
          );
      setState(() {});
    } catch (e) {
      if (mounted) notice(context, e);
    }
  }

  Future<void> assign() async {
    try {
      final list = await widget.api.list('/api/delivery/couriers');
      if (!mounted) return;
      if (list.isEmpty) {
        notice(context, 'Aucun livreur disponible.');
        return;
      }
      final rider = await showDialog<Data>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Affecter le lot'),
          children: [
            for (final p in list)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, p),
                child: Text(textValue(p['name'])),
              ),
          ],
        ),
      );
      if (rider == null || !mounted) return;
      final reason = await askText(
        context,
        'Motif de l’affectation',
        'Motif',
        initial: 'Tournée de quartier',
      );
      if (reason != null) {
        await act('assign', {'courier': rider['id'], 'reason': reason});
      }
    } catch (e) {
      if (mounted) notice(context, e);
    }
  }

  Future<void> changeIncident(bool resume) async {
    final reason = await askText(
      context,
      resume ? 'Reprendre la livraison' : 'Suspendre la livraison',
      'Motif',
    );
    if (reason != null && mounted) {
      await act(resume ? 'resume' : 'incident', {'reason': reason});
    }
  }

  Future<void> proof(Data h) async {
    final code = await askText(
      context,
      'Valider l’encaissement de ${cash(h['due'])}',
      'Code à 6 chiffres du client',
      digits: true,
    );
    if (code != null) {
      await act('handoffs/${h['order_id']}/deliver', {
        'code': code,
        'received': h['due'],
      });
    }
  }

  Future<void> absent(Data h) async {
    final reason = await askText(context, 'Déclarer une absence', 'Motif');
    if (reason != null) {
      await act('handoffs/${h['order_id']}/absent', {'reason': reason});
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    gps?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = data;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        Text(
          'Détail du lot',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 12),
        if (error != null)
          EmptyView(
            'Suivi indisponible',
            error!,
            action: TextButton(
              onPressed: refresh,
              child: const Text('Réessayer'),
            ),
          ),
        if (b == null && error == null)
          const Center(child: CircularProgressIndicator()),
        if (b != null) ...[
          HeadlineRow(
            title: textValue(b['merchant']),
            state: labelState(b['state']),
          ),
          const SizedBox(height: 5),
          Text(textValue(b['point'])),
          if (b['incident_reason'] != null && admin)
            Text(
              textValue(b['incident_reason']),
              style: const TextStyle(color: quiet),
            ),

          const SizedBox(height: 10),
          if (b['latitude'] != null ||
              b['drop_lat'] != null ||
              (demoMode &&
                  b['point'] ==
                      'Entrée de la résidence Amal · Tabriquet, Salé'))
            DeliveryMap(data: b),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (admin && ['WAITING', 'ASSIGNED'].contains(b['state']))
                FilledButton.icon(
                  onPressed: acting ? null : assign,
                  icon: const Icon(Icons.person_add_alt_1),
                  label: Text(
                    b['state'] == 'ASSIGNED'
                        ? 'Réassigner'
                        : 'Affecter un livreur',
                  ),
                ),
              if (admin &&
                  [
                    'ASSIGNED',
                    'EN_ROUTE',
                    'ARRIVED',
                    'INCIDENT',
                  ].contains(b['state']))
                OutlinedButton.icon(
                  onPressed: acting
                      ? null
                      : () => changeIncident(b['state'] == 'INCIDENT'),
                  icon: const Icon(Icons.warning_amber_rounded),
                  label: Text(
                    b['state'] == 'INCIDENT'
                        ? 'Reprendre le lot'
                        : 'Signaler un incident',
                  ),
                ),
              if (courier && b['state'] == 'ASSIGNED' && b['prepared'] == true)
                FilledButton(
                  onPressed: acting
                      ? null
                      : () => act('collect', {'simulation': false}),
                  child: const Text('Collecter les sacs'),
                ),
              if (courier &&
                  demoMode &&
                  b['state'] == 'ASSIGNED' &&
                  b['prepared'] == true)
                OutlinedButton(
                  onPressed: acting
                      ? null
                      : () => act('collect', {'simulation': true}),
                  child: const Text('Démarrer la simulation'),
                ),
              if (courier && b['state'] == 'EN_ROUTE' && b['simulated'] != true)
                OutlinedButton.icon(
                  onPressed: toggleGps,
                  icon: const Icon(Icons.my_location),
                  label: Text(
                    gps == null ? 'Partager la position' : 'Arrêter le partage',
                  ),
                ),
              if (courier && b['state'] == 'EN_ROUTE')
                FilledButton(
                  onPressed: acting ? null : () => act('arrive'),
                  child: const Text('Confirmer l’arrivée'),
                ),
              if ((courier || admin) &&
                  demoMode &&
                  b['state'] == 'EN_ROUTE' &&
                  b['simulated'] == true)
                OutlinedButton(
                  onPressed: acting
                      ? null
                      : () => act('simulate', {'percent': 100}),
                  child: const Text('Simuler l’arrivée'),
                ),
              if (courier && b['state'] == 'ASSIGNED' && b['prepared'] != true)
                const Tag(
                  'En attente de la préparation',
                  icon: Icons.hourglass_bottom,
                ),
            ],
          ),
          const SizedBox(height: 12),
          for (final h in (b['handoffs'] as List? ?? []).cast<Data>())
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    HeadlineRow(
                      title: textValue(h['customer_name']),
                      state: labelState(h['state']),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'À encaisser : ${cash(h['due'])}${h['received'] == null ? '' : ' · Reçu ${cash(h['received'])}'}',
                    ),
                    if ((courier || admin) &&
                        h['state'] == 'PENDING' &&
                        b['state'] == 'ARRIVED') ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: [
                          if (courier)
                            FilledButton(
                              onPressed: acting ? null : () => proof(h),
                              child: const Text('Remettre le panier'),
                            ),
                          OutlinedButton(
                            onPressed: acting ? null : () => absent(h),
                            child: const Text('Signaler une absence'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class AuditBoard extends StatelessWidget {
  const AuditBoard({super.key, required this.api});
  final Api api;
  @override
  Widget build(BuildContext context) => DataFeed(
    title: 'Journal des opérations',
    subtitle: 'Publications, clôtures, affectations, remises et interventions.',
    load: () async {
      final result = await Future.wait([
        api.list('/api/orders/manage/audit'),
        api.list('/api/delivery/audit'),
      ]);
      return [...result.first, ...result.last]..sort(
        (a, b) =>
            textValue(b['occurred_at']).compareTo(textValue(a['occurred_at'])),
      );
    },
    emptyTitle: 'Aucune opération',
    emptyDetail: 'Les actions suivies seront enregistrées ici.',
    row: (context, a, refresh) => Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HeadlineRow(
            title: auditLabel(a['action']),
            state: clockTime(a['occurred_at']),
          ),
          const SizedBox(height: 4),
          Text(textValue(a['reason'])),
          Text(
            'Cible ${a['target']} · Acteur ${a['actor']}',
            style: const TextStyle(color: quiet, fontSize: 12),
          ),
        ],
      ),
    ),
  );
}

String auditLabel(dynamic s) => switch (s) {
  'PUBLISH' => 'Créneau publié',
  'CLOSE_VALIDATED' => 'Créneau validé',
  'CLOSE_CANCELLED' => 'Annulé au seuil',
  'CANCEL' => 'Annulation',
  'ASSIGN' => 'Affectation',
  'INCIDENT' => 'Incident',
  'RESUME' => 'Reprise',
  'READY' => 'Préparation',
  'COLLECT' => 'Collecte',
  'ARRIVE' => 'Arrivée',
  'DELIVERED' => 'Remise',
  'ABSENT' => 'Absence',
  _ => textValue(s),
};

class HeadlineRow extends StatelessWidget {
  const HeadlineRow({super.key, required this.title, required this.state});
  final String title, state;
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 12,
    runSpacing: 6,
    children: [
      Text(
        title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleLarge,
      ),
      Tag(state, color: lime),
    ],
  );
}

int toCents(String raw) {
  final value = raw.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d{1,6}(\.\d{1,2})?$').hasMatch(value)) return -1;
  return (double.parse(value) * 100).round();
}

Future<void> perform(
  BuildContext context,
  Future<dynamic> Function() action,
  VoidCallback refresh,
) async {
  try {
    await action();
    if (context.mounted) {
      notice(context, 'Action enregistrée.');
      refresh();
    }
  } catch (e) {
    if (context.mounted) notice(context, e);
  }
}

Future<bool> confirm(BuildContext context, String title, String detail) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(detail),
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
    ) ??
    false;

Future<String?> askText(
  BuildContext context,
  String title,
  String label, {
  String initial = '',
  bool digits = false,
}) async {
  String current = initial;
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextFormField(
        initialValue: initial,
        autofocus: true,
        maxLength: digits ? 6 : 200,
        keyboardType: digits ? TextInputType.number : TextInputType.text,
        decoration: InputDecoration(labelText: label),
        onChanged: (value) => current = value.trim(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () {
            if (current.isNotEmpty) Navigator.pop(context, current);
          },
          child: const Text('Valider'),
        ),
      ],
    ),
  );
}

class ImpactButton extends StatelessWidget {
  const ImpactButton({super.key, required this.api});
  final Api api;
  @override
  Widget build(BuildContext context) => FilledButton.icon(
    icon: const Icon(Icons.insights),
    label: const Text('Bilan des commandes'),
    onPressed: () {
      final result = api.get('/api/orders/manage/impact');
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(
            api.role == 'ADMIN' ? 'Tous les commerces' : 'Mon commerce',
          ),
          content: FutureBuilder<Data>(
            future: result,
            builder: (context, snapshot) {
              if (snapshot.hasError) return Text('${snapshot.error}');
              final d = snapshot.data;
              if (d == null) return const LinearProgressIndicator();
              final n = integer(d['answers']);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Depuis le début · Démonstrations incluses',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Panel(
                    color: lime,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Ventes de produits livrés'),
                        Text(
                          cash(d['sales']),
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        Text("${d['delivered']} paniers remis"),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text("Frais des paniers remis · ${cash(d['fees'])}"),
                  Text("Créneaux validés · ${d['validated']}"),
                  Text("Créneaux annulés · ${d['cancelled']}"),
                  const Divider(height: 28),
                  Text(
                    "Achats imprévus",
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    n == 0
                        ? 'Aucune réponse pour le moment.'
                        : "${d['spontaneous']} sur $n réponses · ${cash(d['spontaneous_sales'])} de produits",
                  ),
                  if (n > 0)
                    LinearProgressIndicator(
                      value: integer(d['spontaneous']) / n,
                    ),
                  const SizedBox(height: 8),
                  const Text(
                    'Déclarations volontaires après livraison. Ces réponses ne prouvent pas un gain de ventes.',
                  ),
                  const Divider(height: 28),
                  Text(
                    d['rating'] == null
                        ? 'Aucun avis'
                        : "★ ${d['rating']} / 5 · ${d['reviews']} avis",
                  ),
                ],
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Fermer'),
            ),
          ],
        ),
      );
    },
  );
}

String courierSummary(List<Data> jobs) {
  final done = jobs.where((j) => j['state'] == 'FINISHED');
  final eligible = done.where(
    (j) =>
        j['simulated'] == false &&
        j['elapsed_seconds'] != null &&
        j['trip_fee'] != null &&
        integer(j['bags']) > 0 &&
        j['bags'] == j['delivered'],
  );
  int sum(String key) => eligible.fold<int>(0, (n, j) => n + integer(j[key]));
  final seconds = sum('elapsed_seconds');
  return '''Sur les ${jobs.length} dernières tournées, ${done.length} terminées.

${eligible.length} tournées chronométrées hors simulation, avec tous les paniers remis et un tarif connu.

Paniers remis · ${sum('delivered')}
Tarifs cumulés · ${cash(sum('trip_fee'))}
Collecte → fin · ${seconds ~/ 60} min ${seconds % 60} s

Ces tarifs ne représentent pas un bénéfice net. Le temps avant collecte et les dépenses ne sont pas mesurés.''';
}
