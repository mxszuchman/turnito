-- DATOS DE DEMO: centros y horarios ficticios. Se puede volver a ejecutar.
delete from centros where telefono like '011 5555-01%';
insert into centros (nombre, zona, sistema, telefono) values
 ('Centro Imagen Palermo Sur','Palermo','agendapro','011 5555-0101'),
 ('Diagnóstico Belgrano Integral','Belgrano','turnera','011 5555-0102'),
 ('Instituto de Imágenes Caballito','Caballito','telefono','011 5555-0103'),
 ('Centro Médico Recoleta Imágenes','Recoleta','agendapro','011 5555-0104'),
 ('Almagro Diagnóstico','Almagro','telefono','011 5555-0105'),
 ('Resonancias del Centro','Microcentro','turnera','011 5555-0106'),
 ('Imagen Médica Belgrano R','Belgrano','telefono','011 5555-0107'),
 ('Imágenes Recoleta Plus','Recoleta','otro','011 5555-0108');

create temp table demo_est as select * from (values
 ('Centro Imagen Palermo Sur', array['resonancia','tomografia','ecografia','radiografia']),
 ('Diagnóstico Belgrano Integral', array['resonancia','tomografia','ecografia','radiografia','mamografia']),
 ('Instituto de Imágenes Caballito', array['resonancia','ecografia','radiografia','mamografia']),
 ('Centro Médico Recoleta Imágenes', array['resonancia','tomografia','ecografia','mamografia']),
 ('Almagro Diagnóstico', array['tomografia','ecografia','radiografia']),
 ('Resonancias del Centro', array['resonancia','tomografia']),
 ('Imagen Médica Belgrano R', array['resonancia','ecografia','mamografia']),
 ('Imágenes Recoleta Plus', array['resonancia','tomografia','ecografia','radiografia'])
) v(nombre, slugs);
insert into centro_estudios (centro_id, estudio_id)
select c.id, e.id from demo_est d join centros c on c.nombre = d.nombre and c.telefono like '011 5555-01%'
join estudios e on e.slug = any(d.slugs);

-- nivel_min: el plan debe tener nivel >= nivel_min para estar cubierto
create temp table demo_cob as select * from (values
 ('Centro Imagen Palermo Sur','osde',0),('Centro Imagen Palermo Sur','swiss-medical',1),('Centro Imagen Palermo Sur','medife',1),
 ('Diagnóstico Belgrano Integral','osde',1),('Diagnóstico Belgrano Integral','swiss-medical',0),('Diagnóstico Belgrano Integral','galicia-salud',0),
 ('Instituto de Imágenes Caballito','osde',0),('Instituto de Imágenes Caballito','medife',0),('Instituto de Imágenes Caballito','galicia-salud',1),
 ('Centro Médico Recoleta Imágenes','osde',2),('Centro Médico Recoleta Imágenes','swiss-medical',2),('Centro Médico Recoleta Imágenes','medife',2),('Centro Médico Recoleta Imágenes','galicia-salud',2),
 ('Almagro Diagnóstico','osde',0),('Almagro Diagnóstico','swiss-medical',0),('Almagro Diagnóstico','medife',0),('Almagro Diagnóstico','galicia-salud',0),
 ('Resonancias del Centro','osde',1),('Resonancias del Centro','swiss-medical',1),('Resonancias del Centro','galicia-salud',0),
 ('Imagen Médica Belgrano R','medife',0),('Imagen Médica Belgrano R','swiss-medical',0),('Imagen Médica Belgrano R','osde',0),
 ('Imágenes Recoleta Plus','swiss-medical',2),('Imágenes Recoleta Plus','osde',2)
) v(nombre, prepaga, nivel_min);
insert into cobertura (centro_id, estudio_id, plan_id, fuente_url, verificado_en)
select c.id, ce.estudio_id, pl.id, 'demo', current_date
from demo_cob d
join centros c on c.nombre = d.nombre and c.telefono like '011 5555-01%'
join prepagas pp on pp.slug = d.prepaga
join planes pl on pl.prepaga_id = pp.id and pl.nivel >= d.nivel_min
join centro_estudios ce on ce.centro_id = c.id;

-- Genera horarios libres al azar para los próximos días (solo centros demo)
create or replace function generar_disponibilidad_demo(p_dias int default 14) returns void
language sql security invoker set search_path = public as $$
  insert into disponibilidad (centro_id, estudio_id, inicio, fuente)
  select ce.centro_id, ce.estudio_id,
         (dia + time '08:00' + k * interval '30 minutes') at time zone 'America/Argentina/Buenos_Aires', 'demo'
  from centro_estudios ce
  join centros c on c.id = ce.centro_id and c.telefono like '011 5555-01%'
  cross join (select (now() at time zone 'America/Argentina/Buenos_Aires')::date + o as dia from generate_series(0, p_dias) o) dias
  cross join generate_series(0, 23) k
  where extract(dow from dia) <> 0 and (extract(dow from dia) <> 6 or k < 10)
    and (abs(hashtext(ce.centro_id || '-' || ce.estudio_id || '-' || dia || '-' || k)) % 1000) / 1000.0
        < case when ce.estudio_id = (select id from estudios where slug = 'resonancia') then .08 else .16 end
  on conflict do nothing;
$$;
select generar_disponibilidad_demo();
-- Para renovarlos cada día: select cron.schedule('demo-turnos','0 6 * * *','select generar_disponibilidad_demo()');
