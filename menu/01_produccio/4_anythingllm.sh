#!/bin/bash
source "$ROOT_DIR/lib/core.sh"
engine_structure=$(get_engine_structure)

open_URL "http://localhost:3001"

if [ ! -f "./01-Volums/04_01-AnythingLLM/.env" ]; then
  cp ./01-Volums/04_01-AnythingLLM/.env.example ./01-Volums/04_01-AnythingLLM/.env
  podman unshare chown -R 1000:1000 ./01-Volums/04_01-AnythingLLM
fi

echo -e "\nIniciant perfil de PRODUCCIÓ (Ollama + AnythingLLM)..."
$engine_structure --profile produccio-al up -d
read -p "Prem [Enter] per tornar al menú..."
