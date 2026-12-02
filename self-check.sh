#!/bin/sh
# Prova os 5 casos do recibo, o shim do install-hook num caminho com espaço, hits 0 no lcov o quality vermelho, o quality ausente, o preflight e as duas cópias do SKILL.md em sincronia. Não toca no repo do chamador.
set -eu
SKILL_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
ZERO=0000000000000000000000000000000000000000
# Mesmo fallback do gate.sh: no Windows, `python3` pode ser o atalho da Microsoft Store.
PYTHON=python3
"$PYTHON" -c '' >/dev/null 2>&1 || PYTHON=python
# Espaço no caminho de propósito: a skill copiada e o shim instalado têm de aguentar.
# cd + pwd normaliza: no macOS o TMPDIR termina em "/" e o caminho ficaria com "//".
WORK=$(CDPATH= cd -- "$(mktemp -d "${TMPDIR:-/tmp}/dd XXXX")" && pwd)
trap 'rm -rf "$WORK"' EXIT
# As duas cópias do SKILL.md só podem diferir nos caminhos de instalação (começo da linha que termina em
# "Rode de dentro do repo do projeto") e no destino dos links para o SETUP.md, que em skills/ sobe dois níveis.
SUB_SKILL=$SKILL_DIR/skills/doctor-deploy/SKILL.md
if grep -n '](SETUP\.md' "$SUB_SKILL" >&2; then
  echo "skills/doctor-deploy/SKILL.md: link para SETUP.md tem de ser ../../SETUP.md" >&2; exit 1
fi
sed 's/^Todo `gate.sh` deste texto.*Rode de dentro do repo do projeto/Rode de dentro do repo do projeto/' "$SKILL_DIR/SKILL.md" > "$WORK/skill-raiz.md"
sed -e 's/^Esta entrada em `skills\/doctor-deploy\/`.*Rode de dentro do repo do projeto/Rode de dentro do repo do projeto/' -e 's#](\.\./\.\./SETUP\.md#](SETUP.md#g' "$SUB_SKILL" > "$WORK/skill-sub.md"
diff "$WORK/skill-raiz.md" "$WORK/skill-sub.md" >&2 || { echo "SKILL.md da raiz e skills/doctor-deploy/SKILL.md divergem" >&2; exit 1; }
SKILL="$WORK/skill dir"
mkdir -p "$SKILL/skills/doctor-deploy"
cp "$SKILL_DIR/gate.sh" "$SKILL_DIR/pre-push.sh" "$SKILL_DIR/layers.py" "$SKILL"
cp "$SKILL_DIR/skills/doctor-deploy/gate.sh" "$SKILL_DIR/skills/doctor-deploy/pre-push.sh" "$SKILL/skills/doctor-deploy"
GATE=$SKILL/skills/doctor-deploy/gate.sh
PY=$SKILL/layers.py
dd_toml() { printf 'version = 1\nproject = "%s"\n' "${1:-test-repo}" > .doctor-deploy.toml; }
TMP=$WORK/repo
mkdir -p "$TMP" && cd "$TMP"
git init -b main >/dev/null
git config user.email t@example.com
git config user.name t
export CI=1
if "$GATE" preflight >/dev/null 2>&1; then
  echo "preflight aceitou repo sem .doctor-deploy.toml" >&2; exit 1
fi
if "$GATE" install-hook >/dev/null 2>&1; then
  echo "install-hook aceitou repo sem .doctor-deploy.toml" >&2; exit 1
fi
dd_toml mainrepo
"$GATE" install-hook 2>/dev/null
HOOK=$TMP/.git/hooks/pre-push
grep -qF "\"$SKILL\"" "$HOOK"
"$GATE" preflight 2>&1 | grep -q "ok: hook pre-push é o shim"
# Shim com a skill fora do lugar de instalação: acha o plugin mais novo; sem skill, bloqueia só a main.
FHOME=$WORK/fakehome
for n in 1 2; do
  v=0.0.$n
  mkdir -p "$FHOME/.claude/plugins/cache/m/doctor-deploy/$v"
  printf '#!/bin/sh\necho via-plugin-%s >&2\n' "$v" > "$FHOME/.claude/plugins/cache/m/doctor-deploy/$v/pre-push.sh"
  chmod +x "$FHOME/.claude/plugins/cache/m/doctor-deploy/$v/pre-push.sh"
  touch -t "20260101000$n" "$FHOME/.claude/plugins/cache/m/doctor-deploy/$v/pre-push.sh"
done
# Clone presente junto: a pasta gravada sumiu (cache de versão antiga do plugin), o plugin mais novo vem antes do clone.
mkdir -p "$FHOME/.agents/skills/doctor-deploy"
printf '#!/bin/sh\necho via-clone >&2\n' > "$FHOME/.agents/skills/doctor-deploy/pre-push.sh"
chmod +x "$FHOME/.agents/skills/doctor-deploy/pre-push.sh"
sed "s#$SKILL#$WORK/sumiu#" "$HOOK" > "$WORK/shim" && chmod +x "$WORK/shim"
: | HOME="$FHOME" "$WORK/shim" 2>&1 | grep -q via-plugin-0.0.2 || { echo "shim não achou o plugin mais novo antes do clone" >&2; exit 1; }
rm -r "$FHOME/.claude"
: | HOME="$FHOME" "$WORK/shim" 2>&1 | grep -q via-clone || { echo "shim não achou o clone" >&2; exit 1; }
rm -r "$FHOME/.agents"
mkdir -p "$FHOME/.gemini/config/plugins/doctor-deploy/skills/doctor-deploy"
printf '#!/bin/sh\necho via-antigravity >&2\n' > "$FHOME/.gemini/config/plugins/doctor-deploy/skills/doctor-deploy/pre-push.sh"
chmod +x "$FHOME/.gemini/config/plugins/doctor-deploy/skills/doctor-deploy/pre-push.sh"
: | HOME="$FHOME" "$WORK/shim" 2>&1 | grep -q via-antigravity || { echo "shim não achou o plugin do Antigravity (skills/)" >&2; exit 1; }
rm -rf "$FHOME/.gemini/config/plugins/doctor-deploy/skills"
printf '#!/bin/sh\necho via-antigravity-root >&2\n' > "$FHOME/.gemini/config/plugins/doctor-deploy/pre-push.sh"
chmod +x "$FHOME/.gemini/config/plugins/doctor-deploy/pre-push.sh"
: | HOME="$FHOME" "$WORK/shim" 2>&1 | grep -q via-antigravity-root || { echo "shim não achou fallback na raiz do plugin Antigravity" >&2; exit 1; }
rm -r "$FHOME/.gemini"
if printf 'refs/heads/main %s refs/heads/main %s\n' "$ZERO" "$ZERO" | HOME="$FHOME" "$WORK/shim" 2>/dev/null; then
  echo "shim sem skill deixou passar push para a main" >&2; exit 1
fi
printf 'refs/heads/feat %s refs/heads/feat %s\n' "$ZERO" "$ZERO" | HOME="$FHOME" "$WORK/shim" 2>/dev/null
if printf 'refs/heads/feat %s refs/heads/feat %s\n' "$ZERO" "$ZERO" | PUSH_GATE_BRANCHES='main, *' HOME="$FHOME" "$WORK/shim" 2>/dev/null; then
  echo "shim sem skill e com 'main, *' deixou passar push de branch de PR" >&2; exit 1
fi

mkdir -p src
export DD_STAMP="$WORK/stamp"
: > "$DD_STAMP"
printf '%s\n' '{"scripts":{"quality":"node stamp.js"}}' > package.json
printf '%s\n' "require('fs').appendFileSync(process.env.DD_STAMP, '1\n')" > stamp.js
printf '%s\n' 'export const a = 1' > src/a.ts
git add .doctor-deploy.toml package.json stamp.js src/a.ts
git commit -m 'init' >/dev/null
SHA=$(git rev-parse HEAD)

stamp_n() { wc -l < "$DD_STAMP" 2>/dev/null || echo 0; }

# deleção por último, que era o bug
printf '%s %s %s %s\n%s %s %s %s\n' \
  refs/heads/main "$SHA" refs/heads/main "$ZERO" \
  refs/heads/old "$ZERO" refs/heads/old "$ZERO" | "$HOOK"
test "$(stamp_n)" -eq 1
"$GATE" check "$SHA" >/dev/null
# Recibo de outro código do portão (outra instalação ou versão) não vale.
cp "$PY" "$WORK/layers.bak" && echo '# outra versão' >> "$PY"
if "$GATE" check "$SHA" >/dev/null 2>&1; then
  echo "check aceitou recibo gravado por outro código do portão" >&2; exit 1
fi
cp "$WORK/layers.bak" "$PY"
"$GATE" check "$SHA" >/dev/null

printf '%s %s %s %s\n%s %s %s %s\n' \
  refs/heads/main "$SHA" refs/heads/main "$ZERO" \
  refs/heads/old "$ZERO" refs/heads/old "$ZERO" | "$HOOK"
test "$(stamp_n)" -eq 1

printf '%s\n' '# nota' > README.md
git add README.md
git commit -m 'docs: nota' >/dev/null
SHA_MD=$(git rev-parse HEAD)
"$GATE" check "$SHA_MD" >/dev/null
printf '%s %s %s %s\n' refs/heads/main "$SHA_MD" refs/heads/main "$SHA" | "$HOOK"
test "$(stamp_n)" -eq 1

# squash: commit órfão (não descende do testado) com o mesmo código + *.md
"$GATE" check "$(git commit-tree "$SHA_MD^{tree}" -m squash)" >/dev/null

printf '%s\n' 'export const b = 1' > src/b.ts
git add src/b.ts
git commit -m 'docs: forjado' >/dev/null
SHA_TS=$(git rev-parse HEAD)
if "$GATE" check "$SHA_TS" >/dev/null 2>&1; then
  echo "delta .ts não invalidou" >&2
  exit 1
fi
if "$GATE" check "$(git commit-tree "$SHA_TS^{tree}" -m squash)" >/dev/null 2>&1; then
  echo "squash com .ts não invalidou" >&2
  exit 1
fi
if "$GATE" check 0123456789abcdef0123456789abcdef01234567 >/dev/null 2>&1; then
  echo "SHA inexistente passou no check" >&2
  exit 1
fi
printf '%s %s %s %s\n' refs/heads/main "$SHA_TS" refs/heads/main "$SHA_MD" | "$HOOK"
test "$(stamp_n)" -eq 2

printf '%s\n' 'x' > untracked.txt
if "$GATE" prepare >/dev/null 2>&1; then
  echo "tree suja gravou recibo" >&2
  exit 1
fi
rm untracked.txt
"$PYTHON" -c 'import json,sys; r=json.load(open(sys.argv[1])); assert r["tested_sha"]==sys.argv[2]' \
  "$(git rev-parse --git-dir)/doctor-deploy/receipt.json" "$SHA_TS"

printf '%s %s %s %s\n' refs/heads/old "$ZERO" refs/heads/old "$ZERO" | "$HOOK"
test "$(stamp_n)" -eq 2

# hits 0 no relatório fresco é vermelho; hits 1 e arquivo fora do relatório não são
mkdir -p covrepo && cd covrepo
git init -b main >/dev/null
git config user.email t@example.com
git config user.name t
dd_toml covrepo
mkdir -p src coverage
printf '%s\n' 'x = 1' > src/a.py
git add .doctor-deploy.toml src/a.py && git commit -m a >/dev/null
printf '%s\n' 'x = 2' > src/a.py
git add src/a.py && git commit -m b >/dev/null
BASE=$(git rev-parse HEAD~1)
git update-ref refs/remotes/origin/master "$BASE"
printf '%s\n' 'SF:src/a.py' 'DA:1,0' 'end_of_record' > coverage/lcov.info
touch coverage/lcov.info
if "$PYTHON" "$PY" layers --started 0 >/dev/null; then
  echo "hits 0 não ficou vermelho" >&2
  exit 1
fi
printf '%s\n' 'SF:src/a.py' 'DA:1,1' 'end_of_record' > coverage/lcov.info
"$PYTHON" "$PY" layers --started 0 >/dev/null
printf '%s\n' 'SF:src/outro.py' 'DA:1,1' 'end_of_record' > coverage/lcov.info
"$PYTHON" "$PY" layers --started 0 >/dev/null

# branch não tomada em linha alterada é vermelho, mesmo com hits 1
printf '%s\n' 'SF:src/a.py' 'DA:1,1' 'BRDA:1,0,0,1' 'BRDA:1,0,1,0' 'end_of_record' > coverage/lcov.info
if "$PYTHON" "$PY" layers --started 0 >/dev/null; then
  echo "branch não tomada no diff não ficou vermelho" >&2
  exit 1
fi
printf '%s\n' 'SF:src/a.py' 'DA:1,1' 'BRDA:1,0,0,1' 'BRDA:1,0,1,2' 'end_of_record' > coverage/lcov.info
"$PYTHON" "$PY" layers --started 0 >/dev/null
rm -rf coverage
# coverage.xml na raiz (pytest-cov --cov-report=xml) é lido: hits 0 é vermelho
printf '%s\n' '<coverage><packages><package><classes><class filename="src/a.py"><lines><line number="1" hits="0"/></lines></class></classes></package></packages></coverage>' > coverage.xml
if "$PYTHON" "$PY" layers --started 0 >/dev/null; then
  echo "hits 0 no coverage.xml não ficou vermelho" >&2
  exit 1
fi
rm coverage.xml
# pasta oculta: "./.storybook/x.ts" no relatório casa com ".storybook/x.ts" do diff
"$PYTHON" -c 'import sys; sys.path.insert(0, sys.argv[1]); import layers; from pathlib import Path
assert layers.norm("./.storybook/x.ts", Path("/r")) == ".storybook/x.ts"
assert layers.norm("/r/.config/a.ts", Path("/r")) == ".config/a.ts"' "$SKILL"
# audit: saída não-zero sem achado (comando inexistente, rede, sem lock) é skip; achado é vermelho
"$PYTHON" -c 'import sys; sys.path.insert(0, sys.argv[1]); import layers; from subprocess import CompletedProcess as P
s = lambda out: layers.audit_status(P([], 1, out, ""))
assert s("3 high severity vulnerabilities") == "red", s("3 high severity vulnerabilities")
assert s("found 2 vulnerabilities (1 moderate, 1 high)") == "red"
assert s("Found 1 known vulnerability in 1 package") == "red"
assert s("1 vulnerability") == "red"
assert s("Usage Error: Couldnt find a script named audit") == "error"
assert s("npm ERR! code ENOLOCK") == "error"
assert layers.audit_status(P([], 0, "", "")) == "green"' "$SKILL"

# mocks: banco e módulo testado são vermelho; outro módulo próprio é aviso; banco real injetado passa
mock_red() {
  git add -A && git commit -qm "$1" >/dev/null
  if "$PYTHON" "$PY" layers --started 0 >/dev/null; then
    echo "mocks: $1 não ficou vermelho" >&2
    exit 1
  fi
  git reset -q --hard HEAD~1
}
write_test() { mkdir -p src/__tests__ && printf '%s\n' "$@" > src/__tests__/svc.test.ts; }
write_test 'vi.mock("@/lib/prisma")'
mock_red "mock do banco"
write_test 'vi.mock("../svc", () => ({}))'
mock_red "mock do módulo testado"
write_test 'vi.mock("@/lib/logger")' 'await migrate(db)' 'vi.doMock("#/db/index", () => ({ db }))'
git add -A && git commit -qm "mock na fronteira e banco real" >/dev/null
out=$("$PYTHON" "$PY" layers --started 0)
printf '%s\n' "$out" | grep -q 'mocks: src/__tests__/svc.test.ts:1 .*(@/lib/logger)'

# cc: função nova acima de 15 na working tree, antes do commit
if command -v lizard >/dev/null 2>&1; then
  {
    echo 'def f(x):'
    i=0
    while [ $i -lt 16 ]; do echo "    if x == $i: return $i"; i=$((i + 1)); done
    echo '    return -1'
  } > src/complexa.py
  if "$GATE" cc >/dev/null 2>&1; then
    echo "cc não pegou função nova acima de 15 antes do commit" >&2
    exit 1
  fi
  rm src/complexa.py
  "$GATE" cc >/dev/null 2>&1
  # homônimos: a anônima simples depois da complexa não esconde a complexa
  {
    echo 'const a = [1].map((x) => {'
    i=0
    while [ $i -lt 16 ]; do echo "  if (x === $i) return $i"; i=$((i + 1)); done
    echo '  return -1'
    echo '})'
    echo 'const b = [1].map((x) => x)'
  } > src/anon.js
  if "$GATE" cc >/dev/null 2>&1; then
    echo "cc: (anonymous) simples escondeu a (anonymous) acima de 15" >&2
    exit 1
  fi
  rm src/anon.js
fi

# quality que sai 2 (como make com erro) é vermelho, não skip; sem entrypoint é skip
mkdir -p "$TMP/qrepo" && cd "$TMP/qrepo"
git init -b main >/dev/null
git config user.email t@example.com
git config user.name t
dd_toml qrepo
mkdir -p scripts
printf '%s\n' 'raise SystemExit(2)' > scripts/quality.py
git add .doctor-deploy.toml scripts && git commit -m a >/dev/null
if "$GATE" prepare >/dev/null 2>&1; then
  echo "quality com saída 2 não ficou vermelho" >&2
  exit 1
fi
git rm -rq scripts && git commit -m b >/dev/null
if "$GATE" prepare >/dev/null 2>&1; then
  echo "sem quality e sem liberação gravou recibo" >&2
  exit 1
fi
git config doctor-deploy.allowNoQuality true
"$GATE" prepare >/dev/null 2>&1
"$GATE" check "$(git rev-parse HEAD)" >/dev/null 2>&1
if ! "$GATE" preflight >/dev/null 2>&1; then
  echo "preflight reprovou repo liberado" >&2
  exit 1
fi
git config --unset doctor-deploy.allowNoQuality
if "$GATE" preflight >/dev/null 2>&1; then
  echo "preflight aprovou repo sem quality" >&2
  exit 1
fi
if "$GATE" check "$(git rev-parse HEAD)" >/dev/null 2>&1; then
  echo "check aceitou recibo sem quality depois de revogada a liberação" >&2
  exit 1
fi
"$PYTHON" -c 'import json,sys; r=json.load(open(sys.argv[1])); assert "quality" in r["skipped"], r' \
  "$(git rev-parse --git-dir)/doctor-deploy/receipt.json"
# quality que reescreve arquivo versionado (formatter com --write) não grava recibo
mkdir -p scripts
printf '%s\n' 'x' > fmt.txt
printf '#!/bin/sh\necho y >> fmt.txt\n' > scripts/quality.sh
git add -A && git commit -qm fmt
rm -f "$(git rev-parse --git-dir)/doctor-deploy/receipt.json"
if "$GATE" prepare >/dev/null 2>&1; then
  echo "quality que sujou a árvore gravou recibo" >&2
  exit 1
fi
git checkout -q -- fmt.txt
# package.json ilegível: mensagem clara, não traceback
printf '%s\n' '{' > package.json
"$GATE" preflight 2>&1 | grep -q "package.json ilegível" || { echo "package.json inválido sem mensagem clara" >&2; exit 1; }
rm package.json

# integração: service e componente tocados precisam de teste de integração
mkdir -p "$TMP/irepo" && cd "$TMP/irepo"
git init -b main >/dev/null
git config user.email t@example.com
git config user.name t
dd_toml irepo
printf '%s\n' 'x' > README.md
git add .doctor-deploy.toml README.md && git commit -qm base >/dev/null
git update-ref refs/remotes/origin/main HEAD
mkdir -p src/services src/components
printf '%s\n' 'export const total = () => 1' > src/services/conta.service.ts
if "$GATE" integration >/dev/null 2>&1; then
  echo "integration não acusou service sem teste na working tree" >&2
  exit 1
fi
git add -A && git commit -qm service >/dev/null
if "$PYTHON" "$PY" layers --started 0 >/dev/null; then
  echo "service sem teste de integração não ficou vermelho" >&2
  exit 1
fi
mkdir -p src/services/__tests__
printf '%s\n' 'vi.mock("@/lib/prisma")' 'import { total } from "../conta.service"' > src/services/__tests__/conta.test.ts
git add -A && git commit -qm "teste com mock" >/dev/null
if "$PYTHON" "$PY" layers --started 0 2>/dev/null | grep -q '"integration": "green"'; then
  echo "teste com banco mockado contou como integração" >&2
  exit 1
fi
printf '%s\n' 'import { total } from "../conta.service"' 'const db = createDb(":memory:")' > src/services/__tests__/conta.test.ts
printf '%s\n' 'export function Botao() { return null }' > src/components/Botao.tsx
printf '%s\n' 'import { Botao } from "./Botao"' 'render(<Botao />)' 'fireEvent.click(x)' > src/components/Botao.test.tsx
"$GATE" integration >/dev/null 2>&1
git add -A && git commit -qm "integração real" >/dev/null
"$PYTHON" "$PY" layers --started 0 2>/dev/null | grep -q '"integration": "green"'
# hooks/ e components/ fora de JS/TS não são UI (hooks em Python, ViewComponent do Rails)
mkdir -p src/hooks app/components
printf '%s\n' 'x = 1' > src/hooks/stripe.py
printf '%s\n' 'class BotaoComponent; end' > app/components/botao_component.rb
"$GATE" integration >/dev/null 2>&1 || { echo "hooks/ em Python ou components/ em Ruby cobrado como UI" >&2; exit 1; }
rm -r src/hooks app/components
# Python: banco real do Django/pytest-django conta como integração
mkdir -p app/services tests
printf '%s\n' 'def total(): return 1' > app/services/conta.py
printf '%s\n' 'import pytest' 'from app.services.conta import total' '@pytest.mark.django_db' 'def test_total(): assert total() == 1' > tests/test_conta.py
"$GATE" integration >/dev/null 2>&1 || { echo "teste com pytest.mark.django_db não contou como integração" >&2; exit 1; }
rm -r app tests

# grafo de imports: alias do tsconfig, cobertura transitiva, classificação por import do banco
mkdir -p "$TMP/grepo" && cd "$TMP/grepo"
git init -b main >/dev/null
git config user.email t@example.com
git config user.name t
dd_toml grepo
printf '%s\n' 'x' > README.md
git add .doctor-deploy.toml README.md && git commit -qm base >/dev/null
git update-ref refs/remotes/origin/main HEAD
mkdir -p src/dominio src/api
# JSONC: comentário, vírgula final e "/*" dentro de string
printf '%s\n' '{ /* bundler */ "compilerOptions": { "paths": { "~app/*": ["./src/*"], }, } }' > tsconfig.json
printf '%s\n' 'export const db = {}' > src/db.ts
printf '%s\n' 'import { db } from "../db"' 'export const regra = () => db' > src/dominio/regra.ts
printf '%s\n' 'import { regra } from "~app/dominio/regra"' 'export const router = { regra }' > src/api/router.ts
printf '%s\n' 'const { router } = await import("~app/api/router")' 'const mem = ":memory:"' > src/api/router.test.ts
"$GATE" integration >/dev/null 2>&1 || { echo "regra coberta pelo teste do router (via alias) foi acusada" >&2; exit 1; }
printf '%s\n' 'import { db } from "../db"' 'export const outra = () => db' > src/dominio/outra.ts
if "$GATE" integration >/dev/null 2>&1; then
  echo "módulo fora das pastas que importa o banco não foi cobrado" >&2
  exit 1
fi
rm src/dominio/outra.ts
mkdir -p src/a/utils src/b/utils
printf '%s\n' 'import { db } from "../../db"' 'export const f = () => db' > src/a/utils/format.ts
cp src/a/utils/format.ts src/b/utils/format.ts
printf '%s\n' 'import { f } from "./format"' 'const mem = ":memory:"' > src/a/utils/format.test.ts
if "$GATE" integration >/dev/null 2>&1; then
  echo "teste de a/utils/format cobriu o homônimo b/utils/format" >&2
  exit 1
fi
rm -r src/a src/b
printf '%s\n' 'vi.mock("~app/dominio/regra")' 'const { router } = await import("~app/api/router")' 'const mem = ":memory:"' > src/api/router.test.ts
if "$GATE" integration >/dev/null 2>&1; then
  echo "módulo mockado no teste de integração contou como coberto" >&2
  exit 1
fi

# mutação: Stryker falso escreve o relatório; mutante vivo em linha alterada é vermelho
mkdir -p "$TMP/mrepo" && cd "$TMP/mrepo"
git init -b main >/dev/null
git config user.email t@example.com
git config user.name t
dd_toml mrepo
printf '%s\n' node_modules reports > .gitignore
mkdir -p src node_modules/.bin
printf '%s\n' 'export const a = 1' 'export const b = 2' 'export const c = 3' > src/calc.ts
git add -A && git commit -qm base >/dev/null
git update-ref refs/remotes/origin/main HEAD
printf '%s\n' 'export const a = 1' 'export const b = (x: number) => x > 2' 'export const c = 3' > src/calc.ts
git add -A && git commit -qm muda >/dev/null
cat > node_modules/.bin/stryker.js <<'JS'
const fs = require("fs"); const a = process.argv; const f = a[a.indexOf("--mutate") + 1].split(",")[0]
fs.mkdirSync("reports/mutation", { recursive: true })
const m = { status: process.env.FAKE_STATUS, mutatorName: "EqualityOperator", location: { start: { line: +process.env.FAKE_LINE } } }
fs.writeFileSync("reports/mutation/mutation.json", JSON.stringify({ files: { [f]: { mutants: [m] } } }))
JS
printf '#!/bin/sh\nexec node "$(dirname "$0")/stryker.js" "$@"\n' > node_modules/.bin/stryker
printf '@node "%%~dp0stryker.js" %%*\r\n' > node_modules/.bin/stryker.cmd
chmod +x node_modules/.bin/stryker
# consentimento é global da máquina: isola num HOME vazio (USERPROFILE no Windows)
mut() { HOME="$WORK/home" USERPROFILE="$WORK/home" FAKE_STATUS=$1 FAKE_LINE=$2 "$PYTHON" "$PY" layers --started 0 2>/dev/null | grep -q "\"mutation\": \"$3\"" || { echo "mutação $1 na linha $2 não deu $3" >&2; exit 1; }; }
mut Survived 2 red
mut NoCoverage 2 red
mut Killed 2 green
mut Ignored 2 green
mut Survived 1 green

# agnóstico, Go: quality em scripts/quality.sh, coverprofile, import de pacote pelo go.mod, sqlmock
newrepo() { mkdir -p "$TMP/$1" && cd "$TMP/$1" && git init -qb main && git config user.email t@example.com && git config user.name t && dd_toml "$1"; }
layer() { "$PYTHON" "$PY" layers --started 0 2>/dev/null | grep -q "\"$1\": \"$2\"" || { echo "$3" >&2; exit 1; }; }
newrepo gorepo
printf 'module example.com/loja\n\ngo 1.22\n' > go.mod
mkdir -p internal/db internal/pedido scripts
printf 'package db\n\nimport "database/sql"\n\ntype Store struct{ DB *sql.DB }\n' > internal/db/db.go
printf 'package pedido\n\nimport "example.com/loja/internal/db"\n\nvar S *db.Store\n\nfunc Total(v int) int {\n\treturn v\n}\n' > internal/pedido/service.go
printf 'package pedido\n\nimport "testing"\n\nfunc TestTotal(t *testing.T) {}\n' > internal/pedido/service_test.go
printf '#!/bin/sh\ntrue\n' > scripts/quality.sh
git add -A && git commit -qm base && git update-ref refs/remotes/origin/main HEAD
"$GATE" preflight 2>&1 | grep -q "ok: quality = sh scripts/quality.sh"
printf 'package pedido\n\nimport "example.com/loja/internal/db"\n\nvar S *db.Store\n\nfunc Total(v int) int {\n\tif v > 100 {\n\t\treturn v * 9 / 10\n\t}\n\treturn v\n}\n' > internal/pedido/service.go
git commit -qam desconto
printf 'mode: set\nexample.com/loja/internal/pedido/service.go:7.24,8.13 1 1\nexample.com/loja/internal/pedido/service.go:8.13,10.3 1 0\nexample.com/loja/internal/pedido/service.go:11.2,11.10 1 1\n' > coverage.out
layer diff_cover red "Go: linha nova com hits 0 no coverprofile não ficou vermelha"
layer integration red "Go: service que importa o pacote do banco passou sem teste de integração"
printf 'package pedido\n\nimport _ "github.com/DATA-DOG/go-txdb"\n' > internal/pedido/service_integration_test.go
printf 'package pedido\n\nfunc mock() { db, m, _ := sqlmock.New(); _ = db; _ = m }\n' > internal/pedido/repo_test.go
git add internal && git commit -qm testes
layer integration green "Go: teste txdb na pasta do pacote não cobriu o service"
layer mocks red "Go: sqlmock não ficou vermelho"
# mutadores falsos no PATH (sh + .cmd), em node como o Stryker falso; consentimento isolado num HOME vazio
FAKE=$WORK/fakebin
mkdir -p "$FAKE"
fake_bin() {
  printf '#!/bin/sh\nexec node "$(dirname "$0")/%s.js" "$@"\n' "$1" > "$FAKE/$1"
  printf '@node "%%~dp0%s.js" %%*\r\n' "$1" > "$FAKE/$1.cmd"
  chmod +x "$FAKE/$1"
}
cat > "$FAKE/gremlins.js" <<'JS'
const fs = require("fs"); const a = process.argv; const o = a[a.indexOf("--output") + 1]
const m = { type: "ARITHMETIC_BASE", status: process.env.FAKE_STATUS, line: +process.env.FAKE_LINE }
fs.writeFileSync(o, JSON.stringify({ go_module: "example.com/loja", files: [{ file_name: "internal/pedido/service.go", mutations: [m] }] }))
JS
fake_bin gremlins
mutf() { PATH="$FAKE:$PATH" HOME="$WORK/home" USERPROFILE="$WORK/home" FAKE_STATUS=$1 FAKE_LINE=$2 "$PYTHON" "$PY" layers --started 0 2>/dev/null | grep -q "\"mutation\": \"$3\"" || { echo "mutação $1 linha $2 não deu $3 ($4)" >&2; exit 1; }; }
mutf LIVED 9 red gremlins
case "$(uname -s)" in
  # gremlins <= 0.6.0 no Windows marca tudo NOT COVERED: a skill pula em vez de reprovar
  MINGW*|MSYS*|CYGWIN*) mutf "NOT COVERED" 9 skip "gremlins no Windows" ;;
  *) mutf "NOT COVERED" 9 red gremlins ;;
esac
mutf KILLED 9 green gremlins
mutf LIVED 3 green "gremlins fora do diff"

# espelho local do CI: ci:local fora do quality avisa, inclusive com quality no toml; chamada direta ou por variante não
newrepo mirror
mkdir -p scripts && printf 'process.exit(0)\n' > scripts/ci-local.mjs
printf '{"scripts":{"quality":"true","ci:local":"node scripts/ci-local.mjs","ci":"npm ci"}}\n' > package.json
git add -A && git commit -qm base
"$GATE" preflight 2>&1 | grep -q "espelho local do CI fora do quality: ci:local" || { echo "preflight não avisou do ci:local fora do quality" >&2; exit 1; }
! "$GATE" preflight 2>&1 | grep -q "fora do quality: ci " || { echo "preflight tratou 'npm ci' como espelho do CI" >&2; exit 1; }
! "$GATE" preflight 2>&1 | grep -q "fora do quality: scripts/ci-local.mjs" || { echo "preflight duplicou o arquivo já chamado pelo script" >&2; exit 1; }
"$GATE" discover --json | "$PYTHON" -c 'import json,sys; g=json.load(sys.stdin)["gaps"]; assert any("ci:local" in x for x in g), g'
printf '{"scripts":{"quality":"npm run ci:local","ci:local":"node scripts/ci-local.mjs"}}\n' > package.json
! "$GATE" preflight 2>&1 | grep -q "espelho local do CI" || { echo "preflight avisou com quality chamando o ci:local" >&2; exit 1; }
printf '{"scripts":{"quality":"pnpm ci:local:fast","ci:local":"node scripts/ci-local.mjs","ci:local:fast":"node scripts/ci-local.mjs --skip-build"}}\n' > package.json
! "$GATE" preflight 2>&1 | grep -q "espelho local do CI" || { echo "preflight avisou com variante que roda o mesmo arquivo" >&2; exit 1; }
printf '{"scripts":{"quality":"true","ci:local":"node scripts/ci-local.mjs"}}\n' > package.json
printf '[gate]\nquality = "npm run quality"\n' >> .doctor-deploy.toml
"$GATE" preflight 2>&1 | grep -q "espelho local do CI fora do quality: ci:local" || { echo "quality no toml calou o aviso do espelho" >&2; exit 1; }
dd_toml mirror && printf '[gate]\nquality = "node scripts/ci-local.mjs"\n' >> .doctor-deploy.toml
! "$GATE" preflight 2>&1 | grep -q "espelho local do CI" || { echo "avisou com o toml chamando o espelho" >&2; exit 1; }
git checkout -q -- package.json .doctor-deploy.toml

# quality do toml roda por shell: "a && b" com b falhando é vermelho, não verde com "&&" virando argumento
newrepo shrepo
printf '[gate]\nquality = "true && false"\n' >> .doctor-deploy.toml
git add -A && git commit -qm base
if "$GATE" prepare >/dev/null 2>&1; then echo "quality 'true && false' no toml gravou recibo verde" >&2; exit 1; fi

# protocolo de skip: linha do quality em $DOCTOR_DEPLOY_SKIP_FILE vira quality:<nome> no recibo; valor herdado não vale
newrepo skiprepo
mkdir -p scripts .github/workflows
printf '#!/bin/sh\necho "docker: sem Docker" >> "$DOCTOR_DEPLOY_SKIP_FILE"\necho "# comentário" >> "$DOCTOR_DEPLOY_SKIP_FILE"\n' > scripts/quality.sh
printf 'jobs:\n  t:\n    steps:\n      - run: sh scripts/quality.sh\n' > .github/workflows/ci.yml
git add -A && git commit -qm base && git update-ref refs/remotes/origin/main HEAD
"$GATE" prepare >/dev/null 2>&1 || { echo "prepare do skiprepo não ficou verde (job legado intocado deveria ser só aviso)" >&2; exit 1; }
"$PYTHON" -c 'import json,sys; s=json.load(open(sys.argv[1],encoding="utf-8"))["skipped"]; assert "quality:docker" in s and not any("coment" in x for x in s), s' "$(git rev-parse --git-dir)/doctor-deploy/receipt.json"
printf 'intruso\n' > "$WORK/herdado"
DOCTOR_DEPLOY_SKIP_FILE="$WORK/herdado" "$GATE" ci --no-quality --json 2>/dev/null | "$PYTHON" -c 'import json,sys; s=json.load(sys.stdin)["skipped"]; assert not any(x.startswith("quality:") for x in s), s'

# revisão por job do CI: hash exato no [ci.jobs]; mudança sem ci-ack é vermelha, com dica; comentário não conta
cijob() { PYTHONUTF8=1 "$PYTHON" "$PY" layers --started 0 2>/dev/null | PYTHONUTF8=1 "$PYTHON" -c 'import json,sys; print(json.dumps(json.load(sys.stdin), ensure_ascii=False))'; }
"$GATE" ci-ack ci.yml/t 2>/dev/null && git commit -qam "ci-ack t" && git update-ref refs/remotes/origin/main HEAD
grep -q '^"ci.yml/t" = "[0-9a-f]\{12\}"' .doctor-deploy.toml || { echo "ci-ack não gravou o hash do job" >&2; cat .doctor-deploy.toml >&2; exit 1; }
printf '      - run: shellcheck infra/*.sh\n' >> .github/workflows/ci.yml && git commit -qam "ci: shellcheck"
cijob | grep -q '"ci": "red"' || { echo "job alterado sem ci-ack não ficou vermelho" >&2; exit 1; }
cijob | grep -q '`shellcheck` não aparece no quality' || { echo "vermelho do job sem a dica da ferramenta" >&2; cijob >&2; exit 1; }
cijob | grep -q 'scripts/quality.sh' || { echo "vermelho do job sem dizer onde editar o quality" >&2; exit 1; }
printf 'shellcheck infra/*.sh || true\n' >> scripts/quality.sh && "$GATE" ci-ack ci.yml/t 2>/dev/null && git commit -qam "quality + ci-ack"
cijob | grep -q '"ci": "green"' || { echo "job revisado com ci-ack continuou vermelho" >&2; cijob >&2; exit 1; }
git update-ref refs/remotes/origin/main HEAD
printf '# só comentário\n' >> .github/workflows/ci.yml && git commit -qam "ci: comentário"
cijob | grep -q '"ci": "green"' || { echo "comentário no workflow deixou o job vermelho" >&2; exit 1; }
printf '  novo:\n    steps:\n      - uses: golangci/golangci-lint-action@v6\n' >> .github/workflows/ci.yml && git commit -qam "ci: job novo"
cijob | grep -q 'job ci.yml/novo novo sem declaração' || { echo "job novo sem declaração não ficou vermelho" >&2; cijob >&2; exit 1; }
cijob | grep -q 'action nova `golangci/golangci-lint-action@v6`' || { echo "action nova não apareceu na dica" >&2; exit 1; }
"$GATE" ci-ack --exclude ci.yml/novo "lint só no CI" 2>/dev/null && git commit -qam "exclui novo"
cijob | grep -q '"ci": "green"' || { echo "job excluído com motivo continuou vermelho" >&2; cijob >&2; exit 1; }
grep -q '"ci.yml/novo" = "excluído@[0-9a-f]\{12\}: lint só no CI"' .doctor-deploy.toml || { echo "exclusão sem motivo ou sem hash no toml" >&2; cat .doctor-deploy.toml >&2; exit 1; }
git update-ref refs/remotes/origin/main HEAD
mkdir -p .github/actions/lint && printf 'runs:\n  using: composite\n  steps:\n    - run: eslint .\n      shell: bash\n' > .github/actions/lint/action.yml
# a action entra no fim do arquivo, ou seja, no job `novo` (excluído): a mudança nela tem de chegar ao job
printf '      - uses: ./.github/actions/lint\n' >> .github/workflows/ci.yml
git add -A && git commit -qm "ci: action local" && git update-ref refs/remotes/origin/main HEAD
printf '    - run: shellcheck x.sh\n      shell: bash\n' >> .github/actions/lint/action.yml && git add -A && git commit -qm "action local muda"
cijob | grep -q 'job ci.yml/novo mudou desde a exclusão (lint só no CI)' && cijob | grep -q '"ci": "red"' || { echo "mudança na composite action local não deixou vermelho o job excluído que a usa" >&2; cijob >&2; exit 1; }
"$GATE" discover --json | "$PYTHON" -c 'import json,sys; g=json.load(sys.stdin)["gaps"]; assert any("ci.yml/novo" in x for x in g), g' || { echo "discover omitiu job excluído que mudou" >&2; exit 1; }
git reset -q --hard HEAD~1
if "$GATE" ci-ack nao/existe >/dev/null 2>&1; then echo "ci-ack aceitou job inexistente" >&2; exit 1; fi
printf '[ci.jobs]\n"ci.yml/t" = "qualquer"\n' > "$WORK/bad.toml" && cat .doctor-deploy.toml > "$WORK/ok.toml"
sed '/^\[ci.jobs\]/,$d' "$WORK/ok.toml" > .doctor-deploy.toml && cat "$WORK/bad.toml" >> .doctor-deploy.toml
if "$GATE" preflight >/dev/null 2>&1; then echo "preflight aceitou [ci.jobs] com valor inválido" >&2; exit 1; fi
cp "$WORK/ok.toml" .doctor-deploy.toml

# passo removido do quality: aviso com o passo
printf '#!/bin/sh\necho "docker: sem Docker" >> "$DOCTOR_DEPLOY_SKIP_FILE"\n' > scripts/quality.sh && git commit -qam "quality encolhe"
cijob | grep -q 'quality: passo removido de scripts/quality.sh: `shellcheck infra/\*.sh || true`' || { echo "passo removido do quality não avisou" >&2; cijob >&2; exit 1; }

# extração de jobs: GitLab (extends em cadeia, âncora, include local, contexto global), CircleCI (commands, orbs),
# GitHub (env do topo, âncora, flow, comentário inline, reutilizável só workflow_call), dica de script por interpretador
"$PYTHON" - "$SKILL" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import layers as L
def H(files):
    return {k: L.job_hash(v) for k, v in L.ci_jobs(sorted(files), files.get).items()}
def changed(a, b):
    ha, hb = H(a), H(b)
    return sorted(k for k in set(ha) | set(hb) if ha.get(k) != hb.get(k))
def edit(files, path, old, new):
    assert old in files[path], old
    return {**files, path: files[path].replace(old, new)}
GH, GL, CC = ".github/workflows/ci.yml", ".gitlab-ci.yml", ".circleci/config.yml"
gl = {GL: "include:\n  - local: ci/test.yml\nvariables:\n  A: '1'\n.base: &b\n  image: node\n.tpl:\n  extends: .base2\n"
          ".base2:\n  script:\n    - npm test\nlint:\n  <<: *b\n  script:\n    - npm run lint\nunit:\n  extends: .tpl\n",
      "ci/test.yml": "e2e:\n  script:\n    - npm run e2e\n"}
assert sorted(H(gl)) == ["gitlab-ci/e2e", "gitlab-ci/lint", "gitlab-ci/unit"], H(gl)
assert changed(gl, edit(gl, GL, "- npm test", "- npm test --ci")) == ["gitlab-ci/unit"], "extends em cadeia"
assert changed(gl, edit(gl, GL, "image: node", "image: node:22")) == ["gitlab-ci/lint"], "âncora <<: *b"
assert changed(gl, edit(gl, "ci/test.yml", "npm run e2e", "npm run e2e:ci")) == ["gitlab-ci/e2e"], "include local"
assert len(changed(gl, edit(gl, GL, "A: '1'", "A: '2'"))) == 3, "variables global"
cc = {CC: "version: 2.1\norbs:\n  node: circleci/node@5\ncommands:\n  check:\n    steps:\n      - run: npm test\n"
          "jobs:\n  test:\n    steps:\n      - check\n  build:\n    steps:\n      - run: npm run build\n"}
assert sorted(H(cc)) == ["circleci/build", "circleci/test"], H(cc)
assert changed(cc, edit(cc, CC, "- run: npm test", "- run: npm test --ci")) == ["circleci/test"], "command citado"
assert changed(cc, edit(cc, CC, "node@5", "node@6")) == ["circleci/build", "circleci/test"], "orbs"
gh = {GH: "env:\n  CI: '1'\njobs:\n  t: &t\n    steps:\n      - run: tsc  # tipos\n  f: {runs-on: x, steps: [{run: a}]}\n",
      ".github/workflows/r.yml": "on:\n  workflow_call:\njobs:\n  r:\n    steps:\n      - run: x\n",
      ".github/workflows/both.yml": "on: [push, workflow_call]\njobs:\n  b:\n    steps:\n      - run: y\n"}
assert sorted(H(gh)) == ["both.yml/b", "ci.yml/f", "ci.yml/t"], H(gh)
assert changed(gh, edit(gh, GH, "CI: '1'", "CI: '2'")) == ["ci.yml/f", "ci.yml/t"], "env do topo"
assert changed(gh, edit(gh, GH, "# tipos", "# outro")) == [], "comentário inline"
assert changed(gh, edit(gh, GH, "run: a}", "run: b}")) == ["ci.yml/f"], "flow"
assert L._strip_yaml_comment("echo 'a # b' # c") == "echo 'a # b' "
assert L._step_tool("bash ./scripts/x.sh --fast") == "scripts/x.sh" and L._step_tool("python -m pytest") == "pytest"
assert L.SETUP_ACTION.match("actions/checkout@v4") and not L.SETUP_ACTION.match("golangci/golangci-lint-action@v6")
# terceira revisão: aspa depois de `=`, subpasta de workflows, `spec:` e include de outro projeto no GitLab, flag com valor
assert L._strip_yaml_comment("git log --format='%H # %s' # c") == "git log --format='%H # %s' "
assert L._strip_yaml_comment("echo don't # c") == "echo don't "
assert not L._is_ci_job_file(".github/workflows/sub/x.yml") and L._is_ci_job_file(".github/workflows/x.yaml")
gl2 = {GL: "spec:\n  inputs:\n    env:\n---\ninclude:\n  - project: g/p\n    file:\n      - ci/x.yml\n  - local: ci/test.yml\nlint:\n  script: [x]\n",
       "ci/x.yml": "fantasma:\n  script: [y]\n", "ci/test.yml": "e2e:\n  script: [z]\n"}
assert sorted(H(gl2)) == ["gitlab-ci/e2e", "gitlab-ci/lint"], H(gl2)
for cmd, tool in [("pnpm -C web lint", "lint"), ("npm -w api run test", "test"), ("yarn workspace web lint", "lint"),
                  ("make -j 4 lint", "lint"), ("pnpm --filter=x lint", "lint"), ("pnpm --filter x lint", "lint"), ("bash -c 'x'", "bash")]:
    assert L._step_tool(cmd) == tool, (cmd, L._step_tool(cmd))
PY

# revisão por job, segunda leva: mudança fora do diff vira skip no recibo, --all recusa com dica, comentário fica,
# rename sugere ci-ack, prepare imprime avisos legíveis, runner .mjs não vira "passo removido"
newrepo jobrepo
mkdir -p scripts .github/workflows
printf 'echo tsc\n' > scripts/quality.sh
printf 'jobs:\n  t:\n    steps:\n      - run: tsc\n' > .github/workflows/ci.yml
"$GATE" ci-ack ci.yml/t 2>/dev/null
git add -A && git commit -qm base && git update-ref refs/remotes/origin/main HEAD
printf '      - run: shellcheck x.sh\n' >> .github/workflows/ci.yml && git commit -qam "ci pela UI" && git update-ref refs/remotes/origin/main HEAD
printf 'x\n' > nota.txt && git add -A && git commit -qm "meu diff"
layer ci skip "job mudado fora do diff não deixou a camada ci em skip"
"$GATE" prepare >/dev/null 2>&1 || { echo "prepare com drift do CI fora do diff não ficou verde" >&2; exit 1; }
"$PYTHON" -c 'import json,sys; assert "ci" in json.load(open(sys.argv[1],encoding="utf-8"))["skipped"]' "$(git rev-parse --git-dir)/doctor-deploy/receipt.json" || { echo "drift do CI fora do recibo" >&2; exit 1; }
awk '{print} /^\[ci\.jobs\]/{print "# revisado com o time"}' .doctor-deploy.toml > "$WORK/t.toml" && cp "$WORK/t.toml" .doctor-deploy.toml
if "$GATE" ci-ack --all >/dev/null 2>&1; then echo "ci-ack --all carimbou job com dica (shellcheck fora do quality)" >&2; exit 1; fi
printf 'echo tsc\nshellcheck x.sh || true\n' > scripts/quality.sh
"$GATE" ci-ack --all 2>/dev/null || { echo "ci-ack --all recusou sem dica" >&2; exit 1; }
grep -q '^# revisado com o time' .doctor-deploy.toml || { echo "ci-ack apagou comentário de [ci.jobs]" >&2; cat .doctor-deploy.toml >&2; exit 1; }
git commit -qam "quality + ack" && git update-ref refs/remotes/origin/main HEAD
git mv .github/workflows/ci.yml .github/workflows/main.yml && git commit -qm "renomeia workflow"
cijob | grep -q 'main.yml/t: mesmo conteúdo de ci.yml/t' || { echo "rename de workflow sem a dica de ci-ack" >&2; cijob >&2; exit 1; }
"$GATE" prepare > "$WORK/prep.out" 2>&1 || true
grep -q '^\[doctor-deploy\] ci: job main.yml/t' "$WORK/prep.out" && ! grep -q '{"layers"' "$WORK/prep.out" || { echo "prepare não imprimiu os avisos legíveis" >&2; cat "$WORK/prep.out" >&2; exit 1; }
"$GATE" ci-ack main.yml/t 2>/dev/null
cijob | grep -q '"ci": "red"' && cijob | grep -q 'mudança sem commit' || { echo "ci-ack sem commit valeu contra os jobs do HEAD" >&2; cijob >&2; exit 1; }
git checkout -q .doctor-deploy.toml
cp .doctor-deploy.toml "$WORK/inl.toml" && sed '/^\[ci\.jobs\]/,$d' "$WORK/inl.toml" > .doctor-deploy.toml && printf '[ci]\njobs = {}\n' >> .doctor-deploy.toml
cp .doctor-deploy.toml "$WORK/inl2.toml"
"$GATE" ci-ack main.yml/t 2>&1 | grep -q 'fora de uma seção \[ci.jobs\]' && cmp -s .doctor-deploy.toml "$WORK/inl2.toml" || { echo "ci-ack com ci.jobs inline não recusou claro ou mexeu no toml" >&2; cat .doctor-deploy.toml >&2; exit 1; }
git checkout -q .doctor-deploy.toml
newrepo mjsrepo
mkdir -p scripts && printf 'const a = 1;\nrun("lint");\n' > scripts/run.mjs && printf '[gate]\nquality = "node scripts/run.mjs"\n' >> .doctor-deploy.toml
git add -A && git commit -qm base && git update-ref refs/remotes/origin/main HEAD
printf 'run("lint");\n' > scripts/run.mjs && git commit -qam "refatora runner"
! cijob | grep -q 'passo removido' || { echo "refatoração do runner .mjs virou passo removido" >&2; exit 1; }

# scaffold-quality: instalação travada e sugestão ativas, CI comentado por job, job com segredo fora, sem duplicar, sem sobrescrever, recusa com quality
newrepo scafrepo
mkdir -p .github/workflows
printf '{"scripts":{"lint":"eslint .","typecheck":"tsc --noEmit","test:coverage":"vitest run --coverage"}}\n' > package.json
: > pnpm-lock.yaml
printf 'jobs:\n  t:\n    steps:\n      - run: pnpm install --frozen-lockfile\n      - run: |\n          if [ -n "$X" ]; then\n            pnpm lint:extra\n          fi\n  d:\n    steps:\n      - run: pnpm deploy --token ${{ secrets.T }}\n' > .github/workflows/ci.yml
"$GATE" scaffold-quality 2>/dev/null || { echo "scaffold-quality falhou" >&2; exit 1; }
sh -n scripts/quality.sh || { echo "scripts/quality.sh gerado com sintaxe inválida" >&2; exit 1; }
grep -qx 'pnpm install --frozen-lockfile' scripts/quality.sh && grep -qx 'pnpm run lint' scripts/quality.sh && grep -qx 'pnpm run test:coverage' scripts/quality.sh || { echo "scaffold sem linhas ativas esperadas" >&2; cat scripts/quality.sh >&2; exit 1; }
grep -qx '# pnpm lint:extra' scripts/quality.sh || { echo "scaffold não comentou o comando do CI" >&2; cat scripts/quality.sh >&2; exit 1; }
! grep -q '^# if \|^# fi' scripts/quality.sh || { echo "scaffold copiou controle de fluxo do CI" >&2; exit 1; }
grep -q 'job ci.yml/d usa segredo' scripts/quality.sh && ! grep -q '^# pnpm deploy' scripts/quality.sh || { echo "scaffold não separou o job com segredo" >&2; cat scripts/quality.sh >&2; exit 1; }
! grep -q '^# pnpm install --frozen-lockfile' scripts/quality.sh || { echo "scaffold duplicou comando já ativo" >&2; exit 1; }
if "$GATE" scaffold-quality --force >/dev/null 2>&1; then :; else echo "scaffold --force falhou" >&2; exit 1; fi
rm scripts/quality.sh
printf '{"scripts":{"quality":"true"}}\n' > package.json
if "$GATE" scaffold-quality >/dev/null 2>&1; then echo "scaffold gerou com quality existente" >&2; exit 1; fi

# agnóstico, Rails: constantes do Zeitwerk, request spec -> controller -> service, stub do ActiveRecord, SimpleCov
newrepo rbrepo
mkdir -p app/models app/controllers app/services/pagamentos spec/requests spec/services/pagamentos coverage
printf 'class Pedido < ApplicationRecord\nend\n' > app/models/pedido.rb
printf 'class PedidosController < ApplicationController\n  def create\n    Pagamentos::Cobrar.new(Pedido.create!).call\n  end\nend\n' > app/controllers/pedidos_controller.rb
printf 'module Pagamentos\n  class Cobrar\n    def call\n      true\n    end\n  end\nend\n' > app/services/pagamentos/cobrar.rb
git add -A && git commit -qm base && git update-ref refs/remotes/origin/main HEAD
printf 'module Pagamentos\n  class Cobrar\n    def call\n      @pedido.update!(pago: true)\n    end\n  end\nend\n' > app/services/pagamentos/cobrar.rb
git commit -qam cobranca
layer integration red "Rails: service tocado sem spec com banco real passou"
printf 'require "rails_helper"\n\nRSpec.describe "Pedidos", type: :request do\n  it { post "/pedidos" }\nend\n' > spec/requests/pedidos_spec.rb
git add spec && git commit -qm request
layer integration green "Rails: request spec não cobriu o service pelo controller"
printf 'require "spec_helper"\n\nRSpec.describe Pagamentos::Cobrar do\n  it { allow(Pedido).to receive(:find) }\nend\n' > spec/services/pagamentos/cobrar_spec.rb
git add spec && git commit -qm stub
layer mocks red "Rails: stub de Pedido.find não ficou vermelho"
# caminho absoluto nativo, como o SimpleCov grava (C:/... no Windows)
R=$(git rev-parse --show-toplevel)
printf '{"RSpec":{"coverage":{"%s/app/services/pagamentos/cobrar.rb":{"lines":[1,1,1,0,null,null,null]}}}}' "$R" > coverage/.resultset.json
layer diff_cover red "Rails: linha nova com 0 no SimpleCov não ficou vermelha"
printf '{"RSpec":{"coverage":{"%s/app/services/pagamentos/cobrar.rb":{"lines":[1,1,1,1,null,null,null],"branches":{"[:if, 0, 4, 6, 4, 30]":{"[:then, 1, 4, 6, 4, 20]":0}}}}}}' "$R" > coverage/.resultset.json
layer diff_cover red "Rails: branch não exercitada no SimpleCov não ficou vermelha"
# duas execuções no resultset (merge do SimpleCov): o branch coberto em qualquer uma conta como coberto
printf '{"A":{"coverage":{"%s/app/services/pagamentos/cobrar.rb":{"lines":[1,1,1,1,null,null,null],"branches":{"[:if, 0, 4, 6, 4, 30]":{"[:then, 1, 4, 6, 4, 20]":0}}}}},"B":{"coverage":{"%s/app/services/pagamentos/cobrar.rb":{"lines":[1,1,1,1,null,null,null],"branches":{"[:if, 0, 4, 6, 4, 30]":{"[:then, 1, 4, 6, 4, 20]":3}}}}}}' "$R" "$R" > coverage/.resultset.json
layer diff_cover green "Rails: branch coberto numa das execuções do resultset ficou vermelho"
# mutant falso via `bundle exec mutant run --since`: imprime a linha "evil:" de mutante vivo
printf 'GEM\n  specs:\n    mutant (0.17.1)\n' > Gemfile.lock
printf 'usage: opensource\nintegration:\n  name: minitest\n' > .mutant.yml
git add -A && git commit -qm mutant
cat > "$FAKE/bundle.js" <<'JS'
if (process.env.FAKE_STATUS === "evil") {
  console.log(`evil:Pagamentos::Cobrar#call:${process.cwd()}/app/services/pagamentos/cobrar.rb:3:3f2a1`)
  process.exit(1)
}
JS
fake_bin bundle
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) mutf evil 0 skip "mutant no Windows (sem fork)" ;;
  *) mutf evil 0 red mutant; mutf killed 0 green mutant
     PATH="$FAKE:$PATH" HOME="$WORK/home" USERPROFILE="$WORK/home" FAKE_STATUS=evil "$PYTHON" "$PY" layers --started 0 2>/dev/null \
       | grep -q "cobrar.rb:3 Pagamentos::Cobrar#call" || { echo "aviso do mutant sem o subject completo" >&2; exit 1; } ;;
esac

# hook de projeto que delega (scripts/pre-push.sh)
mkdir -p "$TMP/hrepo" && cd "$TMP/hrepo"
git init -b main >/dev/null
git config user.email t@example.com
git config user.name t
dd_toml hrepo
mkdir -p scripts
printf '#!/bin/sh\n# delega a doctor-deploy/pre-push.sh\necho via-projeto >&2\nexec "%s"\n' "$SKILL/pre-push.sh" > scripts/pre-push.sh
chmod +x scripts/pre-push.sh
git add .doctor-deploy.toml scripts && git commit -m a >/dev/null
HHOOK=$(pwd)/.git/hooks/pre-push
mkdir -p .git/hooks
printf '#!/bin/sh\nexec "%s"\n' "$SKILL/pre-push.sh" > "$HHOOK"
"$GATE" preflight 2>&1 | grep -q "pula o scripts/pre-push.sh"
rm "$HHOOK"
"$GATE" install-hook 2>/dev/null
grep -q 'scripts/pre-push.sh' "$HHOOK"
"$GATE" preflight 2>&1 | grep -q "ok: hook pre-push -> scripts/pre-push.sh"
: | "$HHOOK" 2>&1 | grep -q via-projeto

# core.hooksPath (husky e afins): install-hook e preflight usam a pasta que o git lê
newrepo hprepo
git config core.hooksPath .githooks
printf '#!/bin/sh\ntrue\n' > q.sh && git add q.sh && git commit -qm a
"$GATE" install-hook 2>/dev/null
grep -q "doctor-deploy: shim" .githooks/pre-push || { echo "install-hook ignorou core.hooksPath" >&2; exit 1; }
"$GATE" preflight 2>&1 | grep -q "ok: hook pre-push é o shim" || { echo "preflight ignorou core.hooksPath" >&2; exit 1; }

# hook com dois refs protegidos e quality que lê stdin: o segundo ref ainda passa pelo portão
newrepo sirepo
mkdir -p scripts
printf '%s\n' 'x' > a.txt
printf '#!/bin/sh\ncat >/dev/null\n' > scripts/quality.sh
git add -A && git commit -qm a
OLD=$(git rev-parse HEAD)
printf '%s\n' 'y' > a.txt && git commit -qam b
if printf '%s %s %s %s\n%s %s %s %s\n' \
  refs/heads/main "$(git rev-parse HEAD)" refs/heads/main "$ZERO" \
  refs/heads/rel "$OLD" refs/heads/rel "$ZERO" | PUSH_GATE_BRANCHES=main,rel "$SKILL/pre-push.sh" 2>/dev/null; then
  echo "quality que lê stdin engoliu o segundo ref do push" >&2
  exit 1
fi

# `*` cobra push de qualquer branch; deleção e tag seguem puladas (#47)
newrepo allrepo
mkdir -p scripts
printf '#!/bin/sh\nexit 1\n' > scripts/quality.sh
git add -A && git commit -qm a
H=$(git rev-parse HEAD)
printf 'refs/heads/feat/x %s refs/heads/feat/x %s\n' "$H" "$ZERO" | "$SKILL/pre-push.sh" 2>/dev/null \
  || { echo "pre-push sem * cobrou branch não protegida" >&2; exit 1; }
if printf 'refs/heads/feat/x %s refs/heads/feat/x %s\n' "$H" "$ZERO" | PUSH_GATE_BRANCHES='*' "$SKILL/pre-push.sh" 2>/dev/null; then
  echo "pre-push com * não cobrou o push da branch de PR" >&2; exit 1
fi
if printf 'refs/heads/feat/x %s refs/heads/feat/x %s\n' "$H" "$ZERO" | PUSH_GATE_BRANCHES=' main ,	* ' "$SKILL/pre-push.sh" 2>/dev/null; then
  echo "pre-push não reconheceu * com espaço e tab na lista" >&2; exit 1
fi
printf '(delete) %s refs/heads/feat/x %s\nrefs/tags/v1 %s refs/tags/v1 %s\n' "$ZERO" "$H" "$H" "$ZERO" \
  | PUSH_GATE_BRANCHES='*' "$SKILL/pre-push.sh" 2>/dev/null \
  || { echo "pre-push com * cobrou deleção ou tag" >&2; exit 1; }
printf '[gate]\nprotected_branches = ["*"]\n' >> .doctor-deploy.toml && git commit -qam toml
H=$(git rev-parse HEAD)
if printf 'refs/heads/feat/x %s refs/heads/feat/x %s\n' "$H" "$ZERO" | "$SKILL/pre-push.sh" 2>/dev/null; then
  echo "pre-push ignorou protected_branches = [\"*\"] do .doctor-deploy.toml" >&2; exit 1
fi

# prontidão: preflight e discover listam ferramenta ausente com o comando de instalação; recusa segue listada
newrepo readyrepo
printf '%s\n' '[[package]]' > Cargo.lock
printf '%s\n' '{"name":"r"}' > package.json
git add -A && git commit -qm a
XDG_CONFIG_HOME="$WORK/xdg-ready" "$PYTHON" - "$SKILL" <<'PY'
import contextlib, io, shutil, sys
sys.path.insert(0, sys.argv[1])
import layers as L
real = shutil.which
L.shutil.which = lambda n, *a, **k: None if n in ("lizard", "cargo-audit", "gremlins") else real(n, *a, **k)
repo = L.root()
cfg = L.repo_config(repo)
m = {t["tool"]: t for t in L.missing_tools(repo, cfg)}
assert m["lizard"]["layer"] == "cc" and "pipx install lizard" in m["lizard"]["install"], m
assert m["cargo-audit"]["layer"] == "audit" and "cargo install cargo-audit" in m["cargo-audit"]["install"], m
assert m["mutation"]["install"] == "", m
assert not any(t["declined"] for t in m.values()), m
L.cmd_consent("lizard", "no")
L.cmd_consent("cargo-audit", "yes")
err = io.StringIO()
with contextlib.redirect_stderr(err):
    L.cmd_preflight()
out = err.getvalue()
assert "cc: lizard ausente [recusado" in out, out
assert "audit: cargo-audit ausente (Cargo.lock); instalar no usuário, só com aprovação: cargo install cargo-audit" in out, out
assert "prontidão: camadas que pulam nesta máquina (ferramenta ausente ou recusada): cc, audit, mutation" in out, out
assert "sem consentimento" not in out, out
d = L.discover_report(repo)
assert [t["tool"] for t in d["missingTools"]] == ["lizard", "cargo-audit", "mutation"], d["missingTools"]
assert not any("lizard" in g for g in d["gaps"]) and any("cargo-audit" in g for g in d["gaps"]), d["gaps"]
try:
    L.cmd_consent("rm", "yes")
    raise AssertionError("consent aceitou ferramenta desconhecida")
except SystemExit:
    pass
PY
# Go: gremlins é ferramenta da máquina (oferece comando); gerenciador do lock só informa, sem comando
newrepo readygo
printf 'module example.com/r\n\ngo 1.22\n' > go.mod
printf '%s\n' '{"lockfileVersion":3}' > package-lock.json
git add -A && git commit -qm a
XDG_CONFIG_HOME="$WORK/xdg-ready-go" "$PYTHON" - "$SKILL" <<'PY'
import contextlib, io, shutil, sys
sys.path.insert(0, sys.argv[1])
import layers as L
real = shutil.which
L.shutil.which = lambda n, *a, **k: None if n in ("gremlins", "npm") else real(n, *a, **k)
repo = L.root()
m = {t["tool"]: t for t in L.missing_tools(repo, L.repo_config(repo))}
assert m["gremlins"]["layer"] == "mutation" and m["gremlins"]["install"].startswith("go install github.com/go-gremlins/"), m
assert m["npm"]["install"] == "", m
assert "mutation" not in m, m
err = io.StringIO()
with contextlib.redirect_stderr(err):
    L.cmd_preflight()
out = err.getvalue()
assert "audit: npm ausente (package-lock.json); dependência do projeto ou da stack, a skill não instala" in out, out
L.cmd_consent("gremlins", "no")
PY
# mutador presente e mutação recusada: diz como reativar, sem chamar o mutador de dependência a instalar
newrepo readymut
mkdir -p node_modules/.bin
printf '%s\n' node_modules > .gitignore
printf '%s\n' '{"name":"m"}' > package.json
printf '#!/bin/sh\n' > node_modules/.bin/stryker && cp node_modules/.bin/stryker node_modules/.bin/stryker.cmd
git add -A && git commit -qm a
XDG_CONFIG_HOME="$WORK/xdg-ready-mut" "$PYTHON" - "$SKILL" <<'PY'
import contextlib, io, sys
sys.path.insert(0, sys.argv[1])
import layers as L
L.cmd_consent("mutation", "no")
err = io.StringIO()
with contextlib.redirect_stderr(err):
    L.cmd_preflight()
out = err.getvalue()
assert "mutation: mutação recusada nesta máquina (mutador presente); gate.sh consent mutation yes reativa" in out, out
assert "dependência do projeto" not in out, out
PY

# added_lines_map em lote (inclusive arquivo com espaço) e audit de uv.lock via pip-audit falso
newrepo batchrepo
mkdir -p src
printf '%s\n' '{"name":"ação","scripts":{"quality":"true"}}' > package.json
printf '%s\n' 'export const a = 1' > "src/arquivo com espaco.ts"
printf '%s\n' 'export const b = 1' > src/b.ts
git add -A && git commit -qm base && git update-ref refs/remotes/origin/main HEAD
printf '%s\n' 'export const a = 1' 'export const a2 = 2' > "src/arquivo com espaco.ts"
printf '%s\n' 'export const b = 1' 'export const b2 = 2' > src/b.ts
printf '%s\n' 'version = 1' > uv.lock
git add -A && git commit -qm altera
"$PYTHON" -c 'import sys; sys.path.insert(0, sys.argv[1]); import layers
m = layers.added_lines_map(layers.base_sha())
assert m["src/arquivo com espaco.ts"] == [2], m
assert m["src/b.ts"] == [2], m' "$SKILL"
cat > "$FAKE/pip-audit.js" <<'JS'
console.error("Found 1 known vulnerability in 1 package"); process.exit(1);
JS
fake_bin pip-audit
( PATH="$FAKE:$PATH" layer audit red "pip-audit com uv.lock não ficou vermelho" )

# base dinâmica via origin/HEAD (branch develop)
newrepo dynrepo
git switch -qc develop
mkdir -p src
printf '%s\n' 'export const a = 1' > src/a.ts
git add src && git commit -qm base
git update-ref refs/remotes/origin/develop HEAD
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/develop
printf '%s\n' 'export const a = 1' 'export const b = 2' > src/a.ts
git commit -qam feat
[ -n "$("$PYTHON" -c 'import sys; sys.path.insert(0, sys.argv[1]); import layers; print(layers.base_sha())' "$SKILL")" ] || { echo "base_sha não detectou origin/HEAD -> origin/develop" >&2; exit 1; }

# .doctor-deploy.toml: obrigatório, inválido falha alto (preflight e pre-push), fallback doctor-deploy.toml, [plugin] root, migração e overrides
newrepo cfgrepo
git switch -qc trunk
mkdir -p src/legacy src/usecases src/infra scripts reports
rm -f .doctor-deploy.toml
if "$GATE" preflight >/dev/null 2>&1; then
  echo "preflight aceitou repo sem .doctor-deploy.toml" >&2; exit 1
fi
"$GATE" preflight 2>&1 | grep -q "obrigatório na raiz" || { echo "preflight sem .doctor-deploy.toml não avisou claro" >&2; exit 1; }
printf '%s\n' '{}' > .doctor-deploy.json
"$GATE" preflight 2>&1 | grep -q "substituído por .doctor-deploy.toml" || { echo ".doctor-deploy.json legado sem erro claro" >&2; exit 1; }
rm .doctor-deploy.json
printf '%s\n' '[' > .doctor-deploy.toml
"$GATE" preflight 2>&1 | grep -q ".doctor-deploy.toml ilegível" || { echo ".doctor-deploy.toml inválido sem erro claro" >&2; exit 1; }
if printf 'refs/heads/feat %s refs/heads/feat %s\n' "$ZERO" "$ZERO" | "$SKILL/pre-push.sh" 2>/dev/null; then
  echo "pre-push deixou passar .doctor-deploy.toml inválido" >&2
  exit 1
fi
printf 'version = 1\n' > .doctor-deploy.toml
"$GATE" preflight 2>&1 | grep -q "obrigatório 'project'" || { echo ".doctor-deploy.toml sem project não falhou" >&2; exit 1; }
# Ambiguidade: .doctor-deploy.toml + doctor-deploy.toml falha alto
dd_toml cfgrepo
printf 'version = 1\nproject = "cfgrepo"\n' > doctor-deploy.toml
"$GATE" preflight 2>&1 | grep -q "uso ambíguo" || { echo "ambiguidade toml não falhou" >&2; exit 1; }
rm .doctor-deploy.toml
# Fallback doctor-deploy.toml (sem ponto) aceito normalmente
"$GATE" preflight >/dev/null 2>&1 || true
"$PYTHON" -c 'import sys; sys.path.insert(0, sys.argv[1]); import layers
d = layers._fallback_toml_loads("""
# comentario
version = 1
project = "demo"
[gate]
protected_branches = ["main", "trunk"]
quality = "sh scripts/custom.sh"
[limits]
size = 5
cc = 20
""")
assert d["project"] == "demo" and d["limits"]["size"] == 5 and d["gate"]["protected_branches"] == ["main", "trunk"], d
try:
    layers._fallback_toml_loads("project = [\"x\"]]\n")
    raise AssertionError("colchete sobrando passou")
except ValueError:
    pass' "$SKILL"
rm doctor-deploy.toml
if "$GATE" init --project >/dev/null 2>&1; then
  echo "init aceitou --project sem valor" >&2; exit 1
fi
if "$GATE" init --opcao-invalida >/dev/null 2>&1; then
  echo "init aceitou opção desconhecida" >&2; exit 1
fi
printf '%s\n' '{"project":123}' > .doctor-deploy.json
if "$GATE" init 2>&1 | grep -qi "traceback"; then
  echo "init deu traceback com project não-string no JSON legado" >&2; exit 1
fi
"$GATE" init 2>&1 | grep -q "project deve ser string não vazia" || { echo "init não validou project não-string no JSON legado" >&2; exit 1; }
rm .doctor-deploy.json
# Migração automática de .doctor-deploy.json via gate.sh init
cat > .doctor-deploy.json <<'JSON'
{
  "baseBranch": "trunk",
  "protectedBranches": ["trunk"],
  "quality": "sh scripts/custom.sh",
  "limits": { "size": 5, "cc": 20 },
  "coverageFiles": ["reports/custom.lcov"],
  "ignorePaths": ["src/legacy/**"],
  "dbModules": ["(^|[/.])datasource$"],
  "realDbPatterns": ["startFakeContainer\\("],
  "integration": { "dataDirs": ["usecases"], "ignore": ["src/usecases/ignorado.ts"] },
  "disableLayers": ["size"]
}
JSON
"$GATE" init --project cfgrepo 2>&1 | grep -q "migrado de .doctor-deploy.json" || { echo "gate.sh init não migrou .doctor-deploy.json" >&2; exit 1; }
rm .doctor-deploy.json
printf '%s\n' 'export const db = {}' > src/infra/datasource.ts
printf '%s\n' 'export const ok = 1' > src/usecases/criar.ts
printf '%s\n' '#!/bin/sh' 'echo custom-q >&2' 'exit 1' > scripts/custom.sh
git add -A && git commit -qm base && git update-ref refs/remotes/origin/trunk HEAD
(cd src/usecases && "$GATE" preflight 2>&1 | grep -q "ok: quality = sh scripts/custom.sh") || { echo "preflight em subpasta ignorou quality do .doctor-deploy.toml" >&2; exit 1; }
if printf 'refs/heads/trunk %s refs/heads/trunk %s\n' "$(git rev-parse HEAD)" "$ZERO" | "$SKILL/pre-push.sh" 2>/dev/null; then
  echo "pre-push não protegeu protected_branches do .doctor-deploy.toml" >&2
  exit 1
fi
# [plugin] root: inválido falha alto; válido reencaminha pre-push.sh e gate.sh
ALT_ROOT="$WORK/alt-plugin"
mkdir -p "$ALT_ROOT"
cp "$SKILL/gate.sh" "$SKILL/layers.py" "$ALT_ROOT"
printf '#!/bin/sh\necho forwarded-to-root >&2\nexit 0\n' > "$ALT_ROOT/pre-push.sh"
chmod +x "$ALT_ROOT/pre-push.sh"
cp .doctor-deploy.toml "$WORK/cfg.bak"
{ cat "$WORK/cfg.bak"; printf '\n[plugin]\nroot = "%s"\n' "$WORK/nao-existe"; } > .doctor-deploy.toml
"$GATE" preflight 2>&1 | grep -q "plugin.root inválido" || { echo "plugin.root inválido não falhou" >&2; exit 1; }
{ cat "$WORK/cfg.bak"; printf '\n[plugin]\nroot = "%s"\n' "$ALT_ROOT"; } > .doctor-deploy.toml
printf 'refs/heads/feat %s refs/heads/feat %s\n' "$ZERO" "$ZERO" | "$SKILL/pre-push.sh" 2>&1 | grep -q "forwarded-to-root" || { echo "plugin.root não reencaminhou para a raiz do plugin" >&2; exit 1; }
"$GATE" preflight 2>&1 | grep -q "ok: plugin.root ->" || { echo "preflight não confirmou plugin.root" >&2; exit 1; }
{ cat "$WORK/cfg.bak"; printf '\n[plugin]\nroot = "../../alt-plugin"\n'; } > .doctor-deploy.toml
printf 'refs/heads/feat %s refs/heads/feat %s\n' "$ZERO" "$ZERO" | "$SKILL/pre-push.sh" 2>&1 | grep -q "forwarded-to-root" || { echo "plugin.root relativo não reencaminhou para a raiz do plugin" >&2; exit 1; }
mv "$WORK/cfg.bak" .doctor-deploy.toml
printf '%s\n%s\n%s\n%s\n%s\n%s\n' 'export const a1=1' 'export const a2=2' 'export const a3=3' 'export const a4=4' 'export const a5=5' 'export const a6=6' > src/legacy/velho.ts
printf '%s\n' 'export const x = 1' > src/usecases/ignorado.ts
printf '%s\n' 'import { db } from "../infra/datasource"' 'export const run = () => db' > src/usecases/criar.ts
printf '%s\n' 'vi.mock("../infra/datasource")' 'import { run } from "../usecases/criar"' 'startFakeContainer()' > src/usecases/criar.test.ts
mkdir -p reports
printf '%s\n' 'SF:src/usecases/criar.ts' 'DA:1,1' 'DA:2,1' 'end_of_record' > reports/custom.lcov
git add -A && git commit -qm overrides
out=$("$PYTHON" "$PY" layers --started 0)
printf '%s\n' "$out" | grep -q '"diff_cover": "green"' || { echo "coverage_files customizado não foi lido: $out" >&2; exit 1; }
printf '%s\n' "$out" | grep -q '"size": "skip"' || { echo "disable_layers não pulou size: $out" >&2; exit 1; }
printf '%s\n' "$out" | grep -q '"mocks": "green"' || { echo "real_db_patterns não liberou db_modules custom: $out" >&2; exit 1; }
printf '%s\n' "$out" | grep -q '"integration": "green"' || { echo "integration com real_db_patterns/ignore não ficou green: $out" >&2; exit 1; }
# limits.size = 5 sem disable_layers reprova arquivo com 6 linhas fora de ignore_paths
sed 's/"size"//' .doctor-deploy.toml > .dd.tmp && mv .dd.tmp .doctor-deploy.toml
printf '%s\n%s\n%s\n%s\n%s\n%s\n' 'export const a1=1' 'export const a2=2' 'export const a3=3' 'export const a4=4' 'export const a5=5' 'export const a6=6' > src/grande.ts
git add -A && git commit -qm grande
layer size red "limits.size = 5 no .doctor-deploy.toml não reprovou arquivo de 6 linhas"

# discover --json: funciona mesmo sem .doctor-deploy.toml (acusa gap), e lê .doctor-deploy.toml quando existe
newrepo discrepo
rm -f .doctor-deploy.toml
mkdir -p .github/workflows .husky reports
cat > .github/workflows/ci.yml <<'YAML'
jobs:
  test:
    steps:
      - run: bun install --frozen-lockfile
      - run: |
          bun --bun run check
          bun --bun run test:coverage
YAML
printf '%s\n' '{"scripts":{"check":"biome check","typecheck":"tsc --noEmit","test:coverage":"vitest run --coverage"}}' > package.json
: > bun.lock
: > reports/lcov.info
git add -A && git commit -qm base
HOME="$WORK/home" USERPROFILE="$WORK/home" "$GATE" discover --json > "$WORK/disc_missing.json"
"$PYTHON" -c 'import json,sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d["config"]["exists"] is False and d["config"]["required"] is True, d["config"]
assert any(".doctor-deploy.toml" in g for g in d["gaps"]), d["gaps"]' "$WORK/disc_missing.json"
cat > .doctor-deploy.toml <<'TOML'
version = 1
project = "discrepo"
[gate]
coverage_files = ["reports/lcov.info"]
TOML
HOME="$WORK/home" USERPROFILE="$WORK/home" "$GATE" discover --json > "$WORK/disc.json"
"$PYTHON" -c 'import json,sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d["stacks"]["js"]["packageManager"] == "bun", d
assert "husky" in d["git"]["hooksManagers"], d
assert d["config"]["exists"] is True and d["config"]["path"] == ".doctor-deploy.toml", d["config"]
assert "reports/lcov.info" in d["coverage"]["artifacts"], d
cmds = d["ci"][0]["commands"]
assert "bun install --frozen-lockfile" in cmds and "bun --bun run test:coverage" in cmds, cmds
assert d["quality"]["configured"] is False, d
assert "bun --bun run check && bun --bun run typecheck && bun --bun run test:coverage" == d["quality"]["suggested"], d
assert "sem entrypoint de quality" in d["gaps"], d["gaps"]' "$WORK/disc.json"
"$GATE" discover | grep -q "stacks: js"

# monorepo: múltiplos coverages (TS + Go em subpastas), tsconfig por subpacote e audit em subpasta
newrepo monorepo
mkdir -p apps/web/src/services apps/web/coverage apps/api/internal/db apps/api/internal/pedido
printf '%s\n' '{"compilerOptions":{"paths":{"@/*":["./src/*"]}}}' > apps/web/tsconfig.json
printf '%s\n' 'export const db = {}' > apps/web/src/db.ts
printf '%s\n' 'export const a = 1' > apps/web/src/services/a.ts
printf 'module example.com/api\n\ngo 1.22\n' > apps/api/go.mod
printf 'package pedido\n\nfunc Total() int { return 1 }\n' > apps/api/internal/pedido/svc.go
git add -A && git commit -qm base && git update-ref refs/remotes/origin/main HEAD

printf '%s\n' 'import { db } from "@/db"' 'export const a = () => db' > apps/web/src/services/a.ts
printf '%s\n' 'import { a } from "@/services/a"' 'const mem = ":memory:"' > apps/web/src/services/a.test.ts
printf 'package pedido\n\nfunc Total() int {\n\treturn 2\n}\n' > apps/api/internal/pedido/svc.go
printf 'package pedido\n\nimport _ "github.com/DATA-DOG/go-txdb"\n' > apps/api/internal/pedido/svc_test.go
printf '%s\n' 'SF:src/services/a.ts' 'DA:1,1' 'DA:2,1' 'end_of_record' > apps/web/coverage/lcov.info
printf 'mode: set\nexample.com/api/internal/pedido/svc.go:3.18,5.2 1 1\n' > apps/api/coverage.out
git add -A && git commit -qm mono
out=$("$PYTHON" "$PY" layers --started 0)
printf '%s\n' "$out" | grep -q '"diff_cover": "green"' || { echo "monorepo: coverages mesclados não ficaram green: $out" >&2; exit 1; }
printf '%s\n' "$out" | grep -q '"integration": "green"' || { echo "monorepo: tsconfig por subpacote não resolveu: $out" >&2; exit 1; }

# audit em subdiretório (apps/web/package-lock.json) roda no cwd do subpacote
printf '%s\n' '{}' > apps/web/package-lock.json
git add apps/web/package-lock.json && git commit -qm lock
cat > "$FAKE/npm.js" <<'JS'
const fs = require("fs");
if (!fs.existsSync("package-lock.json")) { console.error("cwd errado"); process.exit(2); }
console.error("1 high severity vulnerability");
process.exit(1);
JS
fake_bin npm
( PATH="$FAKE:$PATH" layer audit red "audit em subpasta não rodou no cwd do subpacote" )
rm -f "$FAKE/npm" "$FAKE/npm.cmd" "$FAKE/npm.js"

# modo CI (gate.sh ci): aceita árvore com artefato untracked, --base explícito, --no-quality e --json
newrepo cirepo
mkdir -p src coverage
printf '%s\n' 'export const a = 1' > src/a.ts
# O quality gera o lcov, como num projeto real: gravado antes do portão, ele sai da janela de frescor (2 s) em máquina lenta.
cat > package.json <<'JSON'
{"scripts":{"quality":"node -e \"const f=require('fs');f.writeFileSync('coverage/lcov.info',f.readFileSync('lcov.fixture'))\""}}
JSON
git add -A && git commit -qm base && git update-ref refs/remotes/origin/main HEAD
printf '%s\n' 'export const a = 1' 'export const b = 2' > src/a.ts
git add -A && git commit -qm pr
printf '%s\n' 'SF:src/a.ts' 'DA:1,1' 'DA:2,0' 'end_of_record' > coverage/lcov.info
printf '%s\n' 'build artifact' > untracked.log
if "$GATE" ci --base origin/main --no-quality >/dev/null 2>&1; then
  echo "ci não ficou vermelho com hits 0 no lcov" >&2
  exit 1
fi
if "$GATE" ci --base nao-existe --no-quality >/dev/null 2>&1; then
  echo "ci aceitou --base inexistente" >&2
  exit 1
fi
printf '%s\n' 'SF:src/a.ts' 'DA:1,1' 'DA:2,1' 'end_of_record' > lcov.fixture
if ! "$GATE" ci --base origin/main --json > "$WORK/ci.json" 2>"$WORK/ci.err"; then
  cat "$WORK/ci.err" >&2
  exit 1
fi
"$PYTHON" -c 'import json,sys
p = json.load(open(sys.argv[1], encoding="utf-8"))
assert p["layers"]["diff_cover"] == "green", p' "$WORK/ci.json"
# base com barra que só existe no remoto (PR empilhada no checkout do Actions) resolve; base pedida e não resolvida é vermelho
git update-ref refs/remotes/origin/feat/base HEAD~1
"$GATE" ci --base feat/base --no-quality --json 2>/dev/null | "$PYTHON" -c 'import json,sys
p = json.load(sys.stdin)
assert p["base_sha"] and p["layers"]["diff_cover"] == "green", p' || { echo "ci não resolveu base com barra só no remoto (origin/feat/base)" >&2; exit 1; }
if GITHUB_BASE_REF=sumiu/base "$GATE" ci --no-quality 2>"$WORK/ci-nobase.err" >/dev/null; then
  echo "ci passou verde com GITHUB_BASE_REF não resolvida" >&2; exit 1
fi
grep -q "base sumiu/base não resolvida" "$WORK/ci-nobase.err" || { cat "$WORK/ci-nobase.err" >&2; exit 1; }
[ ! -f "$(git rev-parse --git-dir)/doctor-deploy/receipt.json" ] || { echo "ci não deve gravar receipt.json" >&2; exit 1; }

echo "self-check ok"
