# Dados de mock (só para ver o app, nunca em produção)

1. Suba a API com `ALLOW_DEV_LOGIN=true` num banco vazio (ela aplica as migrations).
2. `psql $DATABASE_URL -f 1_times_e_jogos.sql`
3. Crie os usuários e o time do coração de cada um (Corinthians = id 1):
   `curl -XPOST :3000/v1/auth/dev -d '{"name":"ana"}'` (idem bia, caio, duda), depois `PATCH /v1/me`
   com `{"favorite_team_id":1,"display_name":"Ana"}` e o token de cada um.
4. `psql $DATABASE_URL -f 2_registros_e_palpites.sql` e depois `3_ajustes.sql`.
5. App web de prévia: `cd app && flutter create --platforms web . && flutter build web --no-web-resources-cdn
   --dart-define=API_BASE=http://localhost:3000 --dart-define=DEV_LOGIN=true`, sirva `build/web` e entre com o login de desenvolvimento "ana".
