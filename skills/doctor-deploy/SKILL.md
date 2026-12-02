---
name: doctor-deploy
description: >-
  Doctor Deploy: portão local de push/merge com recibo. Use no /dd e quando
  o usuário pedir push, merge, squash-merge, publish, deploy, "faz o push",
  "commita e pusha", "mergear", "sobe pra main", "prepara o merge",
  "prepara a PR" ou "deixa pronto pro merge". No preparo roda o portão uma
  vez e grava o verde. No push/merge não repete se o SHA empurrado for o
  testado ou só difere dele em *.md. Não use para commit sem push.
---

# Doctor Deploy

Esta entrada em `skills/doctor-deploy/` reencaminha `gate.sh` e `pre-push.sh` para a raiz do plugin. Todo `gate.sh` deste texto e do [SETUP.md](../../SETUP.md) é o do plugin que carregou esta skill: o `gate.sh` duas pastas acima deste `SKILL.md`, na raiz do plugin (no Claude Code, `"${CLAUDE_PLUGIN_ROOT}/gate.sh"` quando a variável existe no shell; no Antigravity, `"$HOME/.gemini/config/plugins/doctor-deploy/gate.sh"`). Não use o `gate.sh` de outra instalação da máquina (o clone em `~/.agents/skills/doctor-deploy` ou o outro plugin): o recibo guarda a assinatura do código do portão que o gravou, e o `check` de outra instalação ou versão o recusa. Rode de dentro do repo do projeto; no Windows, pelo sh do Git: `"/c/Program Files/Git/bin/sh.exe" "<caminho do gate.sh>" prepare`. Os scripts são POSIX, LF (no Windows rodam no sh do Git for Windows, o mesmo dos hooks) e chamam `python3`, ou `python` quando `python3` não roda (atalho da Microsoft Store), em modo UTF-8. Não copie esta skill para o repo. Não instale ferramenta com `pip install --user` (PEP 668 no Ubuntu).

O portão existe para não subir vermelho. Repetir um verde já gravado é o bug, não rigor. Um recibo válido é o verde.

## Modos

- **Preparo** ("prepara o merge", "prepara a PR", "deixa pronto"): rode o portão, grave o recibo, pare. Não faça push e não crie a PR: "prepara a PR" é deixar o commit pronto para ela. `gh pr create` só quando o usuário pedir a PR.
- **Push/merge** ("faz o push", "mergear", "squash-merge", "sobe pra main"): confira o recibo primeiro. Se for válido, faça a operação e não rode o quality de novo.
- **Push para branch não protegida** (fora de `PUSH_GATE_BRANCHES`, padrão `main,master`): o hook não age, e o agente não roda `check` nem `prepare`. O portão protege a branch principal; na PR, quem cobra é o CI do projeto, quando existe. Se o usuário pedir o preparo, é o modo Preparo. Com `*` na lista, toda branch é protegida e vale o modo Push/merge.
- **Commit sem push:** não dispare esta skill.

## Antes de tudo

0. `gate.sh preflight` — exige `.doctor-deploy.toml` (ou `doctor-deploy.toml`) na raiz do repo e confere entrypoint de quality, hook, base, artefato de cobertura, consentimentos e ferramentas das camadas. Sem `.doctor-deploy.toml` ou sem quality (sem `doctor-deploy.allowNoQuality`) reprova; o resto é aviso, porque no portão vira skip. **Reprovou, ou avisou de hook ou cobertura na primeira vez neste repo: rode `gate.sh discover --json`, crie o `.doctor-deploy.toml` com `gate.sh init` (migra `.doctor-deploy.json` automaticamente se existir), leia [SETUP.md](../../SETUP.md) e monte o setup antes de seguir. Sem entrypoint de quality, `gate.sh scaffold-quality` gera um `scripts/quality.sh` inicial a partir do CI e da stack, para revisar.** O setup termina quando o preflight sai verde e um `quality` real gerou o lcov.
1. `gate.sh install-hook` — só cria o shim se `.git/hooks/pre-push` não existir. Hook de projeto não se sobrescreve.
2. **Prontidão.** O `preflight` lista cada camada que pula nesta máquina por ferramenta ausente (`missingTools` no `discover --json`), com o comando de instalação. Mostre esse relatório ao usuário e pergunte, ferramenta por ferramenta, se deseja instalar. **Nada é instalado sem um sim explícito.** Sim: rode o comando do relatório, que instala no usuário (`pipx`/`uv tool`, `go install`, `gem`, `cargo`; lizard, ferramentas de audit e gremlins) e não no manifesto do projeto, e grave `gate.sh consent <ferramenta> yes`; sem o instalador, diga isso e deixe a camada em skip. Não: `gate.sh consent <ferramenta> no`; o relatório segue listando a ferramenta como recusada, e não pergunte de novo até o usuário pedir. Não atualize ferramenta durante o portão. Item sem comando de instalação (Stryker e mutant, dependências do projeto, [SETUP.md](../../SETUP.md) §4; gerenciador do lock `npm`/`pnpm`/`yarn`/`bun`, da stack): só informe. `gate.sh needs-consent` lista o que ainda não teve resposta; `NEED_CONSENT mutation` aparece quando o projeto já tem mutador (Stryker, gremlins, mutant): pergunte uma vez se a camada roda nesta máquina (`gate.sh consent mutation yes|no`; `no` a desliga aqui).

## Preparo

`gate.sh prepare`

- Tree suja, inclusive untracked, recusa o recibo, antes ou depois do quality (quality que reescreve arquivo ou gera artefato fora do `.gitignore` também). HEAD que muda durante o portão também recusa. Não commite por conta própria.
- Quality é o entrypoint do projeto, nesta ordem: `[gate] quality` do `.doctor-deploy.toml`, `npm`/`pnpm`/`bun`/`yarn run quality` (o lock da raiz escolhe o gerenciador), `make quality` (se o `make` existir), `sh scripts/quality.sh`, `python3 scripts/quality.py`. Sem entrypoint: vermelho. A exceção é explícita e por clone: `git config doctor-deploy.allowNoQuality true`. Com ela, `quality` entra em `skipped` e o `check` só aceita esse recibo enquanto a chave existir.
- Antes de escrever os testes do diff: `gate.sh cc` (CC das funções novas ou alteradas, inclusive o não commitado; acima de 15, quebre a função) e depois `gate.sh integration` (módulos tocados sem teste de integração; escreva os que ele listar). Ordem completa em [SETUP.md](../../SETUP.md) §3.
- Depois do quality, as camadas olham o diff contra `origin/master`, `origin/main`, `master` ou `main`. Sem fetch. Sem base, a camada é skip, não vermelho.
- Verde grava `$(git rev-parse --git-dir)/doctor-deploy/receipt.json` com SHA testado, SHA da base, versão, assinatura do código do portão (hash do `gate.sh` e do `layers.py`) e camadas puladas, inclusive os passos que o próprio quality anotou como pulados (`quality:<nome>`, via `$DOCTOR_DEPLOY_SKIP_FILE`, [SETUP.md](../../SETUP.md) §1). Imprima as puladas. Pare.
- Vermelho `ci: job <id> ...`: o diff criou ou alterou um job do CI sem revisão em `[ci.jobs]`. O portão lista o que entrou no job e o que disso o quality não parece rodar. Proponha ao usuário a mudança exata no quality (o portão diz onde), aplique depois do aceite e rode `gate.sh ci-ack <id>`. Job que precisa de segredo, serviço externo ou deploy: proponha `gate.sh ci-ack --exclude <id> "<motivo>"`. Job excluído que mudou também fica vermelho: reconfira se o motivo ainda vale. `gate.sh ci-ack --all` recusa quando algum job pendente tem dica. Não grave revisão nem exclusão sem o usuário ver o job: o `ci-ack` é a declaração de que o quality cobre o job ([SETUP.md](../../SETUP.md) §0).

## Push / merge

`gate.sh check <sha-que-vai-subir>`

Válido se o recibo está verde, a versão e a assinatura do portão batem com a instalação que checa e o conteúdo do SHA é o testado, salvo `*.md`. Ancestralidade não conta: merge, squash e rebase do commit testado passam; se a base andou, o código alheio aparece no delta e invalida. A mensagem do commit não conta: `docs:` com `.ts` ou `.json` invalida. O risco aceito é um `.md` que a suíte lê (um teste que confere a documentação) passar sem rerodar.

Se o check sair 0, faça o push ou o merge. Não chame quality. O hook faz a mesma leitura e sai 0.

Se sair não-zero, rode `prepare` de novo e só então empurre. O hook, sem recibo, só roda o portão se `HEAD` for o `local_sha` e a tree estiver limpa. Caso contrário bloqueia: não testa a working tree no lugar de outro commit.

Deleção de branch não passa pelo portão e não desliga o portão dos outros refs do mesmo push.

## Camadas do diff

| Camada | Vermelho | Skip barulhento |
|---|---|---|
| Quality | entrypoint falhou | sem entrypoint |
| Diff-cover | linha alterada de fonte presente no artefato fresco (lcov, Cobertura, coverprofile do Go, SimpleCov) com hits 0 ou com branch não exercitada | sem artefato, artefato velho, ou sem base. Arquivo fora do relatório é aviso, não verde silencioso e não vermelho |
| Tamanho | arquivo novo de fonte acima de 400 linhas, ou editado que sai de ≤400 para >400 | teste, gerado, sem base |
| CC | função nova com CC > 15, ou alterada que cruza 15, se `lizard` existir | sem lizard, sem aceite, teste, gerado |
| Mocks | linha adicionada em teste que mocka o módulo de banco (sem banco real no mesmo arquivo) ou o próprio módulo testado; stub de query/persistência do ActiveRecord (`receive(:find)`, `:update!`...); `sqlmock` | sem base. Mock de outro módulo próprio é aviso |
| Integração | service, action, rota, router, controller ou repositório tocado (em Rails, também model e job; em Go, pacote que importa o banco) sem teste que o alcance e use banco real; componente ou hook tocado sem teste que renderize e interaja. "Alcança" segue imports (TS/JS, Python), pacotes do `go.mod` e constantes do Zeitwerk | sem base |
| Audit | high/critical quando o lock mudou e a ferramenta existe (`npm`/`pnpm`/`yarn`/`bun audit`, `govulncheck`, `bundle-audit`, `cargo audit`) | ferramenta ausente, rede, erro da ferramenta sem achado, lock intocado |
| CI | job do CI novo ou alterado no diff sem revisão em `[ci.jobs]` (hash do bloco do job mais `env`/`defaults` do workflow, composite actions locais, âncoras YAML, `extends` e `include: local` do GitLab, `commands` do CircleCI; comentário não conta), inclusive job excluído que mudou | sem base; CI só em Jenkinsfile, Azure ou Bitbucket; job sem revisão em dia que o diff não tocou (fica listado) |
| Mutação | mutante vivo (`Survived`/`NoCoverage`) do Stryker numa linha adicionada de fonte JS/TS. Equivalente sai com `// Stryker disable next-line <Operador>: <motivo>` | sem Stryker em `node_modules`, recusa, sem base, sem relatório, ou timeout de 180s |

No diff a barra é 100% das linhas e branches que o relatório lista: hits 0 ou branch não exercitada é vermelho. Linha que o relatório não lista não é executável comprovada. O piso global é do projeto (`thresholds`), medido no setup, e só sobe.

Lock fora de sincronia com o manifest, lint, tipos e build são portões do CI: o quality os reproduz ([SETUP.md](../../SETUP.md) §0), a skill não os reimplementa.

Tetos 400 e 15 são os padrões da skill. Todo repositório precisa do manifesto obrigatório `.doctor-deploy.toml` (ou `doctor-deploy.toml`) na raiz validando `project` e declarando overrides opcionais (tetos, `[plugin] root` para reencaminhar à raiz do plugin, branch base, comando de `quality`, paths ignorados, camadas desativadas, padrões de banco/integração, revisão dos jobs do CI em `[ci.jobs]` — [SETUP.md](../../SETUP.md)). Não abaixe threshold, não alargue exclude, não apague teste para passar.

## Reparo

Vermelho: no máximo 3 rodadas de conserto, cada uma fechada por um `prepare`. Dentro da rodada, itere no comando estreito do que falhou (o teste do arquivo, os tipos ou o lint do pacote, `gate.sh cc`, `gate.sh integration`), não no portão inteiro; rode o `prepare` quando o estreito passar. Se o estreito não passar em 3 tentativas, pare e diga o motivo. Vermelho sem comando estreito (diff-cover, mutação, mocks, tamanho, audit, `ci: job`): conserte e vá direto ao `prepare`. Antes do `prepare`, apague o que o estreito gerou fora do `.gitignore`, ou ele recusa o recibo pela tree suja. Reparo muda a árvore, o recibo velho morre. Falha pré-existente fora do diff vai em commit separado. Não use `--no-verify` salvo emergência declarada, e só depois das 3 rodadas. Diga o motivo numa linha.

## O que esta skill não cobre

Merge pela UI do GitHub e `gh pr merge` não passam pelo hook. O recibo cobre o agente e o `git push`. Para cobrar as mesmas camadas do diff na PR, use `gate.sh ci [--base <ref>] [--no-quality]` ou a action `rennanbastosc-source/doctor-deploy@main` no workflow de CI. Convenção de PR, spec, schema em produção e prova de deploy ficam no `AGENTS.md` do projeto. Se esse arquivo for mais rígido, ele ganha.

Se o `AGENTS.md` disser que o check de CI é o recibo da PR, não rode `prepare` em PR: o portão seria pago duas vezes. O recibo vale para o push direto na branch principal.

Fora do setup ([SETUP.md](../../SETUP.md)), não edite o repo do projeto por conta da skill.
