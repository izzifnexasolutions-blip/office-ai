// Dipanggil oleh hook Claude Code. Hantar aktiviti subagent ke pejabat.
// Senyap kalau pejabat tak dibuka, supaya kerja Claude tak terganggu.
if (process.env.PEJABAT_AI) process.exit(0); // kerja yang pejabat sendiri mulakan sudah dijejak
let s = '';
process.stdin.on('data', d => s += d).on('end', async () => {
  try {
    const { hook_event_name, agent_type, tool_name } = JSON.parse(s);
    if (agent_type) await fetch(`http://127.0.0.1:${process.env.PEJABAT_PORT || 4517}/api/hook`, {
      method: 'POST', headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ hook_event_name, agent_type, tool_name }), signal: AbortSignal.timeout(1500)
    });
  } catch {}
  process.exitCode = 0;
});
