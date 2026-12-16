#!/bin/bash
source "$ROOT_DIR/lib/core.sh"
engine_structure=$(get_engine_structure)

open_URL "http://localhost:3001"

echo -e "\nIniciant perfil de PRODUCCIÓ (Ollama + AnythingLLM)..."
$engine_structure --profile produccio-al up -d
read -p "Prem [Enter] per tornar al menú..."
