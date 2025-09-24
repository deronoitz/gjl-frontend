-- Test script untuk memverifikasi perbaikan set_config function

-- 1. Test set_config function yang sudah diperbaiki
SELECT '🧪 Testing fixed set_config function...' as test_step;

-- Test basic functionality
SELECT set_config('app.test_setting', 'test_value_123', true) as set_config_result;

-- Verify setting was set
SELECT 
    'app.test_setting' as setting_name,
    current_setting('app.test_setting', true) as current_value,
    CASE 
        WHEN current_setting('app.test_setting', true) = 'test_value_123' 
        THEN '✅ PASS' 
        ELSE '❌ FAIL' 
    END as test_result;

-- 2. Test user context setting
SELECT '🧪 Testing user context setting...' as test_step;

DO $$
DECLARE
    real_user_id UUID;
    user_name TEXT;
    test_ip TEXT := '192.168.1.200';
    test_agent TEXT := 'Fixed Test Browser';
    test_session UUID := gen_random_uuid();
BEGIN
    -- Get real user
    SELECT id, name INTO real_user_id, user_name FROM users LIMIT 1;
    
    IF real_user_id IS NULL THEN
        RAISE EXCEPTION 'No users found in database';
    END IF;
    
    RAISE NOTICE '🔧 Using real user: % (%)', user_name, real_user_id;
    
    -- Set user context using fixed function
    PERFORM set_config('app.current_user_id', real_user_id::TEXT, true);
    PERFORM set_config('app.current_ip_address', test_ip, true);
    PERFORM set_config('app.current_user_agent', test_agent, true);
    PERFORM set_config('app.current_session_id', test_session::TEXT, true);
    
    RAISE NOTICE '✅ User context set successfully';
END $$;

-- 3. Verify user context
SELECT '🔍 Verifying user context...' as test_step;

SELECT 
    user_id,
    ip_address,
    user_agent,
    session_id,
    CASE 
        WHEN user_id IS NOT NULL THEN '✅ user_id OK'
        ELSE '❌ user_id NULL'
    END as user_id_status,
    CASE 
        WHEN ip_address IS NOT NULL THEN '✅ ip_address OK'
        ELSE '❌ ip_address NULL'
    END as ip_status
FROM get_current_user_context();

-- 4. Test activity logging dengan context yang sudah di-set
SELECT '🧪 Testing activity logging with fixed context...' as test_step;

DO $$
DECLARE
    test_announcement_id UUID;
    original_title TEXT;
    test_title TEXT;
    log_count_before INT;
    log_count_after INT;
BEGIN
    -- Get first announcement
    SELECT id, title INTO test_announcement_id, original_title FROM announcements LIMIT 1;
    
    IF test_announcement_id IS NULL THEN
        RAISE NOTICE '⚠️ No announcements found for testing';
        RETURN;
    END IF;
    
    -- Count logs before
    SELECT COUNT(*) INTO log_count_before 
    FROM activity_logs 
    WHERE table_name = 'announcements' 
      AND timestamp > NOW() - INTERVAL '1 minute';
    
    RAISE NOTICE '📊 Activity logs before test: %', log_count_before;
    
    -- Create unique test title
    test_title := original_title || ' [FIXED TEST ' || extract(epoch from now())::text || ']';
    
    -- Update untuk trigger activity log
    UPDATE announcements 
    SET title = test_title,
        updated_at = NOW()
    WHERE id = test_announcement_id;
    
    RAISE NOTICE '📝 Updated announcement: %', test_title;
    
    -- Small delay
    PERFORM pg_sleep(0.1);
    
    -- Count logs after
    SELECT COUNT(*) INTO log_count_after 
    FROM activity_logs 
    WHERE table_name = 'announcements' 
      AND timestamp > NOW() - INTERVAL '1 minute';
    
    RAISE NOTICE '📊 Activity logs after test: %', log_count_after;
    
    -- Restore original title
    UPDATE announcements 
    SET title = original_title,
        updated_at = NOW()
    WHERE id = test_announcement_id;
    
    RAISE NOTICE '🔄 Restored original title: %', original_title;
    
    -- Report result
    IF log_count_after > log_count_before THEN
        RAISE NOTICE '✅ Activity logging is working!';
    ELSE
        RAISE NOTICE '❌ Activity logging may not be working';
    END IF;
END $$;

-- 5. Check hasil activity logs
SELECT '📋 Checking recent activity logs...' as test_step;

SELECT 
    table_name,
    operation,
    CASE 
        WHEN user_id IS NOT NULL THEN '✅ ' || user_id::TEXT
        ELSE '❌ NULL'
    END as user_id_status,
    CASE 
        WHEN user_info IS NOT NULL THEN '✅ ' || (user_info->>'name')
        ELSE '❌ NULL'
    END as user_info_status,
    CASE 
        WHEN ip_address IS NOT NULL THEN '✅ ' || ip_address::TEXT
        ELSE '❌ NULL'
    END as ip_address_status,
    CASE 
        WHEN user_agent IS NOT NULL THEN '✅ Present'
        ELSE '❌ NULL'
    END as user_agent_status,
    changed_fields,
    timestamp
FROM activity_logs 
WHERE table_name = 'announcements'
  AND timestamp > NOW() - INTERVAL '2 minutes'
ORDER BY timestamp DESC
LIMIT 3;

-- 6. Summary
SELECT '📊 Test Summary...' as test_step;

SELECT 
    CASE 
        WHEN COUNT(*) = 0 THEN '❌ No recent activity logs found'
        ELSE '✅ Found ' || COUNT(*) || ' recent activity log(s)'
    END as log_count_status
FROM activity_logs 
WHERE table_name = 'announcements' 
  AND timestamp > NOW() - INTERVAL '2 minutes';

SELECT 
    CASE 
        WHEN COUNT(*) = 0 THEN '❌ No logs with user_id found'
        ELSE '✅ Found ' || COUNT(*) || ' log(s) with user_id'
    END as user_id_populated_status
FROM activity_logs 
WHERE table_name = 'announcements' 
  AND timestamp > NOW() - INTERVAL '2 minutes'
  AND user_id IS NOT NULL;

-- Clean up
SELECT set_config('app.current_user_id', '', true);
SELECT set_config('app.current_ip_address', '', true);
SELECT set_config('app.current_user_agent', '', true);
SELECT set_config('app.current_session_id', '', true);
SELECT set_config('app.test_setting', '', true);

SELECT '🎉 Test completed! Check results above.' as final_result;
