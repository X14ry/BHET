import { useState } from 'react';
import { api } from '../api.js';
import { ACTIVITY_CATEGORY, WEEKDAYS, npr, weeklyTimes, when } from '../labels.js';
import Sessions from './Sessions.jsx';
import { ActionButton, Empty, Meta, Pill, useLoad, useRefresh, useToast } from './ui.jsx';

function query(params) {
  const search = new URLSearchParams();
  for (const [key, value] of Object.entries(params)) if (value) search.set(key, value);
  return search.toString();
}

const price = (amount) => (amount === 0 ? 'Free' : npr(amount));

function ActivityCard({ activity, onEdit, onSessions }) {
  const name = activity.title;
  return (
    <article className="card item">
      <div className="item-head">
        <span className="item-title">{name}</span>
        <span className="pills">
          <Pill value={[ACTIVITY_CATEGORY[activity.category] || activity.category, '']} />
          <Pill value={activity.isActive ? ['Open for booking', 'ok'] : ['Hidden', 'warn']} />
        </span>
      </div>
      <p className="muted small-text">{activity.summary}</p>
      <Meta
        rows={[
          [
            'Venue',
            `${activity.venue.name}, ${activity.venue.area} (${activity.venue.city})` +
              (activity.venue.isActive ? '' : ' · venue closed'),
          ],
          ['Every week', weeklyTimes(activity.schedules) + ' (Nepal time)'],
          ['Price', price(activity.priceNpr)],
          ['Group size', `${activity.capacity} people · ${activity.durationMinutes} min`],
          ['Hosted by', activity.hostName],
          ['Places taken', `${activity.upcomingPlacesTaken} upcoming · ${activity.totalBookings} bookings ever`],
          ['Last changed', when(activity.updatedAt)],
        ]}
      />
      <div className="actions">
        <button className="btn small primary" type="button" onClick={() => onSessions(activity)}>
          Sessions and people
        </button>
        <button className="btn small outline" type="button" onClick={() => onEdit(activity)}>
          Edit
        </button>
        {activity.isActive ? (
          <ActionButton
            confirm={
              activity.upcomingPlacesTaken > 0
                ? `Hide ${name}? Nobody can book it any more. The ${activity.upcomingPlacesTaken} places already taken keep their sessions.`
                : `Hide ${name}? Nobody can book it any more.`
            }
            run={() => api('PATCH', `/admin/activities/${activity.id}`, { isActive: false })}
            done={`${name} is hidden.`}
          >
            Hide
          </ActionButton>
        ) : (
          <ActionButton
            kind="teal"
            run={() => api('PATCH', `/admin/activities/${activity.id}`, { isActive: true })}
            done={`${name} is open for booking.`}
          >
            Open for booking
          </ActionButton>
        )}
        {activity.canDelete && (
          <ActionButton
            kind="danger"
            confirm={`Delete ${name} for good? Nobody has booked it.`}
            run={() => api('DELETE', `/admin/activities/${activity.id}`)}
            done={`${name} is deleted.`}
          >
            Delete
          </ActionButton>
        )}
      </div>
    </article>
  );
}

const EMPTY_FORM = {
  title: '',
  summary: '',
  description: '',
  category: 'OUTDOORS',
  hostName: 'BHET Community',
  venueId: '',
  priceNpr: '0',
  capacity: '10',
  durationMinutes: '90',
  imageKey: '',
  isActive: true,
  schedules: [{ weekday: '6', startTime: '10:00' }],
};

function formFrom(activity) {
  if (!activity) return EMPTY_FORM;
  return {
    ...activity,
    venueId: String(activity.venue.id),
    priceNpr: String(activity.priceNpr),
    capacity: String(activity.capacity),
    durationMinutes: String(activity.durationMinutes),
    imageKey: activity.imageKey || '',
    schedules: activity.schedules.map((s) => ({ ...s, weekday: String(s.weekday) })),
  };
}

function bodyFrom(form) {
  return {
    title: form.title,
    summary: form.summary,
    description: form.description,
    category: form.category,
    hostName: form.hostName,
    venueId: Number(form.venueId),
    priceNpr: Number(form.priceNpr),
    capacity: Number(form.capacity),
    durationMinutes: Number(form.durationMinutes),
    imageKey: form.imageKey.trim() || null,
    isActive: form.isActive,
    schedules: form.schedules
      .map((s) => ({ weekday: Number(s.weekday), startTime: s.startTime }))
      .sort((a, b) => a.weekday - b.weekday || a.startTime.localeCompare(b.startTime)),
  };
}

/** Active venues grouped by city, plus the activity's own venue if it has closed since. */
function VenueOptions({ venues, current }) {
  const byCity = new Map();
  for (const v of venues) {
    if (!byCity.has(v.area.city)) byCity.set(v.area.city, []);
    byCity.get(v.area.city).push(v);
  }
  const missing = current && !venues.some((v) => v.id === current.id);
  return (
    <>
      <option value="">Choose a venue</option>
      {missing && (
        <option value={current.id}>
          {current.name}, {current.area} (closed)
        </option>
      )}
      {[...byCity].map(([city, list]) => (
        <optgroup key={city} label={city}>
          {list.map((v) => (
            <option key={v.id} value={v.id}>
              {v.name}, {v.area.name}
            </option>
          ))}
        </optgroup>
      ))}
    </>
  );
}

function FieldError({ errors, path }) {
  if (!errors[path]) return null;
  return <span className="field-error">{errors[path]}</span>;
}

/** Create (activity = null) or edit an activity. */
function ActivityForm({ activity, onClose }) {
  const [form, setForm] = useState(() => formFrom(activity));
  const [errors, setErrors] = useState({});
  const [formError, setFormError] = useState('');
  const [busy, setBusy] = useState(false);
  const [venues] = useLoad(async () => (await api('GET', '/venues')).data, []);
  const toast = useToast();
  const refresh = useRefresh();

  const set = (key) => (e) =>
    setForm({ ...form, [key]: e.target.type === 'checkbox' ? e.target.checked : e.target.value });
  const setSlot = (i, key) => (e) =>
    setForm({
      ...form,
      schedules: form.schedules.map((s, j) => (j === i ? { ...s, [key]: e.target.value } : s)),
    });

  async function submit(e) {
    e.preventDefault();
    setBusy(true);
    setErrors({});
    setFormError('');
    try {
      const body = bodyFrom(form);
      if (activity) await api('PATCH', `/admin/activities/${activity.id}`, body);
      else await api('POST', '/admin/activities', body);
      toast(activity ? `${body.title} is saved.` : `${body.title} is created.`);
      await refresh();
      onClose();
    } catch (err) {
      if (err.code === 'VALIDATION_ERROR' && err.details.length > 0) {
        setErrors(Object.fromEntries(err.details.map((d) => [d.path, d.message])));
        setFormError('Some fields need a look.');
      } else {
        setFormError(err.message);
      }
    } finally {
      setBusy(false);
    }
  }

  const text = (key, label, props = {}) => (
    <label className="field">
      <span>{label}</span>
      <input id={`activity-${key}`} value={form[key]} onChange={set(key)} {...props} />
      <FieldError errors={errors} path={key} />
    </label>
  );

  return (
    <section aria-label={activity ? 'Edit activity' : 'New activity'}>
      <div className="section-head">
        <h1>{activity ? `Edit ${activity.title}` : 'New activity'}</h1>
        <button className="btn ghost small" type="button" onClick={onClose}>
          Back to activities
        </button>
      </div>
      <form id="activity-form" className="card item" onSubmit={submit} noValidate>
        {text('title', 'Title', { required: true, maxLength: 80 })}
        {text('summary', 'Summary (one line in the list)', { required: true, maxLength: 160 })}
        <label className="field">
          <span>Description</span>
          <textarea
            id="activity-description"
            rows={5}
            maxLength={1500}
            required
            value={form.description}
            onChange={set('description')}
          />
          <FieldError errors={errors} path="description" />
        </label>
        <div className="form-grid">
          <label className="field">
            <span>Category</span>
            <select id="activity-category" value={form.category} onChange={set('category')}>
              {Object.entries(ACTIVITY_CATEGORY).map(([value, label]) => (
                <option key={value} value={value}>
                  {label}
                </option>
              ))}
            </select>
            <FieldError errors={errors} path="category" />
          </label>
          {text('hostName', 'Hosted by', { required: true, maxLength: 60 })}
          <label className="field">
            <span>Venue</span>
            <select id="activity-venue" value={form.venueId} onChange={set('venueId')} required>
              <VenueOptions venues={venues || []} current={activity?.venue} />
            </select>
            <FieldError errors={errors} path="venueId" />
          </label>
          {text('priceNpr', 'Price (Rs, 0 = free)', { type: 'number', min: 0, max: 100000 })}
          {text('capacity', 'Places per session', { type: 'number', min: 1, max: 1000 })}
          {text('durationMinutes', 'Length (minutes)', { type: 'number', min: 15, max: 720 })}
          {text('imageKey', 'Artwork key (optional)', { placeholder: 'e.g. sunset', maxLength: 40 })}
        </div>

        <fieldset className="schedule">
          <legend>Every week (Nepal time)</legend>
          {form.schedules.map((slot, i) => (
            <div className="schedule-row" key={i}>
              <select
                aria-label={`Day ${i + 1}`}
                value={slot.weekday}
                onChange={setSlot(i, 'weekday')}
              >
                {WEEKDAYS.slice(1).map((day, d) => (
                  <option key={day} value={d + 1}>
                    {day}
                  </option>
                ))}
              </select>
              <input
                type="time"
                aria-label={`Start time ${i + 1}`}
                value={slot.startTime}
                onChange={setSlot(i, 'startTime')}
                required
              />
              <button
                className="btn small ghost"
                type="button"
                disabled={form.schedules.length === 1}
                onClick={() =>
                  setForm({ ...form, schedules: form.schedules.filter((_, j) => j !== i) })
                }
              >
                Remove
              </button>
              <FieldError errors={errors} path={`schedules.${i}.startTime`} />
            </div>
          ))}
          <FieldError errors={errors} path="schedules" />
          {form.schedules.length < 21 && (
            <button
              className="btn small ghost"
              type="button"
              onClick={() =>
                setForm({
                  ...form,
                  schedules: [...form.schedules, { ...form.schedules.at(-1) }],
                })
              }
            >
              Add a time
            </button>
          )}
        </fieldset>

        <label className="inline-field check">
          <input
            id="activity-active"
            type="checkbox"
            checked={form.isActive}
            onChange={set('isActive')}
          />
          Open for booking
        </label>

        {formError && (
          <p className="form-error" role="alert">
            {formError}
          </p>
        )}
        <div className="actions">
          <button className="btn primary" type="submit" disabled={busy}>
            {activity ? 'Save changes' : 'Create activity'}
          </button>
          <button className="btn ghost" type="button" onClick={onClose}>
            Cancel
          </button>
        </div>
      </form>
    </section>
  );
}

/** The activities people book: create, edit, hide, delete. */
export default function Activities({ refreshKey }) {
  const [filter, setFilter] = useState({ status: '', category: '' });
  // null = the list; 'new' = the create form; an activity = its edit form
  const [editing, setEditing] = useState(null);
  const [viewing, setViewing] = useState(null); // an activity whose sessions are open
  const [activities] = useLoad(
    async () => (await api('GET', `/admin/activities?${query(filter)}`)).data,
    [filter, refreshKey],
  );

  if (viewing) {
    return (
      <Sessions activity={viewing} refreshKey={refreshKey} onBack={() => setViewing(null)} />
    );
  }

  if (editing) {
    return (
      <ActivityForm
        key={editing === 'new' ? 'new' : editing.id}
        activity={editing === 'new' ? null : editing}
        onClose={() => setEditing(null)}
      />
    );
  }

  return (
    <section aria-label="Activities">
      <div className="section-head">
        <h1>Activities</h1>
        <button
          id="activity-new"
          className="btn primary small"
          type="button"
          onClick={() => setEditing('new')}
        >
          New activity
        </button>
      </div>
      <div className="filters">
        <label className="field">
          <span>Status</span>
          <select
            id="activities-status"
            value={filter.status}
            onChange={(e) => setFilter({ ...filter, status: e.target.value })}
          >
            <option value="">Any</option>
            <option value="ACTIVE">Open for booking</option>
            <option value="INACTIVE">Hidden</option>
          </select>
        </label>
        <label className="field">
          <span>Category</span>
          <select
            id="activities-category"
            value={filter.category}
            onChange={(e) => setFilter({ ...filter, category: e.target.value })}
          >
            <option value="">Any</option>
            {Object.entries(ACTIVITY_CATEGORY).map(([value, label]) => (
              <option key={value} value={value}>
                {label}
              </option>
            ))}
          </select>
        </label>
      </div>
      <div id="activities-list" className="list">
        {activities?.map((a) => (
          <ActivityCard key={a.id} activity={a} onEdit={setEditing} onSessions={setViewing} />
        ))}
        {activities && activities.length === 0 && <Empty>No activities match.</Empty>}
      </div>
    </section>
  );
}
