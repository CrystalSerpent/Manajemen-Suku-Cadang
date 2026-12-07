// Membandingkan hasil Naive Bayes versi JavaScript (aplikasi) dengan scikit-learn.
const fs = require('fs');
const html = fs.readFileSync(process.argv[2], 'utf8');
const nb = JSON.parse(fs.readFileSync(process.argv[3], 'utf8'));
const nbIdx = new Map(nb.kata.map((k, i) => [k, i]));
// ambil fungsi nbToken & nbPrediksi persis dari index.html
const src = html.match(/function nbToken[\s\S]*?\n  }\n  function nbPrediksi[\s\S]*?\n  }\n/)[0];
const f = new Function('nb', 'nbIdx', src + 'return nbPrediksi;')(nb, nbIdx);
const rows = fs.readFileSync(process.argv[4], 'utf8').trim().split('\n').slice(1).map(l => { const i = l.lastIndexOf(','); return [l.slice(0, i), l.slice(i + 1)]; });
const out = rows.map(([t]) => { const r = f(t); return [t, r[0].kategori, r[0].p.toFixed(4)]; });
console.log(JSON.stringify(out));
