import { useCallback, useEffect, useState } from 'react';
import { api, currentSession, setSignedOutHandler, signOut } from './api.js';
import Activities from './components/Activities.jsx';
import Brand from './components/Brand.jsx';
import Dashboard from './components/Dashboard.jsx';
import DevTools from './components/DevTools.jsx';
import Login from './components/Login.jsx';
import Money from './components/Money.jsx';
import Reports from './components/Reports.jsx';
import Users from './components/Users.jsx';
import Verifications from './components/Verifications.jsx';
import { ActionsProvider, ToastProvider, useToast } from './components/ui.jsx';

const TABS = [
  ['dashboard', 'Dashboard'],
  ['reports', 'Reports'],
  ['verifications', 'Verifications'],
  ['users', 'Users'],
  ['activities', 'Activities'],
  ['money', 'Money'],
];

function Badge({ id, count }) {
  if (!count) return null;
  return (
    <span id={id} className="badge" aria-label={`${count} waiting`}>
      {count}
    </span>
  );
}

/** The signed-in panel: top bar, tabs and the open tab. */
function Panel({ session, onSignOut }) {
  const toast = useToast();
  const [tab, setTab] = useState('dashboard');
  const [summary, setSummary] = useState(null);
  // Developer tools exist only on a server that is not in production (404 there).
  const [devStatus, setDevStatus] = useState(null);
  // Bumped after every action, so the open list reloads.
  const [refreshKey, setRefreshKey] = useState(0);

  const loadSummary = useCallback(async () => {
    try {
      setSummary((await api('GET', '/admin/summary')).data);
    } catch (err) {
      if (err.code !== 'SIGNED_OUT') toast(err.message, true);
    }
    try {
      setDevStatus((await api('GET', '/admin/dev/status')).data);
    } catch {
      setDevStatus(null);
    }
  }, [toast]);

  const tabs = devStatus ? [...TABS, ['dev', 'Developer tools']] : TABS;

  useEffect(() => {
    loadSummary();
  }, [loadSummary]);

  const refresh = useCallback(async () => {
    setRefreshKey((k) => k + 1);
    await loadSummary();
  }, [loadSummary]);

  const open = (next) => {
    setTab(next);
    if (next === 'dashboard') loadSummary();
  };

  return (
    <ActionsProvider value={refresh}>
      <header className="topbar">
        <Brand />
        {devStatus && (
          <span id="env-badge" className="env-badge" title="Developer tools are on">
            {devStatus.environment} · eSewa {devStatus.esewaMode.toLowerCase()}
          </span>
        )}
        <div className="who">
          <span id="who-email" className="muted">
            {session.email}
          </span>
          <button id="logout" className="btn ghost small" type="button" onClick={onSignOut}>
            Sign out
          </button>
        </div>
      </header>
      <nav className="tabs" role="tablist" aria-label="Sections">
        {tabs.map(([id, label]) => (
          <button
            key={id}
            role="tab"
            data-tab={id}
            aria-selected={tab === id}
            onClick={() => open(id)}
          >
            {label}
            {id === 'reports' && <Badge id="badge-reports" count={summary?.reports.open} />}
            {id === 'verifications' && (
              <Badge id="badge-verifications" count={summary?.pendingVerifications} />
            )}
          </button>
        ))}
      </nav>
      <main className="content" role="tabpanel">
        {tab === 'dashboard' && <Dashboard summary={summary} onOpen={open} />}
        {tab === 'reports' && <Reports refreshKey={refreshKey} />}
        {tab === 'verifications' && <Verifications refreshKey={refreshKey} />}
        {tab === 'users' && <Users refreshKey={refreshKey} />}
        {tab === 'activities' && <Activities refreshKey={refreshKey} />}
        {tab === 'money' && <Money refreshKey={refreshKey} />}
        {tab === 'dev' && devStatus && <DevTools status={devStatus} refreshKey={refreshKey} />}
      </main>
    </ActionsProvider>
  );
}

export default function App() {
  const [session, setSession] = useState(currentSession);
  const [notice, setNotice] = useState('');

  useEffect(() => {
    setSignedOutHandler((message) => {
      setNotice(message);
      setSession(null);
    });
  }, []);

  return (
    <ToastProvider>
      {session ? (
        <Panel
          session={session}
          onSignOut={async () => {
            setNotice('');
            setSession(null);
            await signOut();
          }}
        />
      ) : (
        <Login
          notice={notice}
          onSignedIn={(next) => {
            setNotice('');
            setSession(next);
          }}
        />
      )}
    </ToastProvider>
  );
}
