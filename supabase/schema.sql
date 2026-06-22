create extension if not exists "pgcrypto";

create table if not exists public.annual_incomes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  fiscal_year int not null,
  gross_taxed_income bigint not null default 0 check (gross_taxed_income >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, fiscal_year)
);

create table if not exists public.invoices (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  ruc text,
  timbrado text,
  invoice_number text,
  issue_date date,
  total bigint not null check (total >= 0),
  vat_5 bigint not null default 0 check (vat_5 >= 0),
  vat_10 bigint not null default 0 check (vat_10 >= 0),
  exempt bigint not null default 0 check (exempt >= 0),
  category text not null check (
    category in (
      'salud',
      'educacion',
      'alimentacion',
      'vestimenta',
      'vivienda',
      'servicios_basicos',
      'transporte',
      'otros_deducibles',
      'no_deducible'
    )
  ),
  supplier_name text,
  raw_text text,
  image_path text,
  is_deductible boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists invoices_user_issue_date_idx on public.invoices (user_id, issue_date desc);
create index if not exists invoices_user_category_idx on public.invoices (user_id, category);

create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists annual_incomes_touch_updated_at on public.annual_incomes;
create trigger annual_incomes_touch_updated_at
before update on public.annual_incomes
for each row execute function public.touch_updated_at();

drop trigger if exists invoices_touch_updated_at on public.invoices;
create trigger invoices_touch_updated_at
before update on public.invoices
for each row execute function public.touch_updated_at();

alter table public.annual_incomes enable row level security;
alter table public.invoices enable row level security;

drop policy if exists "Users can manage their annual incomes" on public.annual_incomes;
create policy "Users can manage their annual incomes"
on public.annual_incomes
for all
using (auth.uid() = user_id)
with check (auth.uid() = user_id);

drop policy if exists "Users can manage their invoices" on public.invoices;
create policy "Users can manage their invoices"
on public.invoices
for all
using (auth.uid() = user_id)
with check (auth.uid() = user_id);

insert into storage.buckets (id, name, public)
values ('invoices', 'invoices', false)
on conflict (id) do nothing;

drop policy if exists "Users can upload invoice images" on storage.objects;
create policy "Users can upload invoice images"
on storage.objects
for insert
with check (bucket_id = 'invoices' and auth.uid()::text = (storage.foldername(name))[1]);

drop policy if exists "Users can read own invoice images" on storage.objects;
create policy "Users can read own invoice images"
on storage.objects
for select
using (bucket_id = 'invoices' and auth.uid()::text = (storage.foldername(name))[1]);
