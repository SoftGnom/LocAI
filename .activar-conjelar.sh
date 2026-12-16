#!/bin/bash

if [ ! -f ".gitattributes" ]; then
  echo "Error: No s'ha trobat el fitxer .gitattributes a l'arrel del projecte."
  exit 1
fi

echo "Activant protecció per als fitxers de proves..."

# 1. Configura els filtres clean i smudge dinàmics (%f és substituït per Git per la ruta de cada fitxer)
git config filter.mantenir-fix.clean 'git show HEAD:%f'
git config filter.mantenir-fix.smudge 'sh -c "if [ -f \"\$1\" ]; then cat \"\$1\"; else cat; fi" _ %f'

# 2. Llegeix .gitattributes, ignora comentaris (#) i línies buides, i busca "filter=mantenir-fix"
grep -E '^[[:space:]]*[^#].*filter=mantenir-fix' .gitattributes | while read -r fitxer resta; do
  if [ -n "$fitxer" ]; then
    git update-index --skip-worktree "$fitxer"
    echo "  [ACTIVAT] $fitxer"
  fi
done

echo "Fet! Ja pots modificar aquests fitxers en local per a les teves proves."
