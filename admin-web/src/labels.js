/** Words for the API's codes. Every status shows text, never colour alone. */
export const REASONS = {
  HARASSMENT: 'Harassment or bullying',
  UNSOLICITED_EXPLICIT: 'Unsolicited explicit content',
  FAKE_PROFILE: 'Fake profile',
  LOCATION_PRESSURE: 'Pressure to share location',
  UNDERAGE: 'May be under 18',
  SCAM_SPAM: 'Scam or spam',
  OTHER: 'Something else',
};

/** [label, tone] for the pills. */
export const REPORT_STATUS = {
  OPEN: ['Open', 'warn'],
  REVIEWING: ['Reviewing', ''],
  ACTIONED: ['Action taken', 'ok'],
  DISMISSED: ['Dismissed', ''],
};

export const USER_STATUS = {
  ACTIVE: ['Active', 'ok'],
  SUSPENDED: ['Suspended', 'bad'],
};

export const VERIFICATION = {
  NOT_STARTED: ['Not verified', ''],
  PENDING: ['Waiting for review', 'warn'],
  VERIFIED: ['Verified', 'ok'],
  REJECTED: ['Rejected', 'bad'],
};

export const when = (iso) =>
  iso ? new Date(iso).toLocaleString(undefined, { dateStyle: 'medium', timeStyle: 'short' }) : '—';

export const PAYMENT_STATUS = {
  COMPLETE: ['Paid', 'ok'],
  PENDING: ['Waiting', 'warn'],
  FAILED: ['Failed', 'bad'],
};

export const PAYMENT_METHOD = { ESEWA: 'eSewa', WALLET: 'Wallet' };

/** A booking's state, shown next to a completed payment. */
export const BOOKING_STATUS = {
  CONFIRMED: ['Booked', 'ok'],
  PENDING_PAYMENT: ['Booking held', ''],
  CANCELLED: ['Booking cancelled', ''],
  EXPIRED: ['Hold ran out', ''],
};

/** [label, tone] for a session (GET /admin/activities/:id/sessions). */
export const SESSION_STATUS = {
  OPEN: ['Open', 'ok'],
  FULL: ['Full', 'warn'],
  CLOSED: ['Booking closed', ''],
  STARTED: ['Started', ''],
  CANCELLED: ['Cancelled', 'bad'],
};

/** "Sat 13 Dec, 10:00" in Nepal time, whatever the browser's time zone. */
export const nepalTime = (iso) =>
  new Date(iso).toLocaleString('en-GB', {
    timeZone: 'Asia/Kathmandu',
    weekday: 'short',
    day: 'numeric',
    month: 'short',
    hour: '2-digit',
    minute: '2-digit',
  });

/** Whole Nepali rupees, grouped the South Asian way (1,00,000). */
export const npr = (amount) => `Rs ${Number(amount).toLocaleString('en-IN')}`;

// Nepal is UTC+5:45 all year.
const NEPAL_OFFSET_MS = 345 * 60_000;

/** Midnight in Nepal, `daysAgo` days back (or on the 1st of this month), as an ISO time. */
function nepalMidnight({ daysAgo = 0, monthStart = false } = {}) {
  const day = new Date(Date.now() + NEPAL_OFFSET_MS);
  day.setUTCHours(0, 0, 0, 0);
  if (monthStart) day.setUTCDate(1);
  else day.setUTCDate(day.getUTCDate() - daysAgo);
  return new Date(day.getTime() - NEPAL_OFFSET_MS).toISOString();
}

export const RANGES = [
  ['all', 'All time'],
  ['today', 'Today'],
  ['7d', 'Last 7 days'],
  ['30d', 'Last 30 days'],
  ['month', 'This month'],
];

/** { from } for a RANGES key (empty for all time). */
export function rangeFor(key) {
  switch (key) {
    case 'today':
      return { from: nepalMidnight() };
    case '7d':
      return { from: nepalMidnight({ daysAgo: 6 }) };
    case '30d':
      return { from: nepalMidnight({ daysAgo: 29 }) };
    case 'month':
      return { from: nepalMidnight({ monthStart: true }) };
    default:
      return {};
  }
}

export const ACTIVITY_CATEGORY = {
  OUTDOORS: 'Outdoors',
  FOOD: 'Food',
  GAMES: 'Games',
  CULTURE: 'Culture',
  SPORTS: 'Sports',
};

/** Index 1 = Monday ... 7 = Sunday, as the API numbers weekdays. */
export const WEEKDAYS = [null, 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/** "Wed 17:30 · Sat 10:00" */
export const weeklyTimes = (schedules) =>
  schedules.map((s) => `${WEEKDAYS[s.weekday].slice(0, 3)} ${s.startTime}`).join(' · ');
