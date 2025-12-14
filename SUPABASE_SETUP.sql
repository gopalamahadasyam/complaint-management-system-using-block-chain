-- Run this SQL in your Supabase dashboard (SQL Editor)
-- Project: fwdgzycwksuwncpmvbtw

-- Create police_users table
CREATE TABLE IF NOT EXISTS police_users (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  username TEXT UNIQUE NOT NULL,
  email TEXT UNIQUE NOT NULL,
  contact TEXT,
  address TEXT,
  station TEXT,
  created_at TIMESTAMP DEFAULT NOW(),
  updated_at TIMESTAMP DEFAULT NOW()
);

-- Create complaint_index table
CREATE TABLE IF NOT EXISTS complaint_index (
  id SERIAL PRIMARY KEY,
  complaint_id TEXT UNIQUE NOT NULL,
  short_title TEXT,
  cid TEXT,
  status TEXT DEFAULT 'open',
  created_at TIMESTAMP DEFAULT NOW(),
  updated_at TIMESTAMP DEFAULT NOW(),
  station TEXT,
  submitter_contact TEXT,
  report_type TEXT
);

-- Enable RLS
ALTER TABLE police_users ENABLE ROW LEVEL SECURITY;
ALTER TABLE complaint_index ENABLE ROW LEVEL SECURITY;

-- Create RLS policies
CREATE POLICY "Users can read their own profile" ON police_users
  FOR SELECT USING (auth.uid() = id);

CREATE POLICY "Police can read complaint index" ON complaint_index
  FOR SELECT USING (true);

-- Create indexes for faster queries
CREATE INDEX IF NOT EXISTS idx_complaint_status ON complaint_index(status);
CREATE INDEX IF NOT EXISTS idx_complaint_station ON complaint_index(station);
CREATE INDEX IF NOT EXISTS idx_complaint_created ON complaint_index(created_at DESC);
