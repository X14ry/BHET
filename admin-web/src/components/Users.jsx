import { useState } from 'react';
import { api } from '../api.js';
import { VERIFICATION, when } from '../labels.js';
import { Empty, Meta, Pill, SuspendButtons, UserStatusPill, useLoad } from './ui.jsx';

const PAGE = 20;

async function fetchUsers({ q, status }, before) {
  const params = new URLSearchParams({ limit: String(PAGE) });
  if (q) params.set('q', q);
  if (status) params.set('status', status);
  if (before) params.set('before', before);
  const { data, meta } = await api('GET', `/admin/users?${params}`);
  return { items: data, nextBefore: meta.nextBefore };
}

function UserCard({ user }) {
  return (
    <article className="card item">
      <div className="item-head">
        <span className="item-title">{user.displayName || 'No name yet'}</span>
        <span>
          {user.role === 'ADMIN' && <Pill value={['Moderator', 'ok']} />}{' '}
          <UserStatusPill status={user.status} />
        </span>
      </div>
      <Meta
        rows={[
          ['User', `id ${user.userId} · ${user.email}`],
          ['Email confirmed', user.emailVerified ? 'Yes' : 'No'],
          ['Verification', <Pill value={VERIFICATION[user.verification] || [user.verification, '']} />],
          ['Reports against', String(user.totalReports)],
          ['Joined', when(user.createdAt)],
          ['Last active', when(user.lastActiveAt)],
        ]}
      />
      <div className="actions">
        <SuspendButtons user={user} />
      </div>
    </article>
  );
}

/** Search accounts by email, name or id; suspend or reinstate. */
export default function Users({ refreshKey }) {
  const [q, setQ] = useState('');
  const [filter, setFilter] = useState({ q: '', status: '' });
  const [page, setPage] = useLoad(() => fetchUsers(filter), [filter, refreshKey]);
  const [loadingMore, setLoadingMore] = useState(false);

  async function more() {
    setLoadingMore(true);
    try {
      const next = await fetchUsers(filter, page.nextBefore);
      setPage({ items: [...page.items, ...next.items], nextBefore: next.nextBefore });
    } finally {
      setLoadingMore(false);
    }
  }

  return (
    <section aria-label="Users">
      <div className="section-head">
        <h1>Users</h1>
      </div>
      <form
        id="users-form"
        className="filters"
        onSubmit={(e) => {
          e.preventDefault();
          setFilter({ ...filter, q: q.trim() });
        }}
      >
        <label className="field grow">
          <span>Search</span>
          <input
            id="users-q"
            type="search"
            placeholder="Email, name or user id"
            value={q}
            onChange={(e) => setQ(e.target.value)}
          />
        </label>
        <label className="field">
          <span>Status</span>
          <select
            id="users-status"
            value={filter.status}
            onChange={(e) => setFilter({ ...filter, status: e.target.value })}
          >
            <option value="">Any</option>
            <option value="ACTIVE">Active</option>
            <option value="SUSPENDED">Suspended</option>
          </select>
        </label>
        <button className="btn primary" type="submit">
          Search
        </button>
      </form>
      <div id="users-list" className="list">
        {page?.items.map((user) => <UserCard key={user.userId} user={user} />)}
        {page && page.items.length === 0 && <Empty>No users match.</Empty>}
      </div>
      {page?.nextBefore && (
        <button className="btn ghost block" type="button" disabled={loadingMore} onClick={more}>
          Load more
        </button>
      )}
    </section>
  );
}
