-- 001_catalogs.sql
-- Idempotent catalog seed: interests, areas, venues, icebreakers, report reasons.
-- Safe to re-run: every insert upserts on a natural unique key.
-- Area coordinates are approximate neighbourhood centroids (server-side only).
-- Venues are well-known public places; verify opening hours before a real launch.

SET NAMES utf8mb4;

-- ---------------------------------------------------------------------------
-- Interests (30)
-- ---------------------------------------------------------------------------
INSERT INTO interests (name, category) VALUES
  ('Hiking', 'Outdoors'),
  ('Trekking', 'Outdoors'),
  ('Cycling', 'Outdoors'),
  ('Camping', 'Outdoors'),
  ('Paragliding', 'Outdoors'),
  ('Running', 'Outdoors'),
  ('Music', 'Arts & Culture'),
  ('Live Music', 'Arts & Culture'),
  ('Photography', 'Arts & Culture'),
  ('Painting', 'Arts & Culture'),
  ('Dance', 'Arts & Culture'),
  ('Museums & Heritage', 'Arts & Culture'),
  ('Momo Hunting', 'Food & Drink'),
  ('Coffee', 'Food & Drink'),
  ('Cooking', 'Food & Drink'),
  ('Street Food', 'Food & Drink'),
  ('Reading', 'Learning'),
  ('Languages', 'Learning'),
  ('Tech & Coding', 'Learning'),
  ('Volunteering', 'Learning'),
  ('Yoga', 'Wellness'),
  ('Meditation', 'Wellness'),
  ('Fitness', 'Wellness'),
  ('Football', 'Sports'),
  ('Cricket', 'Sports'),
  ('Futsal', 'Sports'),
  ('Movies', 'Entertainment'),
  ('Gaming', 'Entertainment'),
  ('Board Games', 'Entertainment'),
  ('Travel', 'Entertainment')
AS new_row
ON DUPLICATE KEY UPDATE category = new_row.category;

-- ---------------------------------------------------------------------------
-- Areas (26) across Kathmandu, Lalitpur, Bhaktapur and Pokhara
-- ---------------------------------------------------------------------------
INSERT INTO areas (name, city, latitude, longitude) VALUES
  ('Thamel', 'Kathmandu', 27.715400, 85.312300),
  ('Durbarmarg', 'Kathmandu', 27.710600, 85.317600),
  ('Basantapur', 'Kathmandu', 27.704400, 85.307000),
  ('Sundhara', 'Kathmandu', 27.700400, 85.312400),
  ('New Baneshwor', 'Kathmandu', 27.691500, 85.342000),
  ('Boudha', 'Kathmandu', 27.721500, 85.362000),
  ('Maharajgunj', 'Kathmandu', 27.736900, 85.330400),
  ('Chabahil', 'Kathmandu', 27.717200, 85.346600),
  ('Koteshwor', 'Kathmandu', 27.678900, 85.349400),
  ('Kalanki', 'Kathmandu', 27.693300, 85.281000),
  ('Mangal Bazar', 'Lalitpur', 27.672700, 85.325300),
  ('Jawalakhel', 'Lalitpur', 27.672700, 85.313700),
  ('Pulchowk', 'Lalitpur', 27.678100, 85.316900),
  ('Kupondole', 'Lalitpur', 27.685700, 85.317500),
  ('Jhamsikhel', 'Lalitpur', 27.679500, 85.306000),
  ('Satdobato', 'Lalitpur', 27.658800, 85.324700),
  ('Durbar Square Area', 'Bhaktapur', 27.672200, 85.428000),
  ('Taumadhi', 'Bhaktapur', 27.671600, 85.429400),
  ('Suryabinayak', 'Bhaktapur', 27.662000, 85.429000),
  ('Madhyapur Thimi', 'Bhaktapur', 27.680200, 85.387000),
  ('Lakeside', 'Pokhara', 28.209600, 83.958600),
  ('Damside', 'Pokhara', 28.201600, 83.963700),
  ('Ratopairo', 'Pokhara', 28.187200, 83.979000),
  ('Mahendrapul', 'Pokhara', 28.216700, 83.989000),
  ('Bagar', 'Pokhara', 28.237600, 83.996600),
  ('Chipledhunga', 'Pokhara', 28.219600, 83.985800)
AS new_row
ON DUPLICATE KEY UPDATE latitude = new_row.latitude, longitude = new_row.longitude;

-- ---------------------------------------------------------------------------
-- Public venues (25)
-- ---------------------------------------------------------------------------
INSERT INTO venues (name, area_id, category, public_note)
SELECT v.name, a.id, v.category, v.public_note
FROM (
  SELECT 'Garden of Dreams' AS name, 'Thamel' AS area, 'Kathmandu' AS city, 'PARK' AS category,
         'Walled public garden with staff on site during opening hours.' AS public_note
  UNION ALL SELECT 'Kaiser Library', 'Thamel', 'Kathmandu', 'LIBRARY',
         'Historic public library beside the Garden of Dreams.'
  UNION ALL SELECT 'Himalayan Java Coffee, Thamel', 'Thamel', 'Kathmandu', 'CAFE',
         'Busy cafe on a main street.'
  UNION ALL SELECT 'Narayanhiti Palace Museum', 'Durbarmarg', 'Kathmandu', 'MUSEUM',
         'Former royal palace, now a public museum.'
  UNION ALL SELECT 'Kathmandu Durbar Square', 'Basantapur', 'Kathmandu', 'OTHER',
         'Busy heritage square, crowded during the day.'
  UNION ALL SELECT 'Shanti Batika (Ratna Park)', 'Sundhara', 'Kathmandu', 'PARK',
         'Central public park near Ratna Park.'
  UNION ALL SELECT 'Civil Mall', 'Sundhara', 'Kathmandu', 'MALL',
         'Shopping mall with food court and security staff.'
  UNION ALL SELECT 'Boudhanath Stupa Square', 'Boudha', 'Kathmandu', 'OTHER',
         'Open public square around the stupa, lined with cafes.'
  UNION ALL SELECT 'Taragaon Museum', 'Boudha', 'Kathmandu', 'MUSEUM',
         'Small public museum and gallery near Boudha.'
  UNION ALL SELECT 'Patan Museum', 'Mangal Bazar', 'Lalitpur', 'MUSEUM',
         'Museum inside Patan Durbar Square with a courtyard cafe.'
  UNION ALL SELECT 'Patan Durbar Square', 'Mangal Bazar', 'Lalitpur', 'OTHER',
         'Busy heritage square, well lit in the evening.'
  UNION ALL SELECT 'Cafe du Temple, Patan', 'Mangal Bazar', 'Lalitpur', 'CAFE',
         'Rooftop cafe overlooking Patan Durbar Square.'
  UNION ALL SELECT 'Central Zoo', 'Jawalakhel', 'Lalitpur', 'PARK',
         'Ticketed public zoo, busy on weekends.'
  UNION ALL SELECT 'Labim Mall', 'Pulchowk', 'Lalitpur', 'MALL',
         'Shopping mall with cafes and cinema.'
  UNION ALL SELECT 'Bhaktapur Durbar Square', 'Durbar Square Area', 'Bhaktapur', 'OTHER',
         'Heritage square with ticketed entry for visitors.'
  UNION ALL SELECT 'National Art Gallery, Bhaktapur', 'Durbar Square Area', 'Bhaktapur', 'MUSEUM',
         'Public art gallery inside the old palace.'
  UNION ALL SELECT 'Siddha Pokhari', 'Durbar Square Area', 'Bhaktapur', 'PARK',
         'Large public pond with a walking path.'
  UNION ALL SELECT 'Nyatapola Square', 'Taumadhi', 'Bhaktapur', 'OTHER',
         'Open square around the five-storey temple.'
  UNION ALL SELECT 'Cafe Nyatapola', 'Taumadhi', 'Bhaktapur', 'CAFE',
         'Cafe in a pagoda building on Taumadhi Square.'
  UNION ALL SELECT 'Basundhara Park', 'Lakeside', 'Pokhara', 'PARK',
         'Public park on the Lakeside strip.'
  UNION ALL SELECT 'Phewa Lake Promenade', 'Lakeside', 'Pokhara', 'PARK',
         'Busy lakeside walkway, lively in the evening.'
  UNION ALL SELECT 'Himalayan Java Coffee, Lakeside', 'Lakeside', 'Pokhara', 'CAFE',
         'Cafe on the main Lakeside road.'
  UNION ALL SELECT 'International Mountain Museum', 'Ratopairo', 'Pokhara', 'MUSEUM',
         'Large public museum with open grounds.'
  UNION ALL SELECT 'Gorkha Memorial Museum', 'Mahendrapul', 'Pokhara', 'MUSEUM',
         'Public museum on Gurkha history.'
  UNION ALL SELECT 'Bindhyabasini Temple Courtyard', 'Bagar', 'Pokhara', 'OTHER',
         'Open public temple courtyard, busy in the mornings.'
) AS v
JOIN areas a ON a.name = v.area AND a.city = v.city
ON DUPLICATE KEY UPDATE category = v.category, public_note = v.public_note, is_active = 1;

-- ---------------------------------------------------------------------------
-- Icebreakers (20)
-- ---------------------------------------------------------------------------
INSERT IGNORE INTO icebreakers (text) VALUES
  ('What is the best momo you have had in the valley, and where?'),
  ('If you had a free Saturday in your city, how would you spend it?'),
  ('Mountains or lakes: which side of Nepal is more your vibe?'),
  ('What is a song you have had on repeat lately?'),
  ('What is one place in your city you would recommend to a newcomer?'),
  ('What is a hobby you picked up recently?'),
  ('Tea or coffee, and how do you take it?'),
  ('What is the most memorable trek or trip you have done?'),
  ('Which festival do you look forward to most each year?'),
  ('What is a book or film that changed how you think?'),
  ('What does a perfect weekend look like for you?'),
  ('Is there a skill you would love to learn this year?'),
  ('What is your go-to comfort food?'),
  ('Sunrise at Nagarkot or sunset at Phewa Lake?'),
  ('What is something you are proud of from this past month?'),
  ('Which language would you learn instantly if you could?'),
  ('What is the best piece of advice you have received?'),
  ('What kind of music would we hear at your ideal cafe?'),
  ('What is a small thing that always makes your day better?'),
  ('If you could plan a group outing, what would it be?');

-- ---------------------------------------------------------------------------
-- Report reasons (labels for the reports.reason ENUM)
-- ---------------------------------------------------------------------------
INSERT INTO report_reasons (code, label, sort_order) VALUES
  ('HARASSMENT', 'Harassment or bullying', 1),
  ('UNSOLICITED_EXPLICIT', 'Unsolicited explicit content', 2),
  ('FAKE_PROFILE', 'Fake profile or impersonation', 3),
  ('LOCATION_PRESSURE', 'Pressure to share location', 4),
  ('UNDERAGE', 'Appears to be under 18', 5),
  ('SCAM_SPAM', 'Scam or spam', 6),
  ('OTHER', 'Something else', 7)
AS new_row
ON DUPLICATE KEY UPDATE label = new_row.label, sort_order = new_row.sort_order;
