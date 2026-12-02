import { useState } from 'react';
import { api } from '../api.js';
import { REASONS, REPORT_STATUS, when } from '../labels.js';
import { ActionButton, Empty, Meta, Pill, SuspendButtons, UserStatusPill, useLoad } from './ui.jsx';

const PAGE = 20;

async function fetchReports(status, before) {
  const params = new URLSearchParams({ limit: String(PAGE) });
  if (status) params.set('status', status);
  if (before) params.set('before', before);
  const { data, meta } = await api('GET', `/admin/reports?${params}`);
  return { items: data, nextBefore: meta.nextBefore };
}

function ReportCard({ report }) {
  const reported = report.reported;
  const setStatus = (label, next, kind, done) =>
    report.status === next ? null : (
      <ActionButton
        kind={kind}
        run={() => api('PATCH', `/admin/reports/${report.id}`, { status: next })}
        done={done}
      >
        {label}
      </ActionButton>
    );
  return (
    <article className="card item">
      <div className="item-head">
        <span className="item-title">{REASONS[report.reason] || report.reason}</span>
        <Pill value={REPORT_STATUS[report.status] || [report.status, '']} />
      </div>
      <Meta
        rows={[
          ['Report', `#${report.id} · ${when(report.createdAt)}`],
          [
            'Reported',
            reported ? (
              <>
                {reported.displayName || 'No name'} (id {reported.userId}) · {reported.email}{' '}
                <UserStatusPill status={reported.status} /> · {reported.totalReports} report
                {reported.totalReports === 1 ? '' : 's'} in total
              </>
            ) : (
              'Account deleted'
            ),
          ],
          [
            'Reported by',
            report.reporter
              ? `${report.reporter.displayName || 'No name'} (id ${report.reporter.userId})`
              : 'Account deleted',
          ],
          report.connectionId && ['From chat', `connection #${report.connectionId}`],
          report.reviewedAt && ['Reviewed', when(report.reviewedAt)],
        ]}
      />
      {report.details && <p className="details">{report.details}</p>}
      <div className="actions">
        {setStatus('Start review', 'REVIEWING', 'ghost', `Report #${report.id} is being reviewed.`)}
        {setStatus('Action taken', 'ACTIONED', 'teal', `Report #${report.id} is closed: action taken.`)}
        {setStatus('Dismiss', 'DISMISSED', 'ghost', `Report #${report.id} is dismissed.`)}
        {reported && <SuspendButtons user={{ ...reported, role: 'USER' }} />}
      </div>
    </article>
  );
}

/** The report queue, newest first, filtered by status. */
export default function Reports({ refreshKey }) {
  const [status, setStatus] = useState('OPEN');
  const [page, setPage] = useLoad(() => fetchReports(status), [status, refreshKey]);
  const [loadingMore, setLoadingMore] = useState(false);

  async function more() {
    setLoadingMore(true);
    try {
      const next = await fetchReports(status, page.nextBefore);
      setPage({ items: [...page.items, ...next.items], nextBefore: next.nextBefore });
    } finally {
      setLoadingMore(false);
    }
  }

  return (
    <section aria-label="Reports">
      <div className="section-head">
        <h1>Reports</h1>
        <label className="inline-field">
          <span>Status</span>
          <select id="reports-status" value={status} onChange={(e) => setStatus(e.target.value)}>
            <option value="OPEN">Open</option>
            <option value="REVIEWING">Reviewing</option>
            <option value="ACTIONED">Action taken</option>
            <option value="DISMISSED">Dismissed</option>
            <option value="">All</option>
          </select>
        </label>
      </div>
      <div id="reports-list" className="list">
        {page?.items.map((report) => <ReportCard key={report.id} report={report} />)}
        {page && page.items.length === 0 && <Empty>No reports here.</Empty>}
      </div>
      {page?.nextBefore && (
        <button className="btn ghost block" type="button" disabled={loadingMore} onClick={more}>
          Load more
        </button>
      )}
    </section>
  );
}
