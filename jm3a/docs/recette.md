# Recette de Jm3a

| Couche | Vérifications |
|---|---|
| Java | Répartition déterministe et exacte au centime. Rejet des doublons, du groupe vide et des transitions incohérentes. |
| Flutter | Montants, connexion par rôle, jauge de participation et plafond des frais, rendu du trajet simulé sur écran étroit. |
| PostgreSQL et API | Création de créneau, confirmations concurrentes, idempotence, capacité, annulation, restitution du stock, interdiction de confirmation après clôture. |
| Livraison et autorisations | Lot unique, affectation auditée, collecte après préparation, pause et reprise, refus de suivi du panier d’un autre client, code incorrect, remise unique, absences et traces GPS. |
| RabbitMQ et reprise | Clôture pendant l’arrêt du service Livraison. Après redémarrage, le lot est créé une seule fois et les alertes restent consultables. |
| Navigateur | Connexion client, création de session, consultation du créneau sur écran mobile. Connexion de la console admin via Keycloak avec PKCE et nettoyage de l’URL. |
| Charge | k6 sur les deux API publiques, du catalogue et des créneaux. Profil de 15 utilisateurs virtuels pendant 15 secondes, p95 cible sous 500 ms. |
| Secrets | Gitleaks appliqué aux sources, avec les identifiants publics de démonstration explicitement documentés. |

La recette vérifie le trajet simulé et l’ingestion de positions GPS via l’API. Le test physique du GPS sur téléphone et les push système en arrière-plan relèvent du pilote. Les mesures locales de charge servent de repère pour détecter des régressions. Mesurez à nouveau sur l’environnement ciblé avant un déploiement public.

Les commandes de lancement et les identifiants de démonstration figurent dans le [README](../README.md).
