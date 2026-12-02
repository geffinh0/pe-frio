-- Pé-Frio · 0004 · login por e-mail e senha
alter table auth_identities drop constraint auth_identities_provider_check;
alter table auth_identities add constraint auth_identities_provider_check
  check (provider in ('email','google','apple','dev'));
alter table auth_identities add column password_hash text;
alter table auth_identities add constraint auth_identities_email_has_password
  check (provider <> 'email' or password_hash is not null);
