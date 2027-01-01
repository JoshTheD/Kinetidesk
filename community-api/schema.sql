CREATE TABLE IF NOT EXISTS wallpapers (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  author TEXT NOT NULL,
  description TEXT,
  kind TEXT NOT NULL CHECK (kind IN ('gif', 'video', 'image', 'web')),
  ext TEXT NOT NULL,
  r2_key TEXT NOT NULL,
  tags TEXT NOT NULL DEFAULT '[]',
  width INTEGER,
  height INTEGER,
  frame_count INTEGER,
  file_size_bytes INTEGER NOT NULL DEFAULT 0,
  dominant_colors TEXT NOT NULL DEFAULT '[]',
  age_rating TEXT NOT NULL DEFAULT 'everyone' CHECK (age_rating IN ('everyone', '18+')),
  status TEXT NOT NULL DEFAULT 'approved' CHECK (status IN ('approved', 'pending', 'rejected')),
  moderation_reasons TEXT NOT NULL DEFAULT '[]',
  date_added TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_wallpapers_status_date
  ON wallpapers (status, date_added DESC);
