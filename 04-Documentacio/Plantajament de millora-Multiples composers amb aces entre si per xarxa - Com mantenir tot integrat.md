Comunicació entre Projectes Compose Separats amb Podman

1. Visió General i Arquitectura

Quan treballes amb un projecte complex dividit en múltiples fitxers compose.yml independents (per exemple, un projecte per a la capa de dades o serveis base, i un altre per a l'aplicació o els treballadors), cada projecte crea per defecte la seva pròpia xarxa aïllada.

Perquè els contenidors d'un compose.yml es puguin veure i comunicar amb els d'un altre compose.yml, s'utilitza una xarxa externa compartida (external: true).

Components que interactuen

Xarxa externa de Podman (xarxa_comuna): Una xarxa virtual creada directament al motor de Podman fora del cicle de vida de cap fitxer Compose individual.

Servidor DNS intern de Podman (Netavark / Aardvark-dns): Quan diversos contenidors s'uneixen a una xarxa definida per l'usuari, Podman habilita automàticament la resolució de noms interna. Això permet que qualsevol contenidor trobi els altres pel seu nom de servei, nom de contenidor o àlies de xarxa.

Projectes Compose separats (projecte_a/ i projecte_b/): Cada projecte manté el seu propi estat, cicle de vida (up, down, restart) i configuració, però tots dos declaren que es connecten a la mateixa xarxa externa.

2. Compatibilitat: podman-compose vs docker compose

A diferència de les opcions avançades de muntatge, l'ús de xarxes externes (external: true) és un estàndard de l'especificació Compose i funciona de manera consistent en ambdues eines, tot i que hi ha petits matisos de gestió:

Característica

podman-compose (CLI nativa)

docker compose (Via podman.sock)

Suport per a external: true

Total. Connecta els contenidors a la xarxa existent de Podman.

Total. Utilitza l'API compatible de xarxes de Podman.

Resolució DNS entre projectes

Activa per defecte en xarxes creades amb podman network create.

Activa per defecte en xarxes creades prèviament.

Requisits de sistema

Només requereix podman i podman-compose.

Requereix tenir actiu el servei podman.socket i configurat DOCKER_HOST.

Nota important sobre la xarxa default: La xarxa per defecte de Podman (anomenada podman) no sempre té activada la resolució DNS entre contenidors per motius de seguretat i compatibilitat. Per això sempre s'ha de crear una xarxa personalitzada (podman network create ...) per comunicar projectes entre si.

3. Implementació Completa i Explicada

Suposem una estructura de directoris amb dos projectes separats:

/projecte_global/
├── gestor_xarxa.sh
├── projecte_backend/
│   └── compose.yml
└── projecte_frontend/
    └── compose.yml


Pas 1: Crear la xarxa compartida (un sol cop)

Abans d'aixecar cap dels dos projectes, es crea la xarxa al nivell de Podman:

podman network create xarxa_interprojectes


Pas 2: Primer projecte (projecte_backend/compose.yml)

Aquest primer fitxer defineix un servei (per exemple, una base de dades o API) i el connecta a la xarxa externa.

services:
  api_interna:
    image: docker.io/library/nginx:alpine
    container_name: servei_api
    networks:
      xarxa_compartida:
        aliases:
          - api.interna

networks:
  xarxa_compartida:
    external: true
    name: xarxa_interprojectes


Pas 3: Segon projecte (projecte_frontend/compose.yml)

Aquest segon fitxer és totalment independent (es pot aixecar, aturar o actualitzar sense tocar el primer), però apunta a la mateixa xarxa externa.

services:
  client_web:
    image: docker.io/library/alpine:latest
    container_name: servei_client
    command: sh -c "sleep infinity"
    networks:
      - xarxa_compartida

networks:
  xarxa_compartida:
    external: true
    name: xarxa_interprojectes


4. Com funciona la comunicació i com es gestiona

Mecanismes de comunicació interna

Quan ambdós projectes estan aixecats, un contenidor de projecte_frontend pot comunicar-se amb un contenidor de projecte_backend fent servir qualsevol d'aquests identificadors:

Pel container_name: http://servei_api (recomanat quan hi ha una única rèplica, ja que és inequívoc entre projectes).

Pel nom del service: http://api_interna (funciona sempre que no hi hagi dos serveis amb el mateix nom en projectes diferents connectats a la mateixa xarxa).

Pels aliases de xarxa: http://api.interna (molt útil per donar noms lògics estables encara que canviïs el nom del contenidor).

Cicle de vida independent (Gestió)

Pots aturar un projecte sense afectar l'altre: Si executes podman-compose down dins de projecte_frontend/, el contenidor servei_client s'elimina i es desconnecta de xarxa_interprojectes, però la xarxa no s'esborra perquè és external: true, i projecte_backend continua funcionant amb normalitat.

L'ordre d'arrencada és flexible: Pots aixecar primer projecte_frontend i després projecte_backend (o viceversa); tan bon punt el segon s'uneixi a la xarxa, el DNS intern de Podman actualitzarà la resolució de noms automàticament.

5. Script d'Orquestració Global (gestor_xarxa.sh)

Per integrar aquesta gestió dins d'un entorn més gran, aquest script assegura que la xarxa existeix i permet aixecar, aturar o consultar l'estat de tots els projectes de manera ordenada:

#!/usr/bin/env bash
set -euo pipefail

XARXA_NOM="xarxa_interprojectes"
PROJECTES=(
  "./projecte_backend/compose.yml"
  "./projecte_frontend/compose.yml"
)

ACCIO="${1:-up}" # "up", "down" o "status"

assegurar_xarxa() {
  if ! podman network exists "$XARXA_NOM"; then
    echo "[INFO] Creant xarxa compartida: $XARXA_NOM"
    podman network create "$XARXA_NOM"
  fi
}

gestionar_projectes() {
  local accio="$1"

  for fitxer in "${PROJECTES[@]}"; do
    local dir_projecte
    dir_projecte="$(dirname "$fitxer")"
    local nom_projecte
    nom_projecte="$(basename "$dir_projecte")"

    echo "[INFO] Executant '$accio' sobre el projecte: $nom_projecte"

    if [ "$accio" = "up" ]; then
      podman-compose -p "$nom_projecte" -f "$fitxer" up -d
    elif [ "$accio" = "down" ]; then
      podman-compose -p "$nom_projecte" -f "$fitxer" down
    else
      podman-compose -p "$nom_projecte" -f "$fitxer" ps
    fi
  done
}

case "$ACCIO" in
  up)
    assegurar_xarxa
    gestionar_projectes "up"
    ;;
  down)
    gestionar_projectes "down"
    ;;
  status)
    gestionar_projectes "status"
    ;;
  *)
    echo "Ús: $0 {up|down|status}"
    exit 1
    ;;
esac


6. Guia de Verificació i Diagnòstic

Un cop aixecats els dos projectes (./gestor_xarxa.sh up), pots comprovar que la xarxa i la comunicació entre els dos Compose funcionen correctament:

# 1. Inspeccionar quins contenidors estan connectats a la xarxa compartida
podman network inspect xarxa_interprojectes --format '{{range .Containers}}{{.Name}} -> {{.IPv4Address}}{{"\n"}}{{end}}'

# 2. Provar la resolució DNS i connectivitat des del projecte_frontend cap al projecte_backend
podman exec servei_client ping -c 2 servei_api
podman exec servei_client wget -qO- http://api.interna | head -n 5

