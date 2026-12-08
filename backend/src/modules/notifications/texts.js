'use strict';

/**
 * Notification texts, shared by pushes and the in-app list. They never
 * contain message text, exact times or places: lock screens can be seen by
 * others.
 */
const MEETUP_TEXT = Object.freeze({
  PROPOSED: 'proposed a meetup',
  ACCEPTED: 'accepted your meetup plan',
  DECLINED: 'declined the meetup plan',
  CANCELLED: 'cancelled the meetup plan',
  COMPLETED: 'marked the meetup as completed',
});

const rupees = (amount) => `Rs ${Number(amount).toLocaleString('en-IN')}`;

/**
 * `{ title, body }` for one event. `name` is the other person's display name;
 * `refundedNpr` is what a cancelled booking put back in the wallet.
 */
function textFor({ type, name = 'Someone', count = 1, meetupStatus = null, refundedNpr = 0 }) {
  switch (type) {
    case 'CHAT_MESSAGE':
      return {
        title: 'New message',
        body: count > 1 ? `${name} sent you ${count} messages` : `${name} sent you a message`,
      };
    case 'NEW_CONNECTION':
      return { title: "It's mutual!", body: `You and ${name} are now connected` };
    case 'MEETUP':
      return {
        title: 'Meetup plan',
        body: `${name} ${MEETUP_TEXT[meetupStatus] ?? 'updated the meetup plan'}`,
      };
    case 'SAFETY_CHECKIN':
      return {
        title: 'Are you safe?',
        body: 'How did your meetup go? Tap to mark it completed or get help.',
      };
    case 'BOOKING_CANCELLED':
      return {
        title: 'Booking cancelled',
        body:
          refundedNpr > 0
            ? `BHET cancelled one of your bookings. ${rupees(refundedNpr)} is back in your wallet.`
            : 'BHET cancelled one of your bookings. Tap to see why.',
      };
    default:
      return { title: 'BHET', body: '' };
  }
}

module.exports = { MEETUP_TEXT, textFor };
