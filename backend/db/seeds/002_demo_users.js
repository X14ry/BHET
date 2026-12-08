'use strict';

/**
 * 40 clearly fictional demo users across the Kathmandu Valley and Pokhara, so
 * discovery shows cards immediately. Every bio ends with "(Demo profile)" and
 * every email is on the reserved .test domain.
 *
 *   Email:    demo01@demo.bhet.test ... demo40@demo.bhet.test
 *   Password: BhetDemo2026   (same for all; for demos only)
 *
 * Deterministic and idempotent: re-running updates the same 40 accounts.
 * Never runs with NODE_ENV=production. Demo users get no photos here (photos are
 * optional for a complete profile; `npm run demo:photos` adds them from a
 * folder) and default discovery preferences.
 */
const bcrypt = require('bcrypt');

const DEMO_PASSWORD = 'BhetDemo2026';
const DEMO_EMAIL_DOMAIN = 'demo.bhet.test';
const DEMO_COUNT = 40;

// [display name, gender]
const PEOPLE = [
  ['Aarav', 'MAN'],
  ['Anisha', 'WOMAN'],
  ['Bibek', 'MAN'],
  ['Bipana', 'WOMAN'],
  ['Kritika', 'WOMAN'],
  ['Nabin', 'MAN'],
  ['Pratima', 'WOMAN'],
  ['Rohan', 'MAN'],
  ['Sanjana', 'WOMAN'],
  ['Suman', 'NON_BINARY'],
  ['Sushma', 'WOMAN'],
  ['Tenzing', 'MAN'],
  ['Ujjwal', 'MAN'],
  ['Yangchen', 'WOMAN'],
  ['Prakash', 'MAN'],
  ['Rojina', 'WOMAN'],
  ['Sagar', 'MAN'],
  ['Shristi', 'WOMAN'],
  ['Dipesh', 'MAN'],
  ['Manisha', 'WOMAN'],
  ['Kiran', 'PREFER_NOT_TO_SAY'],
  ['Pema', 'WOMAN'],
  ['Asmita', 'WOMAN'],
  ['Nirajan', 'MAN'],
  ['Sabina', 'WOMAN'],
  ['Bishal', 'MAN'],
  ['Ritu', 'WOMAN'],
  ['Saroj', 'MAN'],
  ['Elina', 'WOMAN'],
  ['Gaurav', 'MAN'],
  ['Laxmi', 'WOMAN'],
  ['Milan', 'OTHER'],
  ['Neha', 'WOMAN'],
  ['Prabin', 'MAN'],
  ['Rashmi', 'WOMAN'],
  ['Sudip', 'MAN'],
  ['Tara', 'WOMAN'],
  ['Utsav', 'MAN'],
  ['Yubin', 'MAN'],
  ['Zenisha', 'WOMAN'],
];

const BIOS = [
  'Weekend hiker looking for people to explore new trails with.',
  'Coffee first, then conversation. Always up for a good bookshop.',
  'New in the city and keen to meet friendly people.',
  'Momo enthusiast. Will rate every place we try.',
  'Learning photography one sunrise at a time.',
  'I like slow mornings, live music and long walks.',
  'Looking for genuine connections, not endless chatting.',
  'Board games, badminton and bad puns.',
  'Into cooking, cycling and trying new cafes.',
  'Quiet at first, very chatty after tea.',
];

const pad = (n) => String(n).padStart(2, '0');

/** Builds the 40 demo people from fixed lists; `areaNames` and `interestNames` come from the catalog. */
function buildDemoUsers(areaNames, interestNames, today = new Date()) {
  return PEOPLE.slice(0, DEMO_COUNT).map(([displayName, gender], i) => {
    // Born in (this year - 20..37), so everyone is 19-37 depending on the date: always an adult.
    const year = today.getUTCFullYear() - 20 - ((i * 7) % 18);
    const interestCount = 3 + (i % 4); // 3..6
    return {
      email: `demo${pad(i + 1)}@${DEMO_EMAIL_DOMAIN}`,
      dateOfBirth: `${year}-${pad((i % 12) + 1)}-${pad((i % 27) + 1)}`,
      displayName,
      gender,
      intention: i % 2 === 0 ? 'FRIENDS' : 'DATING', // 20 / 20
      bio: `${BIOS[i % BIOS.length]} (Demo profile)`,
      areaName: areaNames[i % areaNames.length],
      interests: Array.from(
        { length: interestCount },
        (_, k) => interestNames[(i + k * 5) % interestNames.length],
      ),
      minutesSinceActive: (i * 37) % 600,
    };
  });
}

async function seedDemoUsers({ connection, env, log }) {
  if (env.NODE_ENV === 'production') {
    log('  skipped: demo users are never seeded in production');
    return;
  }

  const [areas] = await connection.query('SELECT id, name FROM areas ORDER BY id');
  const [interests] = await connection.query('SELECT id, name FROM interests ORDER BY id');
  if (areas.length === 0 || interests.length < 30) {
    throw new Error('Catalogs are missing. 001_catalogs.sql must run first.');
  }
  const areaId = new Map(areas.map((a) => [a.name, a.id]));
  const interestId = new Map(interests.map((i) => [i.name, i.id]));
  const people = buildDemoUsers(
    areas.map((a) => a.name),
    interests.map((i) => i.name),
  );

  // One hash for the shared demo password (40 hashes would take ~10 s at cost 12).
  const passwordHash = await bcrypt.hash(DEMO_PASSWORD, env.BCRYPT_COST);

  await connection.query(
    `INSERT INTO users (email, password_hash, date_of_birth, email_verified, status, last_active_at)
     VALUES ? AS new_row
     ON DUPLICATE KEY UPDATE password_hash = new_row.password_hash,
       date_of_birth = new_row.date_of_birth, email_verified = 1, status = 'ACTIVE',
       last_active_at = new_row.last_active_at`,
    [
      people.map((p) => [
        p.email,
        passwordHash,
        p.dateOfBirth,
        1,
        'ACTIVE',
        new Date(Date.now() - p.minutesSinceActive * 60_000),
      ]),
    ],
  );

  const [rows] = await connection.query('SELECT id, email FROM users WHERE email IN (?)', [
    people.map((p) => p.email),
  ]);
  const userId = new Map(rows.map((r) => [r.email, r.id]));
  const ids = people.map((p) => userId.get(p.email));

  await connection.query(
    `INSERT INTO profiles (user_id, display_name, gender, bio, intention, area_id, show_area, profile_complete)
     VALUES ? AS new_row
     ON DUPLICATE KEY UPDATE display_name = new_row.display_name, gender = new_row.gender,
       bio = new_row.bio, intention = new_row.intention, area_id = new_row.area_id,
       show_area = new_row.show_area, profile_complete = 1`,
    [
      people.map((p, i) => [
        ids[i],
        p.displayName,
        p.gender,
        p.bio,
        p.intention,
        areaId.get(p.areaName),
        i % 5 === 4 ? 0 : 1, // every fifth demo user hides their neighbourhood (city only)
        1,
      ]),
    ],
  );

  await connection.query('DELETE FROM user_interests WHERE user_id IN (?)', [ids]);
  await connection.query('INSERT INTO user_interests (user_id, interest_id) VALUES ?', [
    people.flatMap((p, i) => p.interests.map((name) => [ids[i], interestId.get(name)])),
  ]);

  log(`  ${people.length} demo users ready (password: ${DEMO_PASSWORD})`);
}

module.exports = seedDemoUsers;
module.exports.DEMO_PASSWORD = DEMO_PASSWORD;
module.exports.DEMO_EMAIL_DOMAIN = DEMO_EMAIL_DOMAIN;
module.exports.DEMO_COUNT = DEMO_COUNT;
module.exports.buildDemoUsers = buildDemoUsers;
module.exports.PEOPLE = PEOPLE;
