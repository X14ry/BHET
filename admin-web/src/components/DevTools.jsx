import { useState } from 'react';
import { api } from '../api.js';
import { SESSION_STATUS, nepalTime, npr } from '../labels.js';
import { Meta, useAction, useLoad } from './ui.jsx';

/** Fill one session with demo attendees, through the real booking flow. */
function FillSession({ refreshKey }) {
  const [activities] = useLoad(
    async () => (await api('GET', '/admin/activities?status=ACTIVE')).data,
    [refreshKey],
  );
  const [activityId, setActivityId] = useState('');
  const [startsAt, setStartsAt] = useState('');
  const [count, setCount] = useState('3');
  const [holds, setHolds] = useState('0');
  const [sessions] = useLoad(
    async () =>
      activityId
        ? (await api('GET', `/admin/activities/${activityId}/sessions`)).data.sessions.filter(
            (s) => s.status === 'OPEN',
          )
        : [],
    [activityId, refreshKey],
  );
  const [busy, run] = useAction();
  const activity = activities?.find((a) => String(a.id) === activityId);
  const free = activity?.priceNpr === 0;

  function submit(e) {
    e.preventDefault();
    run(
      () =>
        api('POST', `/admin/dev/activities/${activityId}/demo-bookings`, {
          ...(startsAt && { startsAt }),
          count: Number(count),
          holds: free ? 0 : Number(holds),
        }),
      (r) =>
        `${nepalTime(r.startsAt)}: ${r.confirmed} booked, ${r.holding} waiting for eSewa` +
        (r.stoppedBecause === 'SESSION_FULL' ? ' (the session is now full).' : '.'),
    );
  }

  return (
    <form id="dev-fill" className="card item" onSubmit={submit}>
      <h2>Fill a session with demo attendees</h2>
      <p className="muted small-text">
        Creates test accounts that book through the real booking code: confirmed places (paid
        from simulated wallet money) and, for paid activities, eSewa holds waiting for payment.
        Then open the activity’s sessions to try cancelling and refunds.
      </p>
      <div className="form-grid">
        <label className="field">
          <span>Activity</span>
          <select
            id="dev-activity"
            required
            value={activityId}
            onChange={(e) => {
              setActivityId(e.target.value);
              setStartsAt('');
            }}
          >
            <option value="">Choose an activity</option>
            {activities?.map((a) => (
              <option key={a.id} value={a.id}>
                {a.title} ({a.priceNpr === 0 ? 'free' : npr(a.priceNpr)})
              </option>
            ))}
          </select>
        </label>
        <label className="field">
          <span>Session</span>
          <select
            id="dev-session"
            value={startsAt}
            disabled={!activityId}
            onChange={(e) => setStartsAt(e.target.value)}
          >
            <option value="">The next one</option>
            {sessions?.map((s) => (
              <option key={s.startsAt} value={s.startsAt}>
                {nepalTime(s.startsAt)} · {s.placesTaken}/{s.capacity} ·{' '}
                {SESSION_STATUS[s.status][0]}
              </option>
            ))}
          </select>
        </label>
        <label className="field">
          <span>Confirmed places</span>
          <input
            id="dev-count"
            type="number"
            min={0}
            max={50}
            value={count}
            onChange={(e) => setCount(e.target.value)}
          />
        </label>
        <label className="field">
          <span>eSewa holds{free ? ' (paid activities only)' : ''}</span>
          <input
            id="dev-holds"
            type="number"
            min={0}
            max={50}
            disabled={free}
            value={free ? '0' : holds}
            onChange={(e) => setHolds(e.target.value)}
          />
        </label>
      </div>
      <div className="actions">
        <button className="btn primary" type="submit" disabled={busy || !activityId}>
          Add demo bookings
        </button>
      </div>
    </form>
  );
}

/** Simulated wallet money for any account (for example your own test login). */
function WalletCredit() {
  const [userId, setUserId] = useState('');
  const [amount, setAmount] = useState('1000');
  const [busy, run] = useAction();
  return (
    <form
      id="dev-wallet"
      className="card item"
      onSubmit={(e) => {
        e.preventDefault();
        run(
          () =>
            api('POST', '/admin/dev/wallet-credit', {
              userId: Number(userId),
              amountNpr: Number(amount),
            }),
          (r) => `Added ${npr(r.creditedNpr)}. User ${r.userId} now has ${npr(r.balanceNpr)}.`,
        );
      }}
    >
      <h2>Add simulated wallet money</h2>
      <p className="muted small-text">
        To try wallet payments in the app without eSewa. Find the user id in Users. It is marked
        as simulated, so revenue never counts it as real money.
      </p>
      <div className="filters">
        <label className="field">
          <span>User id</span>
          <input
            id="dev-user"
            type="number"
            min={1}
            required
            value={userId}
            onChange={(e) => setUserId(e.target.value)}
          />
        </label>
        <label className="field">
          <span>Amount (Rs 100 to 25,000)</span>
          <input
            id="dev-amount"
            type="number"
            min={100}
            max={25000}
            required
            value={amount}
            onChange={(e) => setAmount(e.target.value)}
          />
        </label>
        <button className="btn primary" type="submit" disabled={busy || !userId}>
          Add money
        </button>
      </div>
    </form>
  );
}

/** Only shown when the server is not in production (GET /admin/dev/status answers). */
export default function DevTools({ status, refreshKey }) {
  const [busy, run] = useAction();
  return (
    <section aria-label="Developer tools">
      <div className="section-head">
        <h1>Developer tools</h1>
      </div>
      <p className="notice">
        For developing and testing only. These tools don’t exist on a production server
        (NODE_ENV=production).
      </p>
      <div className="list">
        <article id="dev-status" className="card item">
          <h2>This server</h2>
          <Meta
            rows={[
              ['Environment', status.environment],
              ['eSewa', status.esewaMode === 'TEST' ? 'Test mode (sandbox)' : 'Live'],
              ['Push (Firebase)', status.pushEnabled ? 'On' : 'Off'],
              [
                'Sign-up codes',
                status.devOtpInResponses
                  ? 'Returned in API responses (devOtp) and printed in the server console'
                  : 'Printed in the server console only',
              ],
              ['Demo attendees', String(status.demoAttendees)],
            ]}
          />
          <div className="actions">
            <button
              id="dev-remove"
              className="btn small danger"
              type="button"
              disabled={busy || status.demoAttendees === 0}
              onClick={() => {
                if (
                  window.confirm(
                    `Delete all ${status.demoAttendees} demo attendees with their bookings, payments and wallets?`,
                  )
                ) {
                  run(
                    () => api('DELETE', '/admin/dev/demo-attendees'),
                    (r) => `${r.deleted} demo attendees removed.`,
                  );
                }
              }}
            >
              Remove demo attendees
            </button>
          </div>
        </article>
        <FillSession refreshKey={refreshKey} />
        <WalletCredit />
      </div>
    </section>
  );
}
