-- Só para a prévia: palpites antigos "retroativos" e registros fora da janela de 48 h contam no ranking.
alter table predictions disable trigger user;
update predictions pr set created_at = m.kickoff_at - interval '2 days', updated_at = m.kickoff_at - interval '2 days' from matches m where m.id = pr.match_id;
alter table predictions enable trigger user;
alter table watch_logs disable trigger user;
update watch_logs set is_late = false;
alter table watch_logs enable trigger user;
