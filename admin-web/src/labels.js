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
