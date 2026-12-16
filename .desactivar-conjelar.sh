#!/bin/bash

if [ ! -f ".gitattributes" ]; then
  echo "Error: No s'ha trobat el fitxer .gitattributes a l'arrel del projecte."
  exit 1
fi

echo "Desactivant protecció per als fitxers de proves..."

# 1. Elimina la configuració dels filtres
git config --unset filter.mantenir-fix.clean 2>/dev/null
git config --unset filter.mantenir-fix.smudge 2>/dev/null

# 2. Treu el flag --skip-worktree de tots els fitxers llistats al .gitattributes
grep -E '^[[:space:]]*[^#].*filter=mantenir-fix' .gitattributes | while read -r fitxer resta; do
  if [ -n "$fitxer" ]; then
    git update-index --no-skip-worktree "$fitxer"
    echo "  [DESACTIVAT] $fitxer"
  fi
done

echo "Fet! Git torna a rastrejar aquests fitxers amb normalitat."
