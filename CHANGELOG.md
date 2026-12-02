# Changelog

## Não lançado

## 0.0.6 — 2026-12-02

Recibo assinado pelo código do portão, cada instalação com o próprio `gate.sh`, as duas cópias do `SKILL.md` travadas no self-check e reparo sem repetir o portão inteiro (#54, #55).

- Cada `SKILL.md` aponta só para o `gate.sh` da própria instalação (o clone lê o da raiz; os plugins do Claude Code e do Antigravity, o de `skills/doctor-deploy/`) e proíbe usar o de outra instalação da máquina. Antes as duas cópias listavam os caminhos de todas, e um agente do plugin podia rodar o `gate.sh` de um clone mais velho.
- O recibo guarda um hash do `gate.sh` e do `layers.py` que o gravaram, e o `check` recusa recibo de outro código. Antes ele só comparava o formato do recibo (`VERSION`), e um clone antigo e um plugin novo aceitavam o recibo um do outro, mesmo rodando camadas diferentes. Recibos gravados antes desta versão pedem um `prepare` novo.
- Shim do pre-push: quando a pasta gravada na instalação some (cache de uma versão antiga do plugin do Claude Code), o plugin mais novo do Claude Code vem antes do clone e do Antigravity. Antes o push caía no clone.
- `SKILL.md` da raiz ganha `[gate] quality` do `.doctor-deploy.toml` na ordem dos entrypoints de quality, que só a cópia de `skills/doctor-deploy/` tinha; o `SETUP.md` também. O `self-check.sh` agora falha se as duas cópias divergirem fora da linha dos caminhos de instalação e dos links para o `SETUP.md`.
- Reparo: o agente itera no comando estreito do que falhou (teste do arquivo, tipos ou lint do pacote, `gate.sh cc`, `gate.sh integration`) e fecha cada uma das 3 rodadas com um `prepare`, quando o estreito passa; vermelho sem comando estreito vai direto ao `prepare`. Antes, cada rodada de conserto repetia o portão inteiro (até 3× o quality completo).

## 0.0.5 — 2026-12-01

Relatório de prontidão com instalação só por aprovação, portão no CI das PRs e `*` para cobrar o recibo em toda branch (#47).

- Relatório de prontidão: `preflight` lista cada camada que pula nesta máquina por ferramenta ausente (lizard, ferramenta de audit de qualquer lock do repo, mutador), com o comando de instalação no usuário, e o `discover --json` ganha `missingTools`. O `SKILL.md` troca a regra só do lizard por uma geral: o agente mostra o relatório e pergunta ferramenta por ferramenta, e nada é instalado sem um sim explícito. `gate.sh consent` aceita as ferramentas de audit; a recusa fica registrada e o relatório segue listando.
- `*` em `protected_branches` / `PUSH_GATE_BRANCHES` faz o `pre-push` cobrar o recibo no push de qualquer branch, inclusive a da PR (#47). Deleção e tag seguem puladas; sem a skill, o shim bloqueia qualquer ref.
- CI do próprio repo roda as camadas do diff do portão nas PRs (job `gate`, com a action da `main`), não só o self-check (#52).
- `gate.sh ci` com base pedida (`--base` ou `GITHUB_BASE_REF`) que não resolve agora é GATE RED; antes as camadas pulavam e o resultado era verde (#52).
- Base com barra (`feat/x`) que só existe como `origin/feat/x`, caso de PR empilhada no checkout do Actions, agora resolve (#52).
- Action: `install-lizard` falha o passo quando o lizard não instala, em vez de deixar a camada cc em skip calado (#52).
- Relatório de prontidão: mutação recusada com mutador presente diz como reativar, em vez de "dependência do projeto".

## 0.0.4 — 2026-12-01

Controle de divergência entre o CI e o quality: o portão não deixa o quality ficar para trás do CI nem dar verde por cobertura que falta (#46).

- Correção: o portão roda o quality por `sh -c`. Antes, `quality = "a && b"` no toml executava só `a`, com `&&` e `b` como argumentos, e o recibo saía verde. Caminho no comando usa `/`: `\` some no `sh -c`.
- Espelho local do CI: `preflight` e `discover` detectam script `ci`/`ci:local`, alvo `make ci` ou `scripts/ci-local.*` que o `quality` não chama e avisam (gap no `discover --json`, campos `quality.ciMirror` e `quality.ciMirrorOutsideQuality`). Vale também com `quality` declarado no toml, e uma variante que roda o mesmo arquivo (`ci:local:fast`) conta como chamada. Antes, o portão rodava só o `quality` e os gates extras do espelho (infra, merge com a base) ficavam de fora sem aviso.
- Protocolo de skip do quality: o portão exporta `DOCTOR_DEPLOY_SKIP_FILE`. Cada linha `nome: motivo` que o quality grava ali entra no recibo como `quality:<nome>` em `skipped` e sai nos avisos do `prepare` e do `ci`. Passo pulado por falta de ferramenta (Docker, bash) deixa de virar verde calado.
- `prepare` imprime os avisos das camadas em linhas legíveis, como o `ci`, em vez do JSON.
- Camada `ci` (revisão por job): cada job do CI é declarado em `[ci.jobs]` do toml como coberto (hash do bloco revisado) ou `"excluído@<hash>: <motivo>"`, via `gate.sh ci-ack`. Job novo ou alterado no diff sem revisão é vermelho, inclusive job excluído que mudou, com as linhas novas desde a última revisão conhecida, as ferramentas, scripts e actions que o quality não parece rodar e onde editar o quality. O hash inclui `env`/`defaults` do workflow, composite actions e workflows locais (`uses: ./...`, aninhados), âncoras YAML, `extends`, `include: local` e o contexto global do GitLab, `orbs`/`commands`/`executors` do CircleCI, e ignora comentários, inclusive no fim da linha. Workflow só `workflow_call` entra no hash de quem o chama. Job sem revisão em dia que o diff não tocou deixa a camada em skip (fica no recibo); declaração órfã é aviso, e rename com o mesmo conteúdo vira dica de `ci-ack`. `ci-ack` mostra o que carimba, preserva comentários de `[ci.jobs]` e `--all` recusa quando há dica. Jenkinsfile, Azure e Bitbucket deixam a camada em skip. `discover --json` ganha `ciJobs`. A camada lê `[ci.jobs]` do toml no HEAD, como os jobs: `ci-ack` sem commit não vale e gera aviso. Arquivo em subpasta de `.github/workflows/` não é workflow (o GitHub o ignora). `spec:` do GitLab não é job, e a lista `file:` de um `include: project` não é lida como include local.
- Aviso de passo removido do quality (comando no toml, script `quality` ou scripts `.sh` que ele roda; runner `.mjs`/`.py` fica de fora, para refatoração não virar ruído): a direção inversa da divergência. Não reprova.
- `gate.sh scaffold-quality [--force]`: no setup, grava um `scripts/quality.sh` fino com a instalação travada da stack e a sugestão do `discover` ativas, e os comandos do CI comentados para revisão. Recusa sobrescrever arquivo e recusa quando o projeto já tem quality.

## 0.0.3 — 2026-11-24

Compatibilidade nativa com plugins do Antigravity (`agy plugin install`) e marcador obrigatório em TOML:

- Estrutura de plugin Antigravity + fallback na raiz: adicionados `plugin.json` na raiz e `skills/doctor-deploy/{SKILL.md,gate.sh,pre-push.sh}` reencaminhando para a raiz do plugin, permitindo `skills: ["doctor-deploy"]` no `agy plugin install` sem quebrar clones diretos em `~/.agents/skills/doctor-deploy`.
- Shim e `SKILL.md` com fallback para a raiz: suporte tanto a `~/.gemini/config/plugins/doctor-deploy/skills/doctor-deploy` quanto à raiz `~/.gemini/config/plugins/doctor-deploy` (e no cache do Claude Code).
- Manifesto obrigatório `.doctor-deploy.toml` (com fallback `doctor-deploy.toml`, no estilo `.ai-memory.toml`): substitui `.doctor-deploy.json`, valida `project` e chaves antes de `preflight`/`install-hook`/`cc`/`integration`/`prepare`/`ci`/`check`/`pre-push`, adiciona `[plugin] root` para reencaminhar para a raiz do plugin e o comando `gate.sh init` (com migração automática de `.doctor-deploy.json`).

## 0.0.2 — 2026-11-24

Camada agnóstica à stack de CI, autoconfigurável por agente, com suporte a monorepos e execução em CI:

- Portabilidade e desempenho (#38): fallback do plugin Antigravity no shim, `encoding="utf-8"` explícito, suporte a `uv.lock`/`poetry.lock`/`Pipfile.lock` via `pip-audit` e `added_lines_map` em lote.
- Base dinâmica e manifesto opcional `.doctor-deploy.json` (#39): detecção via `origin/HEAD`, `DOCTOR_DEPLOY_BASE` e overrides gerais (`quality`, `baseBranch`, `protectedBranches`, `limits`, `coverageFiles`, `ignorePaths`, `dbModules`, `realDbPatterns`, `integration`, `disableLayers`) com validação fail-closed.
- Descoberta estruturada para agentes (#40): comando `gate.sh discover [--json]` inspecionando Git, CI, stacks, gerenciadores de hook, cobertura e `gaps`.
- Suporte a monorepos e múltiplos subprojetos (#41): cobertura mesclada de subdiretórios com rebase de caminhos, `tsconfig.json`/`go.mod` por subpacote, resolução Python aninhada e `audit` por subdiretório.
- Modo CI e GitHub Action (#42): `gate.sh ci [--base <ref>] [--no-quality] [--json]` e `action.yml` para validação em PRs no GitHub Actions.
- Setup orientado ao CI: o `SETUP.md` manda ler a config de CI e reproduzir cada portão no `quality` (instalação travada, lint em modo checagem, audit), e propor um CI quando não houver.
- Camada `deps` removida: lock fora de sincronia é portão do CI (`npm ci`, `--frozen-lockfile`, `go mod tidy -diff`...), reproduzido no `quality`. Fecha #29.
- `prepare` recusa o recibo se HEAD mudar ou a árvore sujar durante o portão (#27).
- `install-hook` e `preflight` seguem `core.hooksPath` (#28).
- Hook fecha o stdin do quality: o push com vários refs protegidos não perde refs (#36).
- Caminho de pasta oculta no relatório (`.storybook/`) casa com o diff (#30).
- Audit: erro da ferramenta sem achado vira skip, não vermelho (#31).
- UI só em JS/TS (#32); banco real de Django/pytest-django/SQLAlchemy reconhecido (#33); `coverage.xml` lido (#34).
- CC: homônimos e `(anonymous)` valem o maior (#35); timeout do lizard e erro inesperado numa camada dizem a camada (#37).

## 0.0.1 — 2026-11-24

Primeira versão pública.

- Portão com recibo: `prepare` roda o `quality` do projeto uma vez e grava o verde; `check` aceita o commit com o mesmo conteúdo do testado, salvo `*.md` (squash e rebase passam).
- Hook `pre-push` que confere o recibo, protege só as branches de `PUSH_GATE_BRANCHES` e acha a skill no clone ou no plugin do Claude Code.
- Camadas do diff: diff-cover (100% de linhas e branches alteradas), tamanho, CC, mocks, integração com banco real, lock, audit e mutação.
- Agnóstico: JS/TS, Python, Go e Rails (quality, cobertura, grafo de integração, mocks, audit e mutação por linguagem).
- Setup guiado ([SETUP.md](SETUP.md)) com exemplos por stack.
- Self-check multiplataforma no CI (Ubuntu, macOS e Windows); validado ponta a ponta com apps Go e Rails reais antes da release.
