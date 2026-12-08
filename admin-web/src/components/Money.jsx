import { useState } from 'react';
import { api } from '../api.js';
import {
  BOOKING_STATUS,
  PAYMENT_METHOD,
  PAYMENT_STATUS,
  RANGES,
  npr,
  rangeFor,
  when,
} from '../labels.js';
import { Empty, Pill, useLoad } from './ui.jsx';

const PAGE = 25;

function query(params) {
  const search = new URLSearchParams();
  for (const [key, value] of Object.entries(params)) if (value) search.set(key, value);
  return search.toString();
}

async function fetchPayments(filter, range, before) {
  const { data, meta } = await api(
    'GET',
    `/admin/payments?${query({ ...filter, ...range, limit: String(PAGE), before })}`,
  );
  return { items: data, nextBefore: meta.nextBefore };
}

function Stat({ id, value, label, note }) {
  return (
    <div id={id} className="card stat static">
      <span className="value">{value}</span>
      <span className="label">{label}</span>
      {note && <span className="note">{note}</span>}
    </div>
  );
}

/** The totals for the chosen range. */
function Totals({ revenue }) {
  const { received, events, walletHeldNpr } = revenue;
  return (
    <>
      <div id="money-stats" className="stats">
        <Stat
          id="stat-received"
          value={npr(received.totalNpr)}
          label="Money in (eSewa)"
          note={`${received.count} payment${received.count === 1 ? '' : 's'} · activities ${npr(
            received.bookingsNpr,
          )} · wallet top-ups ${npr(received.topUpsNpr)}`}
        />
        <Stat
          id="stat-events"
          value={npr(events.netNpr)}
          label="Spent on activities"
          note={`${events.paidBookings} paid booking${events.paidBookings === 1 ? '' : 's'} · ${npr(
            events.fromWalletNpr,
          )} from wallets`}
        />
        <Stat id="stat-refunded" value={npr(events.refundedNpr)} label="Refunded to wallets" />
        <Stat
          id="stat-wallets"
          value={npr(walletHeldNpr)}
          label="Held in user wallets"
          note="Right now, whatever the dates"
        />
      </div>
      {received.simulatedNpr > 0 && (
        <p id="money-simulated" className="notice">
          {npr(received.simulatedNpr)} of the money in was paid with the test-mode “Simulate
          payment” button. It is not real money.
        </p>
      )}
    </>
  );
}

/** Each activity's takings; choosing one filters the payments below. */
function ByActivity({ rows, selected, onSelect }) {
  return (
    <div className="card table-wrap">
      <table id="money-activities" className="table wide">
        <caption className="sr-only">Money per activity</caption>
        <thead>
          <tr>
            <th scope="col">Activity</th>
            <th scope="col" className="num">
              Price
            </th>
            <th scope="col" className="num">
              Paid bookings
            </th>
            <th scope="col" className="num">
              People
            </th>
            <th scope="col" className="num">
              Paid
            </th>
            <th scope="col" className="num">
              Refunded
            </th>
            <th scope="col" className="num">
              Net
            </th>
          </tr>
        </thead>
        <tbody>
          {rows.map((row) => {
            const active = String(row.activityId) === selected;
            return (
              <tr key={row.activityId} className={active ? 'selected' : undefined}>
                <th scope="row">
                  <button
                    type="button"
                    className="link"
                    aria-pressed={active}
                    onClick={() => onSelect(active ? '' : String(row.activityId))}
                  >
                    {row.title}
                  </button>
                  {!row.isActive && <span className="muted small-text"> (hidden)</span>}
                </th>
                <td className="num">{row.priceNpr ? npr(row.priceNpr) : 'Free'}</td>
                <td className="num">{row.paidBookings}</td>
                <td className="num">{row.payers}</td>
                <td className="num">{npr(row.grossNpr)}</td>
                <td className="num">{row.refundedNpr ? `−${npr(row.refundedNpr)}` : '—'}</td>
                <td className="num strong">{npr(row.netNpr)}</td>
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}

function PaymentRow({ payment }) {
  const { user, booking, activity } = payment;
  const deleted = user.status === 'DELETED';
  return (
    <tr>
      <td data-label="When">{when(payment.completedAt || payment.createdAt)}</td>
      <td data-label="Who">
        <div>
          <span className="strong">
            {deleted ? 'Deleted account' : user.displayName || 'No name yet'}
          </span>
          <span className="sub">
            id {user.userId} · {user.email}
          </span>
        </div>
      </td>
      <td data-label="For">
        {activity ? (
          <div>
            <span className="strong">{activity.title}</span>
            <span className="sub">
              {booking.reference} · session {when(booking.startsAt)}
              {booking.attendeeName ? ` · for ${booking.attendeeName}` : ''}
            </span>
          </div>
        ) : (
          <span className="strong">Wallet top-up</span>
        )}
      </td>
      <td data-label="Method">{PAYMENT_METHOD[payment.method] || payment.method}</td>
      <td data-label="Amount" className="num strong">
        {npr(payment.amountNpr)}
      </td>
      <td data-label="Status">
        <span className="pills">
          <Pill value={PAYMENT_STATUS[payment.status] || [payment.status, '']} />
          {booking && payment.status === 'COMPLETE' && (
            <Pill value={BOOKING_STATUS[booking.status] || [booking.status, '']} />
          )}
          {booking?.refundedNpr > 0 && <Pill value={[`Refunded ${npr(booking.refundedNpr)}`, 'warn']} />}
          {payment.simulated && <Pill value={['Test payment', 'warn']} />}
        </span>
      </td>
    </tr>
  );
}

/** Who paid how much, for which activity. */
function Payments({ range, activities, activityId, onActivity, refreshKey }) {
  const [q, setQ] = useState('');
  const [filter, setFilter] = useState({ q: '', purpose: '', status: 'COMPLETE' });
  const full = { ...filter, activityId };
  const [page, setPage] = useLoad(
    () => fetchPayments(full, range),
    [filter, activityId, range.from, range.to, refreshKey],
  );
  const [loadingMore, setLoadingMore] = useState(false);

  async function more() {
    setLoadingMore(true);
    try {
      const next = await fetchPayments(full, range, page.nextBefore);
      setPage({ items: [...page.items, ...next.items], nextBefore: next.nextBefore });
    } finally {
      setLoadingMore(false);
    }
  }

  return (
    <>
      <h2>Who paid for what</h2>
      <form
        id="payments-form"
        className="filters"
        onSubmit={(e) => {
          e.preventDefault();
          setFilter({ ...filter, q: q.trim() });
        }}
      >
        <label className="field grow">
          <span>Search</span>
          <input
            id="payments-q"
            type="search"
            placeholder="Name, email, user id or booking ref"
            value={q}
            onChange={(e) => setQ(e.target.value)}
          />
        </label>
        <label className="field">
          <span>Activity</span>
          <select
            id="payments-activity"
            value={activityId}
            onChange={(e) => onActivity(e.target.value)}
          >
            <option value="">Any</option>
            {activities.map((a) => (
              <option key={a.activityId} value={String(a.activityId)}>
                {a.title}
              </option>
            ))}
          </select>
        </label>
        <label className="field">
          <span>For</span>
          <select
            id="payments-purpose"
            value={filter.purpose}
            onChange={(e) => setFilter({ ...filter, purpose: e.target.value })}
          >
            <option value="">Anything</option>
            <option value="BOOKING">Activities</option>
            <option value="TOP_UP">Wallet top-ups</option>
          </select>
        </label>
        <label className="field">
          <span>Status</span>
          <select
            id="payments-status"
            value={filter.status}
            onChange={(e) => setFilter({ ...filter, status: e.target.value })}
          >
            <option value="COMPLETE">Paid</option>
            <option value="PENDING">Waiting</option>
            <option value="FAILED">Failed</option>
            <option value="">Any</option>
          </select>
        </label>
        <button className="btn primary" type="submit">
          Search
        </button>
      </form>
      {page && page.items.length === 0 ? (
        <div className="list">
          <Empty>No payments match.</Empty>
        </div>
      ) : (
        <div className="card table-wrap list">
          <table id="payments-list" className="table stack">
            <caption className="sr-only">Payments, newest first</caption>
            <thead>
              <tr>
                <th scope="col">When</th>
                <th scope="col">Who</th>
                <th scope="col">For</th>
                <th scope="col">Method</th>
                <th scope="col" className="num">
                  Amount
                </th>
                <th scope="col">Status</th>
              </tr>
            </thead>
            <tbody>
              {page?.items.map((payment) => <PaymentRow key={payment.id} payment={payment} />)}
            </tbody>
          </table>
        </div>
      )}
      {page?.nextBefore && (
        <button className="btn ghost block" type="button" disabled={loadingMore} onClick={more}>
          Load more
        </button>
      )}
    </>
  );
}

/** Money: what came in, what each activity earned, and who paid for what. */
export default function Money({ refreshKey }) {
  const [rangeKey, setRangeKey] = useState('all');
  // Fixed when the range is chosen, so both lists cover the same span.
  const [range, setRange] = useState(() => rangeFor('all'));
  const [activityId, setActivityId] = useState('');
  const [revenue] = useLoad(
    () => api('GET', `/admin/revenue?${query(range)}`).then((r) => r.data),
    [range.from, range.to, refreshKey],
  );

  return (
    <section aria-label="Money">
      <div className="section-head">
        <h1>Money</h1>
        <label className="inline-field">
          <span>Dates</span>
          <select
            id="money-range"
            value={rangeKey}
            onChange={(e) => {
              setRangeKey(e.target.value);
              setRange(rangeFor(e.target.value));
            }}
          >
            {RANGES.map(([key, label]) => (
              <option key={key} value={key}>
                {label}
              </option>
            ))}
          </select>
        </label>
      </div>
      <p className="muted small-text">
        Money comes in only through eSewa. Paying from the wallet spends money topped up earlier,
        and refunds go back into the wallet. Dates are Nepal time.
      </p>
      {revenue && (
        <>
          <Totals revenue={revenue} />
          <h2>By activity</h2>
          <ByActivity rows={revenue.byActivity} selected={activityId} onSelect={setActivityId} />
          <Payments
            range={range}
            activities={revenue.byActivity}
            activityId={activityId}
            onActivity={setActivityId}
            refreshKey={refreshKey}
          />
        </>
      )}
    </section>
  );
}
