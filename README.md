# ⚽ Pé-Frio — o Letterboxd do futebol brasileiro

Diário pessoal de jogos + rede social + **Índice Pé-Frio** (seu clube vence mais quando você assiste ou quando não assiste?).
Spec completa em [`docs/spec.md`](docs/spec.md).

```
app/        Flutter (Android/iOS): Riverpod, go_router, Dio
backend/    API Node.js + TypeScript (Fastify) e worker; migrations SQL em backend/db/migrations
deploy/     Caddyfile (HTTPS) e script de backup
docker-compose.yml   Postgres 16 + API + worker + Caddy — tudo numa VPS
```

## Diferença em relação à spec: sem Supabase

A spec previa Supabase. Aqui o banco é um **Postgres em Docker na VPS** e o que o Supabase entregava foi substituído:

| Supabase | Aqui |
| --- | --- |
| Auth | **E-mail e senha** (padrão, senha com scrypt) e, opcionalmente, Google/Apple (a API valida o `id_token` via JWKS). Tudo emite um JWT próprio (`/v1/auth/*`) |
| RLS (`auth.uid()`) | Autorização na API (dono edita o seu, bloqueio some nos dois sentidos). **Integridade fica no banco**: triggers impedem registro de jogo futuro, calculam `is_late`, protegem contadores |
| Edge Function + pg_cron | `backend/src/worker.ts` (calendário diário, jogos do dia a cada 15 min, estatísticas a cada 10 min, push a cada 20 s) |
| Storage | Avatares em volume Docker, servidos pelo Caddy em `/uploads` |
| Realtime | Não usado no MVP (o feed é por pull-to-refresh + push) |
| RPC `get_feed` | `GET /v1/feed` (mesma lógica: bloqueados fora, paginação por cursor) |

## Rodar local

```bash
# 1) Postgres
docker run -d --name pefrio-pg -e POSTGRES_PASSWORD=postgres -e POSTGRES_DB=pefrio -p 5432:5432 postgres:16-alpine

# 2) API (aplica as migrations sozinha ao subir)
cd backend && npm ci
JWT_SECRET=$(openssl rand -hex 32) ALLOW_DEV_LOGIN=true npm run dev

# 3) App (emulador Android acessa o host em 10.0.2.2)
cd app && flutter pub get
flutter run --dart-define=DEV_LOGIN=true --dart-define=API_BASE=http://10.0.2.2:3000
```

Sem `FOOTBALL_DATA_TOKEN` não há jogos no banco. Para testar sem token, rode o worker com o token real
(grátis em football-data.org) ou insira dados manualmente.

## Testes

```bash
# backend (apaga e recria o schema do banco informado — o nome PRECISA terminar em _test)
createdb pefrio_test
cd backend && TEST_DATABASE_URL=postgres://postgres:postgres@localhost:5432/pefrio_test npm test

# banco puro (inclui o exemplo da spec: 40% − 59% = −19)
psql -d pefrio_test -v ON_ERROR_STOP=1 -f backend/db/tests/db_test.sql   # depois de aplicar as migrations

# app
cd app && flutter analyze && flutter test
```

## Deploy na VPS

Requisitos: VPS com Docker + Compose, um domínio com DNS A apontando para ela, portas 80/443 abertas.

```bash
git clone <repo> /opt/pe-frio && cd /opt/pe-frio
cp .env.example .env && nano .env          # DOMAIN, POSTGRES_PASSWORD, JWT_SECRET, ADMIN_TOKEN, FOOTBALL_DATA_TOKEN, GOOGLE_CLIENT_IDS...
docker compose up -d --build
docker compose logs -f api worker           # "migrate: banco em dia", "worker no ar"
curl https://$DOMAIN/health
```

- O Postgres **não** expõe porta ao mundo; só a rede interna do compose o enxerga.
- Atualizar: `git pull && docker compose up -d --build` (migrations novas rodam sozinhas, com lock).
- Backup: `./deploy/backup.sh` (pg_dump + avatares); agende no cron. Teste a restauração uma vez.
- Gere segredos com `openssl rand -hex 32`. `ALLOW_DEV_LOGIN` deve ficar `false`.

### Configurações externas que só você pode fazer

0. **E-mail e senha já funciona sem configurar nada, e não precisa de SMTP** (veja "Contas sem SMTP" abaixo).
1. **Google Sign-In** (opcional): crie os OAuth Client IDs (Android, iOS, Web) no Google Cloud; ponha todos em `GOOGLE_CLIENT_IDS` e o do tipo *Web* em `--dart-define=GOOGLE_SERVER_CLIENT_ID=...` no build do app.
2. **Sign in with Apple** (obrigatório na App Store se houver login Google): habilite a capability no Xcode e ponha o bundle id em `APPLE_CLIENT_ID`.
3. **Push (FCM)**: crie o projeto Firebase, baixe `google-services.json` / `GoogleService-Info.plist` para o app, aplique o plugin `google-services` no Gradle e salve a service account em `secrets/firebase.json`. Sem isso o app funciona, só não envia push.
4. **football-data.org**: token gratuito em `FOOTBALL_DATA_TOKEN`.
5. **Política de privacidade** publicada (as lojas exigem) e `--dart-define=PRIVACY_URL=...`.

Build do app apontando para a VPS:

```bash
flutter build appbundle --dart-define=API_BASE=https://api.seudominio.com.br \
  --dart-define=GOOGLE_SERVER_CLIENT_ID=xxxx.apps.googleusercontent.com \
  --dart-define=SHARE_LINK=https://pefrio.app
```

## Palpites e o Índice Pé-Frio

Assistir não basta: você também **palpita** (resultado e, se quiser, o placar) nos jogos, e o app mede o quanto você é pé-frio de dois jeitos:

- **👀 Assistindo** (o índice da spec): aproveitamento do seu time nos jogos que você viu − nos que não viu.
- **🎯 Palpitando**: aproveitamento do seu time nos jogos em que você **palpitou vitória dele** − nos demais jogos (desde o seu primeiro palpite). Se você crava "vai ganhar" e ele perde, o índice cai.
- **Total** = média dos dois componentes (os que já têm amostra; mínimo de 5 jogos de cada lado em cada um). Exemplo testado: palpite −50 e presença +39 ⇒ total −6.
- **Bolão**: placar exato 5 pontos, só o resultado 3, errou 0. Ranking de amigos, do clube e geral.
- Palpite fecha no apito inicial (trava no banco, não só no app). Palpites dos outros e a torcida só aparecem depois do início, para ninguém copiar.

## Contas sem SMTP

Sem servidor de e-mail, tudo é gerenciado de graça pela própria API:

- **Código de recuperação**: ao criar a conta o app mostra um código (`XXXX-XXXX-XXXX-XXXX`, 80 bits, guardado só como hash) que o usuário precisa anotar. "Esqueci a senha" = e-mail + código + nova senha (`POST /auth/recover`); o código usado é trocado por um novo. Em Configurações → Segurança dá para trocar a senha e gerar outro código (todas as outras sessões caem).
- **Anti força bruta**: trava por e-mail (login 10 e recuperação 5 tentativas a cada 15 min) e limite por IP (`AUTH_RATE_LIMIT_PER_MIN`, padrão 20).
- **Você como administrador** (header `x-admin-token`):

```bash
curl -H "x-admin-token: $ADMIN_TOKEN" "https://$DOMAIN/v1/admin/users?q=ana"      # buscar usuários
curl -H "x-admin-token: $ADMIN_TOKEN" "https://$DOMAIN/v1/admin/stats"            # contagens gerais
curl -X POST -H "x-admin-token: $ADMIN_TOKEN" https://$DOMAIN/v1/admin/users/<id>/recovery-code  # usuário perdeu o código: gera outro
curl -X POST -H "x-admin-token: $ADMIN_TOKEN" -H 'content-type: application/json' \
  -d '{"banned":true,"reason":"spam"}' https://$DOMAIN/v1/admin/users/<id>/ban     # suspender/reativar
curl -X DELETE -H "x-admin-token: $ADMIN_TOKEN" https://$DOMAIN/v1/admin/users/<id>  # apagar conta
```

- Limite honesto: o e-mail **não é verificado** (sem SMTP não há como). Quem perde senha *e* código depende de você gerar um código novo.

## Economia da API de futebol (plano grátis, sem placar ao vivo)

O football-data.org grátis dá 10 chamadas/min, mas o app gasta muito menos:

- **Sem polling de placar ao vivo.** O status "ao vivo" é derivado do relógio (`effective_status`: 3 h após o horário do jogo). Registrar "Eu vi" já funciona durante o jogo.
- O worker consulta só o **calendário 1×/dia por campeonato** e busca **resultados apenas quando um jogo começou há ≥ 100 min e ainda está pendente** (a cada 10 min; 20 min se passar de 4 h). Pausa de 15 min em erro 429 e de 5 min nos demais.
- **Orçamento diário** `API_DAILY_BUDGET` (padrão 60), contado na tabela `api_calls`. Na prática: ~1 chamada/dia + 2 a 3 por janela de jogos. Veja o consumo em `GET /v1/admin/api-usage`.
- O tique de 60 s só lê o banco local, não a API.
- Alternativa gratuita testada: o `openfootball` (GitHub) serve o calendário, mas os resultados atrasam (261 de 380 jogos), então fica só como ideia de fallback.

## Escalações e moderação (sem painel)

A spec deixou em aberto de onde vêm as escalações; o plano gratuito do football-data.org não as traz. Implementei a **opção 3** (cadastro manual):

```bash
curl -X POST https://$DOMAIN/v1/admin/matches/123/lineup \
  -H "x-admin-token: $ADMIN_TOKEN" -H 'content-type: application/json' \
  -d '{"home":[{"name":"Memphis Depay","position":"ATA"},{"name":"Técnico X","role":"tecnico"}],
       "away":[{"name":"Lucas Moura","position":"ATA"}]}'
```

Denúncias: `GET /v1/admin/reports`; ocultar com `POST /v1/admin/hide {"target_type":"watch_log","target_id":"<uuid>"}`.
Sem escalação cadastrada, a página do jogo simplesmente não mostra o boletim e o app pula a etapa de nota dos jogadores.

## Decisões e correções em relação à spec

- **Índice**: cada aproveitamento é arredondado *antes* de subtrair, como no exemplo da spec (40 − 59 = −19). Sem isso o mesmo exemplo daria −20.
- **Só jogos de liga** (pontos corridos) entram no índice no MVP; copas/estaduais ficam para a V2 ("por campeonato").
- **Registros tardios (>48 h)**: contam no diário e no índice do perfil, mas ficam **fora da amostra** do ranking (nem "viu" nem "não viu"), para ninguém marcar só as vitórias. O onboarding (importação) é exceção, mas só vale nos 7 primeiros dias da conta.
- **Importações do onboarding não viram posts** no feed (evita 20 posts de uma vez).
- **Silenciar vs. bloquear**: bloquear some nos dois sentidos e desfaz os follows; silenciar só esconde do silenciador.
- **Sugestões de "contatos que já usam o app"**: não implementado (exige envio de contatos hasheados e consentimento LGPD). Hoje sugere torcedores do mesmo clube.
- **Escudos**: o app usa cor + sigla (risco de marca registrada da spec), nunca o escudo oficial.
- Tabelas extras além das 14: `auth_identities` (login social) e `device_tokens` (push).
- Pênaltis: se a API incluir os pênaltis no `fullTime`, o sync desconta (só tempo normal + prorrogação). Irrelevante para pontos corridos.

## API (resumo, prefixo `/v1`, JWT em `Authorization: Bearer`)

`POST /auth/register|login|recover` (e-mail) · `POST /auth/google|apple` · `POST /me/password` · `POST /me/recovery-code` · `GET/PATCH/DELETE /me` · `POST /me/avatar` · `GET /teams` · `GET /matches` · `GET /matches/current` · `GET /matches/next` · `GET /matches/:id` (página do jogo) · `PUT/DELETE /matches/:id/prediction` ·
`PUT /matches/:id/ratings` · `POST /logs` · `POST /logs/import` · `PATCH/DELETE /logs/:id` · `PUT/DELETE /logs/:id/like` · `GET/POST /logs/:id/comments` ·
`GET /feed?tab=following|hot` · `GET /users/:username[/logs|/followers|/following]` · `PUT/DELETE /users/:username/follow` · `GET /suggestions` ·
`GET /rankings/pe-frio?scope=friends|team&metric=total|presenca|palpite` · `GET /rankings/bolao?scope=friends|team|global` · `GET /rankings/players` · `GET /search?q=` · `GET /notifications` · `PUT/DELETE /blocks/:username` · `POST /reports`.
