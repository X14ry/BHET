import { useState } from 'react';
import { signIn } from '../api.js';
import Brand from './Brand.jsx';

/** Sign in with a BHET account; only moderators get in. */
export default function Login({ notice, onSignedIn }) {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState(notice || '');
  const [busy, setBusy] = useState(false);

  async function submit(event) {
    event.preventDefault();
    setError('');
    setBusy(true);
    try {
      const session = await signIn(email.trim(), password);
      setPassword('');
      onSignedIn(session);
    } catch (err) {
      setError(err.message);
    } finally {
      setBusy(false);
    }
  }

  return (
    <main className="login">
      <form id="login-form" className="card login-card" noValidate onSubmit={submit}>
        <Brand />
        <h1>Moderator sign in</h1>
        <p className="muted">Use a BHET account with the moderator role.</p>
        <label className="field">
          <span>Email</span>
          <input
            id="login-email"
            type="email"
            autoComplete="username"
            required
            value={email}
            onChange={(e) => setEmail(e.target.value)}
          />
        </label>
        <label className="field">
          <span>Password</span>
          <input
            id="login-password"
            type="password"
            autoComplete="current-password"
            required
            value={password}
            onChange={(e) => setPassword(e.target.value)}
          />
        </label>
        {error && (
          <p id="login-error" className="form-error" role="alert">
            {error}
          </p>
        )}
        <button className="btn primary block" type="submit" disabled={busy}>
          {busy ? 'Signing in…' : 'Sign in'}
        </button>
        <p className="hint">
          No moderator yet? On the server run <code>npm run create-admin -- admin@bhet.local</code> in{' '}
          <code>backend/</code>.
        </p>
      </form>
    </main>
  );
}
