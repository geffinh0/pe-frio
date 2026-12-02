# Pé-Frio — Letterboxd do futebol brasileiro

Dec 2, 2026 · @Gefferson

## Visão do produto

Pé-Frio junta duas coisas num app só: o **diário pessoal** de jogos do torcedor e a **rede social** em volta dele. Sozinho, o usuário registra o que assistiu, dá nota e acompanha o próprio Índice Pé-Frio. Com os amigos, ele vê o feed, comenta resenhas, compara notas e disputa quem é mais pé-frio.

As duas partes se alimentam: cada registro no diário vira um post no feed, e o que acontece no feed traz a pessoa de volta para registrar o próximo jogo. O app precisa ser útil mesmo para quem não segue ninguém, e ficar melhor quando os amigos chegam.

**Problema.** O torcedor assiste a dezenas de jogos por ano e não guarda nada disso. Apps de placar mostram o jogo, mas não a relação do torcedor com ele. A discussão sobre quem é pé-frio acontece todo domingo no grupo da família, sem nenhum dado.

**Proposta.** Registrar um jogo em 10 segundos (partida, onde assistiu, nota) e ver isso virar conversa: o registro aparece no feed dos seguidores, que curtem, comentam e comparam notas. A página de cada jogo reúne a nota média da torcida, o boletim dos jogadores e as melhores resenhas. O histórico de cada um vira o Índice Pé-Frio.

**Público.** Torcedor de 16 a 45 anos, ativo em WhatsApp, Instagram e X, que acompanha o próprio clube toda rodada. Começa pelos 20 clubes da Série A e depois abre para Série B, estaduais, Copa do Brasil e Libertadores.

**O gancho.** A frase que faz o app crescer sozinho:

> "Quando você assiste, o Corinthians vence 31% das vezes. Quando você não assiste, 54%. Índice Pé-Frio: −23."

O print disso vai para o grupo, o amigo quer saber o dele, baixa o app e registra os jogos.

**Diferencial.** Letterboxd e apps de diário esportivo gringos não falam a língua do torcedor brasileiro e não têm o pé-frio. Apps de placar brasileiros não têm diário nem perfil social. Grupos de WhatsApp e o X têm a conversa, mas ela se perde e não vira histórico. O Pé-Frio junta as três coisas com tom de zoeira: diário, rede social e estatística pessoal.

## Funcionalidades

O MVP tem as duas metades completas. Do lado pessoal: registro, diário, nota dos jogadores e Índice Pé-Frio. Do lado social: perfil público, seguidores, feed, curtidas, comentários, rankings e notificações. Ficam para depois só os recursos que dependem de muita gente usando ou de muito histórico.

| Funcionalidade | Fase | O que faz |
| --- | --- | --- |
| Conta e onboarding | MVP | Login com Google/Apple, @usuário, foto, bio, clube do coração e importação rápida dos jogos da temporada ("marque os que você viu") |
| Registro de jogo | MVP | Partida, onde assistiu, quanto viu (inteiro, só 1º tempo, só os gols), nota de 0,5 a 5 e resenha de até 500 caracteres |
| Nota dos jogadores | MVP | Depois do registro, nota de 0 a 10 para titulares, reservas que entraram e técnico, com a opção de pular |
| Página do jogo | MVP | Placar, nota média da torcida, boletim dos jogadores, craque e bagre da torcida, resenhas mais curtidas e quais amigos viram |
| Perfil público | MVP | Foto, bio, clube, Índice Pé-Frio, jogos vistos, seguidores, seguindo e as resenhas da pessoa |
| Seguir | MVP | Seguir e deixar de seguir, com sugestões de torcedores do mesmo clube e de contatos que já usam o app |
| Feed | MVP | Registros e resenhas de quem você segue, em ordem de tempo, com aba "Em alta" das resenhas mais curtidas da rodada |
| Curtidas e comentários | MVP | Curtir resenhas e comentar, com respostas em um nível |
| Índice Pé-Frio | MVP | Aproveitamento do time quando você assiste contra quando não assiste, por temporada |
| Ranking de pé-frio | MVP | Quem dá mais azar entre as pessoas que você segue e entre todos os torcedores do clube |
| Card compartilhável | MVP | Imagem para Stories e WhatsApp com o índice, a nota de um jogo ou o boletim, sempre com link para o app |
| Notificações | MVP | Apito final do jogo do seu time, novo seguidor, curtida, comentário e menção |
| Busca | MVP | Encontrar torcedores por @usuário, clubes e jogos |
| Segurança da comunidade | MVP | Bloquear, silenciar, denunciar resenha ou comentário e filtro de palavrões |
| Pé-frio do estádio e por adversário | V2 | Índices separados para jogos no estádio e contra cada rival |
| Retrospectiva do ano | V2 | Em dezembro: jogos vistos, horas, melhor e pior jogo, índice final, no estilo Wrapped |
| Listas | V2 | "Os 10 maiores jogos que vi", "Viradas inesquecíveis" |
| Grupos e ligas de amigos | V2 | Grupo fechado com ranking próprio, conquistas e medalhas |
| Jogos históricos | V3 | Registrar finais e Copas que você viu no passado |
| Mensagens diretas | V3 | Conversa privada entre usuários, que exige moderar mais e por isso fica por último |

## Telas do MVP

São cinco abas na barra inferior: Início, Jogos, Registrar (botão central), Rankings e Perfil. O caminho principal continua sendo abrir o app depois do apito, registrar em 10 segundos e ver o registro aparecer para os amigos.

1. **Onboarding.** Login social, @usuário e foto, clube do coração, "quais jogos desta temporada você viu?" e sugestões de quem seguir. O índice já aparece no primeiro dia.
2. **Início (feed).** No topo, o cartão do jogo do seu time que acabou ou está rolando, com o botão "Eu vi". Abaixo, o feed de quem você segue, com abas "Seguindo" e "Em alta". Quem ainda não segue ninguém vê "Em alta" do seu clube, para a tela nunca ficar vazia.
3. **Jogos.** Rodada atual e anteriores por campeonato. Um toque abre a **página do jogo**: placar, nota média da torcida, boletim dos jogadores, craque e bagre, amigos que viram e resenhas.
4. **Registrar.** Folha que sobe da parte de baixo: onde assistiu, quanto viu, estrelas, resenha opcional e, no passo seguinte, a nota dos jogadores (com "pular"). Ao salvar, oferece o card para compartilhar.
5. **Rankings.** Pé-frio entre quem você segue, pé-frio do clube e jogadores mais bem avaliados pela torcida na rodada.
6. **Perfil.** O seu e o dos outros: foto, bio, clube, Índice Pé-Frio em destaque, números (jogos, seguidores, seguindo), botão seguir e abas Diário e Resenhas.
7. **Resenha com comentários.** Resenha completa, curtidas, comentários e respostas, com menu de denunciar e bloquear.
8. **Notificações e busca.** Lista de atividades (seguidores, curtidas, comentários, menções) e busca por pessoas, clubes e jogos, acessadas pelos ícones no topo do Início.

O card compartilhável é gerado no próprio app: um widget Flutter renderizado em imagem com `RepaintBoundary` e enviado pelo `share_plus`, sem precisar de servidor.

## Arquitetura técnica

Flutter no app e Supabase no backend, a mesma dupla do Vigi. Não há servidor próprio para manter: o banco, o login, os arquivos e as funções agendadas ficam todos no Supabase.

&#91;embedded content: arquitetura · app, Supabase e serviços externos\]

O app nunca chama a API de futebol nem o Firebase direto. Isso protege as chaves, mantém o custo da API fixo e deixa a regra de quem pode ver e editar o quê no RLS do banco.

| Peça | Tecnologia | Papel |
| --- | --- | --- |
| App | Flutter, Riverpod, go\_router, supabase\_flutter, share\_plus, firebase\_messaging | Telas, cache local, geração do card |
| Backend | Supabase (Postgres, Auth, Storage, Realtime, Edge Functions, pg\_cron) | Dados, login, fotos, tempo real, jobs |
| Dados de futebol | football-data.org ou API-Football | Calendário, resultados, escalações |
| Push | Firebase Cloud Messaging | Notificações no Android e iOS |
| Monitoramento | Sentry ou Firebase Crashlytics | Erros do app em produção |

Custo inicial: plano gratuito do Supabase e do Firebase durante o desenvolvimento e o teste fechado. O plano pago do Supabase só entra quando o banco ou o tráfego passar do limite gratuito, perto do lançamento.

## Modelo de dados

São 14 tabelas no Postgres do Supabase, em três grupos: dados de futebol vindos da API, o diário do torcedor e a camada social. O registro (`watch_logs`) é o centro: ele é a linha do diário e, ao mesmo tempo, o post do feed.

| Grupo | Tabela | Colunas principais |
| --- | --- | --- |
| Futebol (API) | `teams` | id, external\_id, name, short\_name, crest\_url, slug |
| Futebol (API) | `competitions` | id, external\_id, name, season, type (liga, copa, estadual) |
| Futebol (API) | `matches` | id, external\_id, competition\_id, home\_team\_id, away\_team\_id, kickoff\_at, status, home\_score, away\_score |
| Futebol (API) | `players` | id, external\_id, name, position, photo\_url, team\_id |
| Futebol (API) | `lineups` | match\_id, player\_id, team\_id, role (titular, reserva, técnico), minutes |
| Diário | `profiles` | id (= auth.users.id), username, display\_name, avatar\_url, bio, favorite\_team\_id, followers\_count, following\_count, logs\_count |
| Diário | `watch_logs` | id, user\_id, match\_id, watched\_where, watched\_how, rating, review, is\_late, likes\_count, comments\_count, created\_at; único por (user\_id, match\_id) |
| Diário | `player_ratings` | user\_id, match\_id, player\_id, score (0 a 10); único por (user\_id, match\_id, player\_id) |
| Social | `follows` | follower\_id, followed\_id, created\_at; chave (follower\_id, followed\_id) |
| Social | `likes` | user\_id, watch\_log\_id, created\_at |
| Social | `comments` | id, watch\_log\_id, user\_id, parent\_id (resposta), body, created\_at |
| Social | `notifications` | id, user\_id, actor\_id, type (follow, like, comment, mention, final\_whistle), watch\_log\_id, read\_at, created\_at |
| Social | `blocks` | blocker\_id, blocked\_id |
| Social | `reports` | id, reporter\_id, target\_type, target\_id, reason, status |

Os contadores (`likes_count`, `followers_count` etc.) são atualizados por triggers no banco, para o feed não precisar contar linhas a cada rolagem. Nota média do jogo e boletim dos jogadores vêm de views materializadas atualizadas a cada 10 minutos em dia de jogo.

O feed é uma função RPC `get_feed(cursor)` que busca os `watch_logs` de quem a pessoa segue, exclui bloqueados e pagina por `created_at`. Isso basta até dezenas de milhares de usuários; só depois vale pensar em feed pré-calculado.

Abaixo, a tabela central como exemplo de RLS:

```sql
create table watch_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references profiles(id) on delete cascade,
  match_id bigint not null references matches(id),
  watched_where text not null check (watched_where in ('stadium','tv','streaming','bar','radio')),
  watched_how text not null default 'full' check (watched_how in ('full','half','highlights')),
  rating numeric(2,1) check (rating between 0.5 and 5),
  review text check (char_length(review) <= 500),
  created_at timestamptz not null default now(),
  unique (user_id, match_id)
);

alter table watch_logs enable row level security;
create policy "le tudo" on watch_logs for select using (true);
create policy "escreve o seu" on watch_logs for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
```

Duas regras contra trapaça: só aceitar registro de jogo com status `live` ou `finished` (não dá para marcar jogo futuro), e marcar como "registro tardio" o que for feito mais de 48 horas depois do apito. Registros tardios contam no diário, mas ficam fora do ranking entre amigos, porque ali alguém poderia marcar só as vitórias. O onboarding é a exceção, já que a importação inicial é toda retroativa.

## Cálculo do Pé-Frio

O índice é a diferença, em pontos percentuais, entre o aproveitamento do time nos jogos que você assistiu e nos que você não assistiu, na mesma temporada.

Aproveitamento usa a conta que o torcedor já conhece: vitória vale 3, empate 1, derrota 0, dividido por 3 × número de jogos.

```latex
\text{Índice} = \frac{P_{\text{viu}}}{3\,J_{\text{viu}}} \times 100 \;-\; \frac{P_{\text{não viu}}}{3\,J_{\text{não viu}}} \times 100
```

**Exemplo.** O time fez 38 jogos. Você viu 16: 5 vitórias, 4 empates, 7 derrotas = 19 pontos de 48 (40%). Nos 22 que não viu: 11 vitórias, 6 empates, 5 derrotas = 39 pontos de 66 (59%). Índice = 40 − 59 = **−19**.

| Índice | Veredito |
| --- | --- |
| −15 ou menos | Pé-frio confirmado |
| −14 a −5 | Suspeito de pé-frio |
| −4 a +4 | Neutro |
| +5 a +14 | Pé-quente em teste |
| +15 ou mais | Pé-quente oficial |

Regras do cálculo:

- Só mostra o veredito com pelo menos 5 jogos vistos e 5 não vistos. Antes disso aparece "Amostra pequena, continue registrando".
- Em jogo decidido nos pênaltis, vale o placar do tempo normal e da prorrogação.
- Registro "só os gols" não conta como assistido; "só 1º tempo" conta.
- Na tela, deixar claro em texto pequeno que é brincadeira: com poucos jogos a diferença é quase sempre sorte. Isso evita reclamação e é honesto.

O cálculo cabe numa view do Postgres, sem servidor extra:

```sql
create view pe_frio as
with games as (
  select m.id, m.competition_id, t.team_id,
         case
           when (t.team_id = m.home_team_id and m.home_score > m.away_score)
             or (t.team_id = m.away_team_id and m.away_score > m.home_score) then 3
           when m.home_score = m.away_score then 1
           else 0
         end as pts
  from matches m
  cross join lateral (values (m.home_team_id), (m.away_team_id)) t(team_id)
  where m.status = 'finished'
)
select p.id as user_id, g.team_id,
  round(100.0 * sum(g.pts) filter (where w.id is not null)
        / nullif(3 * count(*) filter (where w.id is not null), 0)) as aprov_viu,
  round(100.0 * sum(g.pts) filter (where w.id is null)
        / nullif(3 * count(*) filter (where w.id is null), 0)) as aprov_nao_viu,
  count(*) filter (where w.id is not null) as jogos_viu,
  count(*) filter (where w.id is null) as jogos_nao_viu
from profiles p
join games g on g.team_id = p.favorite_team_id
left join watch_logs w
  on w.match_id = g.id and w.user_id = p.id and w.watched_how <> 'highlights'
group by p.id, g.team_id;
```

O app lê a view e calcula o índice (aprov\_viu − aprov\_nao\_viu) e o veredito. Filtrar por temporada é só adicionar a coluna season vinda de competitions.

## Fonte de dados dos jogos

**Decisão: o MVP usa só planos gratuitos.** O football-data.org gratuito fornece calendário e resultados da Série A, que é tudo o que o diário, o feed e o Pé-Frio precisam. A API-Football gratuita (100 requisições/dia) entra como reserva e para testar escalações. Escalação não vem no football-data.org gratuito, então a nota dos jogadores depende da solução escolhida em "Pergunta em aberto", no fim desta seção.

| API | Plano de entrada | O que cobre | Quando usar |
| --- | --- | --- | --- |
| [football-data.org](https://sportsapis.dev/apis/football-data-org) | Grátis: 12 competições, 10 chamadas/min, placar com atraso. 12 EUR/mês libera placar ao vivo; 29 EUR/mês libera escalações | Série A do Brasil está entre as 12 gratuitas | MVP |
| [API-Football](https://www.api-football.com/pricing) | Grátis: 100 requisições/dia; Pro: 7.500/dia (preço não aparece na página) | Todas as competições e endpoints em todos os planos, segundo o site | Quando abrir para Série B, copas e estaduais |
| [Sportmonks](https://www.sportmonks.com/football-api/plans-pricing) | Teste grátis de 14 dias; planos variam pela quantidade de ligas escolhidas | Brasileirão com escalações, eventos e estatísticas detalhadas | V2, se a nota dos jogadores pedir dados mais ricos |

Placar com atraso não atrapalha: o Pé-Frio só precisa do resultado final, e o registro normalmente acontece depois do jogo. A notificação de apito final pode sair alguns minutos depois sem problema.

**Estratégia de cache.** O app nunca chama a API externa direto. Uma Edge Function do Supabase, agendada com pg\_cron, busca os dados e grava em `matches`:

- Uma vez por dia: calendário da temporada inteira (1 chamada por competição).
- Em dia de jogo, a cada 15 minutos entre o primeiro e o último apito: só os jogos do dia.
- O app lê tudo do próprio banco. Com isso, 10 mil usuários gastam o mesmo número de chamadas que 1 usuário.

Guarde sempre o `external_id` de cada clube e jogo. Se trocar de fornecedor, basta uma tabela de equivalência, sem mexer no app.

**Pergunta em aberto: de onde vêm as escalações?**

1. API-Football gratuita, se a temporada atual estiver liberada: cerca de 10 chamadas por rodada, dentro do limite de 100 por dia.
2. Elenco + marcação pela torcida: o app mostra o elenco do clube e quem registra o jogo marca quem jogou; vale o que a maioria marcar.
3. Cadastro manual pelo admin: um painel simples onde você digita as escalações da Série A, cerca de 20 minutos por rodada.
4. Deixar a nota dos jogadores para a V2 e lançar sem ela.

## Monetização, crescimento e riscos

O app é gratuito e cresce pelo card compartilhado. A receita vem depois, com uma assinatura barata e parcerias, quando houver usuários ativos.

**Monetização**

- **Pé-Frio+ (assinatura mensal barata):** índice por campeonato, por local e contra cada adversário, temas do card, retrospectiva completa e sem anúncios.
- **Anúncios leves:** só no diário e no feed, nunca na tela de registro.
- **Parcerias:** bares que exibem jogos, lojas de camisa e influenciadores de clube, com cupom ou destaque.
- **Fora do plano:** nada de apostas ou palpites valendo dinheiro. No Brasil isso exige licença e muda completamente o tipo de empresa.

**Crescimento**

- O card é o motor: todo card leva o nome do app e um link para descobrir o próprio índice.
- Convite com referência: "seu amigo te desafiou a provar que não é pé-frio".
- Perfis do app no Instagram, TikTok e X postando o "pé-frio da rodada" com dados agregados dos usuários.
- Retrospectiva em dezembro, quando todo mundo já está compartilhando a do Spotify.

**Riscos e cuidados**

| Risco | Cuidado |
| --- | --- |
| Escudos e nomes dos clubes são marcas registradas | No MVP, usar cores e sigla em vez do escudo oficial, ou só o escudo que a API fornecer dentro dos termos dela. Não vender produto com marca de clube sem licença |
| LGPD | Coletar só o necessário (e-mail, nome, clube), ter política de privacidade e botão de excluir conta, que as lojas também exigem |
| Usuários menores de idade | Definir idade mínima de 13 anos nos termos e não liberar mensagens privadas no MVP |
| Resenhas ofensivas | Botão de denunciar, filtro de palavrões e possibilidade de ocultar resenhas |
| Custo da API subir | Cache no Supabase e `external_id` permitem trocar de fornecedor |
| Engajamento só em dia de jogo | Notificação após o apito final ("Você viu? Registre agora") e conteúdo entre rodadas |

## Roadmap

Com o MVP completo, a estimativa sobe para cerca de 18 semanas trabalhando meio período. O diário vem primeiro porque o social depende dele; o teste fechado acontece antes de ir para as lojas.

1. **Semanas 1–2: base.** Projeto Supabase, as 14 tabelas, RLS, triggers de contadores e o job que importa clubes, jogos e escalações.
2. **Semanas 3–6: diário.** Flutter com login, onboarding, aba Jogos, página do jogo, registro e nota dos jogadores. Riverpod para estado, go\_router para navegação.
3. **Semanas 7–8: Pé-Frio.** View do índice, perfil, card compartilhável e rankings.
4. **Semanas 9–12: social.** Seguir, feed com `get_feed`, curtidas, comentários, busca e perfil de outros usuários.
5. **Semanas 13–14: notificações e segurança.** Push com Firebase Cloud Messaging, central de notificações, bloquear, denunciar e filtro de palavrões.
6. **Semanas 15–16: teste fechado.** 50 a 100 pessoas de clubes diferentes, de preferência grupos de amigos inteiros, para o lado social funcionar.
7. **Semanas 17–18: lançamento.** Ajustes, publicação na Play Store e na App Store e perfis do app nas redes.

Se o prazo apertar, dá para lançar o teste fechado na semana 12, só com diário, Pé-Frio e social básico, e entregar notificações durante o teste.

**Sinais de que funcionou no teste:** 1 em cada 4 usuários compartilha o card na primeira semana, e quem segue ao menos 3 pessoas registra mais jogos do que quem não segue ninguém.
