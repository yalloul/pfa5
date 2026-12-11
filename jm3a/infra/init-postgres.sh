#!/bin/sh
set -eu
for service in catalog orders delivery notifications identity; do
  case "$service" in
    catalog) password=$CATALOG_DB_PASSWORD ;;
    orders) password=$ORDERS_DB_PASSWORD ;;
    delivery) password=$DELIVERY_DB_PASSWORD ;;
    notifications) password=$NOTIFICATIONS_DB_PASSWORD ;;
    identity) password=$IDENTITY_DB_PASSWORD ;;
  esac
  psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname postgres     --set=service="jm3a_$service" --set=password="$password" <<'SQL'
CREATE ROLE :"service" LOGIN PASSWORD :'password';
CREATE DATABASE :"service" OWNER :"service";
REVOKE CONNECT ON DATABASE :"service" FROM PUBLIC;
SQL
done
