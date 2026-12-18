import { createContext, useCallback, useContext, useEffect, useRef, useState } from 'react';
import { api } from '../api.js';
import { USER_STATUS } from '../labels.js';

// ---------- Toast ----------
const ToastContext = createContext(() => {});

/** Shows one short message at a time at the bottom (announced to screen readers). */
export function ToastProvider({ children }) {
  const [toast, setToast] = useState(null);
  const timer = useRef();
  const show = useCallback((message, isError = false) => {
    setToast({ message, isError });
    clearTimeout(timer.current);
    timer.current = setTimeout(() => setToast(null), 4000);
  }, []);
  useEffect(() => () => clearTimeout(timer.current), []);
  return (
    <ToastContext.Provider value={show}>
      {children}
      <div
        id="toast"
        className={`toast${toast?.isError ? ' error' : ''}`}
        role="status"
        aria-live="polite"
        hidden={!toast}
      >
        {toast?.message}
      </div>
    </ToastContext.Provider>
  );
}

export const useToast = () => useContext(ToastContext);

// ---------- Actions ----------
const ActionsContext = createContext(() => {});

/** `refresh()` reloads the open tab and the counts after an action. */
export const ActionsProvider = ActionsContext.Provider;

/** The `refresh()` above, for forms that save outside an ActionButton. */
export const useRefresh = () => useContext(ActionsContext);

/**
 * `[busy, run]`: `run(work, done)` runs one API action, then shows [done]
 * (a text, or a function of the result) or the server's error, and refreshes.
 */
export function useAction() {
  const [busy, setBusy] = useState(false);
  const toast = useToast();
  const refresh = useContext(ActionsContext);
  async function run(work, done) {
    setBusy(true);
    try {
      const response = await work();
      // API answers are { data }: hand over the data itself.
      const result = response && 'data' in response ? response.data : response;
      toast(typeof done === 'function' ? done(result) : done);
      await refresh();
      return result ?? true;
    } catch (err) {
      toast(err.message, true);
      return null;
    } finally {
      setBusy(false);
    }
  }
  return [busy, run];
}

/**
 * A button that runs one API action: disabled while it runs, then shows
 * [done] (or the server's error) and refreshes the page data.
 */
export function ActionButton({ kind = 'ghost', confirm, run, done, children }) {
  const [busy, setBusy] = useState(false);
  const toast = useToast();
  const refresh = useContext(ActionsContext);
  async function onClick() {
    if (confirm && !window.confirm(confirm)) return;
    setBusy(true);
    try {
      await run();
      toast(done);
      await refresh();
    } catch (err) {
      toast(err.message, true);
    } finally {
      setBusy(false);
    }
  }
  return (
    <button className={`btn small ${kind}`} type="button" disabled={busy} onClick={onClick}>
      {children}
    </button>
  );
}

/** Suspend or reinstate a user (never offered for moderators). */
export function SuspendButtons({ user }) {
  if (!user || user.role === 'ADMIN') return null;
  const name = user.displayName || user.email || `user ${user.userId}`;
  if (user.status === 'SUSPENDED') {
    return (
      <ActionButton
        kind="outline"
        run={() => api('POST', `/admin/users/${user.userId}/unsuspend`)}
        done={`${name} can use BHET again.`}
      >
        Reinstate
      </ActionButton>
    );
  }
  return (
    <ActionButton
      kind="danger"
      confirm={`Suspend ${name}? They are signed out at once and their chats are hidden from others.`}
      run={() => api('POST', `/admin/users/${user.userId}/suspend`)}
      done={`${name} is suspended.`}
    >
      Suspend
    </ActionButton>
  );
}

// ---------- Display ----------
export function Pill({ value }) {
  const [label, tone] = value;
  return <span className={`pill ${tone || ''}`}>{label}</span>;
}

export const UserStatusPill = ({ status }) => <Pill value={USER_STATUS[status] || [status, '']} />;

/** Label/value rows; falsy rows are skipped. */
export function Meta({ rows }) {
  return (
    <dl className="meta">
      {rows.filter(Boolean).map(([term, value]) => (
        <div key={term} className="meta-row">
          <dt>{term}</dt>
          <dd>{value}</dd>
        </div>
      ))}
    </dl>
  );
}

export function Empty({ children }) {
  return <div className="card empty">{children}</div>;
}

/**
 * Loads data with [load] whenever [deps] change; a failure shows as a toast.
 * Returns [data, setData].
 */
export function useLoad(load, deps) {
  const [data, setData] = useState(null);
  const toast = useToast();
  useEffect(() => {
    let live = true;
    load()
      .then((value) => live && setData(value))
      .catch((err) => {
        if (live && err.code !== 'SIGNED_OUT') toast(err.message, true);
      });
    return () => {
      live = false;
    };
    // The caller lists what `load` depends on (like useEffect's own list).
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, deps);
  return [data, setData];
}
