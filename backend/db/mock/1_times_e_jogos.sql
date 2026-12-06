begin;
insert into teams (external_id,name,short_name,slug) values ('cor','Corinthians','COR','cor');
insert into teams (external_id,name,short_name,slug) values ('pal','Palmeiras','PAL','pal');
insert into teams (external_id,name,short_name,slug) values ('fla','Flamengo','FLA','fla');
insert into teams (external_id,name,short_name,slug) values ('spfc','São Paulo','SAO','spfc');
insert into teams (external_id,name,short_name,slug) values ('flu','Fluminense','FLU','flu');
insert into teams (external_id,name,short_name,slug) values ('gre','Grêmio','GRE','gre');
insert into competitions (external_id,name,season,type) values ('BSA-2026','Brasileirão Série A',2026,'liga');
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday,home_score,away_score,finished_at)
 select 'm0',c.id,(select id from teams where slug='cor'),(select id from teams where slug='pal'),now()-interval '43 days','finished',1,2,1,now()-interval '43 days'+interval '2 hours' from competitions c;
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday,home_score,away_score,finished_at)
 select 'm1',c.id,(select id from teams where slug='fla'),(select id from teams where slug='cor'),now()-interval '40 days','finished',2,2,0,now()-interval '40 days'+interval '2 hours' from competitions c;
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday,home_score,away_score,finished_at)
 select 'm2',c.id,(select id from teams where slug='cor'),(select id from teams where slug='spfc'),now()-interval '37 days','finished',3,2,1,now()-interval '37 days'+interval '2 hours' from competitions c;
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday,home_score,away_score,finished_at)
 select 'm3',c.id,(select id from teams where slug='flu'),(select id from teams where slug='cor'),now()-interval '34 days','finished',4,1,1,now()-interval '34 days'+interval '2 hours' from competitions c;
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday,home_score,away_score,finished_at)
 select 'm4',c.id,(select id from teams where slug='cor'),(select id from teams where slug='gre'),now()-interval '31 days','finished',5,0,2,now()-interval '31 days'+interval '2 hours' from competitions c;
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday,home_score,away_score,finished_at)
 select 'm5',c.id,(select id from teams where slug='pal'),(select id from teams where slug='cor'),now()-interval '28 days','finished',6,2,0,now()-interval '28 days'+interval '2 hours' from competitions c;
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday,home_score,away_score,finished_at)
 select 'm6',c.id,(select id from teams where slug='cor'),(select id from teams where slug='fla'),now()-interval '25 days','finished',7,2,1,now()-interval '25 days'+interval '2 hours' from competitions c;
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday,home_score,away_score,finished_at)
 select 'm7',c.id,(select id from teams where slug='spfc'),(select id from teams where slug='cor'),now()-interval '22 days','finished',8,1,2,now()-interval '22 days'+interval '2 hours' from competitions c;
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday,home_score,away_score,finished_at)
 select 'm8',c.id,(select id from teams where slug='cor'),(select id from teams where slug='flu'),now()-interval '19 days','finished',9,1,1,now()-interval '19 days'+interval '2 hours' from competitions c;
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday,home_score,away_score,finished_at)
 select 'm9',c.id,(select id from teams where slug='gre'),(select id from teams where slug='cor'),now()-interval '16 days','finished',10,2,0,now()-interval '16 days'+interval '2 hours' from competitions c;
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday,home_score,away_score,finished_at)
 select 'm10',c.id,(select id from teams where slug='cor'),(select id from teams where slug='pal'),now()-interval '13 days','finished',11,2,1,now()-interval '13 days'+interval '2 hours' from competitions c;
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday,home_score,away_score,finished_at)
 select 'm11',c.id,(select id from teams where slug='fla'),(select id from teams where slug='cor'),now()-interval '10 days','finished',12,1,1,now()-interval '10 days'+interval '2 hours' from competitions c;
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday,home_score,away_score,finished_at)
 select 'm12',c.id,(select id from teams where slug='cor'),(select id from teams where slug='spfc'),now()-interval '7 days','finished',13,0,2,now()-interval '7 days'+interval '2 hours' from competitions c;
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday,home_score,away_score,finished_at)
 select 'm13',c.id,(select id from teams where slug='flu'),(select id from teams where slug='cor'),now()-interval '4 days','finished',14,1,2,now()-interval '4 days'+interval '2 hours' from competitions c;
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday)
 select 'f0',c.id,(select id from teams where slug='cor'),(select id from teams where slug='pal'),now()+interval '1 days','scheduled',15 from competitions c;
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday)
 select 'f1',c.id,(select id from teams where slug='fla'),(select id from teams where slug='cor'),now()+interval '8 days','scheduled',16 from competitions c;
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday)
 select 'f2',c.id,(select id from teams where slug='cor'),(select id from teams where slug='spfc'),now()+interval '15 days','scheduled',17 from competitions c;
commit;