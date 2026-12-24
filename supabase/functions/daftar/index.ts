// Cipta akaun pemilik. Perlu kod sekali guna; lepas ada pemilik, fungsi ini sentiasa menolak.
import { createClient } from 'npm:@supabase/supabase-js@2.45.4';
const H = { 'access-control-allow-origin': '*', 'access-control-allow-headers': 'content-type, apikey, authorization', 'content-type': 'application/json' };
const jawab = (k: number, o: unknown) => new Response(JSON.stringify(o), { status: k, headers: H });
Deno.serve(async (q) => {
  if (q.method === 'OPTIONS') return new Response(null, { headers: H });
  try {
    const { kod, emel, kata } = await q.json();
    if (typeof emel !== 'string' || !/^\S+@\S+\.\S+$/.test(emel)) return jawab(400, { ralat: 'Emel tak sah.' });
    if (typeof kata !== 'string' || kata.length < 10) return jawab(400, { ralat: 'Kata laluan mesti sekurang-kurangnya 10 aksara.' });
    const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth: { persistSession: false } });
    const { data, error } = await db.rpc('tuntut_kod', { p_kod: String(kod ?? '').trim(), p_emel: emel });
    if (error) throw error;
    if (!data) return jawab(403, { ralat: 'Kod salah, atau akaun pemilik sudah dibuat.' });
    const r = await db.auth.admin.createUser({ email: emel.trim(), password: kata, email_confirm: true });
    if (r.error) throw r.error;
    return jawab(200, { ok: true });
  } catch (e) { console.error(e); return jawab(500, { ralat: 'Akaun tak dapat dibuat. Cuba lagi.' }); }
});
