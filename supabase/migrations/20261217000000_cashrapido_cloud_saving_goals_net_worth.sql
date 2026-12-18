-- CashRápido · metas de ahorro e historial de patrimonio en la nube
--
-- Añade las colecciones saving_goals y net_worth_snapshots (ya respaldadas
-- localmente) al esquema y a las funciones de copia en la nube.
-- Idempotente: seguro de ejecutar más de una vez.

begin;

do $schema$
declare
  t text;
  tables text[] := array['saving_goals', 'net_worth_snapshots'];
begin
  foreach t in array tables loop
    execute format($f$
      create table if not exists public.%I (
        user_id uuid not null references auth.users (id) on delete cascade,
        id text not null,
        data jsonb not null default '{}'::jsonb,
        updated_at timestamptz not null default now(),
        primary key (user_id, id)
      );

      create index if not exists %I
        on public.%I (user_id, updated_at desc);

      alter table public.%I enable row level security;
      grant select, insert, update, delete on public.%I to authenticated;

      drop policy if exists %I on public.%I;
      create policy %I on public.%I
        for select to authenticated using (auth.uid() = user_id);

      drop policy if exists %I on public.%I;
      create policy %I on public.%I
        for insert to authenticated with check (auth.uid() = user_id);

      drop policy if exists %I on public.%I;
      create policy %I on public.%I
        for update to authenticated
        using (auth.uid() = user_id) with check (auth.uid() = user_id);

      drop policy if exists %I on public.%I;
      create policy %I on public.%I
        for delete to authenticated using (auth.uid() = user_id);
    $f$,
      t,
      t || '_user_updated_idx', t,
      t,
      t,
      t || '_select_own', t, t || '_select_own', t,
      t || '_insert_own', t, t || '_insert_own', t,
      t || '_update_own', t, t || '_update_own', t,
      t || '_delete_own', t, t || '_delete_own', t
    );
  end loop;
end;
$schema$;

-- Reemplaza la lista fija de tablas para incluir las nuevas colecciones.
create or replace function public.cloud_replace_data(payload jsonb)
returns void
language plpgsql
security invoker
set search_path = public
as $fn$
declare
  uid uuid := auth.uid();
  t text;
  rows jsonb;
  tables text[] := array[
    'transactions', 'categories', 'cards', 'recurring_transactions',
    'notifications',
    'businesses', 'products', 'sales', 'business_expenses', 'closings',
    'product_categories', 'sellers', 'seller_inventory',
    'loans', 'loan_payments', 'borrowers', 'loan_activities',
    'ai_chats',
    'saving_goals', 'net_worth_snapshots'
  ];
begin
  if uid is null then
    raise exception 'No autenticado';
  end if;

  foreach t in array tables loop
    if payload ? t then
      rows := coalesce(payload -> t, '[]'::jsonb);

      execute format('delete from public.%I where user_id = $1', t)
        using uid;

      execute format($q$
        insert into public.%I (user_id, id, data)
        select $1, r.id, coalesce(r.data, '{}'::jsonb)
        from jsonb_to_recordset($2) as r(id text, data jsonb)
        where r.id is not null
      $q$, t)
        using uid, rows;
    end if;
  end loop;
end;
$fn$;

grant execute on function public.cloud_replace_data(jsonb) to authenticated;

create or replace function public.cloud_export_data()
returns jsonb
language plpgsql
security invoker
set search_path = public
as $fn$
declare
  uid uuid := auth.uid();
  t text;
  rows jsonb;
  result jsonb := '{}'::jsonb;
  tables text[] := array[
    'transactions', 'categories', 'cards', 'recurring_transactions',
    'notifications',
    'businesses', 'products', 'sales', 'business_expenses', 'closings',
    'product_categories', 'sellers', 'seller_inventory',
    'loans', 'loan_payments', 'borrowers', 'loan_activities',
    'ai_chats',
    'saving_goals', 'net_worth_snapshots'
  ];
begin
  if uid is null then
    raise exception 'No autenticado';
  end if;

  foreach t in array tables loop
    execute format($q$
      select coalesce(
        jsonb_agg(jsonb_build_object('id', id, 'data', data)),
        '[]'::jsonb
      )
      from public.%I
      where user_id = $1
    $q$, t)
      into rows
      using uid;

    result := result || jsonb_build_object(t, rows);
  end loop;

  return result;
end;
$fn$;

grant execute on function public.cloud_export_data() to authenticated;

commit;
