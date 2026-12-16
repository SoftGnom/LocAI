Orquestració d'Instàncies amb Podman, OverlayFS i Compose

1. Visió General i Arquitectura

Aquesta arquitectura permet desplegar múltiples entorns aïllats (per exemple, 20 instàncies paral·leles) que comparteixen una mateixa carpeta base de només lectura, mentre cadascun escriu els seus propis canvis en una carpeta independent, i tots es comuniquen entre si a través d'una xarxa compartida.

Components que interactuen

Nucli Linux (OverlayFS): Fusiona en temps real:

lowerdir (/ruta/base): Carpeta original intacta (només lectura).

upperdir (/ruta/mod_XX): Carpeta on es guarden les modificacions de cada instància.

workdir (/ruta/work_XX): Carpeta auxiliar interna per a operacions atòmiques (ha d'estar al mateix sistema de fitxers que upperdir i ser única per instància).

Fitxer plantilla (compose.yml): Un únic fitxer YAML parametritzat amb variables d'entorn que defineix l'estructura del contenidor.

Xarxa externa de Podman (xarxa_overlay): Una xarxa prèviament creada que permet la resolució DNS interna entre tots els contenidors llançats des de projectes diferents.

Script orquestrador (gestionar.sh): Automatitza la creació de directoris, injecta les variables de manera aïllada per a cada execució i assigna un nom de projecte únic (-p) per evitar col·lisions.

2. Compatibilitat: podman-compose vs docker compose

A l'ecosistema de Podman hi ha dues maneres principals d'executar fitxers Compose. La seva compatibilitat amb opcions avançades de muntatge (:O,upperdir=...,workdir=...) varia:

Característica

podman-compose (Natiu / CLI)

docker compose (Via podman.sock)

Funcionament

Tradueix el YAML i executa comandes podman directament.

El client oficial de Docker envia peticions a l'API de Podman a través d'un socket.

Suport per a :O, upperdir i workdir

Alt / Recomanat. Passa les opcions del volum directament al motor de Podman.

Limitat / Variable. Pot filtrar o rebutjar opcions de volum que no formen part de l'estàndard de Docker.

Requisits extra

Només tenir instal·lat podman-compose.

Tenir el servei podman.socket actiu i la variable DOCKER_HOST configurada.

Com verificar què tens al sistema

# Comprovar podman-compose
podman-compose --version

# Comprovar docker compose i la ruta del socket de Podman
docker compose version
podman info --format '{{.Host.RemoteSocket.Path}}'


Recomanació per a integració: Fes servir podman-compose (o podman compose quan delegui en podman-compose) per garantir que els paràmetres d'OverlayFS arribin intactes al motor de contenidors.

3. Implementació Completa i Explicada

Pas 1: Crear la xarxa compartida (un sol cop)

Perquè els contenidors de diferents execucions de Compose es puguin comunicar pel seu nom (entorn_01, entorn_02, etc.), cal crear una xarxa externa abans de desplegar les instàncies:

podman network create xarxa_overlay


Pas 2: El fitxer plantilla (compose.yml)

Aquest fitxer actua com a motlle. No conté rutes fixes, sinó marcadors (${...}) que s'omplen dinàmicament en temps d'execució.

services:
  entorn:
    image: alpine
    container_name: entorn_${INST_ID}
    hostname: entorn_${INST_ID}
    command: sh -c "sleep infinity"
    volumes:
      # :O activa OverlayFS; upperdir i workdir es passen per variable
      - /ruta/base:/mnt/entorn:O,upperdir=${UPPER_DIR},workdir=${WORK_DIR}
    networks:
      - xarxa_comuna

networks:
  xarxa_comuna:
    external: true
    name: xarxa_overlay


Pas 3: L'script d'orquestració (gestionar.sh)

#!/usr/bin/env bash
set -euo pipefail

COMPOSE_FILE="./compose.yml"
XARXA_NOM="xarxa_overlay"
BASE_MOD="/ruta/mod"
BASE_WORK="/ruta/work"

ACCIO="${1:-up}"        # Acció a executar: "up" o "down"
INSTANCIA="${2:-all}"   # Identificador concret ("01", "02"...) o "all"

# 1. Assegurem que la xarxa compartida existeix abans de començar
if ! podman network exists "$XARXA_NOM"; then
  podman network create "$XARXA_NOM"
fi

# 2. Funció aïllada per gestionar una única instància
gestionar_instancia() {
  local id="$1"
  local upper_dir="${BASE_MOD}_${id}"
  local work_dir="${BASE_WORK}_${id}"

  # OverlayFS exigeix que les carpetes existeixin prèviament
  mkdir -p "$upper_dir" "$work_dir"

  # Injecció de variables sense contaminar l'entorn global:
  # Només existeixen durant l'execució d'aquesta comanda concreta.
  INST_ID="$id" \
  UPPER_DIR="$upper_dir" \
  WORK_DIR="$work_dir" \
  podman-compose -p "proj_${id}" -f "$COMPOSE_FILE" "$ACCIO" $( [ "$ACCIO" = "up" ] && echo "-d" )
}

# 3. Control de flux (una instància o totes)
if [ "$INSTANCIA" = "all" ]; then
  for i in $(seq -w 1 20); do
    gestionar_instancia "$i"
  done
else
  gestionar_instancia "$INSTANCIA"
fi


4. Com funciona internament (Anàlisi Tècnica)

Aïllament de variables (VAR=valor comanda): En Bash, declarar variables just abans d'una comanda sense export fa que aquestes només s'injectin al procés fill (podman-compose). Quan la comanda acaba, les variables desapareixen i no embruten la sessió del terminal ni altres parts d'un script més gran.

Àmbit local dins de funcions: Declarar local id, local upper_dir i local work_dir garanteix que, si integres aquesta funció dins d'un sistema més extens, no sobreescriuràs variables amb el mateix nom que ja existissin fora de la funció.

Separació per projecte (-p "proj_${id}"): Sense -p, Compose assumeix que estàs reconfigurant el mateix projecte i destruiria el contenidor anterior. Amb -p, cada iteració es tracta com un desplegament independent.

Comunicació interna: Com que tots els contenidors s'uneixen a xarxa_overlay i tenen container_name i hostname únics (entorn_01, entorn_02...), des de dins de entorn_01 pots fer ping entorn_02 o connectar-te a qualsevol servei seu directament pel nom.

5. Guia d'Ús Ràpid i Verificació

Comandes operatives

chmod +x gestionar.sh

# Aixecar una instància concreta
./gestionar.sh up 02

# Aturar i eliminar el contenidor de la instància 02 (conservant /ruta/mod_02)
./gestionar.sh down 02

# Aixecar les 20 instàncies (de la 01 a la 20)
./gestionar.sh up all

# Aturar les 20 instàncies
./gestionar.sh down all


Comprovació del muntatge i de la xarxa

Un cop aixecades les instàncies 01 i 02, pots validar que tot funciona com s'espera:

# 1. Verificar que el muntatge dins del contenidor és de tipus overlay
podman exec entorn_01 mount | grep /mnt/entorn

# 2. Verificar la comunicació entre instàncies per la xarxa compartida
podman exec entorn_01 ping -c 2 entorn_02

