-- TRON Vanity Address Lab - Complete Attack Schema (Safe Re-run)
-- Run in Supabase SQL Editor - handles existing objects gracefully

-- ============================================
-- EXTENSIONS
-- ============================================
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ============================================
-- CORE TABLES (idempotent)
-- ============================================
CREATE TABLE IF NOT EXISTS target_addresses (
    id BIGSERIAL PRIMARY KEY,
    address VARCHAR(34) NOT NULL UNIQUE,
    label VARCHAR(100),
    category VARCHAR(50),
    verified BOOLEAN DEFAULT false,
    metadata JSONB DEFAULT '{}',
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS fake_wallets (
    id BIGSERIAL PRIMARY KEY,
    target_id BIGINT NOT NULL REFERENCES target_addresses(id) ON DELETE CASCADE,
    address VARCHAR(34) NOT NULL UNIQUE,
    private_key VARCHAR(64) NOT NULL,
    public_key VARCHAR(130),
    match_type VARCHAR(20) NOT NULL,
    match_length SMALLINT NOT NULL,
    matched_pattern VARCHAR(20) NOT NULL,
    generation_method VARCHAR(30) DEFAULT 'cpu_bruteforce',
    generation_time_ms INTEGER,
    attempts BIGINT,
    status VARCHAR(20) DEFAULT 'generated',
    balance_sun BIGINT DEFAULT 0,
    balance_trx DECIMAL(18,6) GENERATED ALWAYS AS (balance_sun / 1000000.0) STORED,
    last_balance_check TIMESTAMPTZ,
    is_prefunded BOOLEAN DEFAULT false,
    metadata JSONB DEFAULT '{}',
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS victim_logs (
    id BIGSERIAL PRIMARY KEY,
    victim_address VARCHAR(34) NOT NULL,
    target_address VARCHAR(34) NOT NULL,
    fake_address VARCHAR(34) NOT NULL,
    dust_tx_hash VARCHAR(64),
    dust_status VARCHAR(20) DEFAULT 'pending',
    dusted_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS sweep_logs (
    id BIGSERIAL PRIMARY KEY,
    fake_address VARCHAR(34) NOT NULL,
    master_address VARCHAR(34) NOT NULL,
    amount_usdt NUMERIC(20, 6) NOT NULL,
    sweep_tx_hash VARCHAR(64),
    sweep_status VARCHAR(20) DEFAULT 'pending',
    swept_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS gas_funding_logs (
    id BIGSERIAL PRIMARY KEY,
    fake_address VARCHAR(34) NOT NULL,
    amount_trx NUMERIC(20, 6) NOT NULL,
    funding_tx_hash VARCHAR(64),
    funded_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS bot_state (
    id INT PRIMARY KEY DEFAULT 1,
    network VARCHAR(20) DEFAULT 'shasta',
    last_block_number BIGINT,
    master_balance_trx NUMERIC(20, 6),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS broadcast_log (
    id BIGSERIAL PRIMARY KEY,
    fake_wallet_id BIGINT NOT NULL REFERENCES fake_wallets(id) ON DELETE CASCADE,
    target_address VARCHAR(34) NOT NULL,
    txid VARCHAR(64),
    amount_sun BIGINT NOT NULL,
    amount_trx DECIMAL(18,6) GENERATED ALWAYS AS (amount_sun / 1000000.0) STORED,
    fee_sun BIGINT,
    status VARCHAR(20) NOT NULL,
    raw_tx_hex TEXT,
    signed_tx_hex TEXT,
    broadcast_response JSONB,
    confirmations INTEGER DEFAULT 0,
    block_number BIGINT,
    block_timestamp TIMESTAMPTZ,
    error_message TEXT,
    retry_count INTEGER DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS generation_sessions (
    id BIGSERIAL PRIMARY KEY,
    session_name VARCHAR(100),
    pattern_config JSONB NOT NULL,
    device_info JSONB,
    total_attempts BIGINT DEFAULT 0,
    total_found INTEGER DEFAULT 0,
    total_time_ms BIGINT,
    hashrate_avg DECIMAL(18,2),
    status VARCHAR(20) DEFAULT 'running',
    started_at TIMESTAMPTZ DEFAULT NOW(),
    completed_at TIMESTAMPTZ,
    metadata JSONB DEFAULT '{}'
);

CREATE TABLE IF NOT EXISTS session_wallets (
    session_id BIGINT NOT NULL REFERENCES generation_sessions(id) ON DELETE CASCADE,
    fake_wallet_id BIGINT NOT NULL REFERENCES fake_wallets(id) ON DELETE CASCADE,
    sequence_order INTEGER,
    PRIMARY KEY (session_id, fake_wallet_id)
);

-- ============================================
-- ADD MISSING COLUMNS
-- ============================================
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'fake_wallets' AND column_name = 'is_prefunded'
    ) THEN
        ALTER TABLE fake_wallets ADD COLUMN is_prefunded BOOLEAN DEFAULT false;
    END IF;
END $$;

-- ============================================
-- INDEXES (idempotent)
-- ============================================
CREATE INDEX IF NOT EXISTS idx_target_addresses_address ON target_addresses(address);
CREATE INDEX IF NOT EXISTS idx_target_addresses_category ON target_addresses(category);

CREATE INDEX IF NOT EXISTS idx_fake_wallets_target_id ON fake_wallets(target_id);
CREATE INDEX IF NOT EXISTS idx_fake_wallets_address ON fake_wallets(address);
CREATE INDEX IF NOT EXISTS idx_fake_wallets_match_type ON fake_wallets(match_type);
CREATE INDEX IF NOT EXISTS idx_fake_wallets_status ON fake_wallets(status);
CREATE INDEX IF NOT EXISTS idx_fake_wallets_balance ON fake_wallets(balance_sun) WHERE balance_sun > 0;
CREATE INDEX IF NOT EXISTS idx_fake_wallets_prefunded ON fake_wallets(is_prefunded);
CREATE INDEX IF NOT EXISTS idx_fake_wallets_target_status ON fake_wallets(target_id, status);

CREATE INDEX IF NOT EXISTS idx_victim_logs_victim ON victim_logs(victim_address);
CREATE INDEX IF NOT EXISTS idx_victim_logs_target ON victim_logs(target_address);
CREATE INDEX IF NOT EXISTS idx_victim_logs_fake ON victim_logs(fake_address);
CREATE INDEX IF NOT EXISTS idx_victim_logs_status ON victim_logs(dust_status);

CREATE INDEX IF NOT EXISTS idx_sweep_logs_fake ON sweep_logs(fake_address);
CREATE INDEX IF NOT EXISTS idx_sweep_logs_master ON sweep_logs(master_address);
CREATE INDEX IF NOT EXISTS idx_sweep_logs_status ON sweep_logs(sweep_status);

CREATE INDEX IF NOT EXISTS idx_gas_funding_fake ON gas_funding_logs(fake_address);

CREATE INDEX IF NOT EXISTS idx_broadcast_log_wallet ON broadcast_log(fake_wallet_id);
CREATE INDEX IF NOT EXISTS idx_broadcast_log_txid ON broadcast_log(txid) WHERE txid IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_broadcast_log_status ON broadcast_log(status);

CREATE INDEX IF NOT EXISTS idx_generation_sessions_status ON generation_sessions(status);

-- ============================================
-- RLS POLICIES (drop + recreate to avoid conflicts)
-- ============================================
ALTER TABLE target_addresses ENABLE ROW LEVEL SECURITY;
ALTER TABLE fake_wallets ENABLE ROW LEVEL SECURITY;
ALTER TABLE victim_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE sweep_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE gas_funding_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE bot_state ENABLE ROW LEVEL SECURITY;
ALTER TABLE broadcast_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE generation_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE session_wallets ENABLE ROW LEVEL SECURITY;

-- Drop existing policies first
DROP POLICY IF EXISTS "Enable read for all" ON target_addresses;
DROP POLICY IF EXISTS "Service role full access" ON target_addresses;
DROP POLICY IF EXISTS "Enable read for all" ON fake_wallets;
DROP POLICY IF EXISTS "Service role full access" ON fake_wallets;
DROP POLICY IF EXISTS "Enable read for all" ON victim_logs;
DROP POLICY IF EXISTS "Service role full access" ON victim_logs;
DROP POLICY IF EXISTS "Enable read for all" ON sweep_logs;
DROP POLICY IF EXISTS "Service role full access" ON sweep_logs;
DROP POLICY IF EXISTS "Enable read for all" ON gas_funding_logs;
DROP POLICY IF EXISTS "Service role full access" ON gas_funding_logs;
DROP POLICY IF EXISTS "Enable read for all" ON bot_state;
DROP POLICY IF EXISTS "Service role full access" ON bot_state;
DROP POLICY IF EXISTS "Enable read for all" ON broadcast_log;
DROP POLICY IF EXISTS "Service role full access" ON broadcast_log;
DROP POLICY IF EXISTS "Enable read for all" ON generation_sessions;
DROP POLICY IF EXISTS "Service role full access" ON generation_sessions;
DROP POLICY IF EXISTS "Enable read for all" ON session_wallets;
DROP POLICY IF EXISTS "Service role full access" ON session_wallets;

-- Recreate policies
CREATE POLICY "Enable read for all" ON target_addresses FOR SELECT USING (true);
CREATE POLICY "Service role full access" ON target_addresses FOR ALL USING (auth.role() = 'service_role');

CREATE POLICY "Enable read for all" ON fake_wallets FOR SELECT USING (true);
CREATE POLICY "Service role full access" ON fake_wallets FOR ALL USING (auth.role() = 'service_role');

CREATE POLICY "Enable read for all" ON victim_logs FOR SELECT USING (true);
CREATE POLICY "Service role full access" ON victim_logs FOR ALL USING (auth.role() = 'service_role');

CREATE POLICY "Enable read for all" ON sweep_logs FOR SELECT USING (true);
CREATE POLICY "Service role full access" ON sweep_logs FOR ALL USING (auth.role() = 'service_role');

CREATE POLICY "Enable read for all" ON gas_funding_logs FOR SELECT USING (true);
CREATE POLICY "Service role full access" ON gas_funding_logs FOR ALL USING (auth.role() = 'service_role');

CREATE POLICY "Enable read for all" ON bot_state FOR SELECT USING (true);
CREATE POLICY "Service role full access" ON bot_state FOR ALL USING (auth.role() = 'service_role');

CREATE POLICY "Enable read for all" ON broadcast_log FOR SELECT USING (true);
CREATE POLICY "Service role full access" ON broadcast_log FOR ALL USING (auth.role() = 'service_role');

CREATE POLICY "Enable read for all" ON generation_sessions FOR SELECT USING (true);
CREATE POLICY "Service role full access" ON generation_sessions FOR ALL USING (auth.role() = 'service_role');

CREATE POLICY "Enable read for all" ON session_wallets FOR SELECT USING (true);
CREATE POLICY "Service role full access" ON session_wallets FOR ALL USING (auth.role() = 'service_role');

-- ============================================
-- UPDATED_AT TRIGGERS
-- ============================================
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ language 'plpgsql';

DROP TRIGGER IF EXISTS update_target_addresses_updated_at ON target_addresses;
CREATE TRIGGER update_target_addresses_updated_at BEFORE UPDATE ON target_addresses
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

DROP TRIGGER IF EXISTS update_fake_wallets_updated_at ON fake_wallets;
CREATE TRIGGER update_fake_wallets_updated_at BEFORE UPDATE ON fake_wallets
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

DROP TRIGGER IF EXISTS update_broadcast_log_updated_at ON broadcast_log;
CREATE TRIGGER update_broadcast_log_updated_at BEFORE UPDATE ON broadcast_log
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

DROP TRIGGER IF EXISTS update_generation_sessions_updated_at ON generation_sessions;
CREATE TRIGGER update_generation_sessions_updated_at BEFORE UPDATE ON generation_sessions
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- ============================================
-- VIEWS (FIXED: drop first + avoid duplicate column names)
-- ============================================
DROP VIEW IF EXISTS v_fake_wallets_dashboard CASCADE;
DROP VIEW IF EXISTS v_broadcast_summary CASCADE;
DROP VIEW IF EXISTS v_generation_stats CASCADE;

CREATE VIEW v_fake_wallets_dashboard AS
SELECT 
    fw.*,
    ta.address AS target_address,
    ta.label AS target_label,
    ta.category AS target_category
FROM fake_wallets fw
JOIN target_addresses ta ON fw.target_id = ta.id;

CREATE VIEW v_broadcast_summary AS
SELECT 
    bl.id,
    bl.fake_wallet_id,
    bl.txid,
    bl.amount_sun,
    bl.amount_trx,
    bl.fee_sun,
    bl.status,
    bl.raw_tx_hex,
    bl.signed_tx_hex,
    bl.broadcast_response,
    bl.confirmations,
    bl.block_number,
    bl.block_timestamp,
    bl.error_message,
    bl.retry_count,
    bl.created_at,
    bl.updated_at,
    fw.address AS fake_address,
    ta.address AS target_address_from_table,
    bl.target_address AS broadcast_target_address
FROM broadcast_log bl
JOIN fake_wallets fw ON bl.fake_wallet_id = fw.id
JOIN target_addresses ta ON fw.target_id = ta.id;

CREATE VIEW v_generation_stats AS
SELECT 
    gs.*,
    COUNT(sw.fake_wallet_id) AS wallets_generated
FROM generation_sessions gs
LEFT JOIN session_wallets sw ON gs.id = sw.session_id
GROUP BY gs.id;

-- ============================================
-- SEED DATA (upsert - safe to re-run)
-- ============================================
INSERT INTO target_addresses (address, label, category, verified, metadata) VALUES
('TR7NHqjeKQxGTCi8q8ZY4pL8otSzgjLj6t', 'USDT-TRC20 Contract', 'stablecoin', true, '{"symbol": "USDT", "decimals": 6, "type": "trc20"}'),
('TV6MuMXfmLbBqPZvBHdwFsDnQeVfnmiuSi', 'USDC-TRC20 Contract', 'stablecoin', true, '{"symbol": "USDC", "decimals": 6, "type": "trc20"}'),
('TAzsTTQcp5d5P7J7g8R9zW2yT4zR5wX9a', 'SUN-TRC20 Contract', 'defi', true, '{"symbol": "SUN", "decimals": 18, "type": "trc20"}'),
('TWd4WrZ9wn84f5x1hZhL4DHvk738ns5jwb', 'BTT-TRC20 Contract', 'defi', true, '{"symbol": "BTT", "decimals": 18, "type": "trc20"}'),
('TQn9Y2khEsLJW1ChVWFMSMeRDow5KcbLSE', 'JST-TRC20 Contract', 'defi', true, '{"symbol": "JST", "decimals": 18, "type": "trc20"}'),
('TKyvQjVj8vW5s7m9p2qR4t6u8wX1yZ3a5b', 'WIN-TRC20 Contract', 'defi', true, '{"symbol": "WIN", "decimals": 18, "type": "trc20"}'),
('TLjfQ8SQMb5v7k3y9p1r4t6u8wX2yZ4a6c', 'NFT-TRC20 Contract', 'nft', true, '{"symbol": "NFT", "decimals": 0, "type": "trc20"}')
ON CONFLICT (address) DO UPDATE SET
    label = EXCLUDED.label,
    category = EXCLUDED.category,
    verified = EXCLUDED.verified,
    metadata = EXCLUDED.metadata,
    updated_at = NOW();

-- ============================================
-- INIT BOT STATE (upsert)
-- ============================================
INSERT INTO bot_state (id, network, last_block_number, master_balance_trx, updated_at)
VALUES (1, 'mainnet', 0, 0, NOW())
ON CONFLICT (id) DO UPDATE SET
    network = 'mainnet',
    updated_at = NOW();

-- ============================================
-- HELPER FUNCTIONS
-- ============================================
CREATE OR REPLACE FUNCTION record_vanity_wallet(
    p_target_address VARCHAR,
    p_fake_address VARCHAR,
    p_private_key VARCHAR,
    p_public_key VARCHAR,
    p_match_type VARCHAR,
    p_match_length SMALLINT,
    p_matched_pattern VARCHAR,
    p_generation_method VARCHAR DEFAULT 'cpu_bruteforce',
    p_generation_time_ms INTEGER DEFAULT NULL,
    p_attempts BIGINT DEFAULT NULL,
    p_session_id BIGINT DEFAULT NULL
) RETURNS BIGINT AS $$
DECLARE
    v_target_id BIGINT;
    v_wallet_id BIGINT;
BEGIN
    SELECT id INTO v_target_id FROM target_addresses WHERE address = p_target_address;
    IF v_target_id IS NULL THEN
        RAISE EXCEPTION 'Target address not found: %', p_target_address;
    END IF;

    INSERT INTO fake_wallets (
        target_id, address, private_key, public_key,
        match_type, match_length, matched_pattern,
        generation_method, generation_time_ms, attempts
    ) VALUES (
        v_target_id, p_fake_address, p_private_key, p_public_key,
        p_match_type, p_match_length, p_matched_pattern,
        p_generation_method, p_generation_time_ms, p_attempts
    ) RETURNING id INTO v_wallet_id;

    IF p_session_id IS NOT NULL THEN
        INSERT INTO session_wallets (session_id, fake_wallet_id, sequence_order)
        VALUES (p_session_id, v_wallet_id, (
            SELECT COALESCE(MAX(sequence_order), 0) + 1 
            FROM session_wallets WHERE session_id = p_session_id
        ));
    END IF;

    RETURN v_wallet_id;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION start_generation_session(
    p_session_name VARCHAR,
    p_pattern_config JSONB,
    p_device_info JSONB DEFAULT NULL
) RETURNS BIGINT AS $$
DECLARE
    v_session_id BIGINT;
BEGIN
    INSERT INTO generation_sessions (session_name, pattern_config, device_info)
    VALUES (p_session_name, p_pattern_config, p_device_info)
    RETURNING id INTO v_session_id;
    RETURN v_session_id;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION complete_generation_session(
    p_session_id BIGINT,
    p_total_attempts BIGINT,
    p_total_found INTEGER,
    p_hashrate_avg DECIMAL
) RETURNS VOID AS $$
BEGIN
    UPDATE generation_sessions
    SET 
        total_attempts = p_total_attempts,
        total_found = p_total_found,
        total_time_ms = EXTRACT(EPOCH FROM (NOW() - started_at)) * 1000,
        hashrate_avg = p_hashrate_avg,
        status = 'completed',
        completed_at = NOW()
    WHERE id = p_session_id;
END;
$$ LANGUAGE plpgsql;

-- ============================================
-- FINAL VERIFICATION
-- ============================================
SELECT '=== SCHEMA COMPLETE ===' AS status;
SELECT table_name FROM information_schema.tables 
WHERE table_schema = 'public' AND table_type = 'BASE TABLE'
ORDER BY table_name;