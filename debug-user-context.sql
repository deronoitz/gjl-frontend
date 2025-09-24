-- Debug script untuk mencari tahu mengapa user context tidak ter-set

-- 1. Test fungsi set_config
SELECT 'Testing set_config function...' as test_step;

-- Test set_config function
SELECT set_config('app.current_user_id', 'test-user-123', true) as set_config_result;

-- Cek apakah setting ter-set
SELECT current_setting('app.current_user_id', true) as current_user_id_setting;

-- 2. Test get_current_user_context function
SELECT 'Testing get_current_user_context function...' as test_step;

-- Test dengan setting yang sudah di-set
SELECT * FROM get_current_user_context();

-- 3. Test dengan user ID yang benar-benar ada
DO $$
DECLARE
    real_user_id UUID;
    user_name TEXT;
BEGIN
    -- Get real user
    SELECT id, name INTO real_user_id, user_name FROM users LIMIT 1;
    
    IF real_user_id IS NULL THEN
        RAISE EXCEPTION 'No users found in database';
    END IF;
    
    RAISE NOTICE 'Using real user: % (%)', user_name, real_user_id;
    
    -- Set real user context
    PERFORM set_config('app.current_user_id', real_user_id::TEXT, true);
    PERFORM set_config('app.current_ip_address', '192.168.1.100', true);
    PERFORM set_config('app.current_user_agent', 'Debug Test Browser', true);
    PERFORM set_config('app.current_session_id', gen_random_uuid()::TEXT, true);
    
    -- Test get_current_user_context
    RAISE NOTICE 'Context after setting:';
END $$;

SELECT 'Context after setting real user:' as test_case, * FROM get_current_user_context();

-- 4. Test log_activity function directly
SELECT 'Testing log_activity trigger function...' as test_step;

-- Cek apakah ada announcement untuk test
DO $$
DECLARE
    test_announcement_id UUID;
    original_title TEXT;
    test_title TEXT;
BEGIN
    -- Get first announcement
    SELECT id, title INTO test_announcement_id, original_title FROM announcements LIMIT 1;
    
    IF test_announcement_id IS NULL THEN
        RAISE NOTICE 'No announcements found for testing';
        RETURN;
    END IF;
    
    RAISE NOTICE 'Testing with announcement: % (%)', original_title, test_announcement_id;
    
    -- Create unique test title
    test_title := original_title || ' [DEBUG TEST ' || extract(epoch from now())::text || ']';
    
    -- Update untuk trigger log_activity
    UPDATE announcements 
    SET title = test_title,
        updated_at = NOW()
    WHERE id = test_announcement_id;
    
    RAISE NOTICE 'Updated title to: %', test_title;
    
    -- Check immediate result
    PERFORM pg_sleep(0.1);
    
    -- Restore original
    UPDATE announcements 
    SET title = original_title,
        updated_at = NOW()
    WHERE id = test_announcement_id;
    
    RAISE NOTICE 'Restored title to: %', original_title;
END $$;

-- 5. Check hasil activity logs
SELECT 'Checking activity logs from debug test...' as test_step;

SELECT 
    'Recent logs:' as info,
    table_name,
    operation,
    user_id,
    CASE 
        WHEN user_info IS NOT NULL THEN user_info->>'name'
        ELSE 'null'
    END as user_name,
    ip_address,
    user_agent,
    session_id,
    description,
    timestamp
FROM activity_logs 
WHERE table_name = 'announcements'
  AND timestamp > NOW() - INTERVAL '1 minute'
ORDER BY timestamp DESC
LIMIT 3;

-- 6. Debug current settings
SELECT 'Current session settings:' as info;
SELECT 
    'app.current_user_id' as setting_name,
    current_setting('app.current_user_id', true) as setting_value
UNION ALL
SELECT 
    'app.current_ip_address' as setting_name,
    current_setting('app.current_ip_address', true) as setting_value
UNION ALL
SELECT 
    'app.current_user_agent' as setting_name,
    current_setting('app.current_user_agent', true) as setting_value
UNION ALL
SELECT 
    'app.current_session_id' as setting_name,
    current_setting('app.current_session_id', true) as setting_value;

-- 7. Test trigger function secara langsung
SELECT 'Testing trigger function behavior...' as test_step;

-- Cek apakah trigger ada
SELECT 
    trigger_name,
    event_manipulation,
    action_timing,
    action_statement
FROM information_schema.triggers 
WHERE trigger_name LIKE '%activity_log%'
  AND event_object_table = 'announcements';

-- Clear context
SELECT set_config('app.current_user_id', '', true);
SELECT set_config('app.current_ip_address', '', true);
SELECT set_config('app.current_user_agent', '', true);
SELECT set_config('app.current_session_id', '', true);

SELECT '✅ Debug test completed!' as result;
