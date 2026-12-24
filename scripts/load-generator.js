// Demo load generator: creates real app traffic so Grafana app panels move
// in realtime during a viva/demo. Usage:
//   node scripts/load-generator.js http://<APP_IP>:30080 [seconds]
// Logs in as the demo user, then loops: list items, create item, delete it.
const base = (process.argv[2] || 'http://localhost:30080').replace(/\/$/, '');
const seconds = Number(process.argv[3] || 300);
async function main() {
  const login = await fetch(`${base}/api/auth/login`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: 'demo@example.com', password: 'demo1234' }),
  });
  const { token } = await login.json();
  const auth = { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` };
  const end = Date.now() + seconds * 1000;
  let n = 0;
  while (Date.now() < end) {
    await fetch(`${base}/api/items`, { headers: auth });
    const created = await fetch(`${base}/api/items`, {
      method: 'POST', headers: auth,
      body: JSON.stringify({ title: `Load demo item ${++n}`, description: 'generated for Grafana demo' }),
    });
    const item = await created.json().catch(() => ({}));
    if (item.id) await fetch(`${base}/api/items/${item.id}`, { method: 'DELETE', headers: auth });
    process.stdout.write(`\rcycles: ${n}`);
    await new Promise((r) => setTimeout(r, 500));
  }
  console.log('\ndone');
}
main().catch((e) => { console.error(e); process.exit(1); });
