-- Maneeo Colony: proposed database structure (design artefact, not a migration).
-- Explained in 2026-12-27-colony-management-design.md.
-- Conventions: money is integer paise; times are timestamptz (UTC); every row that
-- belongs to a society carries society_id, and references between such rows are
-- composite (society_id, id) so one society can never point at another's data.
CREATE SCHEMA colony;
SET search_path = colony;

-- ============ 1. Files ============
-- society_id's foreign key is added after societies exists.
CREATE TABLE files (
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL,
  purpose text NOT NULL CHECK (purpose IN ('visitor','request','notice','chat','expense')),
  storage_key text NOT NULL UNIQUE,             -- object name in the private bucket
  content_type text NOT NULL,
  size_bytes integer NOT NULL CHECK (size_bytes > 0),
  uploaded_by_user_id uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz,
  UNIQUE (society_id, id)
);

-- ============ 2. Identity, builders and properties ============
CREATE TABLE users (
  id uuid PRIMARY KEY,
  firebase_uid text UNIQUE,                     -- null after account deletion
  phone text UNIQUE,                            -- E.164; null after account deletion
  display_name text NOT NULL,
  language text NOT NULL DEFAULT 'en' CHECK (language IN ('en','hi')),
  is_active boolean NOT NULL DEFAULT true,
  deleted_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE files ADD FOREIGN KEY (uploaded_by_user_id) REFERENCES users(id);

CREATE TABLE organizations (                    -- the builder
  id uuid PRIMARY KEY,
  name text NOT NULL,
  contact_phone text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE organization_members (
  id uuid PRIMARY KEY,
  organization_id uuid NOT NULL REFERENCES organizations(id),
  user_id uuid REFERENCES users(id),
  phone text NOT NULL,                          -- matched to the user at first login
  role text NOT NULL CHECK (role IN ('owner','viewer')),
  status text NOT NULL CHECK (status IN ('invited','active','removed')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (status <> 'active' OR user_id IS NOT NULL)
);
CREATE UNIQUE INDEX uq_org_members_live ON organization_members (organization_id, phone)
  WHERE status <> 'removed';
CREATE INDEX ix_org_members_user ON organization_members (user_id);

CREATE TABLE societies (                        -- one property
  id uuid PRIMARY KEY,
  organization_id uuid REFERENCES organizations(id),  -- null after handover
  name text NOT NULL,
  address text,
  city text,
  state text,
  pincode text,
  timezone text NOT NULL DEFAULT 'Asia/Kolkata',
  visitor_response_seconds integer NOT NULL DEFAULT 60 CHECK (visitor_response_seconds BETWEEN 20 AND 300),
  visitor_photo_required boolean NOT NULL DEFAULT true,
  gate_retention_days integer NOT NULL DEFAULT 90 CHECK (gate_retention_days BETWEEN 7 AND 365),
  request_auto_close_days integer NOT NULL DEFAULT 3 CHECK (request_auto_close_days BETWEEN 1 AND 30),
  late_fee_paise bigint NOT NULL DEFAULT 0 CHECK (late_fee_paise >= 0),
  gst_rate_bp integer NOT NULL DEFAULT 0 CHECK (gst_rate_bp BETWEEN 0 AND 2800), -- 1800 = 18%; 0 = off
  handed_over_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (organization_id IS NOT NULL OR handed_over_at IS NOT NULL)
);
CREATE INDEX ix_societies_org ON societies (organization_id);
ALTER TABLE files ADD FOREIGN KEY (society_id) REFERENCES societies(id);

CREATE TABLE society_counters (                 -- human-friendly running numbers
  society_id uuid NOT NULL REFERENCES societies(id),
  name text NOT NULL CHECK (name IN ('request','bill','receipt')),
  last_value bigint NOT NULL DEFAULT 0,
  PRIMARY KEY (society_id, name)
);

CREATE TABLE blocks (
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL REFERENCES societies(id),
  name text NOT NULL,
  sort_order integer NOT NULL DEFAULT 0,
  UNIQUE (society_id, name),
  UNIQUE (society_id, id)
);

CREATE TABLE flats (
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL REFERENCES societies(id),
  block_id uuid NOT NULL,
  number text NOT NULL,
  floor integer,
  area_sqft integer CHECK (area_sqft > 0),
  flat_type text,                               -- '2BHK', 'Shop'
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (society_id, block_id) REFERENCES blocks (society_id, id),
  UNIQUE (block_id, number),
  UNIQUE (society_id, id)
);

-- People who work for or run the property. Residents are in occupancies.
CREATE TABLE memberships (
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL REFERENCES societies(id),
  user_id uuid REFERENCES users(id),            -- null until first login; guards may never log in
  name text NOT NULL,
  phone text,
  role text NOT NULL CHECK (role IN ('admin','manager','treasurer','secretary','worker','guard')),
  block_id uuid,                                -- the secretary's block
  pin_hash text,                                -- guards only (argon2)
  pin_failures integer NOT NULL DEFAULT 0,
  pin_locked_until timestamptz,
  status text NOT NULL CHECK (status IN ('invited','active','removed')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (society_id, block_id) REFERENCES blocks (society_id, id),
  UNIQUE (society_id, id),
  CHECK ((role = 'secretary') = (block_id IS NOT NULL)),
  CHECK (role = 'guard' OR pin_hash IS NULL),
  CHECK (role = 'guard' OR phone IS NOT NULL OR status = 'removed'),
  CHECK (role = 'guard' OR status <> 'active' OR user_id IS NOT NULL)
);
CREATE UNIQUE INDEX uq_memberships_live ON memberships
  (society_id, phone, role, block_id) NULLS NOT DISTINCT
  WHERE status <> 'removed' AND phone IS NOT NULL;
CREATE INDEX ix_memberships_user ON memberships (user_id);
CREATE INDEX ix_memberships_phone ON memberships (phone) WHERE status = 'invited';

CREATE TABLE occupancies (                      -- who owns or lives in a flat, and when
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL REFERENCES societies(id),
  flat_id uuid NOT NULL,
  user_id uuid REFERENCES users(id),
  name text NOT NULL,
  phone text,
  relation text NOT NULL CHECK (relation IN ('owner','tenant','family')),
  household_of_id uuid,                         -- family: whose family; ends when they move out
  lives_here boolean NOT NULL,                  -- false for an owner who rents the flat out
  approves_visitors boolean NOT NULL,
  sees_bills boolean NOT NULL,
  status text NOT NULL CHECK (status IN ('invited','active','ended')),
  starts_on date NOT NULL,
  ends_on date,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (society_id, flat_id) REFERENCES flats (society_id, id),
  UNIQUE (society_id, id),
  CHECK (ends_on IS NULL OR ends_on >= starts_on),
  CHECK (status <> 'ended' OR ends_on IS NOT NULL),
  CHECK (status <> 'active' OR user_id IS NOT NULL),
  FOREIGN KEY (society_id, household_of_id) REFERENCES occupancies (society_id, id),
  CHECK (relation = 'family' OR household_of_id IS NULL),
  CHECK (NOT approves_visitors OR lives_here)
);
CREATE UNIQUE INDEX uq_occupancies_live ON occupancies (flat_id, phone)
  WHERE status <> 'ended' AND phone IS NOT NULL;
CREATE INDEX ix_occupancies_user ON occupancies (user_id);
CREATE INDEX ix_occupancies_flat ON occupancies (society_id, flat_id);
CREATE INDEX ix_occupancies_phone ON occupancies (phone) WHERE status = 'invited';

CREATE TABLE vehicles (
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL REFERENCES societies(id),
  flat_id uuid NOT NULL,
  number text NOT NULL,                         -- normalised: no spaces, upper case
  kind text NOT NULL CHECK (kind IN ('two_wheeler','car','other')),
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (society_id, flat_id) REFERENCES flats (society_id, id),
  UNIQUE (society_id, number)
);

-- ============ 3. Gate ============
CREATE TABLE gates (
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL REFERENCES societies(id),
  name text NOT NULL,
  is_active boolean NOT NULL DEFAULT true,
  UNIQUE (society_id, name),
  UNIQUE (society_id, id)
);

CREATE TABLE gate_devices (                     -- the shared phone at a gate
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL REFERENCES societies(id),
  gate_id uuid NOT NULL,
  label text NOT NULL,
  enrol_code_hash text UNIQUE,                  -- one-time code, exchanged for the token
  enrol_expires_at timestamptz,
  token_hash text UNIQUE,
  enrolled_by_user_id uuid NOT NULL REFERENCES users(id),
  last_seen_at timestamptz,
  revoked_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (society_id, gate_id) REFERENCES gates (society_id, id),
  UNIQUE (society_id, id)
);

CREATE TABLE guard_shifts (
  id uuid PRIMARY KEY,                          -- made on the device, so it works offline
  society_id uuid NOT NULL REFERENCES societies(id),
  gate_device_id uuid NOT NULL,
  membership_id uuid NOT NULL,
  pin_verified boolean NOT NULL,                -- false when the shift began offline
  started_at timestamptz NOT NULL,
  ended_at timestamptz,
  FOREIGN KEY (society_id, gate_device_id) REFERENCES gate_devices (society_id, id),
  FOREIGN KEY (society_id, membership_id) REFERENCES memberships (society_id, id),
  UNIQUE (society_id, id),
  CHECK (ended_at IS NULL OR ended_at >= started_at)
);
CREATE UNIQUE INDEX uq_guard_shifts_open ON guard_shifts (gate_device_id) WHERE ended_at IS NULL;

CREATE TABLE visitor_passes (                   -- guest invited in advance
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL REFERENCES societies(id),
  flat_id uuid NOT NULL,
  created_by_user_id uuid NOT NULL REFERENCES users(id),
  visitor_name text,
  code text NOT NULL CHECK (code ~ '^[0-9]{6}$'),
  valid_from timestamptz NOT NULL,
  valid_until timestamptz NOT NULL,
  max_entries integer NOT NULL DEFAULT 1 CHECK (max_entries BETWEEN 1 AND 50),
  used_entries integer NOT NULL DEFAULT 0,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active','cancelled','finished')),
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (society_id, flat_id) REFERENCES flats (society_id, id),
  UNIQUE (society_id, id),
  CHECK (valid_until > valid_from),
  CHECK (used_entries BETWEEN 0 AND max_entries)
);
CREATE UNIQUE INDEX uq_visitor_passes_code ON visitor_passes (society_id, code) WHERE status = 'active';

CREATE TABLE daily_help (                       -- maids, cooks, drivers
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL REFERENCES societies(id),
  name text NOT NULL,
  phone text,
  work_type text NOT NULL,
  code text NOT NULL CHECK (code ~ '^[0-9]{4}$'),
  photo_file_id uuid,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (society_id, photo_file_id) REFERENCES files (society_id, id),
  UNIQUE (society_id, id)
);
CREATE UNIQUE INDEX uq_daily_help_code ON daily_help (society_id, code) WHERE is_active;

CREATE TABLE daily_help_flats (
  society_id uuid NOT NULL,
  daily_help_id uuid NOT NULL,
  flat_id uuid NOT NULL,
  PRIMARY KEY (daily_help_id, flat_id),
  FOREIGN KEY (society_id, daily_help_id) REFERENCES daily_help (society_id, id),
  FOREIGN KEY (society_id, flat_id) REFERENCES flats (society_id, id)
);

CREATE TABLE gate_visits (                      -- one person or vehicle arriving
  id uuid PRIMARY KEY,                          -- made on the device
  society_id uuid NOT NULL REFERENCES societies(id),
  gate_id uuid NOT NULL,
  kind text NOT NULL CHECK (kind IN ('guest','delivery','cab','service','daily_help')),
  visitor_name text,
  visitor_phone text,
  vehicle_number text,
  company text,                                 -- 'Swiggy'
  party_size integer NOT NULL DEFAULT 1 CHECK (party_size BETWEEN 1 AND 50),
  photo_file_id uuid,
  pass_id uuid,
  daily_help_id uuid,
  status text NOT NULL CHECK (status IN ('waiting','approved','refused','inside','left')),
  arrived_at timestamptz NOT NULL,              -- device clock
  received_at timestamptz NOT NULL DEFAULT now(), -- server clock
  recorded_offline boolean NOT NULL DEFAULT false,
  entered_at timestamptz,
  left_at timestamptz,
  purged_at timestamptz,                        -- personal details removed
  FOREIGN KEY (society_id, gate_id) REFERENCES gates (society_id, id),
  FOREIGN KEY (society_id, photo_file_id) REFERENCES files (society_id, id),
  FOREIGN KEY (society_id, pass_id) REFERENCES visitor_passes (society_id, id),
  FOREIGN KEY (society_id, daily_help_id) REFERENCES daily_help (society_id, id),
  UNIQUE (society_id, id)
);
CREATE INDEX ix_gate_visits_register ON gate_visits (society_id, arrived_at DESC);
CREATE INDEX ix_gate_visits_inside ON gate_visits (society_id) WHERE status = 'inside';
CREATE INDEX ix_gate_visits_purge ON gate_visits (arrived_at) WHERE purged_at IS NULL;

CREATE TABLE gate_visit_flats (                 -- a delivery can be for several flats
  society_id uuid NOT NULL,
  visit_id uuid NOT NULL,
  flat_id uuid NOT NULL,
  decision text NOT NULL DEFAULT 'pending' CHECK (decision IN ('pending','approved','refused','no_response')),
  decided_via text CHECK (decided_via IN ('app','phone_call','pass','daily_help')),
  decided_by_user_id uuid REFERENCES users(id),
  decided_at timestamptz,
  resident_check text CHECK (resident_check IN ('confirmed','disputed')),
  resident_check_by_user_id uuid REFERENCES users(id),
  resident_check_at timestamptz,
  PRIMARY KEY (visit_id, flat_id),
  FOREIGN KEY (society_id, visit_id) REFERENCES gate_visits (society_id, id),
  FOREIGN KEY (society_id, flat_id) REFERENCES flats (society_id, id),
  CHECK (decision NOT IN ('approved','refused') OR (decided_via IS NOT NULL AND decided_at IS NOT NULL))
);
CREATE INDEX ix_gate_visit_flats_flat ON gate_visit_flats (society_id, flat_id);

CREATE TABLE gate_events (                      -- the permanent register; no personal details
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL,
  visit_id uuid NOT NULL,
  kind text NOT NULL CHECK (kind IN ('arrived','approved','refused','no_response','entered','left','corrected','confirmed','disputed','purged')),
  flat_id uuid,
  guard_shift_id uuid,
  actor_user_id uuid REFERENCES users(id),
  gate_device_id uuid,
  device_seq bigint,                            -- 1, 2, 3… per phone; a gap means a missing record
  occurred_at timestamptz NOT NULL,
  received_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (society_id, visit_id) REFERENCES gate_visits (society_id, id),
  FOREIGN KEY (society_id, flat_id) REFERENCES flats (society_id, id),
  FOREIGN KEY (society_id, guard_shift_id) REFERENCES guard_shifts (society_id, id),
  FOREIGN KEY (society_id, gate_device_id) REFERENCES gate_devices (society_id, id),
  UNIQUE (gate_device_id, device_seq),
  CHECK ((gate_device_id IS NULL) = (device_seq IS NULL)),
  CHECK (gate_device_id IS NULL OR guard_shift_id IS NOT NULL)
);
CREATE INDEX ix_gate_events_visit ON gate_events (visit_id, occurred_at);

CREATE TABLE gate_corrections (
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL,
  visit_id uuid NOT NULL,
  field text NOT NULL CHECK (field IN ('visitor_name','visitor_phone','vehicle_number','company','party_size','left_at')),
  new_value text,                               -- cleared with the visit's details
  reason text NOT NULL,
  corrected_by_user_id uuid REFERENCES users(id),
  guard_shift_id uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (society_id, visit_id) REFERENCES gate_visits (society_id, id),
  FOREIGN KEY (society_id, guard_shift_id) REFERENCES guard_shifts (society_id, id),
  CHECK (corrected_by_user_id IS NOT NULL OR guard_shift_id IS NOT NULL)
);
CREATE INDEX ix_gate_corrections_visit ON gate_corrections (visit_id);

-- ============ 4. Service requests ============
CREATE TABLE service_categories (
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL REFERENCES societies(id),
  name text NOT NULL,
  target_hours integer NOT NULL DEFAULT 48 CHECK (target_hours > 0),
  is_active boolean NOT NULL DEFAULT true,
  UNIQUE (society_id, name),
  UNIQUE (society_id, id)
);

CREATE TABLE worker_categories (                -- which workers do which jobs
  society_id uuid NOT NULL,
  membership_id uuid NOT NULL,
  category_id uuid NOT NULL,
  PRIMARY KEY (membership_id, category_id),
  FOREIGN KEY (society_id, membership_id) REFERENCES memberships (society_id, id),
  FOREIGN KEY (society_id, category_id) REFERENCES service_categories (society_id, id)
);

CREATE TABLE service_requests (
  id uuid PRIMARY KEY,                          -- made on the phone, so a retry is safe
  society_id uuid NOT NULL REFERENCES societies(id),
  number bigint NOT NULL,
  flat_id uuid,                                 -- null for a common area
  location_note text,
  category_id uuid NOT NULL,
  raised_by_user_id uuid NOT NULL REFERENCES users(id),
  title text NOT NULL,
  description text,
  priority text NOT NULL DEFAULT 'normal' CHECK (priority IN ('normal','urgent')),
  status text NOT NULL DEFAULT 'queued'
    CHECK (status IN ('queued','assigned','visited','waiting','done','closed','cancelled')),
  assigned_to_membership_id uuid,
  waiting_for text CHECK (waiting_for IN ('part','resident','vendor','approval')),
  expected_on date,
  due_at timestamptz NOT NULL,
  done_at timestamptz,
  closed_at timestamptz,
  reopened_count integer NOT NULL DEFAULT 0,
  rating integer CHECK (rating BETWEEN 1 AND 5),
  version integer NOT NULL DEFAULT 1,           -- stops two people overwriting each other
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (society_id, flat_id) REFERENCES flats (society_id, id),
  FOREIGN KEY (society_id, category_id) REFERENCES service_categories (society_id, id),
  FOREIGN KEY (society_id, assigned_to_membership_id) REFERENCES memberships (society_id, id),
  UNIQUE (society_id, number),
  UNIQUE (society_id, id),
  CHECK (flat_id IS NOT NULL OR location_note IS NOT NULL),
  CHECK (status NOT IN ('assigned','visited','waiting') OR assigned_to_membership_id IS NOT NULL),
  CHECK ((status = 'waiting') = (waiting_for IS NOT NULL))
);
CREATE INDEX ix_requests_board ON service_requests (society_id, status, due_at);
CREATE INDEX ix_requests_worker ON service_requests (assigned_to_membership_id, status);
CREATE INDEX ix_requests_flat ON service_requests (flat_id, created_at DESC);

CREATE TABLE service_request_events (           -- the timeline residents see
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL,
  request_id uuid NOT NULL,
  kind text NOT NULL CHECK (kind IN ('created','assigned','status','comment','reopened','rated')),
  from_status text,
  to_status text,
  assigned_to_membership_id uuid,
  note text,
  is_internal boolean NOT NULL DEFAULT false,   -- office-only note
  actor_user_id uuid REFERENCES users(id),      -- null when the system closed it
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (society_id, request_id) REFERENCES service_requests (society_id, id),
  FOREIGN KEY (society_id, assigned_to_membership_id) REFERENCES memberships (society_id, id),
  UNIQUE (society_id, id)
);
CREATE INDEX ix_request_events ON service_request_events (request_id, created_at);

CREATE TABLE service_request_files (
  society_id uuid NOT NULL,
  event_id uuid NOT NULL,
  file_id uuid NOT NULL,
  PRIMARY KEY (event_id, file_id),
  FOREIGN KEY (society_id, event_id) REFERENCES service_request_events (society_id, id),
  FOREIGN KEY (society_id, file_id) REFERENCES files (society_id, id)
);

-- ============ 5. Notices and chat ============
CREATE TABLE notices (
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL REFERENCES societies(id),
  title text NOT NULL,
  body text NOT NULL,
  is_urgent boolean NOT NULL DEFAULT false,
  created_by_user_id uuid NOT NULL REFERENCES users(id),
  published_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz,
  withdrawn_at timestamptz,
  UNIQUE (society_id, id)
);
CREATE INDEX ix_notices_feed ON notices (society_id, published_at DESC);

CREATE TABLE notice_blocks (                    -- no rows = the whole society
  society_id uuid NOT NULL,
  notice_id uuid NOT NULL,
  block_id uuid NOT NULL,
  PRIMARY KEY (notice_id, block_id),
  FOREIGN KEY (society_id, notice_id) REFERENCES notices (society_id, id),
  FOREIGN KEY (society_id, block_id) REFERENCES blocks (society_id, id)
);

CREATE TABLE notice_files (
  society_id uuid NOT NULL,
  notice_id uuid NOT NULL,
  file_id uuid NOT NULL,
  PRIMARY KEY (notice_id, file_id),
  FOREIGN KEY (society_id, notice_id) REFERENCES notices (society_id, id),
  FOREIGN KEY (society_id, file_id) REFERENCES files (society_id, id)
);

CREATE TABLE notice_reads (
  notice_id uuid NOT NULL REFERENCES notices(id),
  user_id uuid NOT NULL REFERENCES users(id),
  read_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (notice_id, user_id)
);

CREATE TABLE chat_channels (
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL REFERENCES societies(id),
  kind text NOT NULL CHECK (kind IN ('society','block','secretaries','staff','custom')),
  block_id uuid,
  name text NOT NULL,
  who_can_post text NOT NULL DEFAULT 'everyone' CHECK (who_can_post IN ('everyone','moderators')),
  last_seq bigint NOT NULL DEFAULT 0,
  archived_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (society_id, block_id) REFERENCES blocks (society_id, id),
  UNIQUE (society_id, id),
  CHECK ((kind = 'block') = (block_id IS NOT NULL))
);
CREATE UNIQUE INDEX uq_chat_channels_auto ON chat_channels (society_id, kind, block_id)
  NULLS NOT DISTINCT WHERE kind <> 'custom';

CREATE TABLE chat_members (
  channel_id uuid NOT NULL REFERENCES chat_channels(id),
  user_id uuid NOT NULL REFERENCES users(id),
  added_by text NOT NULL CHECK (added_by IN ('system','person')),
  is_moderator boolean NOT NULL DEFAULT false,
  last_read_seq bigint NOT NULL DEFAULT 0,
  notifications_muted boolean NOT NULL DEFAULT false,
  silenced_until timestamptz,                   -- set by a moderator
  joined_at timestamptz NOT NULL DEFAULT now(),
  left_at timestamptz,
  PRIMARY KEY (channel_id, user_id)
);
CREATE INDEX ix_chat_members_user ON chat_members (user_id) WHERE left_at IS NULL;

CREATE TABLE chat_messages (
  id uuid PRIMARY KEY,                          -- made on the phone, so a retry is safe
  society_id uuid NOT NULL,
  channel_id uuid NOT NULL,
  seq bigint NOT NULL,                          -- 1, 2, 3… inside the channel
  sender_user_id uuid NOT NULL REFERENCES users(id),
  body text,
  file_id uuid,
  reply_to_id uuid REFERENCES chat_messages(id),
  service_request_id uuid,                      -- set by "Turn into a request"
  created_at timestamptz NOT NULL DEFAULT now(),
  removed_at timestamptz,
  removed_by_user_id uuid REFERENCES users(id),
  FOREIGN KEY (society_id, channel_id) REFERENCES chat_channels (society_id, id),
  FOREIGN KEY (society_id, file_id) REFERENCES files (society_id, id),
  FOREIGN KEY (society_id, service_request_id) REFERENCES service_requests (society_id, id),
  UNIQUE (channel_id, seq),
  CHECK (body IS NOT NULL OR file_id IS NOT NULL OR removed_at IS NOT NULL),
  CHECK (length(body) <= 4000)
);

CREATE TABLE chat_reports (
  id uuid PRIMARY KEY,
  message_id uuid NOT NULL REFERENCES chat_messages(id),
  reported_by_user_id uuid NOT NULL REFERENCES users(id),
  reason text NOT NULL,
  resolution text CHECK (resolution IN ('removed','kept')),
  resolved_by_user_id uuid REFERENCES users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  resolved_at timestamptz,
  UNIQUE (message_id, reported_by_user_id)
);

CREATE TABLE user_blocks (
  user_id uuid NOT NULL REFERENCES users(id),
  blocked_user_id uuid NOT NULL REFERENCES users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, blocked_user_id),
  CHECK (user_id <> blocked_user_id)
);

-- ============ 6. Maintenance money ============
CREATE TABLE charge_heads (                     -- 'Maintenance', 'Water', 'Parking'
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL REFERENCES societies(id),
  name text NOT NULL,
  basis text NOT NULL CHECK (basis IN ('per_flat','per_sqft','chosen_flats')),
  rate_paise bigint NOT NULL CHECK (rate_paise >= 0),
  gst_applies boolean NOT NULL DEFAULT true,
  is_active boolean NOT NULL DEFAULT true,
  UNIQUE (society_id, name),
  UNIQUE (society_id, id)
);

CREATE TABLE flat_charges (                     -- special rate, or membership of 'chosen_flats'
  society_id uuid NOT NULL,
  flat_id uuid NOT NULL,
  charge_head_id uuid NOT NULL,
  amount_paise bigint NOT NULL CHECK (amount_paise >= 0),
  PRIMARY KEY (flat_id, charge_head_id),
  FOREIGN KEY (society_id, flat_id) REFERENCES flats (society_id, id),
  FOREIGN KEY (society_id, charge_head_id) REFERENCES charge_heads (society_id, id)
);

CREATE TABLE bill_runs (                        -- one month's billing
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL REFERENCES societies(id),
  period_start date NOT NULL,
  period_end date NOT NULL,
  due_on date NOT NULL,
  status text NOT NULL CHECK (status IN ('draft','published','cancelled')),
  created_by_user_id uuid NOT NULL REFERENCES users(id),
  published_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (society_id, id),
  CHECK (period_end >= period_start)
);
CREATE UNIQUE INDEX uq_bill_runs_period ON bill_runs (society_id, period_start) WHERE status <> 'cancelled';

CREATE TABLE bills (                            -- a draft run is only a preview; bills exist once published
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL REFERENCES societies(id),
  flat_id uuid NOT NULL,
  run_id uuid,
  number bigint NOT NULL,
  kind text NOT NULL CHECK (kind IN ('monthly','opening_balance','one_time')),
  billed_to_name text NOT NULL,                 -- as printed on the day
  issued_on date NOT NULL,
  due_on date NOT NULL,
  subtotal_paise bigint NOT NULL CHECK (subtotal_paise >= 0),
  tax_paise bigint NOT NULL DEFAULT 0 CHECK (tax_paise >= 0),
  total_paise bigint NOT NULL,
  status text NOT NULL DEFAULT 'issued' CHECK (status IN ('issued','cancelled')),
  cancel_reason text,
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (society_id, flat_id) REFERENCES flats (society_id, id),
  FOREIGN KEY (society_id, run_id) REFERENCES bill_runs (society_id, id),
  UNIQUE (society_id, number),
  UNIQUE (society_id, id),
  CHECK (total_paise = subtotal_paise + tax_paise),
  CHECK ((kind = 'monthly') = (run_id IS NOT NULL)),
  CHECK (status <> 'cancelled' OR cancel_reason IS NOT NULL)
);
CREATE UNIQUE INDEX uq_bills_run_flat ON bills (run_id, flat_id) WHERE status = 'issued';
CREATE INDEX ix_bills_flat ON bills (flat_id, due_on);

CREATE TABLE bill_lines (
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL,
  bill_id uuid NOT NULL,
  charge_head_id uuid,
  kind text NOT NULL CHECK (kind IN ('charge','late_fee','opening_balance')),
  label text NOT NULL,
  quantity integer NOT NULL DEFAULT 1 CHECK (quantity > 0),  -- square feet for per_sqft
  rate_paise bigint NOT NULL,
  amount_paise bigint NOT NULL CHECK (amount_paise >= 0),
  tax_paise bigint NOT NULL DEFAULT 0 CHECK (tax_paise >= 0),
  late_fee_for_bill_id uuid,
  FOREIGN KEY (society_id, bill_id) REFERENCES bills (society_id, id),
  FOREIGN KEY (society_id, charge_head_id) REFERENCES charge_heads (society_id, id),
  FOREIGN KEY (society_id, late_fee_for_bill_id) REFERENCES bills (society_id, id),
  CHECK (amount_paise = quantity * rate_paise),
  CHECK ((kind = 'late_fee') = (late_fee_for_bill_id IS NOT NULL))
);
CREATE INDEX ix_bill_lines_bill ON bill_lines (bill_id);

CREATE TABLE payment_accounts (                 -- the builder's or society's own gateway account
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL REFERENCES societies(id),
  provider text NOT NULL,
  key_id text NOT NULL,
  secret_encrypted bytea NOT NULL,
  webhook_secret_encrypted bytea NOT NULL,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (society_id, id)
);
CREATE UNIQUE INDEX uq_payment_accounts_active ON payment_accounts (society_id) WHERE is_active;

CREATE TABLE payment_orders (                   -- one attempt to pay online
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL,
  account_id uuid NOT NULL,
  flat_id uuid NOT NULL,
  created_by_user_id uuid NOT NULL REFERENCES users(id),
  provider_order_id text UNIQUE,
  dues_paise bigint NOT NULL CHECK (dues_paise > 0),
  fee_paise bigint NOT NULL DEFAULT 0 CHECK (fee_paise >= 0),
  status text NOT NULL CHECK (status IN ('created','paid','failed','expired')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (society_id, account_id) REFERENCES payment_accounts (society_id, id),
  FOREIGN KEY (society_id, flat_id) REFERENCES flats (society_id, id),
  UNIQUE (society_id, id)
);

CREATE TABLE payment_webhooks (                 -- every gateway message, once
  id uuid PRIMARY KEY,
  account_id uuid NOT NULL REFERENCES payment_accounts(id),
  provider_event_id text NOT NULL,
  event_type text NOT NULL,
  provider_order_id text,
  provider_payment_id text,
  amount_paise bigint,
  received_at timestamptz NOT NULL DEFAULT now(),
  processed_at timestamptz,
  UNIQUE (account_id, provider_event_id)
);

CREATE TABLE payments (                         -- money actually received
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL REFERENCES societies(id),
  flat_id uuid NOT NULL,
  order_id uuid,
  method text NOT NULL CHECK (method IN ('online','cash','cheque','bank_transfer')),
  amount_paise bigint NOT NULL CHECK (amount_paise > 0),
  reference text,                               -- UTR, cheque number or gateway payment id
  received_on date NOT NULL,
  receipt_number bigint NOT NULL,
  recorded_by_user_id uuid REFERENCES users(id),
  reversed_at timestamptz,
  reversal_reason text,
  reversed_by_user_id uuid REFERENCES users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (society_id, flat_id) REFERENCES flats (society_id, id),
  FOREIGN KEY (society_id, order_id) REFERENCES payment_orders (society_id, id),
  UNIQUE (order_id),
  UNIQUE (society_id, receipt_number),
  UNIQUE (society_id, id),
  CHECK ((method = 'online') = (order_id IS NOT NULL)),
  CHECK (method = 'online' OR recorded_by_user_id IS NOT NULL),
  CHECK ((reversed_at IS NULL) = (reversal_reason IS NULL))
);
CREATE INDEX ix_payments_flat ON payments (flat_id, received_on);

CREATE TABLE payment_allocations (              -- which bills a payment settled
  society_id uuid NOT NULL,
  payment_id uuid NOT NULL,
  bill_id uuid NOT NULL,
  amount_paise bigint NOT NULL CHECK (amount_paise > 0),
  PRIMARY KEY (payment_id, bill_id),
  FOREIGN KEY (society_id, payment_id) REFERENCES payments (society_id, id),
  FOREIGN KEY (society_id, bill_id) REFERENCES bills (society_id, id)
);
CREATE INDEX ix_allocations_bill ON payment_allocations (bill_id);

CREATE TABLE expenses (
  id uuid PRIMARY KEY,
  society_id uuid NOT NULL REFERENCES societies(id),
  spent_on date NOT NULL,
  category text NOT NULL,
  payee text NOT NULL,
  amount_paise bigint NOT NULL CHECK (amount_paise > 0),
  note text,
  file_id uuid,
  service_request_id uuid,
  recorded_by_user_id uuid NOT NULL REFERENCES users(id),
  cancelled_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (society_id, file_id) REFERENCES files (society_id, id),
  FOREIGN KEY (society_id, service_request_id) REFERENCES service_requests (society_id, id)
);
CREATE INDEX ix_expenses_date ON expenses (society_id, spent_on);

-- ============ 7. Notifications, background jobs, audit ============
CREATE TABLE push_devices (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users(id),
  installation_id uuid NOT NULL,
  platform text NOT NULL CHECK (platform IN ('android','ios')),
  fcm_token text NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, installation_id)
);

CREATE TABLE notifications (                    -- the in-app inbox
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users(id),
  society_id uuid NOT NULL REFERENCES societies(id),
  kind text NOT NULL,
  title text NOT NULL,
  body text NOT NULL,
  link jsonb NOT NULL DEFAULT '{}',             -- which screen to open
  created_at timestamptz NOT NULL DEFAULT now(),
  read_at timestamptz
);
CREATE INDEX ix_notifications_inbox ON notifications (user_id, created_at DESC);

CREATE TABLE jobs (                             -- work saved with the change that caused it
  id uuid PRIMARY KEY,
  kind text NOT NULL,
  payload jsonb NOT NULL,
  run_after timestamptz NOT NULL DEFAULT now(),
  attempts integer NOT NULL DEFAULT 0,
  locked_until timestamptz,
  finished_at timestamptz,
  last_error text,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ix_jobs_due ON jobs (run_after) WHERE finished_at IS NULL;

CREATE TABLE audit_events (                     -- office changes: roles, flats, bills, access
  id uuid PRIMARY KEY,
  society_id uuid REFERENCES societies(id),
  organization_id uuid REFERENCES organizations(id),
  actor_user_id uuid REFERENCES users(id),      -- null for the system
  action text NOT NULL,
  entity_type text NOT NULL,
  entity_id uuid,
  details jsonb NOT NULL DEFAULT '{}',          -- field names and ids; no phone numbers
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (society_id IS NOT NULL OR organization_id IS NOT NULL)
);
CREATE INDEX ix_audit_society ON audit_events (society_id, created_at DESC);

-- ============ 8. Rules the database itself enforces ============
CREATE FUNCTION refuse_change() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION '% records cannot be changed or deleted', TG_TABLE_NAME;
END $$;
CREATE TRIGGER gate_events_permanent BEFORE UPDATE OR DELETE ON gate_events
  FOR EACH ROW EXECUTE FUNCTION refuse_change();
CREATE TRIGGER request_events_permanent BEFORE UPDATE OR DELETE ON service_request_events
  FOR EACH ROW EXECUTE FUNCTION refuse_change();
CREATE TRIGGER audit_events_permanent BEFORE UPDATE OR DELETE ON audit_events
  FOR EACH ROW EXECUTE FUNCTION refuse_change();
CREATE TRIGGER gate_visits_no_delete BEFORE DELETE ON gate_visits
  FOR EACH ROW EXECUTE FUNCTION refuse_change();

-- What the guard first wrote stays as written. The only allowed change is clearing
-- the personal details once, when the retention period ends.
CREATE FUNCTION protect_gate_visit() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF (NEW.society_id, NEW.gate_id, NEW.kind, NEW.party_size, NEW.arrived_at, NEW.received_at, NEW.recorded_offline)
     IS DISTINCT FROM
     (OLD.society_id, OLD.gate_id, OLD.kind, OLD.party_size, OLD.arrived_at, OLD.received_at, OLD.recorded_offline) THEN
    RAISE EXCEPTION 'gate visit facts cannot be changed';
  END IF;
  IF OLD.purged_at IS NOT NULL AND NEW.purged_at IS DISTINCT FROM OLD.purged_at THEN
    RAISE EXCEPTION 'purged_at cannot be changed';
  END IF;
  IF (NEW.visitor_name, NEW.visitor_phone, NEW.vehicle_number, NEW.company)
     IS DISTINCT FROM (OLD.visitor_name, OLD.visitor_phone, OLD.vehicle_number, OLD.company)
     OR (OLD.photo_file_id IS NOT NULL AND NEW.photo_file_id IS DISTINCT FROM OLD.photo_file_id) THEN
    IF NOT (OLD.purged_at IS NULL AND NEW.purged_at IS NOT NULL
            AND NEW.visitor_name IS NULL AND NEW.visitor_phone IS NULL
            AND NEW.vehicle_number IS NULL AND NEW.photo_file_id IS NULL) THEN
      RAISE EXCEPTION 'visitor details cannot be edited; add a correction';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER gate_visits_protect BEFORE UPDATE ON gate_visits
  FOR EACH ROW EXECUTE FUNCTION protect_gate_visit();
