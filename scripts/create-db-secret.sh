#!/usr/bin/env bash
set -euo pipefail
umask 077
mkdir -p .secrets
if [ ! -f .secrets/database.env ]; then
  password=$(openssl rand -hex 24)
  printf 'POSTGRES_USER=app\nPOSTGRES_DB=sentiment\n' > .secrets/database.env
  printf 'POSTGRES_PASSWORD=%s\n' "$password" >> .secrets/database.env
  printf 'DATABASE_URL=postgresql://app:%s@postgres:5432/sentiment\n' \
    "$password" >> .secrets/database.env
  unset password
fi
kubectl -n sentiment create secret generic database \
  --from-env-file=.secrets/database.env \
  --dry-run=client -o yaml | kubectl apply -f -
