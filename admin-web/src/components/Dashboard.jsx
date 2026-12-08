import { npr } from '../labels.js';

/** The counts; each tile opens its tab. */
export default function Dashboard({ summary, onOpen }) {
  const tiles = summary
    ? [
        [summary.reports.open, 'Open reports', 'reports'],
        [summary.reports.reviewing, 'Reports being reviewed', 'reports'],
        [summary.pendingVerifications, 'Verifications to review', 'verifications'],
        [summary.users.active, 'Active users', 'users'],
        [summary.users.suspended, 'Suspended users', 'users'],
        [npr(summary.revenue?.receivedNpr ?? 0), 'Money in (eSewa, all time)', 'money'],
      ]
    : [];
  return (
    <section aria-label="Dashboard">
      <h1>Dashboard</h1>
      <div id="stats" className="stats">
        {tiles.map(([value, label, tab]) => (
          <button key={label} className="card stat" type="button" onClick={() => onOpen(tab)}>
            <span className="value">{value}</span>
            <span className="label">{label}</span>
          </button>
        ))}
      </div>
      <p className="muted small-text">Every action here is written to the audit log with your account.</p>
    </section>
  );
}
