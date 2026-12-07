// Klien Supabase tiruan untuk pengujian: meneruskan query ke server uji lokal (server.py).
(() => {
  const api = async (req) => {
    req.email = localStorage.getItem('TEST_EMAIL') || null;
    const r = await fetch('/api', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(req) });
    return r.json();
  };
  class Q {
    constructor(table) { this.r = { kind: 'select', table, filters: [], order: [] }; this.mode = null; }
    select(cols) { if (this.r.kind === 'select') this.r.cols = cols; else this.ret = cols; return this; }
    order(col, o) { this.r.order.push({ col, asc: !o || o.ascending !== false }); return this; }
    limit(n) { this.r.limit = n; return this; }
    eq(col, val) { this.r.filters.push({ op: 'eq', col, val }); return this; }
    in(col, val) { this.r.filters.push({ op: 'in', col, val }); return this; }
    insert(rows) { this.r.kind = 'insert'; this.r.rows = rows; return this; }
    update(patch) { this.r.kind = 'update'; this.r.patch = patch; return this; }
    delete() { this.r.kind = 'delete'; return this; }
    single() { this.mode = 'single'; return this; }
    maybeSingle() { this.mode = 'maybe'; return this; }
    then(res, rej) {
      return api(this.r).then(({ data, error }) => {
        if (error) return { data: null, error };
        if (this.mode && Array.isArray(data)) {
          if (this.mode === 'single' && data.length !== 1) return { data: null, error: { message: 'JSON object requested, multiple (or no) rows returned' } };
          data = data[0] || null;
        }
        return { data, error: null };
      }).then(res, rej);
    }
  }
  let listener = null;
  const session = () => { const e = localStorage.getItem('TEST_EMAIL'); return e ? { user: { email: e }, access_token: 't' } : null; };
  window.__fnCalls = [];
  window.__STOK_BENGKEL_TEST_CLIENT = {
    from: t => new Q(t),
    rpc: (fn, args) => ({ then: (res, rej) => api({ kind: 'rpc', fn, args }).then(res, rej) }),
    functions: {
      invoke: async (name, opt) => {
        window.__fnCalls.push({ name, body: opt && opt.body });
        if (window.__FN_FAIL) return { data: null, error: { message: 'Edge Function returned a non-2xx status code' } };
        return api({ kind: 'fn', name, body: opt && opt.body });
      }
    },
    auth: {
      onAuthStateChange(cb) { listener = cb; setTimeout(() => cb('INITIAL_SESSION', session()), 0); return { data: { subscription: { unsubscribe() {} } } }; },
      async getSession() { return { data: { session: session() }, error: null }; },
      async signInWithOAuth() { localStorage.setItem('TEST_EMAIL', window.__NEXT_LOGIN || 'pemilik@test.id'); setTimeout(() => listener && listener('SIGNED_IN', session()), 0); return { data: {}, error: null }; },
      async signOut() { localStorage.removeItem('TEST_EMAIL'); listener && listener('SIGNED_OUT', null); return { error: null }; }
    }
  };
})();
