-- CODE ONE BY ONE | Supabase PostgreSQL
-- Execute no SQL Editor do projecto Supabase (ambiente novo).
create extension if not exists pgcrypto;

create table if not exists public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 full_name text,
 created_at timestamptz not null default now()
);
create table if not exists public.companies (
 id uuid primary key default gen_random_uuid(),
 name text not null,
 nif text,
 address text,
 phone text,
 currency text not null default 'AOA',
 created_at timestamptz not null default now()
);
create table if not exists public.company_members (
 company_id uuid not null references public.companies(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 role text not null default 'owner' check(role in ('owner','admin','staff','viewer')),
 created_at timestamptz not null default now(),
 primary key(company_id,user_id)
);
create table if not exists public.clients (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.companies(id) on delete cascade,
 name text not null, nif text, email text, phone text, address text,
 created_at timestamptz not null default now()
);
create table if not exists public.products (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.companies(id) on delete cascade,
 name text not null, sku text, price numeric(15,2) not null default 0 check(price>=0),
 tax_rate numeric(5,2) not null default 14 check(tax_rate>=0 and tax_rate<=100),
 created_at timestamptz not null default now()
);
create table if not exists public.document_sequences (
 company_id uuid not null references public.companies(id) on delete cascade,
 fiscal_year int not null, doc_type text not null default 'FT', series text not null default 'A',
 next_number bigint not null default 1 check(next_number>0),
 primary key(company_id,fiscal_year,doc_type,series)
);
create table if not exists public.invoices (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.companies(id) on delete cascade,
 customer_id uuid references public.clients(id) on delete set null,
 number text not null, issue_date date not null default current_date,
 subtotal numeric(15,2) not null default 0, tax_total numeric(15,2) not null default 0,
 total numeric(15,2) not null default 0, paid numeric(15,2) not null default 0,
 status text not null default 'Emitida', customer_name text,
 created_at timestamptz not null default now(), unique(company_id,number)
);
create table if not exists public.invoice_items (
 id uuid primary key default gen_random_uuid(), invoice_id uuid not null references public.invoices(id) on delete cascade,
 company_id uuid not null references public.companies(id) on delete cascade,
 product_id uuid references public.products(id) on delete set null,
 description text not null, quantity numeric(12,3) not null check(quantity>0),
 unit_price numeric(15,2) not null check(unit_price>=0), tax_rate numeric(5,2) not null default 14,
 line_subtotal numeric(15,2) not null, tax_amount numeric(15,2) not null, line_total numeric(15,2) not null
);
create table if not exists public.expenses (
 id uuid primary key default gen_random_uuid(), company_id uuid not null references public.companies(id) on delete cascade,
 description text not null, category text, expense_date date not null default current_date,
 total numeric(15,2) not null check(total>=0), created_at timestamptz not null default now()
);
create table if not exists public.audit_logs (
 id bigint generated always as identity primary key, company_id uuid references public.companies(id) on delete cascade,
 user_id uuid references auth.users(id) on delete set null, action text not null, entity text,
 entity_id text, details jsonb, created_at timestamptz not null default now()
);

create or replace function public.is_company_member(p_company uuid)
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.company_members m where m.company_id=p_company and m.user_id=auth.uid()) $$;

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path=public
as $$ begin insert into public.profiles(id,full_name) values(new.id,coalesce(new.raw_user_meta_data->>'full_name','')); return new; end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute procedure public.handle_new_user();

create or replace function public.create_my_company(p_name text,p_nif text default null,p_address text default null,p_phone text default null)
returns uuid language plpgsql security definer set search_path=public
as $$ declare cid uuid; begin
 if auth.uid() is null then raise exception 'Sessão não autenticada'; end if;
 if length(trim(coalesce(p_name,'')))<2 then raise exception 'Indica o nome da empresa'; end if;
 insert into public.companies(name,nif,address,phone) values(trim(p_name),nullif(trim(p_nif),''),nullif(trim(p_address),''),nullif(trim(p_phone),'')) returning id into cid;
 insert into public.company_members(company_id,user_id,role) values(cid,auth.uid(),'owner');
 return cid;
end $$;

create or replace function public.create_invoice(p_company_id uuid,p_customer_id uuid,p_issue_date date,p_items jsonb)
returns jsonb language plpgsql security definer set search_path=public
as $$ declare yr int; seq bigint; docno text; inv uuid; sub numeric(15,2):=0; tax numeric(15,2):=0; rec jsonb; qty numeric; price numeric; rate numeric; base numeric; vat numeric; disc numeric; descr text; prod uuid; cname text;
begin
 if auth.uid() is null or not public.is_company_member(p_company_id) then raise exception 'Sem permissão para esta empresa'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)=0 then raise exception 'A factura precisa de pelo menos um artigo'; end if;
 if not exists(select 1 from public.clients where id=p_customer_id and company_id=p_company_id) then raise exception 'Cliente inválido'; end if;
 yr:=extract(year from p_issue_date);
 insert into public.document_sequences(company_id,fiscal_year,doc_type,series,next_number) values(p_company_id,yr,'FT','A',1) on conflict do nothing;
 select next_number into seq from public.document_sequences where company_id=p_company_id and fiscal_year=yr and doc_type='FT' and series='A' for update;
 docno:='FT A/'||seq||'/'||yr;
 select name into cname from public.clients where id=p_customer_id and company_id=p_company_id;
 insert into public.invoices(company_id,customer_id,number,issue_date,customer_name) values(p_company_id,p_customer_id,docno,p_issue_date,cname) returning id into inv;
 for rec in select value from jsonb_array_elements(p_items) loop
  qty:=greatest(0,(rec->>'quantity')::numeric); price:=greatest(0,(rec->>'unit_price')::numeric); rate:=greatest(0,least(100,coalesce((rec->>'tax_rate')::numeric,14))); disc:=greatest(0,least(100,coalesce((rec->>'discount_percent')::numeric,0)));
  if qty<=0 then raise exception 'Quantidade inválida'; end if;
  base:=round(qty*price*(1-disc/100),2); vat:=round(base*rate/100,2); sub:=sub+base; tax:=tax+vat; descr:=coalesce(nullif(rec->>'description',''),'Artigo'); prod:=nullif(rec->>'product_id','')::uuid;
  insert into public.invoice_items(invoice_id,company_id,product_id,description,quantity,unit_price,tax_rate,line_subtotal,tax_amount,line_total)
  values(inv,p_company_id,prod,descr,qty,price,rate,base,vat,base+vat);
 end loop;
 update public.invoices set subtotal=sub,tax_total=tax,total=sub+tax where id=inv;
 update public.document_sequences set next_number=seq+1 where company_id=p_company_id and fiscal_year=yr and doc_type='FT' and series='A';
 insert into public.audit_logs(company_id,user_id,action,entity,entity_id,details) values(p_company_id,auth.uid(),'invoice.created','invoice',inv::text,jsonb_build_object('number',docno));
 return jsonb_build_object('id',inv,'number',docno,'subtotal',sub,'tax_total',tax,'total',sub+tax);
end $$;

alter table public.profiles enable row level security;
alter table public.companies enable row level security;
alter table public.company_members enable row level security;
alter table public.clients enable row level security;
alter table public.products enable row level security;
alter table public.document_sequences enable row level security;
alter table public.invoices enable row level security;
alter table public.invoice_items enable row level security;
alter table public.expenses enable row level security;
alter table public.audit_logs enable row level security;

create policy "profile own read" on public.profiles for select using(id=auth.uid());
create policy "profile own update" on public.profiles for update using(id=auth.uid()) with check(id=auth.uid());
create policy "members read own memberships" on public.company_members for select using(user_id=auth.uid());
create policy "company members read company" on public.companies for select using(public.is_company_member(id));
create policy "company owners update company" on public.companies for update using(exists(select 1 from public.company_members m where m.company_id=id and m.user_id=auth.uid() and m.role in ('owner','admin'))) with check(public.is_company_member(id));
create policy "clients member access" on public.clients for all using(public.is_company_member(company_id)) with check(public.is_company_member(company_id));
create policy "products member access" on public.products for all using(public.is_company_member(company_id)) with check(public.is_company_member(company_id));
create policy "invoices member read" on public.invoices for select using(public.is_company_member(company_id));
create policy "invoice items member read" on public.invoice_items for select using(public.is_company_member(company_id));
create policy "expenses member access" on public.expenses for all using(public.is_company_member(company_id)) with check(public.is_company_member(company_id));
create policy "sequence member read" on public.document_sequences for select using(public.is_company_member(company_id));
create policy "audit member read" on public.audit_logs for select using(public.is_company_member(company_id));

revoke all on function public.create_my_company(text,text,text,text) from public, anon;
revoke all on function public.create_invoice(uuid,uuid,date,jsonb) from public, anon;
grant execute on function public.create_my_company(text,text,text,text) to authenticated;
grant execute on function public.create_invoice(uuid,uuid,date,jsonb) to authenticated;
grant execute on function public.is_company_member(uuid) to authenticated;
