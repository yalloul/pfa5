# Jm3a — Livraison groupée de quartier

Projet de fin d’année. L’épicier publie un créneau à un point de remise commun. Les habitants passent des commandes indépendantes. Une fois tous les paniers confirmés, un lot regroupe les paniers et les participants partagent le coût du trajet.

## Lancer la plateforme en local

Installez Docker avec le plugin Compose. Sur Mac, ouvrez Docker Desktop et attendez que son moteur soit prêt. Exécutez les commandes depuis le dossier `jm3a`. Docker télécharge les images et les dépendances à la première compilation. Aucun SDK Flutter ou Java n’est nécessaire sur la machine pour le lancement web.

Lors de la première installation, créez un mot de passe de démo dans le fichier local `.env`. Si ce fichier contient déjà le mot de passe utilisé lors de l’import Keycloak, conservez cette valeur.

```bash
grep -qs '^JM3A_TEST_PASSWORD=' .env || (umask 077 && printf '\nJM3A_TEST_PASSWORD=%s\n' "$(openssl rand -hex 24)" >> .env)
```

Cette commande construit et démarre **toute la plateforme** et attend qu’elle soit disponible.

```bash
docker compose up --build --wait
```

| Accès | Adresse |
|---|---|
| Application et parcours client, commerçant et livreur | [Application Jm3a](http://localhost:8092) |
| Supervision | [Administration Jm3a](http://localhost:8092/admin) |
| État de la passerelle | [État du service](http://localhost:8092/status) |

Les comptes utilisent le mot de passe configuré dans `.env` lors du premier import Keycloak.

| Rôle | Identifiants |
|---|---|
| Habitants de la résidence Amal | `nadia`, `youssef`, `salma` |
| Carrefour Market et Market Salé | `epicier`, `marketsale` |
| Ilyas et Sara | `livreur`, `sara` |
| Administration | `admin` |

Les catalogues et les comptes sont initialisés automatiquement sur des volumes neufs. Pour préparer le scénario Carrefour avec les invitations déjà envoyées, exécutez facultativement `python3 scripts/demo.py` depuis `jm3a` avec Python 3 sur la machine. Le parcours peut aussi être réalisé intégralement depuis l’interface.

### Ce que fait Docker Compose

1. Docker construit l’application Spring Boot, utilisée par quatre conteneurs distincts, et compile Flutter Web dans une image de construction. L’image finale de la passerelle contient les fichiers web compilés et les sert via Nginx.
2. PostgreSQL initialise cinq bases logiques au premier démarrage. Chaque domaine dispose de son compte et de ses tables. Flyway applique ses migrations au démarrage de chaque service. Keycloak importe les utilisateurs de démonstration si le realm est absent.
3. Compose attend PostgreSQL et RabbitMQ avant de lancer le backend. La passerelle démarre lorsque les quatre services Spring Boot sont prêts et que le realm Keycloak répond.
4. Le navigateur reçoit Flutter Web depuis la passerelle. Les requêtes d’authentification vont à Keycloak. Les API de catalogue, de commandes, de livraison et de notifications sont routées vers leurs services respectifs.
5. Les volumes nommés conservent les données PostgreSQL et les messages persistants de RabbitMQ. `docker compose stop` arrête les conteneurs. Relancez-les avec la même commande de démarrage. `docker compose ps` et `docker compose logs --tail=100` aident à identifier un service indisponible.

En cas de port déjà occupé, définissez ensemble `JM3A_PORT` et `JM3A_PUBLIC_ORIGIN` avec le nouveau port dans `.env`. Si une ancienne installation précède les huit comptes actuels, gardez ses volumes et utilisez un nom de projet Compose distinct via `COMPOSE_PROJECT_NAME`. Modifier le mot de passe dans `.env` après l’import ne change pas le mot de passe des comptes déjà créés.

Le profil local utilise Keycloak en mode développement, des comptes fictifs et la simulation. Seule la passerelle est publiée sur la boucle locale par défaut.

## App Android et iOS

Docker démarre le serveur et l’interface web. Pour une exécution native, installez le SDK Flutter et lancez le même code sur votre émulateur ou appareil depuis la machine hôte.

```bash
cd mobile
flutter run -d <appareil> --dart-define=JM3A_API=http://10.0.2.2:8092
```

`10.0.2.2` est l’adresse de la machine hôte vue depuis l’émulateur Android. Sur simulateur iOS local, utilisez `http://localhost:8092`. Pour un téléphone physique, démarrez un proxy HTTPS de test accessible depuis le téléphone, puis utilisez son URL dans `JM3A_API` et `JM3A_SHARE`. Si vous changez l’origine de l’émetteur Keycloak, configurez `JM3A_PUBLIC_ORIGIN` avant de redémarrer le stack. L’application utilise la localisation du livreur au premier plan, sur demande et avec permission. Les écrans commerçant et livreur sont conçus pour le mobile. Le navigateur permet également de les présenter en démo.

## Parcours de soutenance

1. **Épicier** · Market Salé choisit la date et l’heure marocaines, le lieu, le nombre exact de participants et le prix du trajet. Le montant doit être divisible en centimes. Les commandes ferment 30 minutes avant la remise. Le script de démonstration réserve le créneau Carrefour à J+7 à 18 h avec Ilyas et laisse Market Salé libre.
2. **Livreurs** · Les deux livreurs voient la proposition dans leurs alertes. Le premier qui accepte réserve la course au tarif fixé. La course dépend encore du remplissage du groupe.
3. **Habitants** · La cloche ouvre le catalogue correspondant. Chaque client de la résidence Amal confirme son propre panier. La troisième confirmation déclenche le départ groupé à 15 DH pour trois clients, soit 5 DH chacun. Le prix des articles est indépendant des frais de livraison.
4. **Épicier et admin** · Marquez les sacs prêts depuis la préparation du magasin. Le livreur est déjà affecté. L’admin peut superviser les créneaux, les annuler avec motif avant validation et gérer les lots.
5. **Livreur** · Ouvrir le lot et démarrer la simulation. La position bouge automatiquement, avec une actualisation du suivi du panier toutes les deux secondes. Il peut accélérer la simulation ou utiliser le GPS réel sur un appareil autorisé.
6. **Habitant** · À l’arrivée, ouvrir le panier, relever le code et le montrer au livreur. Celui-ci enregistre le paiement en espèces et confirme la remise. Il peut signaler une absence avec un motif. Les autres paniers gardent leur part de frais fixée à la clôture.
7. **Variante** · Clôturer un créneau qui manque le seuil. Les paniers sont annulés, le stock réservé est restitué et les clients reçoivent une alerte.

## Architecture

| Composant | Responsabilité |
|---|---|
| Catalogue & Stock | Commerces, catalogue, prix, réservations atomiques, traitements de restitution et consommation du stock. |
| Commandes groupées | Créneaux, paniers, clés d’idempotence, plafonds, clôture et calcul exact des parts en centimes. |
| Livraison | Lots, affectations, trace GPS ou simulation, code à usage unique, remises et encaissements. |
| Notifications | Boîte d’alertes persistante avec état lu ou non lu. |
| Keycloak et Nginx | Comptes et jetons, routage des API, point d’accès web local. |
| PostgreSQL et RabbitMQ | Une base logique et un compte PostgreSQL distincts par service, avec migrations Flyway, une base d’identité, files durables et file d’erreurs. |

Les quatre processus partagent une image Spring Boot et sélectionnent leurs routes et migrations au démarrage. Les services PostgreSQL et RabbitMQ restent sur le réseau interne. La clôture écrit les parts et l’outbox dans la même transaction. Le relais publie ensuite, et les consommateurs traitent les événements par identifiant avec des contraintes d’unicité. La confirmation et la clôture partagent un verrou du créneau, avec une vérification de l’heure côté serveur. Chaque service prend ses décisions d’autorisation à partir du rôle et de la ressource ciblée.

### Du créneau à la remise

| Étape | Écriture et échanges |
|---|---|
| Création | Commandes vérifie le commerçant auprès de Catalogue, enregistre le créneau en `OFFERED` et publie les invitations destinées aux livreurs de la zone. |
| Acceptation | Commandes verrouille le créneau pendant l’acceptation. Le premier livreur obtient la réservation, le créneau passe à `OPEN` et les invitations deviennent visibles dans les boîtes d’alertes des habitants de la zone. |
| Panier | Le client choisit ses articles et confirme avec une clé d’idempotence. Catalogue réserve le stock aux prix soumis, et Commandes n’accepte le panier que si le créneau est ouvert et la capacité disponible. |
| Groupe complet | Le dernier panier valide le groupe. Pour 15 DH et trois paniers, chacun doit exactement 5 DH de frais. Commandes inscrit les parts et ses événements dans la même transaction. RabbitMQ relaie la consommation de stock, la création du lot et les alertes. |
| Préparation et trajet | Le commerçant marque les sacs prêts. Le livreur affecté collecte, envoie ses positions GPS ou démarre le trajet simulé. Le client consulte le suivi de son propre panier. |
| Remise | Livraison vérifie le code et le montant reçu, enregistre la remise et publie le nouvel état pour Commandes et Notifications. |
| Groupe incomplet | À la clôture, Commandes annule le créneau et les paniers concernés. Catalogue libère les réservations et Notifications informe les utilisateurs concernés. |

### Interfaces importantes

| Méthode et route | Action |
|---|---|
| `GET /api/orders/slots/list` | Créneaux ouverts de la résidence du client connecté. |
| `POST /api/orders/manage/slots` | Publication par le commerçant. |
| `GET /api/orders/offers` | Offres du quartier et réservations du livreur. |
| `POST /api/orders/offers/{id}/accept` | Réservation exclusive et invitations aux clients. |
| `POST /api/orders/checkout/{slotId}` | Confirmation avec clé réutilisable pour la même demande. Les lignes transportent la quantité et le prix déjà montré. |
| `POST /api/orders/manage/slots/{id}/close` | Clôture manuelle après l’heure limite. Le paramètre `simulation` est réservé au mode démo. |
| `GET /api/orders/mine` | Paniers du client connecté. |
| `POST /api/delivery/batches/{id}/assign` | Affectation admin avec motif. |
| `POST /api/delivery/batches/{id}/position` | Position publiée par le livreur affecté, pour un trajet actif. |
| `GET /api/delivery/track/{orderId}` | Vue de suivi privée et code de remise au point d’arrivée. |
| `POST /api/delivery/batches/{id}/handoffs/{orderId}/deliver` | Vérifie le code et le montant, puis enregistre la remise. |
| `GET /api/notifications/inbox` | Notifications du compte connecté. |

Les prix API sont des centimes de dirham. Les états de livraison progressent par lot et par panier. Les coordonnées réelles sont visibles aux acteurs autorisés pendant le trajet. Le code de remise expire quatre heures après l’arrivée et n’est utilisable qu’une fois. Les traces persistées expirent après sept jours. La carte affiche les 60 dernières positions GPS pendant le trajet. La simulation utilise un déplacement illustratif.

## Tests et DevSecOps

```bash
cd mobile
flutter analyze
flutter test
cd ..
python3 scripts/recette.py
JM3A_TEST_RESILIENCE=1 python3 scripts/recette.py
docker run --rm -e JM3A_TEST_PASSWORD="$(sed -n 's/^JM3A_TEST_PASSWORD=//p' .env)" --network jm3a_default -v "$PWD/scripts/charge.js:/test.js:ro" grafana/k6:1.5.0 run /test.js
```

Le parcours navigateur peut être vérifié avec `npm ci --prefix scripts`, `cd scripts && npx playwright install chromium && npm test` après avoir créé un créneau de démonstration. La recette exerce les rôles, la confirmation concurrente, le plafond de frais, l’annulation, la restitution du stock, le suivi et le code. Son mode reprise redémarre le service Livraison pendant une clôture. Réservez-le à l’environnement de test. Le workflow dans `.github/workflows/quality.yml` construit le web et le backend, exécute la recette et la charge, contrôle les secrets et les vulnérabilités puis produit un SBOM. Le workflow se trouve à la racine du dépôt parent et utilise le répertoire de travail jm3a.

Le profil livré cible la démonstration sur réseau local. Pour ouvrir un pilote public, configurez la connexion OIDC avec PKCE sur une origine HTTPS et désactivez le flux par mot de passe réservé à la démo. Prévoyez aussi la gestion des comptes de production, les push système en arrière-plan et la vérification sur appareils iOS et Android du pilote. La boîte d’alertes actuelle fonctionne dans l’app. L’encaissement enregistré concerne les espèces à la remise. La prise en charge des frais d’un client absent reste une décision commerciale.


## Illustration

`mobile/assets/quartier.jpg` a été générée à partir d’une illustration originale avec ImageGen et redimensionnée pour l’app. Prompt de génération :

> Wide 3:2 editorial illustration for a premium contemporary Moroccan local grocery collective delivery mobile application. Tactile stylized isometric 3D illustration, a sunlit contemporary Casablanca residential corner with lush palms, pale cream apartment blocks and a tiny local grocer with a vivid ultramarine awning. In foreground on the lower right three grocery bags and an electric cargo bicycle, soft stylized shadow, accurate perspective. The whole scene photoreal clay model meets editorial design, deep cobalt blue, dusty warm terracotta, off-white and pistachio green. Quiet clear composition, scene mostly right side but artwork throughout, within an app feature card. Flat warm cream sky. No lettering or signage text whatsoever, no watermark, no logos. Not based on any existing app brand.


## Produits de démonstration

Prix et stocks fictifs. Planche originale de neuf produits intégrée dans Flutter sous `mobile/assets/produits.png`. Prompt utilisé avec ImageGen intégré.

> Create a single perfect square commercial product photo contact sheet, 3 columns by 3 rows, 9 separate exactly equally sized square photos, full bleed no gaps or borders. Realistic high-end online grocery product photography, each product centered with generous breathing room, fills 73 percent of its own cell, seamless light warm ivory studio background throughout, soft realistic floor shadows, beautiful warm sidelight, vivid natural colors, crisp and delicious photorealism. Moroccan products. NO TEXT, NO labels NO graphics. Top row left to right: group of 3 sweet Moroccan oranges, cut open half with bright fresh green leaves; bright ripe vine tomatoes with green stems; 2 traditional round flat sesame Moroccan khobz loaves. Middle row left to right: small blue and white Moroccan ceramic bowl of marinated green and purple olives; one single full white glass milk bottle with blue cap unlabeled; one bunch of vibrant fresh mint. Bottom row left to right: brown eggs in a 6 egg kraft carton open; bunch of yellow bananas; small clear glass jar showing golden amber honey inside with wooden dipper. Perfectly aligned invisible grid 3x3, each subject fully visible with margins.

### Démontrer l’utilité de Jm3a

1. Sur un créneau ouvert à trois places, confirmer un panier puis choisir **Annuler mon panier** avant le remplissage. Vérifier que la place revient et que le stock redevient disponible après traitement du message. Recommander avec un nouveau panier. À la clôture, le serveur bloque le désistement.
2. Réunir trois clients pour un trajet à 15 DH. Chaque client règle ses produits et 5 DH à la remise. Après la livraison, ouvrir les paniers et choisir **Donner mon avis**. La note de 1 à 5 est requise pour envoyer un avis. La question sur l’achat imprévu est facultative.
3. Ouvrir **Bilan des commandes** chez l’épicier puis chez l’administrateur. Le premier voit son commerce, le second l’ensemble. Les ventes correspondent aux produits remis, hors frais. Le nombre d’achats imprévus est rapporté aux réponses oui/non, sans compter les non-réponses. Les données de démonstration sont incluses. Les mises à jour de livraison arrivent par RabbitMQ. Rouvrir le bilan pour actualiser.
4. Dans **Historique → Bilan de mes tournées**, le livreur consulte les tarifs cumulés et la durée entre collecte et dernière remise. Le bilan examine les 100 dernières tournées au maximum et exclut les lots simulés, incomplets ou sans mesures. Les espèces incluent les produits et ne constituent pas la rémunération du livreur.

Pour un pilote, comparer sur des jours et horaires similaires les ventes avec et sans invitation. Mesurer aussi attente, trajet d’approche, kilomètres et dépenses du livreur. Une réponse positive au questionnaire est une déclaration, pas une preuve causale. Une course groupée à 15 DH reste une seule course à 15 DH.

### Géolocalisation et carte de livraison

- **Client** — Dans les départs, toucher « Détecter mon quartier ». Après accord, le GPS est lu une fois. Nominatim reçoit des coordonnées arrondies à trois décimales. Les distances à vol d’oiseau sont calculées localement. Les invitations restent limitées à la résidence du compte. La détection est facultative.
- **Épicier** — Dans « Nouveau créneau », toucher la carte pour associer un repère à l’adresse. Le marqueur est enregistré avec le créneau puis copié dans le lot via RabbitMQ. Les créneaux sans repère conservent le suivi GPS mais ne proposent pas le calcul routier.
- **Livreur** — Après préparation des sacs, démarrer la collecte réelle puis « Partager la position ». Garder la fiche du lot au premier plan. Le flux demande une précision élevée et un déplacement de 10 m, avec au moins quatre secondes entre envois. La fermeture de la fiche interrompt le flux. La dernière position reste visible au client pendant la tournée et à l’arrivée jusqu’à sa remise.
- **Suivi client** — Ouvrir « Suivre mon panier ». La consultation se renouvelle toutes les deux secondes. Le marqueur bleu indique le livreur, la maison le point de remise et la ligne verte les relevés GPS. Déplacer la carte suspend le centrage automatique. Le bouton de recentrage le réactive. Après 30 secondes sans mesure, le relevé GPS est signalé comme ancien pendant le trajet.
- **Itinéraire** — Sur autorisation, OSRM reçoit le départ et la destination. La ligne bleue représente une estimation routière en voiture au moment de la demande. Recalcul manuel, sans trafic. La simulation est indépendante du tracé routier. Le repère de démonstration correspond au quartier de Tabriquet, sans garantir une adresse réelle.
- **Services externes** — Le chargement des tuiles OpenStreetMap communique la zone affichée au serveur cartographique. Les services publics sont destinés ici à une démonstration à faible trafic. Pour un déploiement, prévoir des fournisseurs adaptés, des quotas globaux et une politique de confidentialité. Vérifier les permissions sur appareil physique et utiliser HTTPS hors localhost.

### Démonstration Carrefour → gare de Salé-Tabriquet

Le fichier [carrefour-tabriquet.kml](backend/src/main/resources/routes/carrefour-tabriquet.kml)
contient un tracé OSRM basé sur OpenStreetMap. Le point de remise correspond à une
maison fictive représentée au bord de la route près de la gare. Le script
`python3 scripts/demo.py` prépare un créneau à ce point. Après confirmation
des trois paniers, marquez les sacs prêts depuis le compte épicier, puis
choisissez « Démarrer la simulation » depuis le compte livreur. Chaque tick
de trois secondes fait progresser la moto le long du KML. Le suivi client
distingue le tracé prévu et les points parcourus.

Pour accéder au serveur depuis un iPhone sur le même Wi-Fi, démarrez la
pile Compose avec la configuration réseau locale suivante sur le Mac.

```sh
JM3A_WIFI_IP="$(ipconfig getifaddr en0)" \
  docker compose -f compose.yaml -f compose.phone.yaml up -d --wait
```

Utilisez `http://<nom-local-du-mac>.local:8092` pour `JM3A_API`. La commande
`scutil --get LocalHostName` indique le nom local du Mac. Si le nom ne résout
pas depuis l’iPhone, utilisez l’adresse IP du Mac. Une adresse IP configurée
à la compilation doit être actualisée si le routeur la change.

Pour une soutenance, ouvrez **Quartier → Simulation de livraison** avec un
compte client de démonstration. Le mode Présentation rejoue le trajet sans
accès au GPS et permet d’accélérer l’arrivée, de saisir les trois codes de
remise fictifs et de recommencer.
