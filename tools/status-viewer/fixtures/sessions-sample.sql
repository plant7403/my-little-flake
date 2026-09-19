CREATE TABLE session (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  agent TEXT,
  model TEXT,
  time_created INTEGER NOT NULL,
  time_updated INTEGER NOT NULL
);
INSERT INTO session (id, title, agent, model, time_created, time_updated) VALUES
  ('ses_demo_a', 'Demo session alpha', 'atlas', 'demo-model', 1757896800, 1757896900),
  ('ses_demo_b', 'Demo session beta', 'atlas', 'demo-model', 1757897000, 1757897100),
  ('ses_demo_c', 'Demo session gamma', 'junior', 'demo-model', 1757897200, 1757897300);
