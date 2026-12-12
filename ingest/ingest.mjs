// Carga horarios reales a `disponibilidad`. Corre en tu máquina o servidor, nunca en el navegador.
// CSV con encabezado: centro_id,estudio,inicio   (estudio = slug, inicio = ISO con zona, ej. 2026-12-15T09:30:00-03:00)
// Uso: SUPABASE_URL=... SUPABASE_SERVICE_KEY=... node ingest.mjs horarios.csv [fuente]
import { createClient } from '@supabase/supabase-js';
import { readFileSync } from 'node:fs';
const [, , file, fuente = 'manual'] = process.argv;
const { SUPABASE_URL, SUPABASE_SERVICE_KEY } = process.env;
if (!file || !SUPABASE_URL || !SUPABASE_SERVICE_KEY) { console.error('Faltan argumentos o variables de entorno (ver comentario arriba).'); process.exit(1); }
const sb = createClient(SUPABASE_URL, SUPABASE_SERVICE_KEY, { auth: { persistSession: false } });
const { data: est, error: e0 } = await sb.from('estudios').select('id,slug');
if (e0) { console.error(e0.message); process.exit(1); }
const eid = Object.fromEntries(est.map(e => [e.slug, e.id]));
const rows = [];
for (const l of readFileSync(file, 'utf8').trim().split(/\r?\n/).slice(1)) {
  const [c, e, i] = l.split(',').map(s => s.trim()); const d = new Date(i);
  if (c && eid[e] && !isNaN(d)) rows.push({ centro_id: +c, estudio_id: eid[e], inicio: d.toISOString(), fuente });
}
let ok = 0;
for (let i = 0; i < rows.length; i += 500) {
  const { error } = await sb.from('disponibilidad').upsert(rows.slice(i, i + 500), { onConflict: 'centro_id,estudio_id,inicio' });
  if (error) { console.error('Error:', error.message); process.exit(1); }
  ok += Math.min(500, rows.length - i);
}
console.log(`Listo: ${ok} horarios cargados (${rows.length} válidos de ${file}).`);
