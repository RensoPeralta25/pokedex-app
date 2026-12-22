#!/usr/bin/env bash
# Inspector de la base local para la demostración (PA-13, PA-16).
# Requiere adb, sqlite3 y la versión debug instalada en el dispositivo.
#
#   tool/db_inspector.sh count              registros por tabla
#   tool/db_inspector.sh show 25            un Pokémon con sus tipos y metadatos
#   tool/db_inspector.sh alter 25 HACKEADO  cambia el nombre y el primer tipo
#
# `alter` cierra la app antes de escribir. Al volver a abrirla con conexión, la
# comprobación del arranque restaura el dato. En modo avión se ve alterado.
set -euo pipefail

PKG="${PKG:-com.example.dart_final_project}"
DB="app_flutter/pokedex.sqlite"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

usage() { sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

number() {
  [[ "${1:-}" =~ ^[1-9][0-9]*$ ]] || { echo "El ID debe ser un número positivo" >&2; exit 1; }
}

pull() { adb exec-out run-as "$PKG" cat "$DB" > "$TMP/pokedex.sqlite"; }

push() {
  adb push "$TMP/pokedex.sqlite" /data/local/tmp/pokedex.sqlite > /dev/null
  adb shell chmod 644 /data/local/tmp/pokedex.sqlite
  adb shell run-as "$PKG" rm -f "$DB-wal" "$DB-shm" "$DB-journal"
  adb shell run-as "$PKG" cp /data/local/tmp/pokedex.sqlite "$DB"
  adb shell rm /data/local/tmp/pokedex.sqlite
}

show() {
  sqlite3 -header -column "$TMP/pokedex.sqlite" \
    "SELECT p.id, p.name, group_concat(t.type_name, '/') AS types, p.updated_at
     FROM pokemon p LEFT JOIN pokemon_types t ON t.pokemon_id = p.id
     WHERE p.id = $1 GROUP BY p.id;
     SELECT * FROM sync_metadata;"
}

case "${1:-}" in
  count)
    pull
    for table in $(sqlite3 "$TMP/pokedex.sqlite" \
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name"); do
      printf '%-20s %s\n' "$table" "$(sqlite3 "$TMP/pokedex.sqlite" "SELECT COUNT(*) FROM $table")"
    done
    ;;
  show)
    number "${2:-}"
    pull
    show "$2"
    ;;
  alter)
    number "${2:-}"
    [[ "${3:-}" =~ ^[A-Za-z0-9_-]+$ ]] || { echo "Nombre: solo letras, números, - y _" >&2; exit 1; }
    adb shell am force-stop "$PKG"
    pull
    sqlite3 "$TMP/pokedex.sqlite" \
      "INSERT OR IGNORE INTO types (name) VALUES ('ghost'), ('normal');
       UPDATE pokemon SET name = '$3' WHERE id = $2;
       UPDATE pokemon_types SET type_name =
         CASE type_name WHEN 'ghost' THEN 'normal' ELSE 'ghost' END
       WHERE pokemon_id = $2 AND slot = 1;"
    push
    show "$2"
    ;;
  *) usage ;;
esac
