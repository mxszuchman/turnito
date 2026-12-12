# Turnito

Buscador de turnos de estudios médicos según tu prepaga y plan. PWA estática + Supabase.

## Puesta en marcha (unos 15 minutos)

1. **Supabase**: creá un proyecto en supabase.com.
2. **Base de datos**: en *SQL Editor* ejecutá `schema.sql` y después `seed_demo.sql` (centros y horarios de ejemplo).
3. **Config**: en *Project Settings → API* copiá la *Project URL* y la clave *anon public* a `config.js`. Nunca pongas ahí la `service_role`.
4. **Probar en local**: `npx serve .` y abrí http://localhost:3000.
5. **Publicar**: subí la carpeta a Netlify, Vercel o Cloudflare Pages (es un sitio estático, sin build). La PWA solo se instala por HTTPS, y esos servicios lo dan. En el celular: menú del navegador → "Agregar a pantalla de inicio".

## Pasar de demo a datos reales

- Poné `demo: false` en `config.js` y borrá los centros de ejemplo: `delete from centros where telefono like '011 5555-01%';`
- **Centros, estudios y cobertura**: cargalos en `centros`, `centro_estudios` y `cobertura` (desde el Table Editor, o con un script a partir de las cartillas de cada prepaga). Guardá `fuente_url` y `verificado_en`.
- **Horarios**: `ingest/ingest.mjs` carga un CSV (`centro_id,estudio,inicio`):
  `cd ingest && npm i && SUPABASE_URL=... SUPABASE_SERVICE_KEY=... node ingest.mjs horarios.csv agendapro`
- Ejecutalo desde tu máquina o un servidor (cron, GitHub Actions). La `service_role` no puede ir en el navegador.

## Antes de lanzar

- Revisá los términos de uso de cada fuente antes de automatizar la lectura de horarios.
- Los datos de salud son sensibles (Ley 25.326): la app solo guarda el plan; no agregues órdenes, diagnósticos ni números de afiliado.
- Mostrá siempre el aviso de que la cobertura y los coseguros se confirman con la prepaga.
