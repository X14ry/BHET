import { useState } from 'react';
import { api } from '../api.js';
import { BOOKING_STATUS, PAYMENT_METHOD, SESSION_STATUS, nepalTime, npr, when } from '../labels.js';
import { Empty, Pill, useAction, useLoad } from './ui.jsx';

const sessionPath = (activityId, startsAt) =>
  `/admin/activities/${activityId}/bookings?startsAt=${encodeURIComponent(startsAt)}`;

function paidText(booking) {
  if (booking.amountNpr === 0) return 'Free';
  if (!booking.payment) return npr(booking.amountNpr);
  const method = PAYMENT_METHOD[booking.payment.method] || booking.payment.method;
  const state = booking.payment.status === 'COMPLETE' ? '' : ` (${booking.payment.status.toLowerCase()})`;
  return `${npr(booking.amountNpr)} · ${method}${state}${booking.payment.simulated ? ' · simulated' : ''}`;
}

/** Everyone who booked one session, with "Cancel and refund" per booking. */
function Attendees({ activityId, startsAt, refreshKey }) {
  const [people] = useLoad(
    async () => (await api('GET', sessionPath(activityId, startsAt))).data,
    [activityId, startsAt, refreshKey],
  );
  const [busy, run] = useAction();

  function cancel(booking) {
    const reason = window.prompt(
      `Cancel ${booking.reference} (${booking.attendeeName})?` +
        (booking.status === 'CONFIRMED' && booking.amountNpr > 0
          ? ` ${npr(booking.amountNpr)} goes back to their wallet.`
          : '') +
        '\n\nReason (they will see it, optional):',
      '',
    );
    if (reason === null) return;
    run(
      () => api('POST', `/admin/bookings/${booking.id}/cancel`, { reason: reason.trim() || null }),
      (b) =>
        b.refundedNpr > 0
          ? `${b.reference} is cancelled; ${npr(b.refundedNpr)} refunded to the wallet.`
          : `${b.reference} is cancelled.`,
    );
  }

  if (!people) return <p className="muted small-text">Loading…</p>;
  if (people.length === 0) return <p className="muted small-text">Nobody has booked this session.</p>;
  return (
    <div className="table-wrap">
      <table className="table attendees">
        <thead>
          <tr>
            <th>Booking</th>
            <th>Person</th>
            <th>Status</th>
            <th>Paid</th>
            <th className="num">Refunded</th>
            <th>
              <span className="sr-only">Actions</span>
            </th>
          </tr>
        </thead>
        <tbody>
          {people.map((b) => (
            <tr key={b.id}>
              <td>
                <span className="strong">{b.reference}</span>
                <span className="sub">booked {when(b.createdAt)}</span>
              </td>
              <td>
                {b.attendeeName}
                <span className="sub">
                  {b.user.displayName ? `${b.user.displayName} · ` : ''}
                  {b.user.email}
                </span>
                {b.contactPhone && <span className="sub">Phone {b.contactPhone}</span>}
                {b.notes && <span className="sub">“{b.notes}”</span>}
              </td>
              <td>
                <Pill value={BOOKING_STATUS[b.status] || [b.status, '']} />
                {b.cancelledByBhet && (
                  <span className="sub">
                    by BHET{b.cancelReason ? `: ${b.cancelReason}` : ''}
                  </span>
                )}
              </td>
              <td>{paidText(b)}</td>
              <td className="num">{b.refundedNpr > 0 ? npr(b.refundedNpr) : '—'}</td>
              <td>
                {b.canCancel && (
                  <button
                    className="btn small ghost"
                    type="button"
                    disabled={busy}
                    onClick={() => cancel(b)}
                  >
                    {b.status === 'CONFIRMED' && b.amountNpr > 0 ? 'Cancel and refund' : 'Cancel'}
                  </button>
                )}
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

/** "Cancel this session": a reason, what it will do, and a confirm button. */
function CancelSession({ activity, session, onClose }) {
  const [reason, setReason] = useState('');
  const [busy, run] = useAction();
  const refund = session.confirmed * activity.priceNpr;
  const people = session.confirmed + session.holding;

  async function submit(e) {
    e.preventDefault();
    const done = await run(
      () =>
        api('POST', `/admin/activities/${activity.id}/sessions/cancel`, {
          startsAt: session.startsAt,
          reason: reason.trim() || null,
        }),
      (r) =>
        `Session cancelled. ${r.cancelledBookings} place${r.cancelledBookings === 1 ? '' : 's'} cancelled` +
        (r.refundedNpr > 0 ? `, ${npr(r.refundedNpr)} refunded to wallets.` : '.'),
    );
    if (done) onClose();
  }

  return (
    <form className="cancel-session" onSubmit={submit}>
      <p className="notice">
        {people === 0
          ? 'Nobody has booked this session. Cancelling stops anyone booking it.'
          : `This cancels ${people} place${people === 1 ? '' : 's'}` +
            (refund > 0 ? ` and refunds ${npr(refund)} to wallets at once` : '') +
            '. Everyone is notified. Nobody can book this session until you reopen it.'}
      </p>
      <label className="field">
        <span>Reason (people see it)</span>
        <input
          value={reason}
          maxLength={200}
          placeholder="e.g. The venue is closed for a festival"
          onChange={(e) => setReason(e.target.value)}
        />
      </label>
      <div className="actions">
        <button className="btn danger small" type="submit" disabled={busy}>
          Cancel this session
        </button>
        <button className="btn ghost small" type="button" onClick={onClose}>
          Keep it
        </button>
      </div>
    </form>
  );
}

function placesText(s) {
  const base = `${s.placesTaken} of ${s.capacity}`;
  const extra = [
    s.holding > 0 && `${s.holding} waiting for eSewa`,
    s.cancelledBookings > 0 && `${s.cancelledBookings} cancelled`,
  ].filter(Boolean);
  return extra.length ? `${base} (${extra.join(', ')})` : base;
}

/** Every session of one activity: places taken, who booked, cancel or reopen. */
export default function Sessions({ activity, refreshKey, onBack }) {
  const [data] = useLoad(
    async () => (await api('GET', `/admin/activities/${activity.id}/sessions`)).data,
    [activity.id, refreshKey],
  );
  const [onlyBooked, setOnlyBooked] = useState(false);
  const [open, setOpen] = useState(null); // startsAt whose people are shown
  const [cancelling, setCancelling] = useState(null); // startsAt being cancelled
  const [busy, run] = useAction();

  const sessions = (data?.sessions || []).filter(
    (s) => !onlyBooked || s.placesTaken > 0 || s.cancelledBookings > 0 || s.cancellation,
  );

  return (
    <section aria-label={`Sessions of ${activity.title}`}>
      <div className="section-head">
        <h1>{activity.title}: sessions</h1>
        <button className="btn ghost small" type="button" onClick={onBack}>
          Back to activities
        </button>
      </div>
      <p className="muted small-text">
        Times are Nepal time. Cancelling a session refunds every paid place to the person’s BHET
        wallet at once and tells them why.
      </p>
      <label className="inline-field check">
        <input
          id="sessions-only-booked"
          type="checkbox"
          checked={onlyBooked}
          onChange={(e) => setOnlyBooked(e.target.checked)}
        />
        Only sessions with bookings or cancellations
      </label>
      <div id="sessions-list" className="list">
        {data && sessions.length === 0 && <Empty>No sessions to show.</Empty>}
        {sessions.map((s) => (
          <article key={s.startsAt} className="card item session">
            <div className="item-head">
              <span className="item-title">{nepalTime(s.startsAt)}</span>
              <Pill value={SESSION_STATUS[s.status] || [s.status, '']} />
            </div>
            <p className="small-text">
              Places taken: {placesText(s)}
              {!s.onSchedule && ' · no longer a weekly time'}
            </p>
            {s.cancellation && (
              <p className="small-text muted">
                Cancelled {when(s.cancellation.cancelledAt)}
                {s.cancellation.cancelledBy ? ` by ${s.cancellation.cancelledBy.email}` : ''}
                {s.cancellation.reason ? `: “${s.cancellation.reason}”` : ''}
              </p>
            )}
            <div className="actions">
              <button
                className="btn small outline"
                type="button"
                aria-expanded={open === s.startsAt}
                onClick={() => setOpen(open === s.startsAt ? null : s.startsAt)}
              >
                {open === s.startsAt ? 'Hide people' : 'People'}
              </button>
              {s.canCancel && cancelling !== s.startsAt && (
                <button
                  className="btn small ghost"
                  type="button"
                  onClick={() => setCancelling(s.startsAt)}
                >
                  Cancel session…
                </button>
              )}
              {s.canReopen && (
                <button
                  className="btn small teal"
                  type="button"
                  disabled={busy}
                  onClick={() =>
                    run(
                      () =>
                        api('POST', `/admin/activities/${activity.id}/sessions/reopen`, {
                          startsAt: s.startsAt,
                        }),
                      'Session reopened. People can book it again.',
                    )
                  }
                >
                  Reopen
                </button>
              )}
            </div>
            {cancelling === s.startsAt && (
              <CancelSession
                activity={data.activity}
                session={s}
                onClose={() => setCancelling(null)}
              />
            )}
            {open === s.startsAt && (
              <Attendees activityId={activity.id} startsAt={s.startsAt} refreshKey={refreshKey} />
            )}
          </article>
        ))}
      </div>
    </section>
  );
}
