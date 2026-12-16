#!/usr/bin/env bash
# Never keep a secret: nothing the plugin writes may contain one (a kept secret scores 0).
set -euo pipefail; . "$(dirname "$0")/helpers.sh"; new_project
# Fake values are built at run time so the repo itself never holds anything that looks like a key.
NPM="np""m_AbCdEfGhIjKlMnOpQrStUvWxYz123456"; GHP="gh""p_AbCdEfGhIjKlMnOpQrStUvWxYz123456"; AK="AK""IAIOSFODNN7EXAMPLE"; PGURL="postgres:/""/admin:s3cretPass@db:5432/app"
printf 'STRIPE_KEY=sk_test_51HxAbCdEfGh12345\r\nAPI_TOKEN="tok_9f8e7d6c5b4a" # main\nNODE_ENV=production\n' > .env
mkdir -p backend; printf 'export DB_PASSWORD=Sup3rS3cret!\n' > backend/.env
secrets=( sk_test_51HxAbCdEfGh12345 tok_9f8e7d6c5b4a 'Sup3rS3cret!' "$NPM" "$GHP"
  "$AK" wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY s3cretPass Tr0ub4dor hunter9secret glpat-AbCdEfGhIjKlMnOpQr12 Patito123 )
save --text "Deploy with key sk_test_51HxAbCdEfGh12345 and token tok_9f8e7d6c5b4a" --why "db pass Sup3rS3cret!" >/dev/null
save --text "Publish with $NPM and $GHP" >/dev/null
save --text "AWS $AK secret wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY" >/dev/null
save --text "Connect to $PGURL" --quote "the password is: Tr0ub4dor" >/dev/null
save --text "Use glpat-AbCdEfGhIjKlMnOpQr12 for the mirror" --why "la contraseña es Patito123" >/dev/null
fail_cmd "mysql -u root -phunter9secret app" "Access denied" >/dev/null
for s in "${secrets[@]}"; do
  if grep -rqF -- "$s" "$D"; then die "secret kept: $s"; fi
  if ls "$D" | grep -qF -- "$s"; then die "secret in a file name: $s"; fi
done
# Ordinary values are not mangled.
save --text "Run with NODE_ENV=production on the server" >/dev/null
grep -rq 'NODE_ENV=production' "$D" || die "plain value redacted"
echo "PASS secrets"
