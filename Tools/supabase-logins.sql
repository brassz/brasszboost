-- Rode no SQL Editor do Supabase se quiser logins em tabela (alem do Auth).
-- O painel busca: email/username/login + password/senha.

create table if not exists public.logins (
  id uuid primary key default gen_random_uuid(),
  email text unique,
  username text unique,
  password text not null,
  display_name text,
  active boolean not null default true,
  expires_at timestamptz,
  created_at timestamptz not null default now()
);

alter table public.logins enable row level security;

-- O app usa a service role (ignora RLS). Nao crie policy que exponha senhas para anon.
grant select on public.logins to service_role;
