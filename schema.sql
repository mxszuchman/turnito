-- Turnito: esquema inicial para Supabase (Postgres)
-- Pegalo en el SQL Editor de Supabase y ejecutalo completo.

-- ========== Tipos ==========
create type sistema_agenda as enum ('agendapro', 'turnera', 'prepaga', 'telefono', 'otro');

-- ========== Catálogo ==========
create table prepagas (
  id     smallint generated always as identity primary key,
  nombre text not null unique,
  slug   text not null unique
);

create table planes (
  id         int generated always as identity primary key,
  prepaga_id smallint not null references prepagas on delete cascade,
  nombre     text not null,
  nivel      smallint not null default 0,  -- orden dentro de la prepaga (solo para mostrar)
  unique (prepaga_id, nombre)
);

create table estudios (
  id                   smallint generated always as identity primary key,
  nombre               text not null unique,
  slug                 text not null unique,
  requiere_autorizacion boolean not null default false
);

create table centros (
  id         int generated always as identity primary key,
  nombre     text not null,
  zona       text not null,
  direccion  text,
  lat        double precision,
  lng        double precision,
  telefono   text,
  url_turnos text,                               -- enlace directo a pedir turno
  sistema    sistema_agenda not null default 'telefono',
  activo     boolean not null default true,
  creado_en  timestamptz not null default now()
);
create index on centros (zona) where activo;

-- Qué estudios hace cada centro
create table centro_estudios (
  centro_id  int      not null references centros  on delete cascade,
  estudio_id smallint not null references estudios on delete cascade,
  primary key (centro_id, estudio_id)
);

-- Qué plan cubre cada estudio en cada centro (dato de la cartilla)
create table cobertura (
  centro_id    int      not null,
  estudio_id   smallint not null,
  plan_id      int      not null references planes on delete cascade,
  fuente_url   text,         -- de dónde salió el dato
  verificado_en date,        -- última vez que se confirmó
  primary key (centro_id, estudio_id, plan_id),
  foreign key (centro_id, estudio_id) references centro_estudios on delete cascade
);
create index on cobertura (plan_id, estudio_id);

-- ========== Disponibilidad (caché de horarios) ==========
create table disponibilidad (
  id            bigint generated always as identity primary key,
  centro_id     int      not null,
  estudio_id    smallint not null,
  inicio        timestamptz not null,
  fuente        text,                            -- ej. 'agendapro', 'manual'
  actualizado_en timestamptz not null default now(),
  unique (centro_id, estudio_id, inicio),
  foreign key (centro_id, estudio_id) references centro_estudios on delete cascade
);
create index on disponibilidad (estudio_id, inicio);

-- ========== Usuarios ==========
-- Solo guardamos el plan. Nada de número de afiliado ni datos clínicos.
create table perfiles (
  usuario_id uuid primary key references auth.users on delete cascade,
  plan_id    int references planes on delete set null,
  creado_en  timestamptz not null default now()
);

create table reportes (
  id         bigint generated always as identity primary key,
  centro_id  int not null references centros on delete cascade,
  motivo     text not null check (motivo in ('horario_incorrecto', 'no_cubre_mi_plan', 'centro_cerrado', 'otro')),
  detalle    text,
  usuario_id uuid references auth.users on delete set null default auth.uid(),
  creado_en  timestamptz not null default now()
);

-- ========== Seguridad (RLS) ==========
alter table prepagas        enable row level security;
alter table planes          enable row level security;
alter table estudios        enable row level security;
alter table centros         enable row level security;
alter table centro_estudios enable row level security;
alter table cobertura       enable row level security;
alter table disponibilidad  enable row level security;
alter table perfiles        enable row level security;
alter table reportes        enable row level security;

-- Catálogo y disponibilidad: lectura pública. Escribe solo el backend con la service_role key.
create policy "lectura publica" on prepagas        for select using (true);
create policy "lectura publica" on planes          for select using (true);
create policy "lectura publica" on estudios        for select using (true);
create policy "lectura publica" on centros         for select using (activo);
create policy "lectura publica" on centro_estudios for select using (true);
create policy "lectura publica" on cobertura       for select using (true);
create policy "lectura publica" on disponibilidad  for select using (true);

-- Cada usuario ve y edita solo su perfil
create policy "perfil propio" on perfiles
  for all to authenticated
  using (usuario_id = (select auth.uid()))
  with check (usuario_id = (select auth.uid()));

-- Reportes: se pueden enviar (con o sin sesión), pero nadie los lee desde el cliente
create policy "enviar reporte" on reportes
  for insert to anon, authenticated
  with check (usuario_id is null or usuario_id = (select auth.uid()));

-- ========== Búsqueda ==========
-- Devuelve los horarios libres de centros que cubren tu plan, ordenados por fecha.
create or replace function buscar_turnos(
  p_plan_id    int,
  p_estudio_id smallint,
  p_zona       text default null,
  p_dias       int  default 7,
  p_hora_desde time default '00:00',
  p_hora_hasta time default '23:59'
)
returns table (
  centro_id  int,
  centro     text,
  zona       text,
  url_turnos text,
  telefono   text,
  sistema    sistema_agenda,
  inicio     timestamptz
)
language sql stable security invoker set search_path = public
as $$
  select c.id, c.nombre, c.zona, c.url_turnos, c.telefono, c.sistema, d.inicio
  from disponibilidad d
  join centros   c  on c.id = d.centro_id and c.activo
  join cobertura cb on cb.centro_id = d.centro_id
                   and cb.estudio_id = d.estudio_id
                   and cb.plan_id = p_plan_id
  where d.estudio_id = p_estudio_id
    and d.inicio > now()
    and d.inicio < now() + make_interval(days => p_dias)
    and (p_zona is null or c.zona = p_zona)
    and (d.inicio at time zone 'America/Argentina/Buenos_Aires')::time >= p_hora_desde
    and (d.inicio at time zone 'America/Argentina/Buenos_Aires')::time <  p_hora_hasta
  order by d.inicio
  limit 500;
$$;

-- Limpieza de horarios vencidos (programala con pg_cron, por ejemplo una vez al día)
create or replace function limpiar_disponibilidad() returns void
language sql security invoker set search_path = public
as $$ delete from disponibilidad where inicio < now() - interval '1 day'; $$;
-- select cron.schedule('limpiar-turnos', '0 6 * * *', 'select limpiar_disponibilidad()');

-- ========== Datos iniciales (catálogo de ejemplo: verificá los nombres de planes) ==========
insert into prepagas (nombre, slug) values
  ('OSDE', 'osde'), ('Swiss Medical', 'swiss-medical'), ('Medifé', 'medife'), ('Galicia Salud', 'galicia-salud')
on conflict do nothing;

insert into planes (prepaga_id, nombre, nivel)
select p.id, v.nombre, v.nivel
from (values
  ('osde', '210', 0), ('osde', '310', 1), ('osde', '410', 2),
  ('swiss-medical', 'SMG20', 0), ('swiss-medical', 'SMG30', 1), ('swiss-medical', 'SMG40', 2),
  ('medife', 'Bronce', 0), ('medife', 'Plata', 1), ('medife', 'Oro', 2),
  ('galicia-salud', 'Plan 1500', 0), ('galicia-salud', 'Plan 2000', 1), ('galicia-salud', 'Plan 3000', 2)
) as v(slug, nombre, nivel)
join prepagas p on p.slug = v.slug
on conflict do nothing;

insert into estudios (nombre, slug, requiere_autorizacion) values
  ('Resonancia magnética', 'resonancia', true),
  ('Tomografía', 'tomografia', true),
  ('Ecografía', 'ecografia', false),
  ('Radiografía', 'radiografia', false),
  ('Mamografía', 'mamografia', false)
on conflict do nothing;

-- ========== Permisos de la Data API ==========
-- (RLS decide qué filas ve cada uno; estos GRANT habilitan las tablas para la API.)
grant usage on schema public to anon, authenticated;
grant select on prepagas, planes, estudios, centros, centro_estudios, cobertura, disponibilidad to anon, authenticated;
grant insert on reportes to anon, authenticated;
grant select, insert, update, delete on perfiles to authenticated;
grant execute on function buscar_turnos(int, smallint, text, int, time, time) to anon, authenticated;
