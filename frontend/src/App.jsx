import { useCallback, useEffect, useState } from 'react';

const TOKEN_KEY = 'task-manager-token';
const EMAIL_KEY = 'task-manager-email';

async function api(path, options = {}) {
  const token = localStorage.getItem(TOKEN_KEY);
  const res = await fetch(path, {
    ...options,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...(options.headers || {}),
    },
  });
  if (res.status === 204) return null;
  const body = await res.json().catch(() => ({}));
  if (!res.ok) {
    throw new Error(body.error || `Request failed (${res.status})`);
  }
  return body;
}

export default function App() {
  const [token, setToken] = useState(() => localStorage.getItem(TOKEN_KEY) || '');
  const [email, setEmail] = useState(() => localStorage.getItem(EMAIL_KEY) || '');
  const [loginEmail, setLoginEmail] = useState('demo@example.com');
  const [loginPassword, setLoginPassword] = useState('');
  const [items, setItems] = useState([]);
  const [title, setTitle] = useState('');
  const [description, setDescription] = useState('');
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(false);
  const [submitting, setSubmitting] = useState(false);

  const logout = useCallback(() => {
    localStorage.removeItem(TOKEN_KEY);
    localStorage.removeItem(EMAIL_KEY);
    setToken('');
    setEmail('');
    setItems([]);
    setError('');
  }, []);

  const loadItems = useCallback(async () => {
    setLoading(true);
    try {
      const data = await api('/api/items');
      setItems(data.items || []);
      setError('');
    } catch (err) {
      if (/unauthorized/i.test(err.message)) {
        logout();
        setError('Your session expired. Please log in again.');
      } else {
        setError(err.message);
      }
    } finally {
      setLoading(false);
    }
  }, [logout]);

  useEffect(() => {
    if (token) loadItems();
  }, [token, loadItems]);

  async function handleLogin(e) {
    e.preventDefault();
    setError('');
    setSubmitting(true);
    try {
      const data = await api('/api/auth/login', {
        method: 'POST',
        body: JSON.stringify({ email: loginEmail, password: loginPassword }),
      });
      localStorage.setItem(TOKEN_KEY, data.token);
      localStorage.setItem(EMAIL_KEY, data.user.email);
      setToken(data.token);
      setEmail(data.user.email);
      setLoginPassword('');
    } catch (err) {
      setError(err.message || 'Login failed');
    } finally {
      setSubmitting(false);
    }
  }

  async function handleAddItem(e) {
    e.preventDefault();
    if (!title.trim()) {
      setError('Title is required');
      return;
    }
    setError('');
    setSubmitting(true);
    try {
      const data = await api('/api/items', {
        method: 'POST',
        body: JSON.stringify({ title: title.trim(), description: description.trim() }),
      });
      setItems((prev) => [...prev, data.item]);
      setTitle('');
      setDescription('');
    } catch (err) {
      setError(err.message || 'Failed to add item');
    } finally {
      setSubmitting(false);
    }
  }

  async function handleDelete(id) {
    setError('');
    try {
      await api(`/api/items/${id}`, { method: 'DELETE' });
      setItems((prev) => prev.filter((i) => i.id !== id));
    } catch (err) {
      setError(err.message || 'Failed to delete item');
    }
  }

  if (!token) {
    return (
      <main className="page">
        <section className="card login-card">
          <p className="eyebrow">DevOps Semester Project</p>
          <h1>Task Manager</h1>
          <p className="subtitle">Log in to add and manage your items.</p>
          {error && (
            <div className="alert" role="alert" data-testid="login-error">
              {error}
            </div>
          )}
          <form onSubmit={handleLogin} className="form">
            <label htmlFor="login-email">Email</label>
            <input
              id="login-email"
              data-testid="login-email"
              type="email"
              autoComplete="username"
              value={loginEmail}
              onChange={(e) => setLoginEmail(e.target.value)}
              required
            />
            <label htmlFor="login-password">Password</label>
            <input
              id="login-password"
              data-testid="login-password"
              type="password"
              autoComplete="current-password"
              value={loginPassword}
              onChange={(e) => setLoginPassword(e.target.value)}
              required
            />
            <button
              type="submit"
              className="btn btn-primary"
              data-testid="login-submit"
              disabled={submitting}
            >
              {submitting ? 'Logging in…' : 'Log in'}
            </button>
          </form>
          <p className="hint">
            Demo account: <code>demo@example.com</code> / <code>demo1234</code>
          </p>
        </section>
      </main>
    );
  }

  return (
    <main className="page">
      <header className="topbar">
        <div>
          <p className="eyebrow">DevOps Semester Project</p>
          <h1>Task Manager</h1>
        </div>
        <div className="user-box">
          <span className="user-email">{email}</span>
          <button type="button" className="btn btn-ghost" data-testid="logout" onClick={logout}>
            Log out
          </button>
        </div>
      </header>

      {error && (
        <div className="alert" role="alert">
          {error}
        </div>
      )}

      <section className="card">
        <h2>Add an item</h2>
        <form onSubmit={handleAddItem} className="form">
          <label htmlFor="item-title">Title</label>
          <input
            id="item-title"
            data-testid="item-title"
            type="text"
            placeholder="e.g. Deploy to EC2"
            value={title}
            onChange={(e) => setTitle(e.target.value)}
            required
          />
          <label htmlFor="item-description">Description (optional)</label>
          <textarea
            id="item-description"
            data-testid="item-description"
            placeholder="Notes about this item…"
            value={description}
            onChange={(e) => setDescription(e.target.value)}
            rows={3}
          />
          <button
            type="submit"
            className="btn btn-primary"
            data-testid="add-item-submit"
            disabled={submitting}
          >
            {submitting ? 'Adding…' : 'Add item'}
          </button>
        </form>
      </section>

      <section className="card">
        <h2>Your items</h2>
        {loading ? (
          <p className="muted">Loading items…</p>
        ) : items.length === 0 ? (
          <p className="muted">No items yet. Add your first one above.</p>
        ) : null}
        <ul className="item-list" data-testid="item-list">
          {items.map((item) => (
            <li key={item.id} className="item-row" data-testid="item-row">
              <div className="item-body">
                <span className="item-title-text">{item.title}</span>
                {item.description && <span className="item-desc">{item.description}</span>}
                {item.created_at && (
                  <span className="item-date">
                    {new Date(item.created_at).toLocaleString()}
                  </span>
                )}
              </div>
              <button
                type="button"
                className="btn btn-danger"
                data-testid="item-delete"
                aria-label={`Delete ${item.title}`}
                onClick={() => handleDelete(item.id)}
              >
                Delete
              </button>
            </li>
          ))}
        </ul>
      </section>
    </main>
  );
}
