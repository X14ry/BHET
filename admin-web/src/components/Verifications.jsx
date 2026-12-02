import { useState } from 'react';
import { api } from '../api.js';
import { VERIFICATION, when } from '../labels.js';
import { ActionButton, Empty, Meta, Pill, useLoad } from './ui.jsx';

function VerificationCard({ v }) {
  const name = v.displayName || v.email;
  const review = (label, status, kind, done) => (
    <ActionButton
      kind={kind}
      run={() => api('PATCH', `/admin/users/${v.userId}/verification`, { status })}
      done={done}
    >
      {label}
    </ActionButton>
  );
  return (
    <article className="card item">
      <div className="item-head">
        <span className="item-title">{name}</span>
        <Pill value={VERIFICATION[v.status] || [v.status, '']} />
      </div>
      <Meta
        rows={[
          ['User', `id ${v.userId} · ${v.email}`],
          ['Selfie', v.selfieDone ? 'Done' : 'Not done'],
          ['Photo ID', v.idDocumentDone ? 'Done' : 'Not done'],
          ['Sent for review', when(v.submittedAt)],
          v.reviewedAt && ['Reviewed', when(v.reviewedAt)],
        ]}
      />
      {v.status === 'PENDING' && (
        <div className="actions">
          {review('Approve', 'VERIFIED', 'teal', `${name} is verified.`)}
          {review('Reject', 'REJECTED', 'danger', `${name}'s verification was rejected.`)}
        </div>
      )}
    </article>
  );
}

/** The demo identity verifications: the queue (oldest first) or the reviewed ones. */
export default function Verifications({ refreshKey }) {
  const [status, setStatus] = useState('PENDING');
  const [items] = useLoad(
    async () => (await api('GET', `/admin/verifications?status=${status}`)).data,
    [status, refreshKey],
  );
  return (
    <section aria-label="Verifications">
      <div className="section-head">
        <h1>Identity verification</h1>
        <label className="inline-field">
          <span>Status</span>
          <select
            id="verifications-status"
            value={status}
            onChange={(e) => setStatus(e.target.value)}
          >
            <option value="PENDING">Waiting for review</option>
            <option value="VERIFIED">Verified</option>
            <option value="REJECTED">Rejected</option>
          </select>
        </label>
      </div>
      <p className="notice">
        Demo verification: no photo or document is uploaded. Approve only to show the
        &quot;Verified&quot; badge in the demo.
      </p>
      <div id="verifications-list" className="list">
        {items?.map((v) => <VerificationCard key={v.userId} v={v} />)}
        {items && items.length === 0 && <Empty>Nothing here.</Empty>}
      </div>
    </section>
  );
}
