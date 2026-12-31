import 'dart:convert';

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'design.dart';

const mapTiles =
    'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}';
const mapCredits = 'Fond Esri et partenaires · Tracé © OpenStreetMap';
const demoPoint = LatLng(34.055, -6.789);
LatLng? coords(Data d, String lat, String lon) {
  final a = d[lat], b = d[lon];
  if (a is! num ||
      b is! num ||
      !a.isFinite ||
      !b.isFinite ||
      a.abs() > 90 ||
      b.abs() > 180) {
    return null;
  }
  return LatLng(a.toDouble(), b.toDouble());
}

LatLng? destination(Data d) => coords(d, 'drop_lat', 'drop_lon');
String distanceLabel(double m) =>
    m < 1000 ? '${m.round()} m' : '${(m / 1000).toStringAsFixed(1)} km';
String district(Data address) {
  for (final k in [
    'neighbourhood',
    'quarter',
    'suburb',
    'city_district',
    'village',
    'town',
    'city',
  ]) {
    final v = address[k];
    if (v is String && v.trim().isNotEmpty) return v;
  }
  return 'Quartier inconnu';
}

Future<Data> publicData(Uri uri) async {
  final res = await http
      .get(
        uri,
        headers: {if (!kIsWeb) 'User-Agent': 'Jm3a-Sale/1.0 (ma.jm3a.app)'},
      )
      .timeout(const Duration(seconds: 10));
  if (res.statusCode != 200) throw const FormatException();
  return jsonDecode(utf8.decode(res.bodyBytes)) as Data;
}

class Locate extends StatefulWidget {
  const Locate({super.key, required this.changed});
  final ValueChanged<LatLng?> changed;
  @override
  State<Locate> createState() => _LocateState();
}

class _LocateState extends State<Locate> {
  bool busy = false;
  String? result;
  Future<void> locate() async {
    final consent = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Détecter mon quartier'),
        content: const Text(
          'Une lecture GPS permet de calculer les distances sur votre appareil. Pour identifier le quartier, la position arrondie à environ 100 m sera envoyée à Nominatim (© OpenStreetMap). Votre résidence enregistrée reste inchangée.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Retour'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Localiser'),
          ),
        ],
      ),
    );
    if (consent != true || !mounted) return;
    setState(() => busy = true);
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw const FormatException();
      }
      final fix = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (!mounted) return;
      widget.changed(LatLng(fix.latitude, fix.longitude));
      result = 'Position trouvée · Quartier indisponible';
      try {
        final data = await publicData(
          Uri.https('nominatim.openstreetmap.org', '/reverse', {
            'format': 'jsonv2',
            'lat': fix.latitude.toStringAsFixed(3),
            'lon': fix.longitude.toStringAsFixed(3),
            'zoom': '14',
            'accept-language': 'fr',
          }),
        );
        result =
            '${district(data["address"] as Data)} · ±${fix.accuracy.round()} m';
      } catch (_) {
        /* Les distances restent disponibles hors ligne. */
      }
    } catch (_) {
      if (mounted) {
        notice(
          context,
          'Localisation indisponible. Vérifiez le GPS et les autorisations.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.my_location, color: royal),
    title: Text(busy ? 'Localisation…' : result ?? 'Détecter mon quartier'),
    subtitle: Text(
      result == null
          ? 'Voir les distances aux points de remise'
          : 'Distances à vol d’oiseau · © OpenStreetMap',
    ),
    onTap: busy ? null : locate,
    trailing: result == null
        ? null
        : IconButton(
            icon: const Icon(Icons.close),
            onPressed: busy
                ? null
                : () {
                    widget.changed(null);
                    setState(() => result = null);
                  },
          ),
  );
}

typedef Road = ({List<LatLng> points, double meters, double seconds});
Road parseRoad(Data data) {
  final r = (data['routes'] as List).first as Data;
  final points = [
    for (final p in r['geometry']['coordinates'] as List)
      coords({'x': p[1], 'y': p[0]}, 'x', 'y')!,
  ];
  if (points.length < 2) throw const FormatException();
  return (
    points: points,
    meters: (r['distance'] as num).toDouble(),
    seconds: (r['duration'] as num).toDouble(),
  );
}

class DeliveryMap extends StatefulWidget {
  const DeliveryMap({
    super.key,
    required this.data,
    this.pick,
    this.tiles = true,
  });
  final Data data;
  final ValueChanged<LatLng>? pick;
  final bool tiles;
  @override
  State<DeliveryMap> createState() => _DeliveryMapState();
}

class _DeliveryMapState extends State<DeliveryMap> {
  final controller = MapController();
  Road? road;
  bool loading = false, follow = true, failed = false;
  LatLng? get rider => coords(widget.data, 'latitude', 'longitude');
  bool get legacy =>
      demoMode &&
      widget.pick == null &&
      destination(widget.data) == null &&
      widget.data['point'] == 'Entrée de la résidence Amal · Tabriquet, Salé';
  LatLng? get end => legacy ? demoPoint : destination(widget.data);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void center() {
    if (!mounted) return;
    final points = [
      ?rider,
      ?end,
      ...?road?.points,
      for (final point in gpsTrace(widget.data['planned_route']))
        LatLng(point.$1, point.$2),
    ];
    if (points.toSet().length > 1) {
      controller.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(points),
          padding: const EdgeInsets.all(44),
          maxZoom: 17,
        ),
      );
    } else {
      controller.move(rider ?? end ?? demoPoint, 15);
    }
  }

  @override
  void didUpdateWidget(DeliveryMap old) {
    super.didUpdateWidget(old);
    if (rider == null || destination(old.data) != destination(widget.data)) {
      road = null;
    }
    if (follow &&
        ((old.data['latitude'] == null && rider != null) ||
            (old.data['planned_route'] == null &&
                widget.data['planned_route'] != null) ||
            (rider != coords(old.data, 'latitude', 'longitude') &&
                widget.data['planned_route'] == null))) {
      WidgetsBinding.instance.addPostFrameCallback((_) => center());
    }
  }

  Future<void> route() async {
    final start = rider!, stop = end!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Calculer le trajet routier ?'),
        content: const Text(
          'Le service public OSRM recevra la position affichée et le point de remise pour calculer un itinéraire en voiture, sans trafic en direct.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Retour'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Calculer'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true || rider == null) return;
    setState(() => loading = true);
    try {
      final path =
          '${start.longitude},${start.latitude};${stop.longitude},${stop.latitude}';
      final answer = parseRoad(
        await publicData(
          Uri.parse(
            'https://router.project-osrm.org/route/v1/driving/$path?overview=full&geometries=geojson',
          ),
        ),
      );
      if (!mounted || rider == null || stop != end) return;
      setState(() => road = answer);
      center();
    } catch (_) {
      if (mounted) {
        notice(context, 'Itinéraire indisponible. Le suivi reste actif.');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Marker pin(LatLng p, IconData icon, Color color, String label) => Marker(
    point: p,
    width: 38,
    height: 38,
    child: Tooltip(
      message: label,
      child: CircleAvatar(
        backgroundColor: Colors.white,
        child: CircleAvatar(
          radius: 16,
          backgroundColor: color,
          child: Icon(icon, size: 20, color: Colors.white),
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final planned = [
      for (final p in gpsTrace(widget.data['planned_route']))
        LatLng(p.$1, p.$2),
    ];
    final trace = [
      for (final p in gpsTrace(widget.data['trace'])) LatLng(p.$1, p.$2),
    ];
    final stamp = DateTime.tryParse('${widget.data["position_at"]}');
    final age = stamp == null
        ? null
        : DateTime.now().difference(stamp).inSeconds.clamp(0, 999999);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: 340,
            child: Stack(
              children: [
                FlutterMap(
                  mapController: controller,
                  options: MapOptions(
                    initialCenter: rider ?? end ?? demoPoint,
                    initialZoom: 15,
                    minZoom: 3,
                    maxZoom: 19,
                    onMapReady: center,
                    onPositionChanged: (_, gesture) {
                      if (gesture) follow = false;
                    },
                    onTap: (_, p) => widget.pick?.call(p),
                  ),
                  children: [
                    if (widget.tiles)
                      TileLayer(
                        urlTemplate: mapTiles,
                        userAgentPackageName: 'ma.jm3a.app',
                        maxNativeZoom: 19,
                        errorTileCallback: (_, e, stack) {
                          if (mounted && !failed) setState(() => failed = true);
                        },
                      ),
                    PolylineLayer(
                      polylines: [
                        if (road != null)
                          Polyline(
                            points: road!.points,
                            color: royal,
                            strokeWidth: 5,
                          ),
                        if (planned.length > 1 && road == null)
                          Polyline(
                            points: planned,
                            color: const Color(0xff2161f3),
                            strokeWidth: 7,
                            borderStrokeWidth: 2,
                            borderColor: Colors.white,
                          ),
                        if (trace.length > 1)
                          Polyline(
                            points: trace,
                            color: planned.isEmpty
                                ? Colors.teal
                                : const Color(0xff173fa5),
                            strokeWidth: 3,
                          ),
                      ],
                    ),
                    if (end != null)
                      MarkerLayer(
                        markers: [pin(end!, Icons.home_work, ink, 'Remise')],
                      ),
                    if (rider case final position?)
                      TweenAnimationBuilder<Offset>(
                        tween: Tween(
                          end: Offset(position.latitude, position.longitude),
                        ),
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 1800),
                        builder: (context, value, child) => MarkerLayer(
                          markers: [
                            Marker(
                              point: LatLng(value.dx, value.dy),
                              width: 50,
                              height: 50,
                              child: const Tooltip(
                                message: 'Position du livreur',
                                child: CircleAvatar(
                                  backgroundColor: Colors.white,
                                  child: CircleAvatar(
                                    radius: 21,
                                    backgroundColor: royal,
                                    child: Text(
                                      '🏍️',
                                      style: TextStyle(fontSize: 25),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: IconButton.filled(
                    onPressed: () {
                      follow = true;
                      center();
                    },
                    tooltip: 'Recentrer',
                    icon: const Icon(Icons.center_focus_strong),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Material(
                    color: Colors.white,
                    child: InkWell(
                      onTap: () => launchUrl(
                        Uri.parse('https://www.openstreetmap.org/copyright'),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Text(mapCredits, style: TextStyle(fontSize: 11)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (legacy)
          const Text(
            'Ancien créneau · Repère approximatif de démonstration à Tabriquet.',
          ),
        if (failed)
          const Text(
            'Certaines tuiles sont indisponibles. Vérifiez votre connexion.',
          ),
        if (widget.pick != null)
          const Text('Touchez la carte pour placer la remise.')
        else ...[
          Text(
            widget.data['state'] == 'OPEN'
                ? 'Point de remise · En attente des autres paniers'
                : widget.data['state'] == 'ASSIGNED'
                ? (widget.data['prepared'] == true
                      ? 'Sacs prêts · En attente du départ'
                      : 'Le commerce doit encore préparer les sacs.')
                : widget.data['simulated'] == true
                ? 'Simulation · trajet indicatif'
                : rider == null
                ? 'En attente du GPS du livreur'
                : age == null
                ? 'Dernière position connue'
                : age > 30
                ? 'Position ancienne · $age s'
                : 'Position GPS · il y a $age s',
          ),
          if (planned.length > 1 && road == null)
            const Text('Bleu · parcours de la simulation'),
          if (trace.length > 1 && planned.isEmpty)
            const Text('Vert · trajet parcouru'),
          if (road != null)
            Text(
              'Bleu · itinéraire calculé · ${distanceLabel(road!.meters)} · ${(road!.seconds / 60).ceil()} min hors trafic',
            ),
          if (rider != null && end != null && planned.isEmpty)
            OutlinedButton.icon(
              onPressed: loading ? null : route,
              icon: const Icon(Icons.route),
              label: Text(
                loading
                    ? 'Calcul…'
                    : road == null
                    ? 'Itinéraire routier'
                    : 'Recalculer le trajet',
              ),
            ),
          if (end == null)
            const Text('Ce créneau ne possède pas de coordonnées de remise.'),
        ],
      ],
    );
  }
}

typedef ResidenceSelection = ({String name, LatLng point});

class ResidencePicker extends StatefulWidget {
  const ResidencePicker({super.key, required this.name, this.initial});
  final String name;
  final LatLng? initial;

  @override
  State<ResidencePicker> createState() => _ResidencePickerState();
}

class _ResidencePickerState extends State<ResidencePicker> {
  final map = MapController();
  late final query = TextEditingController(text: widget.name);
  late LatLng selected = widget.initial ?? demoPoint;
  List<({String label, LatLng point})> results = [];
  bool searching = false;
  String? message;

  @override
  void dispose() {
    query.dispose();
    map.dispose();
    super.dispose();
  }

  Future<void> search() async {
    final address = query.text.trim();
    if (address.isEmpty || searching) return;
    setState(() {
      searching = true;
      results = [];
      message = null;
    });
    try {
      final data = await publicData(
        Uri.https('photon.komoot.io', '/api/', {
          'q': address.toLowerCase().contains('salé')
              ? address
              : '$address, Salé',
          'limit': '5',
          'lat': '34.052',
          'lon': '-6.805',
        }),
      );
      if (!mounted || query.text.trim() != address) return;
      setState(() {
        for (final feature in data['features'] as List) {
          final pair = feature['geometry']['coordinates'] as List;
          final place = coords({'lat': pair[1], 'lon': pair[0]}, 'lat', 'lon');
          if (place == null) continue;
          final info = feature['properties'] as Map;
          final label = [
            info['name'] ?? info['street'],
            info['district'],
            info['city'],
          ].whereType<String>().toSet().join(' · ');
          if (label.isNotEmpty) results.add((label: label, point: place));
        }
        if (results.isEmpty) {
          message = 'Aucun résultat. Place le repère sur la carte.';
        }
      });
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              message = 'Recherche indisponible. Place le repère sur la carte.',
        );
      }
    } finally {
      if (mounted) setState(() => searching = false);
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
      Text('Point de remise', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 12),
      TextField(
        controller: query,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => search(),
        onChanged: (_) => setState(() {
          results = [];
          message = null;
        }),
        decoration: InputDecoration(
          labelText: 'Résidence ou adresse à Salé',
          suffixIcon: IconButton(
            tooltip: 'Rechercher',
            onPressed: searching ? null : search,
            icon: const Icon(Icons.search),
          ),
        ),
      ),
      if (searching) const LinearProgressIndicator(),
      for (final result in results)
        ListTile(
          dense: true,
          leading: const Icon(Icons.place_outlined),
          title: Text(result.label),
          onTap: () {
            FocusScope.of(context).unfocus();
            map.move(result.point, 17);
            setState(() {
              selected = result.point;
              results = [];
            });
          },
        ),
      if (message != null) Text(message!),
      const SizedBox(height: 12),
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          height: 290,
          child: Stack(
            fit: StackFit.expand,
            children: [
              FlutterMap(
                mapController: map,
                options: MapOptions(
                  initialCenter: selected,
                  initialZoom: 16,
                  maxZoom: 19,
                  onPositionChanged: (camera, _) => selected = camera.center,
                ),
                children: [
                  TileLayer(
                    urlTemplate: mapTiles,
                    userAgentPackageName: 'ma.jm3a.app',
                  ),
                ],
              ),
              const IgnorePointer(
                child: Center(
                  child: FractionalTranslation(
                    translation: Offset(0, -.5),
                    child: Icon(Icons.location_on, color: royal, size: 48),
                  ),
                ),
              ),
              Positioned(
                right: 4,
                bottom: 4,
                child: Material(
                  color: Colors.white,
                  child: InkWell(
                    onTap: () => launchUrl(
                      Uri.parse(
                        'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer',
                      ),
                    ),
                    child: const Text(
                      mapCredits,
                      style: TextStyle(fontSize: 10),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 8),
      const Text('Déplace la carte pour placer le repère sur l’entrée.'),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: () =>
            Navigator.pop(context, (name: query.text.trim(), point: selected)),
        child: const Text('Confirmer ce point de remise'),
      ),
    ],
  );
}
