-- 003_activities.sql: demo activities at public venues (idempotent).
-- Coordinates are approximate public landmarks, used only for the map pin.

UPDATE venues SET latitude = 27.714200, longitude = 85.314800 WHERE name = 'Garden of Dreams';
UPDATE venues SET latitude = 27.673500, longitude = 85.325200 WHERE name = 'Cafe du Temple, Patan';
UPDATE venues SET latitude = 27.672800, longitude = 85.325300 WHERE name = 'Patan Durbar Square';
UPDATE venues SET latitude = 27.673400, longitude = 85.325900 WHERE name = 'Patan Museum';
UPDATE venues SET latitude = 27.715200, longitude = 85.311600 WHERE name = 'Himalayan Java Coffee, Thamel';
UPDATE venues SET latitude = 27.671800, longitude = 85.420100 WHERE name = 'Siddha Pokhari';
UPDATE venues SET latitude = 27.721500, longitude = 85.362000 WHERE name = 'Boudhanath Stupa Square';

INSERT INTO activities
  (title, summary, description, category, host_name, venue_id, price_npr, capacity, duration_minutes, image_key)
SELECT a.title, a.summary, a.description, a.category, a.host_name, v.id, a.price, a.capacity, a.duration, a.image_key
FROM (
  SELECT 'Sunset trails' AS title,
         'An easy evening walk through the garden, then tea together.' AS summary,
         'Meet at the garden gate, walk the paths at golden hour and finish with tea at the garden cafe. Easy pace, no experience needed. The price covers garden entry.' AS description,
         'OUTDOORS' AS category, 'BHET Community' AS host_name, 'Garden of Dreams' AS venue,
         300 AS price, 12 AS capacity, 90 AS duration, 'sunset' AS image_key
  UNION ALL SELECT 'Board games and momo',
         'Classic and new board games over a plate of momo.',
         'Two hours of friendly board games on the rooftop. We bring the games; the price includes one plate of momo and a drink. Beginners welcome.',
         'GAMES', 'BHET Community', 'Cafe du Temple, Patan', 500, 8, 120, 'games'
  UNION ALL SELECT 'Heritage photo walk',
         'Photograph the courtyards of Patan with a small group.',
         'A slow walk around Patan Durbar Square and its courtyards. Bring any camera or a phone. We share tips and stop often.',
         'CULTURE', 'BHET Community', 'Patan Durbar Square', 0, 15, 120, 'heritage'
  UNION ALL SELECT 'Museum morning',
         'A relaxed guided visit, then coffee in the courtyard.',
         'Visit the Patan Museum together with a volunteer guide, then talk over coffee in the courtyard cafe. The price covers the ticket.',
         'CULTURE', 'BHET Community', 'Patan Museum', 450, 10, 90, 'museum'
  UNION ALL SELECT 'Coffee and language exchange',
         'Practise Nepali or English over coffee.',
         'Half the time in Nepali, half in English. Everyone buys their own drink. A friendly table for travellers and locals.',
         'FOOD', 'BHET Community', 'Himalayan Java Coffee, Thamel', 0, 10, 90, 'coffee'
  UNION ALL SELECT 'Lakeside stroll',
         'An early walk around Siddha Pokhari.',
         'A gentle morning loop around the pond, then breakfast nearby for those who want it.',
         'OUTDOORS', 'BHET Community', 'Siddha Pokhari', 0, 12, 60, 'lake'
  UNION ALL SELECT 'Stupa kora at dusk',
         'Walk around Boudhanath as the lamps are lit.',
         'Join the evening kora around the stupa, then tea on a rooftop. Quiet and respectful; dress modestly.',
         'CULTURE', 'BHET Community', 'Boudhanath Stupa Square', 0, 15, 60, 'stupa'
) a
JOIN venues v ON v.name = a.venue
WHERE NOT EXISTS (SELECT 1 FROM activities x WHERE x.title = a.title);

INSERT IGNORE INTO activity_schedules (activity_id, weekday, start_time)
SELECT a.id, s.weekday, s.start_time
FROM (
  SELECT 'Sunset trails' AS title, 6 AS weekday, '16:30:00' AS start_time
  UNION ALL SELECT 'Sunset trails', 7, '16:30:00'
  UNION ALL SELECT 'Board games and momo', 5, '17:30:00'
  UNION ALL SELECT 'Board games and momo', 7, '13:00:00'
  UNION ALL SELECT 'Heritage photo walk', 6, '08:00:00'
  UNION ALL SELECT 'Museum morning', 3, '10:00:00'
  UNION ALL SELECT 'Museum morning', 6, '10:00:00'
  UNION ALL SELECT 'Coffee and language exchange', 2, '18:00:00'
  UNION ALL SELECT 'Coffee and language exchange', 4, '18:00:00'
  UNION ALL SELECT 'Lakeside stroll', 7, '07:00:00'
  UNION ALL SELECT 'Stupa kora at dusk', 5, '17:00:00'
) s
JOIN activities a ON a.title = s.title;
